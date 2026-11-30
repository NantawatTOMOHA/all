-- Residents' mover: residents go where we want. With A-Life's module registry this is the
-- "jimmy_resident_post" decision module (bottom of this file's module section); otherwise (older
-- A-Life) through A-Life's own orders, as described here.
-- Setting a garrison post and hoping A-Life's garrison stance walks them there lost out to
-- A-Life's other routines (patrol, regroup, noises) and failed paths. Orders come right
-- after fighting in A-Life's decisions and before all of that, so on the machine running a
-- resident (J.aiUids), about once a second:
--   away from their spot (memory.garrisonPost: their post, job or rest spot, a leg of a long
--   walk, a mission exit or patrol point)   a quiet "follow" order aimed at the spot
--   there                                   a quiet "hold" order on it
-- Fighting comes first (A-Life answers threats before orders) and they come back afterwards.
-- Left alone: anyone surrendered, following a player (memory.jimmyOrder) or off screen.
-- Off duty (not on a guard post, not working a job) and holding their spot with nothing
-- threatening them, they sit on the ground (A-Life's only sitting pose; there's none for
-- chairs). Guards and workers stand. The sitting pose is cleared before they walk (a held
-- pose keeps them from moving).
-- Arriving: they hold once within `arrive` of the spot and only walk again past `near`
-- (so jobs that need them right there, like lifting a body, get them there) - and only in the spot's room (or both
-- outdoors) or with a clear line to it: 0.8 tiles off through a wall isn't there. A guard's own post (post module) is
-- stricter: while its tile is free they're there only on that tile, walked to with legTolerance (M.postTileFree).
-- Doors first: at their base, a walk to a spot in another room, building or outdoors goes in legs along a route we plan
-- through doors (their own windows only when no door will do, and only harmless ones); see "door-first legs" below.
-- A-Life's own walks of theirs there (wandering, errands, programs, retreats) get the same legs on Movement.begin
-- (M.alifeLeg), walked in the one move to A-Life's own target (M.walkOn, through Movement.adminDestination).
-- A spot on another floor: door-first legs on their own floor to the stairs, the stairs, then the legs of that floor
-- ("another floor" below); no stairs or no way to them by a door, the spot is set aside at once and someone outdoors
-- goes indoors to wait (M.shelterFor: on a tile clear of the doors), with "(can't get there)" on their hover line (M.noWay).
-- Getting stuck: a spot on a wall, tree, furniture or other blocked tile is moved to the nearest
-- open tile (the engine's own "could a character stand here" test); a spot A-Life couldn't find a way
-- to (its move failed as unreachable twice, or no route by a door exists) is set aside for that resident for
-- unreachableMs and the next nearest used (when that fails twice too, they wait out the set-aside). Progress is measured along the path when the engine has one (the distance left),
-- else by distance moved, so jittering or circling in place counts as stuck; no progress for stuckMs
-- sends them on a short detour off the way the path was heading (ahead-left / ahead-right, alternating,
-- to a tile with a clear line), then on again - at most maxDetours in a row, then they're left to
-- A-Life's own repathing (and the server's out-of-sight snap). Time spent at a door or window
-- (unlocking, climbing) doesn't count as stuck. stuckFor[uid] says how long (hover tag).
-- A walk A-Life refuses (1.3.14's refused goal: any walk within 1.5 tiles of the one it last gave up on, for 60 s / 15 s)
-- is never sent: the ring tile beside it instead, or a wait until the refusal lapses (M.refused; "(can't get there)").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/AnimalPens"
local J = ProjectALifeJimmy
local R = J.Residents

local M = { near = 2.0, arrive = 1.0, roam = 8.0, roamWatch = 45, longWalk = 20, unreachableMs = 180000, unreachable = {}, pathProgress = 0.5,
    failsToSetAside = 2, failWindowMs = 300000, fails = {}, walking = {}, followMs = 120000, stuckMs = 8000, maxDetours = 2, detourMs = 5000, progress = 0.75, detourTiles = 3,
    track = {}, detours = {}, stuckFor = {}, open = {}, holdMs = 600000, refreshMs = 30000, everyMs = 1000, nextMs = 0,
    sitEveryMs = 15000, applied = {}, sitAt = {}, openChosen = {}, via = {}, givenUp = {},
    noWay = {}, noWayMs = 30000, shelters = {}, shelterVia = {}, stairsSeen = {}, refusals = {},
    metrics = { follow = 0, hold = 0, sat = 0, detours = 0, moved = 0, routes = 0, legs = 0, noRoute = 0, routeCapped = 0, spent = 0 } }
R.mover = M

local stand

-- Something A-Life can "follow" that stays put on a spot.
function M.spotTarget(spot)
    local x, y, z = spot.x, spot.y, spot.z or 0
    return { getX = function() return x end, getY = function() return y end, getZ = function() return z end,
        isDead = function() return false end, jimmySpot = true }
end

-- Can someone stand on this tile? (nil square, not loaded here: assume so.)
function M.standable(x, y, z) return J.standable(x, y, z) end   -- (Core: shared with keep-out, traders, discretion)

local function spotKey(spot)
    return string.format("%d,%d,%d", math.floor(spot.x), math.floor(spot.y), math.floor(tonumber(spot.z) or 0))
end
M.spotKey = spotKey

-- Drop expired set-asides (and a resident's table when it's empty).
function M.pruneUnreachable(uid, now)
    local mine = uid and M.unreachable[uid]
    if mine == nil then return end
    now = now or J.nowMs()
    local any = false
    for key, untilMs in pairs(mine) do
        if now >= untilMs then mine[key] = nil else any = true end
    end
    if not any then M.unreachable[uid] = nil end
end

local function setAside(uid, key, now)
    local mine = uid and M.unreachable[uid]
    local untilMs = mine and mine[key]
    if untilMs == nil then return false end
    if (now or J.nowMs()) >= untilMs then mine[key] = nil return false end
    return true
end

-- Set this spot aside for this resident now, for unreachableMs (false: it was already).
function M.setAsideNow(uid, spot, now)
    if uid == nil or type(spot) ~= "table" or tonumber(spot.x) == nil then return false end
    now = now or J.nowMs()
    local key = spotKey(spot)
    if M.fails[uid] then M.fails[uid][key] = nil end
    if setAside(uid, key, now) then return false end
    M.pruneUnreachable(uid, now)
    M.unreachable[uid] = M.unreachable[uid] or {}
    M.unreachable[uid][key] = now + M.unreachableMs
    M.metrics.unreachable = (M.metrics.unreachable or 0) + 1
    return true
end

-- A-Life couldn't find a way to this spot for this resident. One failure can be a moment's blockage (someone in the
-- doorway, a slow path request): only a second one within failWindowMs sets it aside, for unreachableMs. (The first one
-- also has the next walk there planned by a door: M.routeLeg.) Always the spot they were sent to, never a replacement
-- tile or a leg: keyed to replacements, the set-aside spread ring by ring round one unreachable spot, two failed walks
-- a tile (the 2026-09-28 full test's body job).
function M.noteUnreachable(uid, spot, now)
    if uid == nil or type(spot) ~= "table" or tonumber(spot.x) == nil then return false end
    now = now or J.nowMs()
    local key = spotKey(spot)
    M.fails[uid] = M.fails[uid] or {}
    local f = M.fails[uid][key]
    if f == nil or now - f.firstAt > M.failWindowMs then f = { count = 0, firstAt = now } M.fails[uid][key] = f end
    f.count = f.count + 1
    if f.count < M.failsToSetAside then return false end
    if setAside(uid, key, now) then
        -- set aside already, and the walks to the tile tried instead failed as often: wait until the set-aside ends
        -- (M.gaveUp) instead of walking there and failing for ever (a blocked spot's replacement never changes with its
        -- set-aside, and ring by ring round it was the body job's 300 s of failed walks)
        M.fails[uid][key] = nil
        M.givenUp[uid] = { key = key, untilMs = M.unreachable[uid][key] }
        M.metrics.gaveUp = (M.metrics.gaveUp or 0) + 1
        J.log(string.format("residents: %s can't reach %s or the tile tried for it: waiting", tostring(uid), key))
        return false
    end
    return M.setAsideNow(uid, spot, now)
end

-- Given up on this spot (the one they were sent to) for now: M.noteUnreachable above.
function M.gaveUp(uid, spot, now)
    local g = uid and M.givenUp[uid]
    if g == nil then return false end
    if type(spot) ~= "table" or tonumber(spot.x) == nil or g.key ~= spotKey(spot) or now >= g.untilMs then M.givenUp[uid] = nil return false end
    return true
end

-- Anything set aside for this resident within 3 tiles of the spot (then the shared cache can't be used)?
local function setAsideNear(uid, spot, now)
    local mine = uid and M.unreachable[uid]
    if mine == nil then return false end
    for key, untilMs in pairs(mine) do
        if (now or J.nowMs()) < untilMs then
            local x, y, z = key:match("^(-?%d+),(-?%d+),(-?%d+)$")
            if x and tonumber(z) == math.floor(tonumber(spot.z) or 0) and math.abs(tonumber(x) - math.floor(spot.x)) <= 3
                    and math.abs(tonumber(y) - math.floor(spot.y)) <= 3 then return true end
        end
    end
    return false
end

-- Is this tile outdoors (loaded, and in no room)? Unloaded: can't tell, so no.
function M.outdoors(p)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return false end
    local _, sq = J.call(cell, "getGridSquare", math.floor(p.x), math.floor(p.y), math.floor(tonumber(p.z) or 0))
    return sq ~= nil and J.roomKey(sq) == nil
end

-- Are two tiles in the same room (by the game's room id), or both outdoors? Unloaded: can't tell, so yes.
function M.sameRoom(a, b)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return true end
    local _, sa = J.call(cell, "getGridSquare", math.floor(a.x), math.floor(a.y), math.floor(tonumber(a.z) or 0))
    local _, sb = J.call(cell, "getGridSquare", math.floor(b.x), math.floor(b.y), math.floor(tonumber(b.z) or 0))
    if sa == nil or sb == nil then return true end
    return J.roomKey(sa) == J.roomKey(sb)
end

-- The spot, or the nearest open tile within 3 (same floor) when it's blocked or set aside for this resident: only a
-- tile with a clear line from the spot (not one in the room behind a wall), or for a blocked spot also one in its room.
-- Blocked spots used to take any open tile: a post on a kitchen counter by the outside wall went to the tile outside
-- it, where every path failed (the 2026-09-28 full test). metrics.moved counts a replacement only when it's another tile
-- than last time for this spot (and resident, when set aside for them): a set-aside skips the cache, so every
-- evaluation recomputed it and counted it again ("spots moved off furniture 123", one tile). avoid: a tile never taken
-- instead (the post a rest spot sits beside, M.asidePost: in a pocket of one tile the nearest open tile was the post).
function M.openSpot(spot, uid, now, avoid)
    local key = spotKey(spot)
    local personal = setAsideNear(uid, spot, now) or avoid ~= nil
    local cached = not personal and M.open[key] or nil
    if cached ~= nil then return cached end
    local chosen = (personal and tostring(uid) or "") .. "|" .. key
    local out = spot
    local blocked = not M.standable(spot.x, spot.y, spot.z)
    local aside = not blocked and setAside(uid, key, now)
    if blocked or aside then
        for r = 1, 3 do
            local best, bestD
            for dx = -r, r do
                for dy = -r, r do
                    if (math.abs(dx) == r or math.abs(dy) == r) then
                        local c = { x = math.floor(spot.x + dx) + 0.5, y = math.floor(spot.y + dy) + 0.5, z = spot.z or 0 }
                        local d = dx * dx + dy * dy
                        if (bestD == nil or d < bestD) and not setAside(uid, spotKey(c), now) and M.standable(c.x, c.y, c.z)
                                and not (avoid ~= nil and spotKey(c) == spotKey(avoid))
                                and (M.lineClear(spot, c) or (blocked and M.sameRoom(spot, c))) then best, bestD = c, d end
                    end
                end
            end
            if best then
                out = best
                local tile = spotKey(best)
                if M.openChosen[chosen] ~= tile then M.openChosen[chosen], M.metrics.moved = tile, M.metrics.moved + 1 end
                break
            end
        end
    end
    if out == spot then M.openChosen[chosen] = nil end
    if not personal then M.open[key] = out end
    return out
end

-- Is the straight line between two tiles free of walls and closed doors (the engine's movement test)? ignoreDoors: shut
-- doors don't count (LosUtil's last argument: with false, isDoorBlockedTo stops the line too; 42.21 jar).
local function lineClear(a, b, ignoreDoors)
    if LosUtil == nil or type(LosUtil.lineClearCollide) ~= "function" then return true end
    local ok, blocked = pcall(LosUtil.lineClearCollide, math.floor(b.x), math.floor(b.y), math.floor(tonumber(b.z) or 0),
        math.floor(a.x), math.floor(a.y), math.floor(tonumber(a.z) or 0), ignoreDoors == true)
    return not ok or blocked ~= true
end
M.lineClear = lineClear

-- A detour tile off the way they were heading (the path's direction when the engine has one, else
-- straight at the target): ahead-left or ahead-right, alternating with tries, then square to the side;
-- the first open tile with a clear line from here.
function M.detourSpot(here, target, tries, shell)
    local heading = math.atan2(target.y - here.y, target.x - here.x)
    -- the way they face, if it's roughly toward the target (the path bending round something); otherwise straight at it
    local okX, fx = J.call(shell, "getForwardDirectionX")
    local okY, fy = J.call(shell, "getForwardDirectionY")
    if okX and okY and tonumber(fx) and tonumber(fy) and (fx ~= 0 or fy ~= 0) then
        local facing = math.atan2(fy, fx)
        local diff = math.abs(J.mod(facing - heading + math.pi, 2 * math.pi) - math.pi)   -- (not %: the game's truncates)
        if diff < math.pi / 2 then heading = facing end
    end
    local side = (tries % 2 == 0) and 1 or -1
    for _, turn in ipairs({ math.pi / 4, math.pi / 2 }) do
        for _, dist in ipairs({ 2, M.detourTiles }) do
            local angle = heading + side * turn
            local c = { x = math.floor(here.x + math.cos(angle) * dist) + 0.5, y = math.floor(here.y + math.sin(angle) * dist) + 0.5,
                z = J.floorOf(tonumber(here.z) or tonumber(target.z)) }   -- (a step aside on their own floor)
            if M.standable(c.x, c.y, c.z) and lineClear(here, c) then return c end
        end
    end
    return nil   -- nothing clear to step to (a corridor, a doorway): no detour; A-Life's own repathing carries on
end

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- Is their spot their own guard post: their target, held (jimmyTargetHold), with garrisonPost on its tile? Not a leg of a
-- long walk (R.walk), a mission's exit or an errand's target (Bodies, Sweep, jobs: those set jimmyTargetHold false), which
-- move garrisonPost alone or drop the hold. A hand-over's relief holds their side tile the same way (hasPost).
function M.postSpot(m)
    local t, p = m.jimmyTarget, m.garrisonPost
    return m.jimmyTargetHold == true and type(t) == "table" and type(p) == "table" and tonumber(t.x) ~= nil and tonumber(p.x) ~= nil
        and math.floor(t.x) == math.floor(p.x) and math.floor(t.y) == math.floor(p.y)
        and math.floor(tonumber(t.z) or 0) == math.floor(tonumber(p.z) or 0)
end

-- Is anyone but them (a player or an NPC, alive) on this tile, or within tileClear of its centre? Not loaded here: no.
-- The margin: a guard leaving by the one doorway the relief waits in (a post just inside the front door) is off the
-- tile a step before they've passed her, and a walk on then meets them head-on (A-Life's crowd arrival, 0.8, ends it).
-- onlyOn: the uids that count only standing on the tile itself, one or several separated by spaces (a relief's waiting
-- tile and the guard on the post beside it; a post and everyone resting right beside it, R.markAside): M.named.
M.tileClear = 0.8
function M.named(list, uid)
    return type(list) == "string" and uid ~= nil and string.find(" " .. list .. " ", " " .. tostring(uid) .. " ", 1, true) ~= nil
end
function M.tileTaken(spot, uid, shell, onlyOn)
    local okCell, cell = pcall(getCell)
    local fx, fy, z = math.floor(spot.x), math.floor(spot.y), math.floor(tonumber(spot.z) or 0)
    local cx, cy = fx + 0.5, fy + 0.5
    for ox = -1, 1 do
        for oy = -1, 1 do
            local _, sq = J.call(okCell and cell or nil, "getGridSquare", fx + ox, fy + oy, z)
            local okM, movers = J.call(sq, "getMovingObjects")
            local _, size = J.call(okM and movers or nil, "size")
            for i = 0, (tonumber(size) or 0) - 1 do
                local _, body = J.call(movers, "get", i)
                if body ~= nil and body ~= shell and J.personKind(body) ~= nil then
                    local _, dead = J.call(body, "isDead")
                    local _, data = J.call(body, "getModData")
                    local own = uid ~= nil and type(data) == "table" and data.ProjectALifeUID == uid
                    local beside = onlyOn ~= nil and type(data) == "table" and M.named(onlyOn, data.ProjectALifeUID)
                    if dead ~= true and not own then
                        if ox == 0 and oy == 0 then return true end
                        local _, bx = J.call(body, "getX")
                        local _, by = J.call(body, "getY")
                        if not beside and tonumber(bx) and tonumber(by) and (bx - cx) ^ 2 + (by - cy) ^ 2 <= M.tileClear * M.tileClear then return true end
                    end
                end
            end
        end
    end
    return false
end

local function onTile(here, spot)
    return J.floorOf(here.z) == math.floor(tonumber(spot.z) or 0) and math.floor(here.x) == math.floor(spot.x)
        and math.floor(here.y) == math.floor(spot.y)
end
M.onTile = onTile

-- A guard post (M.postSpot) whose tile is free (standable, nobody else on it): they belong on that tile itself, not
-- within `arrive` of it. The relief of a hand-over whose post had no free tile beside it was sent to the guard's own
-- tile; A-Life's crowd arrival stopped her touching the guard, outside the front door, 0.8 off - "there" - and after the
-- swap nothing changed her spot or her hold, so she stood there and the post's tile stood empty until the Full test's
-- step ended (2026-10-01, 33 s). Any guard ended a walk A-Life's 0.8 short (more than half a tile: the next tile) too.
-- A relief on her waiting tile (jimmyResident.relieves, the server's Shifts.lua): the guard she relieves counts only
-- standing on it - on the post beside it, 0.7 from its centre after their own exact walk, they kept her a tile short.
-- On a post, the same for everyone resting right beside it (R.markAside).
function M.postTileFree(record, spot, shell)
    local m = type(record.memory) == "table" and record.memory or {}
    local res = R.residentOf(record)
    local relieves = type(res) == "table" and res.relieves or nil
    return M.postSpot(m) and M.standable(spot.x, spot.y, spot.z) and not M.tileTaken(spot, record.uid, shell, relieves)
end

-- The post tile their rest spot sits right beside (jimmyResident.aside, the server's R.markAside: "x,y,z"), or nil. Not for
-- anyone holding a post.
function M.asidePost(record)
    local m = type(record.memory) == "table" and record.memory or {}
    local res = R.residentOf(record)
    local a = m.jimmyTargetHold ~= true and type(res) == "table" and type(res.aside) == "string" and res.aside or nil
    if not a then return nil end
    local x, y, z = string.match(a, "^(-?%d+),(-?%d+),(-?%d+)$")
    if x == nil then return nil end
    return { x = tonumber(x), y = tonumber(y), z = tonumber(z) }
end

-- A relief who waited on the outgoing guard's way out holds the post with jimmyResident.clear = "x,y,z k k ..." (the
-- server's Sh.markClearing): the tile beside her waiting tile she steps aside to, then the way's tiles ("x,y", her floor)
-- from the post up to her waiting tile, then after " | " the rest of the guard's way. While anyone is on the post or on one of those tiles (M.tileTaken, the post's
-- `relieves` counting only standing on it) the tile aside, else nil: the post. Sent straight to the post at the swap, she
-- walked back onto the guard's way, and in a corridor neither could get past ("stuck 10s" for the guard). The tile aside
-- taken by someone else: where she stands, unless that is on the way - then a free tile beside her off the way and not the
-- post, else the tile aside all the same (she waits against them). nil once she is on the post, or when the tile aside
-- isn't floor.
function M.clearAside(record, here, shell)
    local m = type(record.memory) == "table" and record.memory or {}
    local res = R.residentOf(record)
    local c = type(res) == "table" and type(res.clear) == "string" and res.clear or nil
    local post = type(m.garrisonPost) == "table" and m.garrisonPost or nil
    if c == nil or post == nil or here == nil or not M.postSpot(m) or onTile(here, post) then return nil end
    local ax, ay, az, rest = string.match(c, "^(-?%d+),(-?%d+),(-?%d+)(.*)$")
    if ax == nil then return nil end
    local aside = { x = tonumber(ax), y = tonumber(ay), z = tonumber(az) }
    if not M.standable(aside.x, aside.y, aside.z) then return nil end
    local relieves = res.relieves
    local near, far = rest, ""
    local bar = string.find(rest, "|", 1, true)
    if bar ~= nil then near, far = string.sub(rest, 1, bar - 1), string.sub(rest, bar + 1) end
    local way, blocked = {}, M.tileTaken(post, record.uid, shell, relieves)
    for x, y in string.gmatch(near, "(-?%d+),(-?%d+)") do
        way[x .. "," .. y] = true
        blocked = blocked or M.tileTaken({ x = tonumber(x), y = tonumber(y), z = aside.z }, record.uid, shell, relieves)
    end
    for x, y in string.gmatch(far, "(-?%d+),(-?%d+)") do way[x .. "," .. y] = true end   -- (the rest of the way: never stepped onto)
    if not blocked then return nil end
    if not M.tileTaken(aside, record.uid, shell) then return aside end
    local hx, hy = math.floor(here.x), math.floor(here.y)
    local px, py = math.floor(post.x), math.floor(post.y)
    if not way[hx .. "," .. hy] and not (hx == px and hy == py) then return { x = hx, y = hy, z = aside.z } end
    for _, d in ipairs(J.steps4) do
        local c = { x = hx + d[1], y = hy + d[2], z = aside.z }
        if not way[c.x .. "," .. c.y] and not (c.x == px and c.y == py) and M.standable(c.x, c.y, c.z) and not M.tileTaken(c, record.uid, shell)
                and lineClear(here, { x = c.x + 0.5, y = c.y + 0.5, z = c.z }) then
            return c
        end
    end
    return aside
end

-- Should they step onto their post's own tile (free, and they're off it)? For the rest module: a tired guard sits on
-- the tile, not beside it.
function M.stepOn(record, here, shell, now)
    local m = type(record.memory) == "table" and record.memory or {}
    local post = type(m.garrisonPost) == "table" and m.garrisonPost or nil
    if post == nil or here == nil or not M.postSpot(m) then return false end
    local spot = M.openSpot(post, record.uid, now or J.nowMs())
    return not onTile(here, spot) and M.postTileFree(record, spot, shell)
end

-- The order a resident should have now, or nil to leave them be. applied: the key of what they're doing now
-- (M.applied); holding this spot means they walk again only past `near`. opts.onTile (the post module; opts.shell their
-- body): a guard post whose tile is free is "there" only on that tile, holding or not, and the walk is marked exact
-- (the post module passes legTolerance). A taken or blocked tile keeps the arrive/near rule (a relief waiting against
-- the guard holds: no flapping). Not on the old orders path (M.sync): A-Life's follow order has no tolerance to ask.
-- Resting right beside a post (M.asidePost; opts.onTile): never there standing on the post's tile, and the walk is exact;
-- while their own tile is free they're there only on it. Within M.arrive of a spot beside the post, the guard going off
-- was "there" without a step, stayed on the post's tile, and the relief could never step on (M.postTileFree). Their tile
-- set aside or blocked, its replacement is never the post (M.openSpot's avoid).
function M.wanted(record, here, now, applied, opts)
    local m = type(record.memory) == "table" and record.memory or {}
    if R.residentOf(record) == nil or R.companionAway(record) then return nil end   -- (A-Life walks its companions)
    if type(m.jimmyOrder) == "table" then return nil end
    local s = m.jimmySurrender
    if type(s) == "table" and J.worldHours() < (tonumber(s.untilHours) or 0) then return nil end
    local spot = type(m.garrisonPost) == "table" and m.garrisonPost or nil
    if spot == nil or here == nil then return nil end
    local besidePost = type(opts) == "table" and opts.onTile == true and M.asidePost(record) or nil
    -- (a relief waiting aside for the outgoing guard to pass: that tile, exactly, as she would her free post tile)
    local clearAt = type(opts) == "table" and opts.onTile == true and M.clearAside(record, here, opts.shell) or nil
    if clearAt ~= nil then spot = clearAt end
    spot = M.openSpot(spot, record.uid, now, besidePost)
    local d = math.sqrt((here.x - spot.x) ^ 2 + (here.y - spot.y) ^ 2)
    local sameFloor = J.floorOf(here.z) == math.floor(tonumber(spot.z) or 0)
    local key = string.format("%d,%d,%d", math.floor(spot.x), math.floor(spot.y), math.floor(tonumber(spot.z) or 0))
    -- holding THIS spot (a replacement tile they stood on while the spot was set aside doesn't count): walk again only past near
    local holding = applied == true or applied == "hold:" .. key
    local exact = type(opts) == "table" and opts.onTile == true and M.postTileFree(record, spot, opts.shell)
    local aside = not exact and besidePost or nil
    local there
    if exact or (aside ~= nil and M.standable(spot.x, spot.y, spot.z) and not M.tileTaken(spot, record.uid, opts.shell)) then
        there = onTile(here, spot)
    else
        -- there only in the spot's room (or both outdoors) or with a clear line to it: straight-line distance alone had a
        -- guard "at" a boarded-up closet's post from the far side of its wall, so the post was never set aside (2026-09-28)
        there = sameFloor and d <= (holding and M.near or M.arrive) and (M.sameRoom(here, spot) or lineClear(here, spot))
            and not (aside ~= nil and onTile(here, aside))
    end
    exact = exact or aside ~= nil
    if not there then
        return { kind = "follow", player = M.spotTarget(spot), untilMs = now + M.followMs, source = "player", quiet = true, exact = exact or nil },
            "follow:" .. key
    end
    return { kind = "hold", anchor = { x = spot.x, y = spot.y, z = spot.z or 0 }, untilMs = now + M.holdMs, source = "player", quiet = true },
        "hold:" .. key
end

-- A tired guard (Needs' fatigue 70+) sits down at their post; A-Life's combat stands them up.
function M.tiredGuard(record)
    if J.opt("Residents_Shifts", true) ~= true or J.opt("Needs_Fatigue", true) ~= true or R.companionAway(record) then return false end
    local m = type(record.memory) == "table" and record.memory or {}
    local needs = m.jimmyNeeds
    if needs == nil and J.relayCopy(m) ~= nil then needs = J.relayCopy(m).jimmyNeeds end
    return m.jimmyTargetHold == true and type(needs) == "table" and (tonumber(needs.fatigue) or 0) >= 70
end

-- Once the post module runs: take back any follow/hold orders we issued before (saved or old).
function M.clearOldOrders()
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    if decisions == nil or type(decisions.orders) ~= "table" or M.ordersCleared then return 0 end
    local n, residents = 0, 0
    for _, uid in ipairs(J.aiUids()) do
        local order = decisions.orders[uid]
        local actors = ProjectALife.ActorRegistry
        local record = actors and actors.read(uid)
        if record and R.residentOf(record) then residents = residents + 1 end
        if type(order) == "table" and order.source == "player" and order.quiet == true and record and R.residentOf(record)
                and type(record.memory.jimmyOrder) ~= "table" and not order.jimmyTend and not R.companionAway(record) then
            decisions.orders[uid] = nil
            n = n + 1
        end
    end
    -- Done once residents were actually loaded (in single player the first check can come before them).
    if residents > 0 then M.ordersCleared = true end
    return n
end

-- As an A-Life decision module (before standing orders): a tired guard at their post sits down.
M.restModule = "jimmy_rest_at_post"
function M.restModuleActive()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    return type(registry) == "table" and type(registry.modules) == "table" and registry.modules[M.restModule] ~= nil
end

function M.atPost(record, shell, reach)
    local m = type(record.memory) == "table" and record.memory or {}
    local post = type(m.garrisonPost) == "table" and m.garrisonPost or nil
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    return post ~= nil and tonumber(x) ~= nil and (x - post.x) ^ 2 + (y - post.y) ^ 2 <= (reach or M.near) ^ 2
end

function M.registerRestModule()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.register) ~= "function" or M.restModuleActive() then return false end
    return J.registerModule({ id = M.restModule, kind = "upkeep", priority = 9, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_RestAtPost"), summary = J.t("IGUI_ALJ_Module_RestAtPostHelp"),
        evaluate = function(actor, shell, context)
            if not J.enabled("residents") or type(actor) ~= "table" or not M.tiredGuard(actor) or not M.atPost(actor, shell) then return nil end
            local now = (context and context.now) or J.nowMs()
            -- (their post's tile free and they're beside it: the post module steps them on first, then they sit there)
            local _, x = J.call(shell, "getX")
            local _, y = J.call(shell, "getY")
            local _, z = J.call(shell, "getZ")
            if tonumber(x) and M.stepOn(actor, { x = x, y = y, z = z }, shell, now) then return nil end
            local decisions = ProjectALife.DecisionLoop or {}
            pcall(M.sit, actor.uid, shell, now, decisions)
            if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "rest_at_post") end
            return { kind = "idle", intent = "rest_at_post", cooldownUntilMs = now + 5000 }
        end })
end

-- A block of their day (memory.jimmyDay) is played by the day module (jimmy_resident_day, Residents/DayActs.lua) while
-- the day plan is on (sandbox Residents_DayPlan) - a sleep block also with it off, while sleeping in beds is on
-- (Residents_Beds: R.dayBlock) - the module is registered and A-Life lets it run for them (a Creator "Off" for it:
-- ModuleRegistry.allows says no); otherwise a sleeper in their sleep window sits here like anyone off duty (Phase 1).
M.dayModule = "jimmy_resident_day"
-- A-Life asks the day module for them: registered, and allowed (A-Life failing to say counts as allowed).
function M.dayModuleAllowed(record)
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.modules) ~= "table" or registry.modules[M.dayModule] == nil then return false end
    if type(registry.allows) == "function" then
        local ok, allowed = pcall(registry.allows, record, M.dayModule)
        if ok and allowed == false then return false end
    end
    return true
end
function M.dayActsRun(record)
    return R.dayBlock(record) ~= nil and M.dayModuleAllowed(record)
end

-- The day module's act still on while A-Life doesn't ask the module for them (switched off for them mid-act: nothing
-- else would ever end the loop): up, with its out-phase. Returns true when it stopped one.
function M.endDayAct(record, shell)
    local D, A = R.dayActs, J.Acts
    local act = A ~= nil and shell ~= nil and A.live[shell] or nil
    if act == nil or act.stopping or D == nil or type(D.ours) ~= "function" or not D.ours(act) or M.dayModuleAllowed(record) then return false end
    return (pcall(A.stop, shell, "day module off"))
end

-- The base alarm is on for them, or they're standing down after it (memory.jimmyAlarmUntil, Residents.lua R.alarmUp):
-- the hold branch sits nobody, and stands up anyone sitting (a sleeper in Phase 1's sitting pose too).
function M.alarmed(record) return R.alarmUp(record) end

-- Up a moment ago from an act the day module played (DayActs.lua D.justUp): not sat straight back down before the
-- server's retag and task catch up.
function M.justUp(uid)
    local D = R.dayActs
    return D ~= nil and type(D.justUp) == "function" and D.justUp(uid) == true
end

-- Off duty: not on a guard post and not working a job - on the schedule, not in a Work shift (jimmyResident.now, which the
-- server writes with each retag and the relay carries: docs/schedule.md §2.4), so a worker at the store neither roams nor
-- sits and someone on a Free shift does.
function M.offDuty(record)
    local m = type(record.memory) == "table" and record.memory or {}
    local resident = R.residentOf(record) or {}
    return m.jimmyTargetHold ~= true and resident.job == nil and resident.now ~= "work" and resident.trading ~= true and m.jimmyJob == nil
        and m.jimmyMission == nil   -- (trading: a resident trader at their stall stands, R.layout)
end

-- Sit down (held pose, renewed), unless they're fighting or already sitting, or one of our own acts is playing
-- (Services/Acts.lua: A-Life's current is nil then, which read as free and sat them down over it).
local function sit(uid, shell, now, decisions)
    local animations = ProjectALife.Animations
    if animations == nil or type(animations.apply) ~= "function" then return end
    if J.Acts ~= nil and J.Acts.current(shell) ~= nil then return end
    local state = type(decisions.states) == "table" and decisions.states[uid] or nil
    if type(state) == "table" and state.kind == "combat" then return end
    local current = type(animations.current) == "table" and animations.current[shell] or nil
    if current == "sit_ground" and now - (M.sitAt[uid] or 0) < M.sitEveryMs then return end
    if current ~= nil and current ~= "sit_ground" then return end   -- busy with another animation
    if pcall(animations.apply, shell, "sit_ground") then
        if M.sitAt[uid] == nil then M.metrics.sat = M.metrics.sat + 1 end
        M.sitAt[uid] = now
    end
end

M.sit = function(uid, shell, now, decisions) return sit(uid, shell, now, decisions) end

-- Up from a sitting pose (it keeps them from walking), and out of any act of ours (at once: a walk starts next).
stand = function(shell)
    if J.Acts ~= nil and J.Acts.current(shell) ~= nil then pcall(J.Acts.stop, shell, "stand", { immediate = true }) end
    local animations = ProjectALife.Animations
    local current = animations and type(animations.current) == "table" and animations.current[shell] or nil
    if current == "sit_ground" and type(animations.clear) == "function" then pcall(animations.clear, shell) end
end
M.stand = function(shell) return stand(shell) end

-- Up from A-Life's sitting pose only (no act of ours touched). Returns true when they were sitting.
function M.unsit(shell)
    local animations = ProjectALife.Animations
    local current = animations and type(animations.current) == "table" and animations.current[shell] or nil
    if current ~= "sit_ground" or type(animations.clear) ~= "function" then return false end
    return (pcall(animations.clear, shell))
end

-- Walking but not getting anywhere: a short detour to one side, then on again.
-- How far they still have to go along the engine's path, or nil when it has none (not started yet).
-- How far they still have to go along the engine's path to target, or nil when there's no live path there (not
-- started, cancelled, or still the old path to somewhere else: a cancelled path keeps its length).
function M.pathLeft(shell, target)
    local _, behavior = J.call(shell, "getPathFindBehavior2")
    local _, started = J.call(behavior, "hasStartedMoving")
    if started ~= true then return nil end
    local _, cancelled = J.call(behavior, "getIsCancelled")
    if cancelled == true then return nil end
    if type(target) == "table" then
        local _, tx = J.call(behavior, "getTargetX")
        local _, ty = J.call(behavior, "getTargetY")
        if tonumber(tx) and tonumber(ty) and (tx - target.x) ^ 2 + (ty - target.y) ^ 2 > 2.25 then return nil end
    end
    local ok, left = J.call(behavior, "getPathLength")
    return ok and tonumber(left) or nil
end

function M.unstick(uid, shell, here, order, key, now)
    local t = M.track[uid]
    local traversal = ProjectALife.ObstacleTraversal
    local busy = traversal and type(traversal.active) == "table" and traversal.active[shell] ~= nil
    -- what they're walking to right now (a detour tile while one's on, else the spot): progress is only ever measured
    -- along one walk; a new walk, or a repath that makes the path longer, starts a fresh measure
    local walk = M.detours[uid] and M.detours[uid].spot or nil
    local goal = walk or (order.player and { x = order.player.getX(), y = order.player.getY() }) or nil
    local walkKey = walk and ("detour:" .. spotKey(walk)) or key
    local left = M.pathLeft(shell, goal)
    if t ~= nil and (t.walk ~= walkKey or (left ~= nil and t.left ~= nil and left > t.left + 1)) then
        t.walk, t.left = walkKey, left
    end
    local progressed
    if t == nil then progressed = false
    elseif left ~= nil and t.left ~= nil then progressed = left <= t.left - M.pathProgress   -- along the path: circling doesn't count
    else progressed = math.abs(here.x - t.x) + math.abs(here.y - t.y) >= M.progress end
    if t == nil or busy or progressed then
        local moved = t ~= nil and not busy
        t = { x = here.x, y = here.y, left = left, walk = walkKey, since = now, tries = t and t.tries or 0, run = moved and 0 or (t and t.run or 0) }
        M.track[uid] = t
    elseif t.left == nil and left ~= nil then
        t.left = left   -- the path has just started: measure from here on
    end
    M.stuckFor[uid] = now - t.since
    local detour = M.detours[uid]
    if detour and (now >= detour.untilMs or (here.x - detour.spot.x) ^ 2 + (here.y - detour.spot.y) ^ 2 <= M.arrive ^ 2) then
        M.detours[uid], detour = nil, nil
    end
    if detour == nil and now - t.since >= M.stuckMs and t.run < M.maxDetours then
        local target = order.player
        local spot = M.detourSpot(here, { x = target.getX(), y = target.getY(), z = target.getZ() }, t.tries, shell)
        t.tries, t.run, t.since = t.tries + 1, t.run + 1, now
        if spot ~= nil then
            detour = { spot = spot, untilMs = now + M.detourMs }
            M.detours[uid] = detour
            M.metrics.detours = M.metrics.detours + 1
            stand(shell)
            if t.run == 1 and R.announce then pcall(R.announce.stuck, uid, shell, now) end
        end
    end
    if detour == nil then return order, key end
    local s = detour.spot
    return { kind = "follow", player = M.spotTarget(s), untilMs = now + M.followMs, source = "player", quiet = true },
        string.format("detour:%d,%d,%d", math.floor(s.x), math.floor(s.y), math.floor(tonumber(s.z) or 0))
end

-- ---------------------------------------------------------------- door-first legs
-- Leaving a room or the house, A-Life hands the whole walk to the engine's native planner (Movement.begin only claims a
-- door, doors only for residents, when the target is in a building they aren't in), and it routes through windows as
-- readily as doors. A-Life refuses a garrison climbing its own site's windows, so the resident was refused, re-planned
-- the same way and paced outside the window with the door wide open (the 2026-09-28 full test: 9 stuck episodes at one
-- bedroom window, none recovered). The planner can't be steered from Lua (42.21's native planner never reads the
-- per-NPC blocked edges), so we choose the waypoints: within their base's grounds + routeMargin, on their own floor
-- (a spot on another floor: to the stairs first, "another floor" below), a
-- walk to a spot that isn't in a clear line and is in another room or building, or outdoors (from outdoors too: round
-- the house, the planner could go in by a door and out by a window), or in the same room when a walk there failed once
-- as unreachable, follows a route planned over the map (J.route): open ground, open doorways, doors that aren't
-- barricaded or obstructed (locked is fine: they have the keys; a shut door costs doorCost, a locked one lockedCost
-- more), low fences (hopCost) and, last, a harmless window of their own (windowCost, with base protection on); never
-- another window or frame, a barricade, a tall fence or an edge a door marker refuses them (getting out is always
-- allowed, as the markers say). It walks in legs: each ends at the farthest route tile in a clear line from where they
-- stand, or at the far side of the next door (A-Life's entrance claim switched off for them: M.beginWrap). No route at
-- all: the spot they were sent to is set aside
-- at once and they wait where they are (the server's out-of-sight snap can still put them there). The route is kept
-- per resident and spot (routeMs; none found: noRouteMs), planned again when they're off it or a leg fails: computed
-- once a walk, not per tick.
M.routeMargin, M.routeCap, M.pocketCap = 5, 3000, 300   -- (5: the default body dump is 4 past the grounds' east edge)
M.routeMs, M.noRouteMs = 30000, 60000
M.doorCost, M.lockedCost, M.hopCost, M.windowCost = 2, 3, 2, 1000   -- (a window only when no door way exists: 0.4.3)

-- Farm plots (the engine tramples a plant under any NPC's body, and residents crossed a field again and again between a
-- post and their rest spot): a route step onto a plant or plowed tile (J.hasPlant) costs cropCost more, so a way round a
-- field a few tiles longer wins; a straight walk that would cross one is routed (alifeLeg) and a leg ends before it
-- (nextLeg); off duty, standing on one ends their roaming (M.roaming: the post module takes them back to their spot).
-- A field with no way round is still crossed: A-Life's pathfinder walks each leg, and plants count only where we choose.
M.cropCost, M.plantsMs = 6, 30000

-- Animal pens (J.AnimalPens: B42's animal zones): livestock take fright at anyone among them. A route never hops a fence
-- into a pen, and any other step into one (a gate) costs penCost more, so the way round wins when there is one; stepping
-- out of a pen is free (one caught inside gets out).
M.penCost = 40
M.plants, M.plantsReset = {}, 0

function M.plantOn(x, y, z, now)
    now = now or J.nowMs()
    if now >= M.plantsReset then M.plants, M.plantsReset = {}, now + M.plantsMs end   -- (fields are dug and harvested)
    local k = math.floor(x) .. "," .. math.floor(y) .. "," .. J.floorOf(z)
    local v = M.plants[k]
    if v == nil then v = J.plantAt(x, y, z) == true M.plants[k] = v end
    return v
end

-- Does the straight line from a to b cross a plant, past a's tile and short of b's? (half-tile steps, one floor)
function M.cropsOn(a, b, now)
    local ax, ay, bx, by = tonumber(a.x), tonumber(a.y), tonumber(b.x), tonumber(b.y)
    if not (ax and ay and bx and by) then return false end
    local z = J.floorOf(a.z)
    local fromK, toK = math.floor(ax) .. "," .. math.floor(ay), math.floor(bx) .. "," .. math.floor(by)
    local dist = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    local steps = math.ceil(dist * 2)
    local seen = {}
    for i = 1, steps - 1 do
        local t = i / steps
        local x, y = math.floor(ax + (bx - ax) * t), math.floor(ay + (by - ay) * t)
        local k = x .. "," .. y
        if k ~= fromK and k ~= toK and not seen[k] then
            seen[k] = true
            if M.plantOn(x, y, z, now) then return true end
        end
    end
    return false
end
M.legTolerance, M.legScan, M.offRoute, M.waitMs = 0.3, 40, 1.5, 5000

-- Their base's grounds (the box round all its areas) + routeMargin, or nil when either end is outside it.
function M.routeBox(record, here, target)
    local resident = R.residentOf(record)
    local B = J.BaseAreas
    if resident == nil or B == nil or type(B.areasOf) ~= "function" then return nil end
    local x1, y1, x2, y2
    for _, a in ipairs(B.areasOf(resident.baseId)) do
        x1, y1 = math.min(x1 or a.x1, a.x1), math.min(y1 or a.y1, a.y1)
        x2, y2 = math.max(x2 or a.x2, a.x2), math.max(y2 or a.y2, a.y2)
    end
    if x1 == nil then return nil end
    local m = M.routeMargin
    local box = { x1 = math.floor(x1) - m, y1 = math.floor(y1) - m, x2 = math.floor(x2) + m, y2 = math.floor(y2) + m }
    for _, p in ipairs({ here, target }) do
        local px, py = math.floor(p.x), math.floor(p.y)
        if px < box.x1 or px > box.x2 or py < box.y1 or py > box.y2 then return nil end
    end
    return box
end

-- What a step over each kind of edge costs this resident on top of the step (nil: never). Door markers are read from
-- the shared J.DoorMarks service, only when there are any. A window only when it's harmless (J.harmlessWindow) and base
-- protection is on to let it through A-Life's own-site rule, at windowCost: a room whose only way out is its own open
-- window still gets them out, and any door way at all wins (windowCost 1000, past any route in a base box: the sixth
-- Full test, climbs through their own windows timing out on A-Life 1.3.14 while a door way was 20-odd steps round; the
-- user would have them use the doors). noWindows: no window at all (an A-Life walk with doorsOnly, which would refuse it).
function M.crossCost(actor, noWindows)
    local DM = J.DoorMarks
    local marks = type(DM) == "table" and type(DM.refuses) == "function" and type(DM.keyOfPair) == "function"
        and type(DM.marks) == "function" and (type(DM.enabled) ~= "function" or DM.enabled()) and not J.isEmpty(DM.marks())
    local windows = noWindows ~= true and J.enabled("base_protection")
    local P = J.AnimalPens
    local pens = type(P) == "table" and P.any()
    return function(kind, object, ax, ay, bx, by, z)
        local window = kind == "window" and windows and J.harmlessWindow(object)
        if kind ~= "open" and kind ~= "opendoor" and kind ~= "door" and kind ~= "hop" and not window then return nil end
        local pen = 0
        if pens and P.at(bx, by, z, 0) and not P.at(ax, ay, z, 0) then
            if kind == "hop" then return nil end
            pen = M.penCost
        end
        if marks then
            local ok, refused = pcall(DM.refuses, actor, DM.keyOfPair(ax, ay, bx, by, z), ax, ay)
            if ok and refused == true then return nil end
        end
        local crop = (M.plantOn(bx, by, z) and M.cropCost or 0) + pen
        if kind == "open" or kind == "opendoor" then return crop end
        if kind == "hop" then return M.hopCost + crop end
        if window then return M.windowCost + crop end
        local _, barred = J.call(object, "isBarricaded")
        if barred == true then return nil end
        -- furniture in its swing: A-Life never opens it (door_obstructed_reroute) and leaves it out of a building's ways in
        local _, obstructed = J.call(object, "isObstructed")
        if obstructed == true then return nil end
        local _, locked = J.call(object, "isLocked")
        local _, byKey = J.call(object, "isLockedByKey")
        return M.doorCost + ((locked == true or byKey == true) and M.lockedCost or 0) + crop
    end
end

-- Plan a route from here to target inside box: first a small search back from the target (pocketCap squares), so a
-- spot in a pocket they can't get into (a boarded-up closet, a Private room) is known at once, then the whole way.
-- { key, untilMs, path } (the tiles, J.route), { none = true } (no way), or neither (too far to search, not loaded:
-- A-Life's own planner). noWindows: as crossCost.
local function search(from, to, box, cost, stand)
    local path, why = J.route(from, to, { box = box, cap = M.pocketCap, cost = cost, stand = stand, reverse = true })
    if path == nil and why == "cap" then path, why = J.route(from, to, { box = box, cap = M.routeCap, cost = cost, stand = stand }) end
    return path, why
end

function M.planRoute(actor, here, target, box, now, noWindows)
    M.metrics.routes = (M.metrics.routes or 0) + 1
    local z = J.floorOf(here.z)
    local from, to = { x = here.x, y = here.y, z = z }, { x = target.x, y = target.y, z = z }
    local via = { key = spotKey(target), untilMs = now + M.routeMs }
    local path, why = search(from, to, box, M.crossCost(actor, noWindows), {})
    if path ~= nil then
        via.path = path
        J.noteWindowPasses(actor.uid, path, z, via.untilMs)   -- (only when no door will do: crossCost prices doors first)
    elseif why == "none" then
        via.none, via.untilMs = true, now + M.noRouteMs
        M.metrics.noRoute = (M.metrics.noRoute or 0) + 1
    else
        M.metrics.routeCapped = (M.metrics.routeCapped or 0) + 1
    end
    return via
end

-- The next leg along a planned route from here: its end ({ x, y, z }: a tile centre; the target itself for the last) and
-- whether it's the last; nil when they're off the route (on no route tile, and none within offRoute in a clear line).
-- The leg ends at the farthest route tile in a clear line from here, or at the far side of the next door (straight
-- across when nothing but that door is in the way, else its near side first); standing on a route tile, always a tile
-- on (over a low fence, which blocks the line); beside one, that tile first.
function M.nextLeg(via, here, target)
    local path = via.path
    local hx, hy = math.floor(here.x), math.floor(here.y)
    local z = J.floorOf(here.z)
    local at, bestD, exact
    for i = #path, 1, -1 do
        local p = path[i]
        if p.x == hx and p.y == hy then at, exact = i, true break end
        -- a route tile nearby only in a clear line: one through the wall isn't on the route (from beside the bedroom's
        -- window, the route's last tile outside it was "nearest" and the leg went through the window)
        local d = (p.x + 0.5 - here.x) ^ 2 + (p.y + 0.5 - here.y) ^ 2
        if d <= M.offRoute * M.offRoute and (bestD == nil or d < bestD) and lineClear(here, { x = p.x + 0.5, y = p.y + 0.5, z = z }) then
            at, bestD = i, d
        end
    end
    if at == nil then return nil end
    local last = at
    for k = at + 1, math.min(#path, at + M.legScan) do
        local p = path[k]
        local tile = { x = p.x + 0.5, y = p.y + 0.5, z = z }
        if p.cross == "door" or p.cross == "opendoor" then
            if lineClear(here, tile, true) then last = k end   -- (on its near side, the step on below crosses it anyway)
            break
        end
        if not lineClear(here, tile) or M.cropsOn(here, tile) then break end
        last = k
    end
    if last == at and at < #path and exact then last = at + 1 end
    if last >= #path then return { x = target.x, y = target.y, z = target.z or z }, true end
    return { x = path[last].x + 0.5, y = path[last].y + 0.5, z = z }, false
end

-- ---------------------------------------------------------------- another floor
-- A walk to a spot on another floor used to be A-Life's whole ("stairs: A-Life's"): no door-first route, the raw spot
-- handed to Movement.begin. From outdoors A-Life claims a door of the spot's building first (doors only for residents)
-- and walks them to the tile outside it; the next walk, to the raw spot upstairs, is the engine's own path, which takes
-- the house's windows as readily as its door, and with the door locked (base protection locks outside doors again
-- behind residents: the usual state at a base) nothing ever pressed them against it for the key (Protection.keyAhead
-- fires at a door in their way). A-Life refuses a garrison its own site's windows, so they paced along the wall under
-- an upstairs rest spot (a player's report on 0.4.6; our own Full test logs of 2026-09-26, 09-30 and 10-01 show the same
-- for guards between upstairs rooms and a ground-floor post). Now the walk goes in stages, floor by floor:
--   1. door-first legs on their own floor (planRoute's costs, nextLeg) to the near end of a staircase that links it to
--      the next floor towards the spot: its foot going up, its landing going down. A locked door on the way is a leg's
--      end like any other, so the key turns.
--   2. the stairs: one walk from that tile to the staircase's far end on the next floor (the engine's path has nothing
--      but the steps to take). Their height reads as either floor on the way: on the steps of a stair plan, on to its end.
--   3. on that floor the ordinary legs (M.routeLeg), or the next staircase.
-- Which staircase: those of the building the higher end is in (its outline + stairMargin; none there, or no building:
-- the whole route box), nearest first by the walk to it plus the walk on from it, at most stairTries tried: the first
-- with a way by a door from here to its near end and from its far end on to the spot (one floor apart; further, or
-- where the far floor can't be searched - upstairs a square that doesn't exist reads as not loaded - the first with a
-- way to its near end). The staircases of an outline are read off the map once per stairsMs (J.stairsIn).
-- No staircase, or none with a way by a door at either end: no way (false), as on one floor - the spot is set aside at
-- once. Where we can't tell (a tile of the outline not loaded, a search capped, a staircase seen whose foot or landing
-- lies outside the route box - the base's areas cover one wing of a building and its stairs are in the other): A-Life's
-- own walk, as before.
M.stairTries, M.stairsMs, M.stairMargin = 4, 60000, 3

-- The outline of the building a tile is in (the game's BuildingDef: its far edges are one past its last tile) grown by
-- stairMargin, or nil (outdoors, not loaded).
function M.buildingBox(p)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local _, sq = J.call(cell, "getGridSquare", math.floor(p.x), math.floor(p.y), J.floorOf(p.z))
    local _, building = J.call(sq, "getBuilding")
    local _, def = J.call(building, "getDef")
    local _, x1 = J.call(def, "getX")
    local _, y1 = J.call(def, "getY")
    local _, x2 = J.call(def, "getX2")
    local _, y2 = J.call(def, "getY2")
    x1, y1, x2, y2 = tonumber(x1), tonumber(y1), tonumber(x2), tonumber(y2)
    if not (x1 and y1 and x2 and y2) then return nil end
    local m = M.stairMargin
    return { x1 = math.floor(x1) - m, y1 = math.floor(y1) - m, x2 = math.floor(x2) + m, y2 = math.floor(y2) + m }
end

local function stairsSeen(area, low, now)
    local key = area.x1 .. "," .. area.y1 .. "," .. area.x2 .. "," .. area.y2 .. "," .. low
    local seen = M.stairsSeen[key]
    if seen == nil or now >= seen.untilMs then
        for k, old in pairs(M.stairsSeen) do if now >= old.untilMs then M.stairsSeen[k] = nil end end
        local list, complete = J.stairsIn(area, low)
        seen = { list = list, complete = complete, untilMs = now + M.stairsMs }
        M.stairsSeen[key] = seen
    end
    return seen.list, seen.complete
end

-- The staircases standing on floor `low` that a walk between here and target could take, and whether that's all of
-- them (everything looked at was loaded).
function M.stairsFor(here, target, box, low, now)
    local upper = J.floorOf(target.z) > J.floorOf(here.z) and target or here
    local home = M.buildingBox(upper)
    if home ~= nil then
        local list, complete = stairsSeen(home, low, now)
        if #list > 0 then return list, complete end
    end
    local scan, clipped = M.stairsBox(box, upper)
    local list, complete = stairsSeen(scan, low, now)
    return list, complete and not clipped
end

-- The part of the route box searched for a staircase when the higher end's building has none: within stairReach tiles
-- of the higher end (its centre snapped to a stairSnap grid, so the read-off staircases are kept while they walk), and
-- whether that cut any of the box off (then what was seen isn't all there is: A-Life's walk where none fits). An axis
-- no longer than 2 x stairReach + 1 is kept whole (a base of the old size searches as before). The route box of a
-- 400-tile base is 160000 squares, read in one tick; this is at most 121 x 121.
M.stairReach, M.stairSnap = 60, 30
local function stairsAxis(lo, hi, at, r, g)
    if hi - lo + 1 <= 2 * r + 1 then return lo, hi end
    local c = math.floor(math.floor(tonumber(at) or lo) / g) * g + math.floor(g / 2)
    c = math.max(lo + r, math.min(hi - r, c))
    return c - r, c + r
end
function M.stairsBox(box, upper)
    local x1, x2 = stairsAxis(box.x1, box.x2, upper.x, M.stairReach, M.stairSnap)
    local y1, y2 = stairsAxis(box.y1, box.y2, upper.y, M.stairReach, M.stairSnap)
    local clipped = x1 ~= box.x1 or y1 ~= box.y1 or x2 ~= box.x2 or y2 ~= box.y2
    return { x1 = x1, y1 = y1, x2 = x2, y2 = y2 }, clipped
end

-- Are they on a staircase's steps? Their height runs from one floor to the next on them, and the steps stand on the
-- lower one: the square under them on either floor it could read as.
function M.onStairs(here)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return false end
    local z = tonumber(here.z) or 0
    local fx, fy, lower, floor = math.floor(here.x), math.floor(here.y), math.floor(z), J.floorOf(z)
    local _, sq = J.call(cell, "getGridSquare", fx, fy, lower)
    local _, steps = J.call(sq, "HasStairs")
    if steps == true then return true end
    if floor == lower then return false end
    _, sq = J.call(cell, "getGridSquare", fx, fy, floor)
    _, steps = J.call(sq, "HasStairs")
    return steps == true
end

local function inBox(box, p)
    local x, y = math.floor(p.x), math.floor(p.y)
    return x >= box.x1 and x <= box.x2 and y >= box.y1 and y <= box.y2
end

-- Plan the way to the stairs for a spot on another floor: { key, z (the floor planned on), stairs = true, untilMs } with
-- entry and exit (the staircase's near end on their floor and its far end on the next: tile centres) and path (the
-- tiles to entry, J.route) when a staircase will do; none = true when there's no way; neither when we can't tell.
function M.planStairs(actor, here, target, box, now, noWindows)
    M.metrics.stairPlans = (M.metrics.stairPlans or 0) + 1
    local hz, tz = J.floorOf(here.z), J.floorOf(target.z)
    local up = tz > hz
    local via = { key = spotKey(target), z = hz, stairs = true, untilMs = now + M.routeMs }
    local list, complete = M.stairsFor(here, target, box, up and hz or hz - 1, now)
    local cands, beyond = {}, false
    for i, s in ipairs(list) do
        local entry, exit = s.foot, s.head
        if not up then entry, exit = s.head, s.foot end
        -- (strict: upstairs a square that isn't there is open air - a staircase up to nothing, or one whose landing went)
        if not (inBox(box, entry) and inBox(box, exit)) then
            -- an end outside the route box (the scan takes in the building's whole outline + stairMargin, which can reach
            -- past the grounds + routeMargin): it can't be searched from here, which isn't "no way" (review 2026-10-02:
            -- it was dropped without a word, and a post upstairs in the base's wing was set aside for good)
            beyond = true
        elseif J.standable(entry.x, entry.y, entry.z, true) and J.standable(exit.x, exit.y, exit.z, true) then
            cands[#cands + 1] = { entry = entry, exit = exit, i = i, d = math.abs(here.x - entry.x) + math.abs(here.y - entry.y)
                + math.abs(exit.x - target.x) + math.abs(exit.y - target.y) }
        end
    end
    -- (the index breaks ties: the game's sort doesn't keep equal items in order)
    table.sort(cands, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.i < b.i end)
    local cost, standHere, standThere = M.crossCost(actor, noWindows), {}, {}
    local from, to = { x = here.x, y = here.y, z = hz }, { x = target.x, y = target.y, z = tz }
    local unsure = not complete or beyond or #cands > M.stairTries
    local pick
    for n = 1, math.min(#cands, M.stairTries) do
        local c = cands[n]
        local path, why = search(from, c.entry, box, cost, standHere)
        if path == nil and why ~= "none" then unsure = true end
        -- Going down, a search on the upper floor that can't tell (the usual answer up there when it finds no way: a
        -- square that isn't built reads as not loaded, so J.route never says "none") keeps the staircase, with no path:
        -- its landing itself is the leg (M.stairStep), walked by A-Life's own planner on the one floor. Before, "can't
        -- tell" was A-Life's raw walk to the spot below, and the engine's way down from an upstairs room is as readily
        -- its window as the stairs (the 2026-10-02 Full test: a worker a floor above his spot for the whole step, A-Life
        -- refusing him the window on his own tile 12 s before). Going up the raw walk has only the stairs to climb.
        if path ~= nil or (not up and why ~= "none") then
            local onward = "unsure"
            if c.exit.z == tz then
                if lineClear(c.exit, to) then onward = "yes"
                else
                    local far, whyFar = search(c.exit, to, box, cost, standThere)
                    if far ~= nil then onward = "yes" elseif whyFar == "none" then onward = "no" end
                end
            end
            if onward ~= "no" then
                local score = (path ~= nil and 2 or 0) + (onward == "yes" and 1 or 0)
                if pick == nil or score > pick.score then pick = { c = c, path = path, score = score } end
                if score == 3 then break end
            end
        end
    end
    if pick ~= nil then
        via.entry, via.exit, via.path = pick.c.entry, pick.c.exit, pick.path
        if pick.path ~= nil then J.noteWindowPasses(actor.uid, pick.path, hz, via.untilMs)   -- (only when no door will do, as planRoute)
        else M.metrics.landingLegs = (M.metrics.landingLegs or 0) + 1 end
    elseif not unsure then
        via.none, via.untilMs = true, now + M.noRouteMs
        M.metrics.noRoute = (M.metrics.noRoute or 0) + 1
    else
        M.metrics.routeCapped = (M.metrics.routeCapped or 0) + 1
    end
    return via
end

-- Where to walk now along a stair plan (one with an entry): a leg on their own floor towards the staircase's near end,
-- "stairs" once they stand at it (on its tile, or within `arrive` of it in a clear line) or on the steps, or nil when
-- they're off the route to it. A plan with no path (going down where the upper floor's search can't tell): the near
-- end itself, one leg on their own floor.
function M.stairStep(via, here)
    if M.onStairs(here) then return "stairs" end
    local e = via.entry
    if onTile(here, e) or (J.floorOf(here.z) == e.z and (here.x - e.x) ^ 2 + (here.y - e.y) ^ 2 <= M.arrive * M.arrive and lineClear(here, e)) then
        return "stairs"
    end
    if via.path == nil then return { x = e.x, y = e.y, z = e.z } end
    return (M.nextLeg(via, here, e))
end

-- The stair plan kept for this walk (store[uid]) or a new one, planned again once from where they stand when they're
-- off its route: the plan and its step (M.stairStep), or the plan alone (none, or can't tell), or nil (not at their base).
local function stairPlan(store, actor, here, target, now, noWindows)
    local uid, hz = actor.uid, J.floorOf(here.z)
    local via = store[uid]
    if via ~= nil and (via.stairs ~= true or via.key ~= spotKey(target) or via.z ~= hz or via.noWindows ~= noWindows or now >= via.untilMs) then
        via, store[uid] = nil, nil
    end
    local fresh = via == nil
    for _ = 1, 2 do
        if via == nil then
            local box = M.routeBox(actor, here, target)
            if box == nil then store[uid] = nil return nil end
            via = M.planStairs(actor, here, target, box, now, noWindows)
            via.noWindows = noWindows
            store[uid] = via
            fresh = true
        end
        if via.entry == nil then return via end
        local step = M.stairStep(via, here)
        if step ~= nil or fresh then return via, step end
        via = nil   -- off the route (pushed aside, fought, roamed): plan again from here, once
    end
    return via
end

-- On the steps of a stair plan for this walk: its far end (whichever floor their height reads as), else nil.
local function onPlannedStairs(store, uid, here, target)
    local via = store[uid]
    if via ~= nil and via.stairs == true and via.exit ~= nil and via.key == spotKey(target) and M.onStairs(here) then
        return { x = via.exit.x, y = via.exit.y, z = via.exit.z }
    end
    return nil
end

-- Where to walk now on the way to target (the spot, orig: the spot they were sent to, for its failures): a leg and
-- whether it's the last; nil to walk straight there (no route needed, or none could be searched: A-Life's own planner);
-- false when no route exists. store: where the walk's route is kept by uid (M.via; the walk indoors to wait has its
-- own, M.shelterVia, so the two don't plan each other's away).
function M.routeLeg(actor, here, target, orig, now, store)
    store = store or M.via
    local uid = actor.uid
    local onSteps = onPlannedStairs(store, uid, here, target)
    if onSteps ~= nil then return onSteps, false end
    if J.floorOf(here.z) ~= J.floorOf(target.z) then   -- another floor: to the stairs, and over them
        if M.onStairs(here) then store[uid] = nil return nil end   -- (on steps we never planned: A-Life's walk up or down them)
        local plan, step = stairPlan(store, actor, here, target, now, nil)
        if plan ~= nil and plan.none then return false end
        if plan == nil or plan.entry == nil or step == nil then return nil end
        if step == "stairs" then return { x = plan.exit.x, y = plan.exit.y, z = plan.exit.z }, false end
        return step, false
    end
    local via = store[uid]
    if via ~= nil and (via.stairs == true or via.key ~= spotKey(target) or now >= via.untilMs) then via, store[uid] = nil, nil end
    if via == nil then
        local box = M.routeBox(actor, here, target)
        if box == nil or lineClear(here, target) then return nil end
        local fails = M.fails[uid]
        local failed = type(orig) == "table" and fails ~= nil and fails[spotKey(orig)] ~= nil
        if M.sameRoom(here, target) and not failed and not M.outdoors(target) then return nil end
        via = M.planRoute(actor, here, target, box, now)
        store[uid] = via
    end
    if via.none then return false end
    if via.path == nil then return nil end
    local leg, last = M.nextLeg(via, here, target)
    if leg == nil then   -- off the route (pushed aside, or A-Life took another door): plan again from here
        local box = M.routeBox(actor, here, target)
        if box == nil then store[uid] = nil return nil end
        via = M.planRoute(actor, here, target, box, now)
        store[uid] = via
        if via.none then return false end
        if via.path == nil then return nil end
        leg, last = M.nextLeg(via, here, target)
        if leg == nil then return nil end
    end
    return leg, last
end

-- ---------------------------------------------------------------- indoors to wait
-- No way to a spot on another floor (no stairs, or none with a way by a door), and they're outdoors: instead of
-- standing or pacing outside until the set-aside ends, they go to a tile indoors at their base that a door leads to, on
-- their own floor, and wait there (off duty: sitting). Found once per set-aside: a fill from where they stand (through
-- doors and over low fences, shelterCap squares) gives the rooms of their base's areas nearest first; of the first
-- shelterRooms rooms with a tile that will do, the shelterDeep-th such tile reached in each (a few steps in), the first
-- with a door-first route. A tile that will do (review 2026-10-02: it was the 4th tile reached, whatever it was - in an
-- ordinary room a neighbour of the door's inside tile - and "there" was within `near` of it, so they sat down on the
-- door's inside tile, where every other resident's leg through that door ends):
--   - clear of every way through: not on either side of a door (shut or open) or of a doorway with no door (an open
--     edge to another room or to outdoors), nor one of the 8 tiles round such a tile;
--   - not a step of a staircase (the engine says a step can be stood on);
--   - not another resident's tile to wait on (M.shelters, on this machine), and nobody standing on it (M.tileTaken).
-- They're there only on the tile itself (the walk asks legTolerance all the way). None (every door boarded, no room in
-- the grounds, only rooms too small to be clear of their doors): they wait where they are, as before.
M.shelterCap, M.shelterRooms, M.shelterDeep = 1500, 3, 4

-- Is this tile on either side of a door or a doorway? seen: answers kept by "x,y" for one search.
function M.byDoor(cell, x, y, z, seen)
    local k = x .. "," .. y
    if seen[k] ~= nil then return seen[k] end
    local out = false
    local _, sq = J.call(cell, "getGridSquare", x, y, z)
    if sq ~= nil then
        local room = J.roomKey(sq)
        for _, s in ipairs(J.steps4) do
            local _, other = J.call(cell, "getGridSquare", x + s[1], y + s[2], z)
            if other ~= nil then
                local kind = J.edgeBetween(sq, other)
                if kind == "door" or kind == "opendoor" or (kind == "open" and J.roomKey(other) ~= room) then out = true break end
            end
        end
    end
    seen[k] = out
    return out
end

function M.findShelter(actor, here, now, shell)
    local resident, B = R.residentOf(actor), J.BaseAreas
    local box = M.routeBox(actor, here, here)
    local okCell, cell = pcall(getCell)
    if resident == nil or box == nil or not okCell or cell == nil then return nil end
    now = now or J.nowMs()
    local areas = B.areasOf(resident.baseId)
    local z = J.floorOf(here.z)
    local stand, seen, theirs = {}, {}, {}
    for uid, kept in pairs(M.shelters) do
        if uid ~= actor.uid and type(kept.tile) == "table" and kept.z == z and now < kept.untilMs then
            theirs[math.floor(kept.tile.x) .. "," .. math.floor(kept.tile.y)] = true
        end
    end
    local function willDo(p, sq)
        local _, steps = J.call(sq, "HasStairs")
        if steps == true or theirs[p.x .. "," .. p.y] then return false end
        for dx = -1, 1 do
            for dy = -1, 1 do
                if M.byDoor(cell, p.x + dx, p.y + dy, z, seen) then return false end
            end
        end
        return not M.tileTaken({ x = p.x + 0.5, y = p.y + 0.5, z = z }, actor.uid, shell)
    end
    local _, order = J.flood(here.x, here.y, z, box, { doors = true, hops = true, cap = M.shelterCap, stand = stand })
    local rooms, list = {}, {}
    for _, p in ipairs(order) do
        local _, sq = J.call(cell, "getGridSquare", p.x, p.y, z)
        local room = J.roomKey(sq)
        local ours = false
        if room ~= nil then
            for _, a in ipairs(areas) do
                if p.x >= a.x1 and p.x <= a.x2 and p.y >= a.y1 and p.y <= a.y2 then ours = true break end
            end
        end
        if ours then
            local r = rooms[room]
            if r == nil then
                r = { n = 0 }
                rooms[room] = r
            end
            if r.n < M.shelterDeep and (r.n > 0 or #list < M.shelterRooms) and willDo(p, sq) then
                if r.n == 0 then list[#list + 1] = r end
                r.n, r.tile = r.n + 1, p
            end
        end
    end
    local cost, from = M.crossCost(actor), { x = here.x, y = here.y, z = z }
    for _, r in ipairs(list) do
        local tile = { x = r.tile.x + 0.5, y = r.tile.y + 0.5, z = z }
        if search(from, tile, box, cost, {}) ~= nil then return tile end
    end
    return nil
end

-- The tile indoors to wait at while their spot (on another floor) has no way to it, or nil (they're indoors already,
-- the spot is on their floor, nothing found, or somebody's on it for now). Kept per resident and spot for the
-- set-aside's length. Somebody else on their tile before they are (shell: their own body): no walk at it (A-Life's
-- crowd arrival would end it against them, short, every time) - they wait where they are, and another tile is looked
-- for once the tile's routeMs is up (a fill each time: not every evaluation).
function M.shelterFor(actor, here, spot, now, shell)
    local uid, hz = actor.uid, J.floorOf(here.z)
    if hz == J.floorOf(spot.z) then M.shelters[uid] = nil return nil end
    local kept = M.shelters[uid]
    if kept ~= nil and (kept.key ~= spotKey(spot) or kept.z ~= hz or now >= kept.untilMs) then kept = nil end
    local function find()
        kept.lookMs = now + M.routeMs
        local ok, tile = pcall(M.findShelter, actor, here, now, shell)
        if not ok or type(tile) ~= "table" then return false end
        kept.tile = tile
        J.log(string.format("residents: %s waits indoors at %s (no way to %s)", J.nameOf(actor, tostring(uid)), spotKey(tile), kept.key))
        return true
    end
    if kept == nil then
        kept = { key = spotKey(spot), z = hz, untilMs = now + M.unreachableMs, tile = false }
        M.shelters[uid] = kept
        if M.outdoors(here) and find() then M.metrics.sheltered = (M.metrics.sheltered or 0) + 1 end
    elseif type(kept.tile) == "table" and not onTile(here, kept.tile) and M.tileTaken(kept.tile, uid, shell) then
        if now < (kept.lookMs or 0) or not find() then return nil end
    end
    return kept.tile or nil
end

-- ---------------------------------------------------------------- as an A-Life module
-- "jimmy_resident_post" (priority 12: after A-Life's standing orders, so your orders and mission
-- escorts win; before A-Life's idle routines): the same wanted spot and detours as above, but the
-- walk is A-Life's own movement and holding is an idle state - no orders re-issued every second.
M.postModule = "jimmy_resident_post"
function M.postModuleActive()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    return type(registry) == "table" and type(registry.modules) == "table" and registry.modules[M.postModule] ~= nil
end

-- Off duty in the daytime, and still near enough to their spot: leave them to A-Life's own idle life.
function M.roaming(record, here, now)
    if not M.offDuty(record) then return false end
    -- (a block the day module plays: to its spot, even while jimmyTask still says "rest" - it can lag a new block by a
    -- game minute, Tasks.lua)
    if M.dayActsRun(record) then return false end
    local mem = type(record.memory) == "table" and record.memory or {}
    local task = type(mem.jimmyTask) == "table" and mem.jimmyTask
        or (J.relayCopy(mem) ~= nil and J.relayCopy(mem).jimmyTask) or nil
    if type(task) ~= "table" or task.kind ~= "rest" then return false end   -- a body to fetch, a mission...: go there
    local rest = R.rest
    local hour = rest and type(rest.hour) == "function" and rest.hour() or nil
    if hour == nil then
        local ok, t = pcall(getGameTime)
        local okH, h = J.call(ok and t or nil, "getHour")
        hour = okH and tonumber(h) or 12
    end
    if hour >= 22 or hour < 6 then return false end   -- night: to their bed spot
    local m = type(record.memory) == "table" and record.memory or {}
    local spot = type(m.garrisonPost) == "table" and m.garrisonPost or nil
    if spot == nil or here == nil then return false end
    local aside = M.asidePost(record)
    if aside ~= nil and onTile(here, aside) then return false end   -- (on the post they rest beside: off it first)
    if J.floorOf(here.z) ~= math.floor(tonumber(spot.z) or 0) then return false end
    if M.plantOn(here.x, here.y, here.z, now) then return false end   -- (on a farm plot: back to their spot, off it)
    if (here.x - spot.x) ^ 2 + (here.y - spot.y) ^ 2 > M.roam * M.roam then return false end
    -- Off their base's grounds, or with nobody around to see them: back to their spot. Away from players A-Life asks
    -- about them rarely and can walk them off between asks, out of reach of both the call-back above and the
    -- off-screen return (dormant and no player within 60) - the gap that let residents leave on their rest day.
    local calm = R.calm
    if type(m.jimmySite) == "table" and calm and type(calm.inBase) == "function" and not calm.inBase(m, here.x, here.y) then
        return false
    end
    return M.watched(here)
end

-- A player within roamWatch of here (J.Traders' player list: online players, or the local ones in single player).
-- True when the list can't be had, so a missing service never pins everyone to their spot.
function M.watched(here)
    local traders = J.Traders
    if traders == nil or type(traders.playerWithin) ~= "function" then return true end
    local ok, player = pcall(traders.playerWithin, here.x, here.y, M.roamWatch)
    if not ok then return true end
    return player ~= nil
end

function M.evaluatePost(actor, shell, context)
    if not J.enabled("residents") or type(actor) ~= "table" or actor.uid == nil then return nil end
    if R.companionAway(actor) then M.applied[actor.uid], M.track[actor.uid] = nil, nil return nil end   -- (A-Life walks its companions)
    local now = (context and context.now) or J.nowMs()
    if now >= (M.openReset or 0) then M.open, M.openReset = {}, now + 30000 end   -- tiles change (doors, furniture)
    M.pruneUnreachable(actor.uid, now)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if not tonumber(x) then return nil end
    local here = { x = x, y = y, z = z }
    local uid = actor.uid
    M.endDayAct(actor, shell)
    -- Someone shot at them and ducked out of sight (A-Life remembers where): let A-Life go looking, and stand aside
    -- in a fight, instead of calling them back to their spot. Guards pinned to a post still hold it.
    local memory = type(actor.memory) == "table" and actor.memory or {}
    -- (the base alarm: up from A-Life's sitting pose at once - it clears a held pose only for a threat it sees; an act of
    -- the day module's is its own to end - and off a post, the muster point as A-Life's own shared lead, which the check
    -- below then hands to A-Life's search)
    if R.alarmed(actor) then M.unsit(shell) end
    pcall(R.shareLead, actor, now)
    if memory.jimmyTargetHold ~= true then
        local perception = ProjectALife and ProjectALife.Perception
        if perception and type(perception.lastKnownFor) == "function" then
            local okL, last = pcall(perception.lastKnownFor, actor, now)
            if okL and last ~= nil then M.applied[uid], M.track[uid] = nil, nil return nil end
        end
        if M.inContact(memory.groupId, now) then M.applied[uid], M.track[uid] = nil, nil return nil end
    end
    local mine = M.applied[uid]
    local order, key = M.wanted(actor, here, now, mine, { onTile = true, shell = shell })
    if order == nil then M.applied[uid], M.track[uid], M.noWay[uid] = nil, nil, nil return nil end
    -- Worn out (R.spent): A-Life's own recovery first - walking them to a post or a zombie with no endurance left takes
    -- them past zombies they can't fight. Both the walk to the post (kind "follow") and the hold there let go; your own
    -- follow order (memory.jimmyOrder) never gets here, M.wanted answers nil for it.
    if R.spent(shell) then
        M.metrics.spent = M.metrics.spent + 1
        M.applied[uid], M.track[uid] = nil, nil
        return nil
    end
    -- Off duty by day they live their own life around the spot (A-Life's idle routines: wandering,
    -- chatting, chores); only straying past `roam` or to another floor calls them back.
    if M.roaming(actor, here, now) then M.applied[uid], M.track[uid], M.noWay[uid] = nil, nil, nil return nil end
    if order.kind == "follow" then
        local spot = { x = order.player.getX(), y = order.player.getY(), z = order.player.getZ() }
        local sent = type(memory.garrisonPost) == "table" and memory.garrisonPost or spot   -- (openSpot may have replaced it)
        local walk, walkKey, legged, last = order, key, false, true
        local gaveUp = M.gaveUp(uid, sent, now)
        local okR, leg, final = false, nil, nil
        if not gaveUp then okR, leg, final = pcall(M.routeLeg, actor, here, spot, sent, now) end
        if gaveUp or (okR and leg == false) then
            -- no way there by a door: set the spot they were sent to aside now (the next nearest is tried) and wait; or
            -- given up on it for now (set aside, and the tile tried instead failed too): wait for the set-aside to end
            if not gaveUp and M.setAsideNow(uid, sent, now) then
                J.log(string.format("residents: %s has no way by a door to %s: set aside", J.nameOf(actor, tostring(uid)), spotKey(sent)))
            end
            M.walking[uid], M.track[uid], M.detours[uid], M.stuckFor[uid] = nil, nil, nil, nil
            M.applied[uid] = "wait:" .. spotKey(spot)
            M.noWay[uid] = now + M.noWayMs   -- (the hover line: "(can't get there)")
            -- a spot on another floor, and they're outdoors: indoors to wait (M.shelterFor), by door-first legs of its own
            local tile = M.shelterFor(actor, here, sent, now, shell)
            if tile ~= nil then
                -- (there only on the tile itself: within `near` of it they were "there" on the door's inside tile, the
                -- first leg's end, and sat down in the doorway - review 2026-10-02)
                if onTile(here, tile) then
                    if M.offDuty(actor) and not M.alarmed(actor) and not M.dayActsRun(actor) and not M.justUp(uid) then
                        sit(uid, shell, now, ProjectALife.DecisionLoop or {})
                    end
                elseif context and type(context.startMovement) == "function" then
                    local okS, step = pcall(M.routeLeg, actor, here, tile, nil, now, M.shelterVia)
                    local goal
                    if okS and type(step) == "table" then goal = step elseif okS and step == nil then goal = tile end
                    if goal then
                        M.sitAt[uid] = nil
                        stand(shell)
                        M.ownLeg, M.ownWalk = type(step) == "table" and uid or nil, uid
                        -- (every walk of it to be stood on: A-Life ends one 0.8 short by default, which is the next tile)
                        local okW, walking = pcall(context.startMovement, actor, shell, goal, "resident_walk",
                            { timeoutMs = 8000, tolerance = M.legTolerance })
                        M.ownLeg, M.ownWalk = nil, nil
                        if okW and walking ~= nil then
                            M.applied[uid] = "shelter:" .. spotKey(tile)
                            return walking
                        end
                    end
                end
            end
            if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "resident_wait") end
            return { kind = "idle", intent = "resident_wait", cooldownUntilMs = now + M.waitMs }
        end
        M.noWay[uid] = nil
        if okR and type(leg) == "table" then
            legged, last = true, final == true
            walk = { kind = "follow", player = M.spotTarget(leg), untilMs = order.untilMs, source = "player", quiet = true }
            if not last then walkKey = "leg:" .. spotKey(leg) end
        end
        -- A-Life refuses this walk (M.goalRefused): a tile beside it instead, or a wait - never the same begin again
        local asked = { x = walk.player.getX(), y = walk.player.getY(), z = walk.player.getZ() }
        local around
        if M.goalRefused(uid, asked, now) then
            around = M.refused(actor, uid, here, asked, sent, legged, now)
            -- no tile beside it, or on that tile already: wait for the refusal to lapse (not a walk to their own tile
            -- every second); with no tile the hover line says "(can't get there)", never "(stuck)"
            if around == nil or onTile(here, around) then
                M.walking[uid], M.track[uid], M.detours[uid], M.stuckFor[uid] = nil, nil, nil, nil
                M.applied[uid] = "refused:" .. spotKey(asked)
                if around == nil then M.noWay[uid] = now + M.noWayMs end
                if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "resident_wait") end
                return { kind = "idle", intent = "resident_wait", cooldownUntilMs = M.refusalWait(uid, now) }
            end
            walk = { kind = "follow", player = M.spotTarget(around), untilMs = order.untilMs, source = "player", quiet = true }
            walkKey, legged, last = "around:" .. spotKey(around), false, false
            asked = around
        end
        walk, walkKey = M.unstick(uid, shell, here, walk, walkKey, now)
        M.sitAt[uid] = nil
        stand(shell)
        local target = { x = walk.player.getX(), y = walk.player.getY(), z = walk.player.getZ() }
        if context == nil or type(context.startMovement) ~= "function" then return nil end
        local detour = string.sub(tostring(walkKey), 1, 7) == "detour:"
        if detour and M.goalRefused(uid, target, now) then   -- (a detour tile within A-Life's refusal: no detour, the walk itself)
            M.detours[uid], detour = nil, false
            target = asked
        end
        -- a leg short of the spot, a spot through a wall, their post's own tile (order.exact: M.wanted) or the tile beside
        -- a refused spot (to be stood on, then waited on): they must get onto the tile (A-Life ends a walk 0.8 short by
        -- default, which can be still in the doorway, the far side of the wall, or the tile beside the post)
        local tolerance
        if not detour and ((legged and not last) or order.exact == true or around ~= nil or not (M.sameRoom(here, target) or lineClear(here, target))) then
            tolerance = M.legTolerance
        end
        -- long walks get a longer leg: 8 s legs re-pathed every 8 s all the way to a mission exit or a store
        local far = (target.x - x) ^ 2 + (target.y - y) ^ 2 > M.longWalk * M.longWalk
        M.ownLeg = legged and uid or nil   -- (M.beginWrap: no entrance claim on a walk along our route)
        M.ownWalk = uid                    -- (M.beginWrap: our walk, already routed: never re-routed as A-Life's own)
        M.beginWhy[uid] = nil              -- (startMovement can answer nil without a begin: Caution, a patrol ban, a home)
        local ok, state = pcall(context.startMovement, actor, shell, target, "resident_walk",
            { timeoutMs = far and 20000 or 8000, tolerance = tolerance })
        M.ownLeg, M.ownWalk = nil, nil
        if not ok or state == nil then
            if ok then pcall(M.onBeginRefused, actor, uid, sent, target, legged and not detour, detour, now) end
            return nil
        end
        -- remember the spot they were sent to (not a leg, a replacement tile, or the door A-Life may swap in): only our
        -- own walks count, and a failure is that spot's
        local operation = type(state.action) == "table" and state.action.operationId or nil
        M.walking[uid] = operation and { op = operation, spot = { x = sent.x, y = sent.y, z = sent.z or 0 }, detour = detour,
            leg = legged and not detour, target = target } or nil   -- (target: the goal A-Life refuses when this walk fails)
        if legged and not detour then M.metrics.legs = (M.metrics.legs or 0) + 1 end
        if M.applied[uid] ~= key then M.metrics.follow = M.metrics.follow + 1 end
        M.applied[uid] = key
        return state
    end
    M.track[uid], M.detours[uid], M.stuckFor[uid], M.via[uid] = nil, nil, nil, nil
    M.noWay[uid], M.shelters[uid], M.shelterVia[uid], M.refusals[uid] = nil, nil, nil, nil
    if M.applied[uid] ~= key then M.metrics.hold = M.metrics.hold + 1 end
    M.applied[uid] = key
    -- (the base alarm and its stand-down: nobody sits through it - the day module has ended their act, and someone in
    -- A-Life's sitting pose gets up; BaseAlarm.lua BA.tick)
    if M.alarmed(actor) then
        stand(shell)
    elseif M.offDuty(actor) and not M.dayActsRun(actor) and not M.justUp(uid) then
        sit(uid, shell, now, ProjectALife.DecisionLoop or {})
    end
    if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "resident_post") end
    return { kind = "idle", intent = "resident_post", cooldownUntilMs = now + 2000 }
end

function M.registerPostModule()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.register) ~= "function" or M.postModuleActive() then return false end
    return J.registerModule({ id = M.postModule, kind = "upkeep", priority = 12, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_ResidentPost"), summary = J.t("IGUI_ALJ_Module_ResidentPostHelp"),
        evaluate = function(actor, shell, context) return M.evaluatePost(actor, shell, context) end })
end

-- ---------------------------------------------------------------- A-Life's squad leader at a base
-- A resident with the leader specialty is A-Life's squad leader, and the whole base is its squad. In
-- peacetime A-Life's leader orders anyone more than 9 tiles away to hold where they stand - so a crew
-- spread over rooms, posts and jobs froze in place (and our own post module, after orders, never ran).
-- At a base, the leader only leads in a fight (contact, or rallying after losses); otherwise its hold
-- orders are taken back. Our posts and rest spots place residents instead.
M.contactMs = 12000

function M.inContact(groupId, now)
    if groupId == nil then return false end
    local tactics = ProjectALife and ProjectALife.SquadTactics
    local held = tactics and type(tactics.contacts) == "table" and tactics.contacts[groupId] or nil
    if type(held) == "table" and now - (tonumber(held.atMs) or 0) <= M.contactMs then
        local kind = tostring(held.kind or "")
        if kind == "actor" or kind == "player" then return true end
    end
    local leader = ProjectALife and ProjectALife.ModuleLeader
    local group = leader and type(leader.groups) == "table" and leader.groups[groupId] or nil
    return type(group) == "table" and now < (tonumber(group.rallyUntilMs) or 0)
end

-- Take back peacetime leader orders from residents this machine runs. Returns how many.
function M.releaseLeaderHolds(now)
    local decisions, actors = ProjectALife and ProjectALife.DecisionLoop, ProjectALife and ProjectALife.ActorRegistry
    if decisions == nil or type(decisions.orders) ~= "table" or actors == nil then return 0 end
    local n = 0
    for _, uid in ipairs(J.aiUids()) do
        local order = decisions.orders[uid]
        if type(order) == "table" and order.source == "leader" then
            local record = actors.read(uid)
            local m = record and type(record.memory) == "table" and record.memory or nil
            if m and R.residentOf(record) and not R.companionAway(record) and not M.inContact(m.groupId, now) then
                if type(decisions.clearLeaderOrder) == "function" then pcall(decisions.clearLeaderOrder, uid, record.generation)
                else decisions.orders[uid] = nil end
                if decisions.orders[uid] == order then decisions.orders[uid] = nil end
                n = n + 1
            end
        end
    end
    M.metrics.leaderReleased = (M.metrics.leaderReleased or 0) + n
    return n
end

-- A resident's walk that A-Life gave up on as unreachable: set that spot aside for them (openSpot).
-- Only walks the post module started (M.walking, matched by operation), never a detour, never A-Life's own moves;
-- the spot noted is the one they were sent to (not a leg, a replacement tile, or a building's door A-Life swapped in).
-- A failed walk to a leg of A-Life's own walk (M.alifeLeg) only drops that walk's kept route; nothing is set aside.
-- Unreachable: A-Life's own "can't get there" results. 1.3.14 added two: an opening it couldn't get round after 3
-- replans (movement_opening_impassable, ALifeMovement.lua:863) and a body frozen in place after 2 steps aside
-- (movement_frozen, :929); a post behind an impassable opening was walked to and failed every 60 s for good.
M.unreachableResults = { movement_target_unreachable = true, movement_path_rejected = true,
    movement_opening_impassable = true, movement_frozen = true, movement_goal_no_floor = true }
function M.onMoveFailed(action, result)
    if type(action) ~= "table" or action.kind ~= "movement" or action.uid == nil then return false end
    local kept = M.alifeVia[action.uid]   -- (a walk to a leg of A-Life's own walk failed: its next begin plans again)
    if kept ~= nil and kept.op ~= nil and kept.op == action.operationId then M.alifeVia[action.uid] = nil end
    kept = M.alifeStairs[action.uid]
    if kept ~= nil and kept.op ~= nil and kept.op == action.operationId then M.alifeStairs[action.uid] = nil end
    if not M.unreachableResults[result] then return false end
    local mine = M.walking[action.uid]
    if mine == nil or mine.op ~= action.operationId then return false end
    M.walking[action.uid] = nil
    if mine.detour then return false end
    if mine.leg then M.via[action.uid] = nil end   -- a leg of our route failed (a door boarded since, someone in it): plan again
    local now = J.nowMs()
    local set = M.noteUnreachable(action.uid, mine.spot, now)
    -- A-Life refuses the goal of a frozen or opening-blocked walk just before it fails it (refuseGoal then Ledger.fail,
    -- ALifeMovement.lua :727 / :921, :856 / :860), so the refusal M.refused meets on the next evaluation is this same
    -- failure, counted here already: marked seen (its own end) so M.refused doesn't note the spot a second time - one
    -- failed walk set the spot aside for unreachableMs at once (review 2026-10-02)
    local ends = M.refusalEnds(action.uid)
    if ends ~= nil and ends > now and type(mine.target) == "table" and M.goalRefused(action.uid, mine.target, now) then
        M.refusals[action.uid] = { key = spotKey(mine.target), untilMs = ends, loggedMs = nil }
    end
    M.applied[action.uid] = nil
    return true, set
end

-- Our route's walks end where we send them. For a walk that ends in a building they aren't in, A-Life's Movement.begin
-- claims one of its entrances and, when that door is more than 1.5 tiles off, swaps the walk's end for it. Its pick
-- (straight-line distance from where they stand, a locked door the same as a shut one for residents, 3 off a door they
-- already hold) and our route disagree: a leg to our door was swapped for the other door, the next leg (outdoors: no
-- claim) went back to ours, and round again for ever, every walk completing, so nothing failed or looked stuck. A walk
-- along our route (M.ownLeg, set round startMovement) goes with A-Life's own entranceClaim = false, and gives up any
-- door it held (Entrances.release).
--
-- Door-first for A-Life's own walks too. Our legs only covered the post module's walks; nearly every other walk of a
-- resident (A-Life's patrol and rest wandering while off duty, errands, programs, retreats, our other features' walks)
-- starts through DecisionLoop's startMovement -> Movement.begin with A-Life's own target, and the native planner took
-- their own windows for those the same way (2026-09-28 full test: "stuck 10s at 7395,6016,0 -> 7396,6009 doing
-- movement/patrol ... path failed, task rest", own-site refusals at the west windows all run: "Still stuck trying to go to
-- a window..."). The post module's rule (M.routeLeg): at their base (both ends in the grounds + routeMargin), on their
-- floor, a target not in a clear line that is in another room or building, or outdoors, is swapped for the next leg of a
-- door-first route (planRoute / nextLeg; on another floor: the legs to the stairs and the stairs, "another floor"
-- above), and the one move walks on leg by leg to A-Life's target (M.walkOn): A-Life
-- starts many walks only once (a retreat turns to "recovering" when its move ends, a patrol counts it as its point
-- reached, a roam drops its heading, scavenging searches where it stands), so a move that ended at the first leg cut
-- them all short (review 2026-09-28). Kept per resident (alifeVia) while the target stays within alifeRetarget tiles
-- and in a clear line of the one it was planned for, for routeMs (a search once a walk, not per begin), and dropped when
-- a walk to one of its legs fails (onMoveFailed: a door boarded since, someone in the doorway); no route (none, too far
-- to search, not loaded) leaves A-Life's target alone: never stranded. A leg short of the target goes with legTolerance
-- and no entrance claim (as our own legs); A-Life's other options pass through (a copy: the caller's table is left
-- alone). Our own post walks (M.ownWalk) are never routed twice. Combat doesn't come through here (Combat.pathToward
-- drives the engine's path itself): a resident fighting through their own latched window is base protection's
-- (Protection.latchAhead).
M.alifeVia, M.alifeRetarget, M.alifeStairs = {}, 2, {}

-- The leg to walk instead of A-Life's target (a tile centre), or nil to leave A-Life's target alone.
function M.alifeLeg(actor, shell, target, options, now)
    local uid = type(actor) == "table" and actor.uid or nil
    if uid == nil or R.residentOf(actor) == nil or R.companionAway(actor) or type(target) ~= "table" then return nil end
    local tx, ty = tonumber(target.x), tonumber(target.y)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if tx == nil or ty == nil or not tonumber(x) or not tonumber(y) then return nil end
    local here, tz = { x = x, y = y, z = z }, J.floorOf(target.z)
    local goal = { x = tx, y = ty, z = tz }
    local noWindows = type(options) == "table" and options.doorsOnly == true
    if J.floorOf(z) ~= tz then
        -- another floor ("another floor" above): legs on their own floor to the stairs' near end, then the stairs' far
        -- end as a leg (walked on from there by the far floor's legs: M.walkOn asks again where they stand). Kept while
        -- the target stays within alifeRetarget of the one planned for, as on one floor. On the steps already, no way,
        -- or can't tell: A-Life's target alone (never stranded).
        M.alifeVia[uid] = nil
        if M.onStairs(here) then return nil end
        local kept = M.alifeStairs[uid]
        local planFor = goal
        if kept ~= nil and kept.tz == tz and (kept.tx - tx) ^ 2 + (kept.ty - ty) ^ 2 < M.alifeRetarget * M.alifeRetarget then
            planFor = { x = kept.tx, y = kept.ty, z = tz }
        end
        local plan, step = stairPlan(M.alifeStairs, actor, here, planFor, now, noWindows)
        if plan == nil then return nil end
        if plan.tx == nil then plan.tx, plan.ty, plan.tz = planFor.x, planFor.y, tz end
        if step == "stairs" then return { x = plan.exit.x, y = plan.exit.y, z = plan.exit.z } end
        if type(step) ~= "table" then return nil end
        return step
    end
    M.alifeStairs[uid] = nil
    local kept = M.alifeVia[uid]
    -- (a target moved across a wall, 1 tile out through the window beside them, isn't the same walk: its route's last
    -- leg would be the new target itself, straight through the window)
    if kept ~= nil and (now >= kept.untilMs or kept.z ~= tz or kept.noWindows ~= noWindows
            or (kept.x - tx) ^ 2 + (kept.y - ty) ^ 2 >= M.alifeRetarget * M.alifeRetarget
            or ((kept.x ~= tx or kept.y ~= ty) and not lineClear({ x = kept.x, y = kept.y, z = tz }, goal))) then
        kept, M.alifeVia[uid] = nil, nil
    end
    if kept == nil then
        local box = M.routeBox(actor, here, goal)
        if box == nil or (lineClear(here, goal) and not M.cropsOn(here, goal, now)) then return nil end
        if M.sameRoom(here, goal) and not M.outdoors(goal) then return nil end
        local via = M.planRoute(actor, here, goal, box, now, noWindows)
        kept = { x = tx, y = ty, z = tz, noWindows = noWindows, untilMs = via.untilMs, via = via }
        M.alifeVia[uid] = kept
    end
    if kept.via.path == nil then return nil end   -- no way by a door, or none searched: A-Life's own target
    local leg, last = M.nextLeg(kept.via, here, goal)
    if leg == nil then   -- off the route (A-Life took another way, or was pushed aside): plan again from here, once
        local box = M.routeBox(actor, here, goal)
        if box == nil then M.alifeVia[uid] = nil return nil end
        local via = M.planRoute(actor, here, goal, box, now, noWindows)
        kept.via, kept.untilMs = via, via.untilMs
        if via.path == nil then return nil end
        leg, last = M.nextLeg(via, here, goal)
    end
    if leg == nil or last then return nil end   -- (the last leg is the target itself)
    return leg
end

-- Walking on: the move A-Life started to our first leg carries on to A-Life's own target. Its completion check
-- (ALifeMovement.lua 879-889 in 1.3.14, every tick, first thing) reads the move's target through
-- Movement.adminDestination and, when that answers another spot, makes it the move's target and paths there (the admin
-- leash's slot; nil ends the move as arrived). While that move's check runs (its isComplete, wrapped in M.beginWrap:
-- M.walkOn), our adminDestination wrap answers: at the leg (within the move's tolerance, A-Life's own arrival test), the
-- next leg (alifeLeg from where they stand), after the last one A-Life's target (through Movement.safeDestination, as
-- begin would have); at A-Life's target within A-Life's own tolerance, nil: arrived (on A-Life 1.4 its own answer,
-- see M.adminWrap). A-Life's leash still applies to what
-- we answer. The action's target follows the leg (MoveWatch and DoorMarks read it). One move: A-Life's timeout, stalls
-- and recoveries cover the walk.
-- Only on our own waypoint: the very table A-Life holds from our last answer (c.held). A-Life 1.3.14 swaps the move's
-- target for waypoints of its own - a step aside when the body is frozen (frozenCheck, :693-734, used at :921-926) and a
-- way round an opening (windowStep, :846-874) - and comes back to the target it left (walk.goal) once they enter the
-- last one's tile (:908). Asked about one of those, we let A-Life have it: our 0.8 "arrived" at its step-aside tile
-- ended walks a tile or two short (review of A-Life 1.3.14). By table, not by spot: its waypoints are tile centres like
-- our legs (a step aside ends on our leg's own tile within 3 squares, frozenRoute :641-661; a detour on a door's far
-- tile, OT:2913-2920), and "next leg" there left its detour on, so it went back to the old leg and ended the walk there.
-- A-Life keeps our answer only when it's another spot (:886-887; else its own table) and hands that same table back
-- after its waypoints (:716/:724, :851/:857); its waypoints are new tables. Before our first answer only A-Life holds
-- the target: by spot (c.current, the move's target as begun).
local function sameSpot(a, b)
    return type(a) == "table" and type(b) == "table" and tonumber(a.x) ~= nil and tonumber(b.x) ~= nil
        and math.abs(a.x - b.x) < 0.001 and math.abs(a.y - b.y) < 0.001
        and math.abs((tonumber(a.z) or 0) - (tonumber(b.z) or 0)) < 0.001
end
M.sameSpot = sameSpot

-- The table A-Life's completion check keeps as the move's target after asking adminDestination about `asked` (:886-887:
-- the answer only when any coordinate differs, compared exactly as A-Life does).
function M.heldTarget(asked, answer)
    if type(answer) ~= "table" then return asked end
    if answer.x ~= asked.x or answer.y ~= asked.y or answer.z ~= asked.z then return answer end
    return asked
end

local function ours(c, target)
    if c.held ~= nil then return rawequal(target, c.held) end
    return sameSpot(target, c.current)
end

function M.walkOnStep(c, actor, shell, target, now)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    local tx, ty = tonumber(target.x), tonumber(target.y)
    if not (tonumber(x) and tonumber(y) and tx and ty) then return nil end
    local dz = (tonumber(z) or 0) - (tonumber(target.z) or 0)
    local d2 = (x - tx) ^ 2 + (y - ty) ^ 2 + dz * dz
    if c.onGoal then
        if d2 <= c.goalTolerance * c.goalTolerance then return "arrived" end
        return nil
    end
    if d2 > c.tolerance * c.tolerance then return nil end
    local ok, leg = pcall(M.alifeLeg, actor, shell, c.goal, c.options, now)
    local nextTarget
    if ok and type(leg) == "table" then
        nextTarget = { x = leg.x, y = leg.y, z = leg.z }
        M.metrics.alifeLegs = (M.metrics.alifeLegs or 0) + 1
    else
        c.onGoal, nextTarget = true, { x = c.goal.x, y = c.goal.y, z = c.goal.z }
        local mv = ProjectALife and ProjectALife.Movement
        if type(mv) == "table" and type(mv.safeDestination) == "function" then
            local okS, safe = pcall(mv.safeDestination, actor, shell, nextTarget)
            if okS and type(safe) == "table" and tonumber(safe.x) and tonumber(safe.y) then nextTarget = safe end
        end
        nextTarget = M.snapGoal(c.uid, nextTarget)   -- (as begin would have had it: the walk began on a leg)
    end
    c.action.target = { x = nextTarget.x, y = nextTarget.y, z = nextTarget.z }
    return nextTarget
end

function M.adminWrap(original)
    return function(actor, shell, target, ...)
        local c = M.walkOn
        if c ~= nil and type(actor) == "table" and actor.uid == c.uid and c.action.status == "running" and type(target) == "table"
                and ours(c, target) then
            local asked = target
            local ok, step = pcall(M.walkOnStep, c, actor, shell, target, J.nowMs())
            -- (at A-Life's target its own answer stands, and its own arrival test ends the walk: A-Life also asks from inside a
            -- detour round an opening, windowStep, where nil would fail the walk, movement_path_rejected)
            if ok and type(step) == "table" then target = step end
            local answer, why = original(actor, shell, target, ...)
            if type(answer) == "table" then c.held = M.heldTarget(asked, answer) end
            return answer, why
        end
        return original(actor, shell, target, ...)
    end
end

-- A-Life 1.3.14 refuses a goal it couldn't reach (an opening it couldn't get round, :860, 60 s; a frozen body, :731,
-- 15 s) and refuses any walk within 1.5 tiles of it meanwhile (Movement.begin, :744). The goal it keeps is what begin
-- was asked for: on a walked-on move, our first leg. So its "stop trying that goal" never matched the goal - the next
-- begin, planned from where they now stood, had another first leg and they walked, replanned 3 times and failed again -
-- while any walk whose first leg was within 1.5 tiles of the old one was refused for a minute. While a walked-on move's
-- check runs (M.walkOn), the refusal is A-Life's own target (c.goal); and a begin to a refused target goes to A-Life as
-- it is, so A-Life refuses it itself (M.beginWrap).
-- A-Life 1.4 refuses the walk's `requested` (the target begin was given: our first leg) from more places, some outside
-- the move's check (its recover, ALifeMovement.lua 1205-1230). So the first leg of the last walked-on move is kept per
-- NPC (M.legGoals, set in M.beginWrap), and a refusal of that leg is a refusal of A-Life's own target too. (A-Life 1.3
-- refuses only inside the check, where M.walkOn answers first.)
M.legGoals = {}
function M.refuseWrap(original)
    return function(uid, goal, ...)
        local c = M.walkOn
        local lg = uid ~= nil and M.legGoals[uid] or nil
        if c ~= nil and uid ~= nil and uid == c.uid and type(c.goal) == "table" then
            goal = { x = c.goal.x, y = c.goal.y, z = c.goal.z }
            M.metrics.goalsRefused = (M.metrics.goalsRefused or 0) + 1
        elseif lg ~= nil and sameSpot(goal, lg.leg) then
            goal = { x = lg.goal.x, y = lg.goal.y, z = lg.goal.z }
            M.metrics.goalsRefused = (M.metrics.goalsRefused or 0) + 1
        end
        return original(uid, goal, ...)
    end
end

-- Has A-Life refused this target for this NPC (at `now`; nil: its own clock)? (false with no goalRefused: A-Life before 1.3.14)
function M.goalRefused(uid, target, now)
    local mv = ProjectALife and ProjectALife.Movement
    if type(mv) ~= "table" or type(mv.goalRefused) ~= "function" then return false end
    local ok, refused = pcall(mv.goalRefused, uid, target, now)
    return ok and refused == true
end

-- When A-Life's refusal of this NPC's goal lapses (Movement.refusedGoals, its own clock), or nil when it can't be read.
function M.refusalEnds(uid)
    local mv = ProjectALife and ProjectALife.Movement
    local r = type(mv) == "table" and type(mv.refusedGoals) == "table" and mv.refusedGoals[uid] or nil
    return type(r) == "table" and tonumber(r.untilMs) or nil
end

-- The post module's walk is one A-Life refuses (its goalRefused, M.evaluatePost). The refusal never reached the module:
-- startMovement hands back a bare nil for it, M.evaluatePost returned nil, A-Life fell through to its own idle, asked
-- again a second later and got the identical begin - for the refusal's whole life, M.unstick's stuck clock running
-- the while ("(stuck)" on the hover line, nobody moving: the 2026-10-02 Full test, a worker a floor above his spot for
-- the step's 60 s, 41 movement_goal_refused in the diag and nothing else). A-Life's orders (J.unrefusedSpot, in
-- followTarget) and its own walks (M.beginWrap) had their answer to 1.3.14's refusal; the module's own begin had none.
-- Once per refusal (M.refusals, by the refusal's own end, M.refusalEnds: A-Life keeps one per NPC, and a leg planned
-- again near the same refused goal is the same refusal, not a second failure): counted, the walk's route dropped (the
-- next evaluation plans afresh), and a failure of the spot they were sent to noted (M.noteUnreachable: a second refusal
-- of it sets it aside, as a second failed walk would). The refusal A-Life records as it fails one of our own walks was
-- counted with that failure (M.onMoveFailed marks it seen): not a second one. Logged once per refusalLogMs. Returns
-- the tile to walk instead: the nearest ring tile round the goal A-Life hasn't refused, standable, not a staircase's
-- step, in a clear line from the goal (J.unrefusedTile: on the goal's side of its walls); nil when there is none (wait).
M.refusalLogMs = 30000
function M.refused(actor, uid, here, asked, sent, legged, now)
    local key = spotKey(asked)
    local ends = M.refusalEnds(uid) or (now + M.refusalLogMs)
    local r = M.refusals[uid]
    local fresh = r == nil or r.untilMs ~= ends or now >= r.untilMs
    if fresh then
        r = { key = key, untilMs = ends, loggedMs = nil }
        M.refusals[uid] = r
        M.metrics.refused = (M.metrics.refused or 0) + 1
        M.via[uid] = nil
        M.noteUnreachable(uid, sent, now)
    end
    local around = J.unrefusedTile(uid, asked, here, function(c) return lineClear(asked, c) end, now)
    if r.loggedMs == nil or now - r.loggedMs >= M.refusalLogMs then
        r.loggedMs = now
        J.log(string.format("residents: %s: A-Life refused a walk to %s%s (for %d s more); %s", J.nameOf(actor, tostring(uid)), key,
            legged and " (a leg)" or "", math.max(0, math.floor((ends - now) / 1000)),
            around and ("the tile beside it " .. spotKey(around) .. " instead") or "no tile beside it: waiting"))
    end
    return around
end

-- How long to wait on a refused walk: looked at again every waitMs, or sooner when the refusal lapses first.
function M.refusalWait(uid, now)
    local ends = M.refusalEnds(uid)
    if ends ~= nil and ends > now then return math.min(ends, now + M.waitMs) end
    return now + M.waitMs
end

-- A-Life 1.5's Movement.begin refuses a goal with no floored, free tile within 2 (nil, "movement_goal_no_floor"; the
-- goal refused 10 s), and its DecisionLoop's startMovement hands back a bare nil for it. M.noteBegin keeps begin's reason
-- per NPC for the post module (M.onBeginRefused); nil after a begin that started, and cleared before each walk the post
-- module starts (DecisionLoop's startMovement may answer nil without calling begin: Caution's skip, a patrol edge ban,
-- DoorPolicy's home_private), so a reason is only ever that walk's own.
M.beginWhy = {}
function M.noteBegin(uid, action, why)
    if uid ~= nil then M.beginWhy[uid] = action == nil and why or nil end
    return action, why
end

-- The post module's walk that 1.5 refused for want of a floor: not a passing blockage (a doorway, a slow path), so the spot
-- they were sent to is set aside at once and the next one is picked (M.wanted's openSpot), instead of walking at it again
-- when the refusal lapses. A leg of our route is planned again and counts as one failure of the spot (M.noteUnreachable); a
-- detour tile is just dropped. A-Life's refusal is this same failure: marked seen, so M.refused doesn't count it again.
-- Returns true when it was one, and whether the spot was set aside.
function M.onBeginRefused(actor, uid, sent, target, leg, detour, now)
    local why = uid ~= nil and M.beginWhy[uid] or nil
    if uid ~= nil then M.beginWhy[uid] = nil end
    if why ~= "movement_goal_no_floor" or not M.unreachableResults[why] then return false end
    now = now or J.nowMs()
    M.walking[uid], M.track[uid], M.stuckFor[uid] = nil, nil, nil
    M.metrics.noFloor = (M.metrics.noFloor or 0) + 1
    local ends = M.refusalEnds(uid)
    if ends ~= nil and ends > now and type(target) == "table" then
        M.refusals[uid] = { key = spotKey(target), untilMs = ends, loggedMs = now }
    end
    M.applied[uid] = nil
    if detour then M.detours[uid] = nil return true, false end
    local set
    if leg then
        M.via[uid] = nil
        set = M.noteUnreachable(uid, sent, now)
    else
        set = M.setAsideNow(uid, sent, now)
    end
    J.log(string.format("residents: %s: A-Life found no floor to stand on at %s%s; %s", J.nameOf(actor, tostring(uid)),
        type(target) == "table" and spotKey(target) or "?", leg and " (a leg)" or "",
        set and ("set " .. spotKey(sent) .. " aside") or "planning again"))
    return true, set == true
end

-- A-Life 1.5 snaps a walk's goal to the nearest tile within 2 that has a floor and is free (TreatAsSolidFloor and
-- isFree(false): no furniture, counter, crate or bed on it), with no test of walls between. For a resident's walk
-- (M.goalFor, set round begin): a goal tile with a floor and something on it is one of ours (an act at furniture, a
-- store, a post a player marked there) and stays as 1.4.6 walked it - the path ends beside it, and our own arrival and
-- unreachable handling take it from there; a goal with no floor (open air) goes to A-Life's tile only when it's on the
-- goal's side of the walls (M.lineClear), else the nearest standable tile within 2 that is, else nowhere (no floor).
M.snapReach = 2
function M.hasFloor(p)
    local okCell, cell = false, nil
    if type(getCell) == "function" then okCell, cell = pcall(getCell) end
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(p.x), math.floor(p.y), J.floorOf(p.z))
    local _, floor = J.call(sq, "TreatAsSolidFloor")
    return floor == true
end

function M.standableWrap(original)
    return function(target, ...)
        local snapped, moved = original(target, ...)
        if M.goalFor == nil or snapped == target or type(target) ~= "table" or tonumber(target.x) == nil
                or not J.enabled("residents") then
            return snapped, moved
        end
        if M.hasFloor(target) then
            M.metrics.goalsKept = (M.metrics.goalsKept or 0) + 1
            return target
        end
        if type(snapped) == "table" and lineClear(target, snapped) then return snapped, moved end
        local z = J.floorOf(target.z)
        local alt = J.nearestStandable(target.x, target.y, z, M.snapReach,
            function(x, y) return lineClear(target, { x = x + 0.5, y = y + 0.5, z = z }) end, true)
        M.metrics.goalsResnapped = (M.metrics.goalsResnapped or 0) + 1
        if alt == nil then return nil end
        return { x = alt.x, y = alt.y, z = target.z }, true
    end
end

-- A walked-on move's goal, as A-Life 1.5's begin would have snapped it (unchanged on 1.4.6, and where 1.5 finds none).
function M.snapGoal(uid, goal)
    local mv = ProjectALife and ProjectALife.Movement
    if type(mv) ~= "table" or type(mv.standableGoal) ~= "function" or type(goal) ~= "table" then return goal end
    local outer = M.goalFor
    M.goalFor = uid
    local ok, snapped = pcall(mv.standableGoal, goal)
    M.goalFor = outer
    if ok and type(snapped) == "table" and tonumber(snapped.x) and tonumber(snapped.y) then
        return { x = snapped.x, y = snapped.y, z = snapped.z or goal.z }
    end
    return goal
end

-- A-Life 1.5's frozen walk steps aside by a route of up to 3 tiles that may now climb (Movement.frozenHops: frozenRoute's
-- climbs, a fence hop or a window). Ours never takes a resident over a pen's fence (M.crossCost, J.AnimalPens); its step
-- aside did, into the livestock. For a resident, a climbing step-aside that ends up in an animal zone from outside one is
-- asked again without climbs (what 1.4.6 always did); no climbs asked (1.4.6), nothing changes.
function M.frozenRouteWrap(original)
    return function(here, target, tried, shell, now, climbs, ...)
        local route, first = original(here, target, tried, shell, now, climbs, ...)
        if climbs ~= true or type(route) ~= "table" or type(here) ~= "table" or not J.enabled("residents") then return route, first end
        local P = J.AnimalPens
        if type(P) ~= "table" or type(P.any) ~= "function" or not P.any() then return route, first end
        if R.residentOf(J.recordOf(shell)) == nil or P.at(here.x, here.y, here.z, 0) then return route, first end
        for _, step in ipairs(route) do
            if type(step) == "table" and P.at(step.x, step.y, step.z, 0) then
                M.metrics.penHopsRefused = (M.metrics.penHopsRefused or 0) + 1
                return original(here, target, tried, shell, now, false, ...)
            end
        end
        return route, first
    end
end

function M.beginWrap(original)
    return function(actor, shell, target, options, ...)
        M.walkOn = nil   -- (only ever set while a walked-on move's check runs)
        M.goalFor = nil  -- (only ever set while a resident's begin runs: one that threw can't leave it for the next)
        local uid = type(actor) == "table" and actor.uid or nil
        if uid ~= nil then M.legGoals[uid] = nil end
        if M.ownLeg ~= nil and uid == M.ownLeg and type(options) == "table" then
            options.entranceClaim = false
            local entrances = ProjectALife and ProjectALife.Entrances
            if type(entrances) == "table" and type(entrances.release) == "function" then pcall(entrances.release, uid) end
            M.metrics.claimsOff = (M.metrics.claimsOff or 0) + 1
        elseif uid ~= nil and uid ~= M.ownWalk and J.enabled("residents") and R.residentOf(actor) ~= nil
                and not M.goalRefused(uid, target) then
            local ok, leg = pcall(M.alifeLeg, actor, shell, target, options, J.nowMs())
            if ok and type(leg) == "table" then
                local o = {}
                if type(options) == "table" then for k, v in pairs(options) do o[k] = v end end
                o.entranceClaim = false
                o.tolerance = math.min(tonumber(o.tolerance) or 0.8, M.legTolerance)
                local entrances = ProjectALife and ProjectALife.Entrances
                if type(entrances) == "table" and type(entrances.release) == "function" then pcall(entrances.release, uid) end
                M.metrics.alifeLegs = (M.metrics.alifeLegs or 0) + 1
                M.goalFor = uid
                local action, reason = original(actor, shell, leg, o, ...)
                M.goalFor = nil
                M.noteBegin(uid, action, reason)
                if action == nil and reason == "movement_goal_no_floor" then M.alifeVia[uid], M.alifeStairs[uid] = nil, nil end
                local kept = M.alifeVia[uid] or M.alifeStairs[uid]
                if kept ~= nil and type(action) == "table" then kept.op = action.operationId end   -- (onMoveFailed)
                if type(action) == "table" and type(action.isComplete) == "function" then   -- walk on to A-Life's target
                    local asked = type(options) == "table" and tonumber(options.tolerance) or nil
                    -- (current: the move's target as begun, A-Life's safe and leashed form of the leg: adminWrap)
                    local begun = type(action.target) == "table" and tonumber(action.target.x) and action.target or leg
                    local c = { uid = uid, action = action, options = options, goal = { x = target.x, y = target.y, z = target.z },
                        tolerance = math.max(0.25, o.tolerance), goalTolerance = math.max(0.25, asked or 0.8),
                        current = { x = begun.x, y = begun.y, z = begun.z } }
                    M.legGoals[uid] = { leg = { x = leg.x, y = leg.y, z = leg.z }, goal = c.goal }
                    local isComplete = action.isComplete
                    action.isComplete = function(...)
                        M.walkOn = c
                        local done = isComplete(...)
                        M.walkOn = nil
                        return done
                    end
                end
                return action, reason
            end
        end
        if uid ~= nil and J.enabled("residents") and R.residentOf(actor) ~= nil then M.goalFor = uid end
        local action, reason = original(actor, shell, target, options, ...)
        M.goalFor = nil
        return M.noteBegin(uid, action, reason)
    end
end

J.addInstaller("residents", function()
    J.wrap("residents", "ProjectALife.Movement", "begin", M.beginWrap)
    -- A-Life 1.5's goal snapping (Movement.standableGoal): only where it has it, so 1.4.6 never marks residents missing
    if type(J.resolve("ProjectALife.Movement.standableGoal")) == "function" then
        J.wrap("residents", "ProjectALife.Movement", "standableGoal", M.standableWrap)
    end
    if type(J.resolve("ProjectALife.Movement.frozenHops")) == "boolean" and type(J.resolve("ProjectALife.Movement.frozenRoute")) == "function" then
        J.wrap("residents", "ProjectALife.Movement", "frozenRoute", M.frozenRouteWrap)
    end
    J.wrap("residents", "ProjectALife.Movement", "adminDestination", M.adminWrap)
    J.wrap("residents", "ProjectALife.Movement", "refuseGoal", M.refuseWrap)
    J.wrap("residents", "ProjectALife.ActionLedger", "fail", function(original)
        return function(operationId, result, ...)
            if J.enabled("residents") then
                local ledger = ProjectALife.ActionLedger
                local action = ledger and type(ledger.get) == "function" and ledger.get(operationId) or nil
                pcall(M.onMoveFailed, action, result)
            end
            return original(operationId, result, ...)
        end
    end)
    return J.wrap("residents", "ProjectALife.ModuleLeader", "tick", function(original)
        return function(shell, data, now, ...)
            if J.enabled("residents") and type(data) == "table" and type(data.ProjectALifeUID) == "string" then
                local actors = ProjectALife and ProjectALife.ActorRegistry
                local record = actors and actors.read(data.ProjectALifeUID)
                local m = record and type(record.memory) == "table" and record.memory or nil
                if m and R.residentOf(record) and not R.companionAway(record) and not M.inContact(m.groupId, tonumber(now) or J.nowMs()) then return end
            end
            return original(shell, data, now, ...)
        end
    end)
end)

function M.sync(now)
    pcall(M.releaseLeaderHolds, now)
    if not M.restModuleActive() then pcall(M.registerRestModule) end
    if not M.postModuleActive() then pcall(M.registerPostModule) end
    -- the day module (Residents/DayActs.lua, which requires this file: looked up here, not required)
    if R.dayActs and not R.dayActs.active() then pcall(R.dayActs.register) end
    if M.postModuleActive() then return M.clearOldOrders() end
    local decisions, actors = ProjectALife and ProjectALife.DecisionLoop, ProjectALife and ProjectALife.ActorRegistry
    if decisions == nil or type(decisions.setOrder) ~= "function" or actors == nil then return 0 end
    decisions.orders = type(decisions.orders) == "table" and decisions.orders or {}
    if now >= (M.openReset or 0) then M.open, M.openReset = {}, now + 30000 end   -- tiles change (doors, furniture)
    local issued = 0
    local live = {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local record = actors.read(uid)
        local shell = record and record.lifecycle == "active" and shellOf(uid) or nil
        local _, shellData = J.call(shell, "getModData")
        if type(shellData) == "table" and (tonumber(shellData.jimmyTendingUntilMs) or 0) > now then
            shell = nil   -- going to bandage someone (Injuries): leave their orders alone
        end
        if shell ~= nil then
            local _, x = J.call(shell, "getX")
            local _, y = J.call(shell, "getY")
            local _, z = J.call(shell, "getZ")
            local here = tonumber(x) and { x = x, y = y, z = z } or nil
            local mine = M.applied[uid]
            local order, key = M.wanted(record, here, now, mine)
            local current = decisions.orders[uid]
            if order ~= nil and order.kind == "follow" then order, key = M.unstick(uid, shell, here, order, key, now)
            else M.track[uid], M.detours[uid], M.stuckFor[uid] = nil, nil, nil end
            if order == nil then
                if mine ~= nil and type(current) == "table" and current.source == "player" then decisions.orders[uid] = nil end
                M.applied[uid] = nil
            else
                if order.kind == "hold" and (M.offDuty(record) or (M.tiredGuard(record) and not M.restModuleActive())) then sit(uid, shell, now, decisions)
                else
                    M.sitAt[uid] = nil
                    if order.kind == "follow" then stand(shell) end
                end
                local stale = type(current) ~= "table" or (tonumber(current.untilMs) or 0) - now < M.refreshMs
                if mine ~= key or stale then
                    local ok, done = pcall(decisions.setOrder, uid, record.generation, order)
                    if ok and done then
                        M.applied[uid] = key
                        issued = issued + 1
                        if order.kind == "follow" then M.metrics.follow = M.metrics.follow + 1 else M.metrics.hold = M.metrics.hold + 1 end
                    end
                end
            end
        end
    end
    for uid in pairs(M.applied) do if not live[uid] then M.applied[uid] = nil end end
    for uid in pairs(M.sitAt) do if not live[uid] then M.sitAt[uid] = nil end end
    for uid in pairs(M.track) do if not live[uid] then M.track[uid], M.detours[uid], M.stuckFor[uid] = nil, nil, nil end end
    return issued
end

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if not J.enabled("residents") then return end
        local now = J.nowMs()
        if now < M.nextMs then return end
        M.nextMs = now + M.everyMs
        local ok, err = pcall(M.sync, now)
        if not ok then J.log("residents mover failed: " .. tostring(err)) end
    end)
end

return M
