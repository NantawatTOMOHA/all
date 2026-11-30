-- Full test stations (part 2): paths and keepout, both at the test base.
--   paths    residents walking their own base: up and down the stairs, through closed doors, out to the yard, from the
--            yard to a spot upstairs with the doors locked (and back out), back in
--            through a locked door of their own (and it locks again), to a post on furniture, to a boarded-up closet
--            (set aside as unreachable, then the out-of-sight snap), behind a fence, into a room whose only way in is a
--            window, to a job, to their beds at night, roaming by day, a tired guard sitting, carrying a body, chasing
--            zombies (one upstairs, one on you by the house, one on you at the fence: judged by who killed it), and the
--            mover's detour picks on the real map. The walker's own counts in its lines (Mv.ownWatch), and the post it
--            leaves parked while it's away (Mv.park), so no second resident moves in its steps.
--   keepout  the grounds and doors against outsiders: no spawning inside, a wanderer walked back out, a raider refused
--            at the locked doors with Base_HostileCanBreach off, a scavenger taking nothing, a raider allowed to force;
--            door markers: a resident goes through the closet door marked No trespassing (M5), and is refused at it
--            marked Private, ending idle rather than stuck (M6: shut; M6b: left open, before the step).
-- The framework is Services/FullTest.lua; shared helpers FullTestMoves.lua. Every number is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv, T = F.W, F.Mv, J.SelfTest

local P = F.paths or {}
F.paths = P
P.closetPlanks = 2
P.snapWatchMs = 10000     -- after a snap, the resident must stay put this long
P.nightHour = 22.5
P.upstairsMs = 150000     -- upstairs from the yard: round to the door, the key, the stairs (locked own door's 120 s plus a floor)
P.dayHour = 10
P.roamTiles = 9           -- Mover.roam (8) plus a tile
P.roamGraceMs = 15000     -- time to walk back from the bed spot before roaming is judged
P.roamMinSamples = 40     -- samples (a tick each, 250 ms) counted per resident before "roaming by day" vouches for them
P.sitMs = 30000
P.bodyMs = 300000
P.sweepMs = 120000
P.keep = { spawnOut = 20, scavengerOut = 10, raiderOut = 30, orderExtraMs = 20000, watchOutMs = 20000, doorReportMs = 75000,
    scavengeReportMs = 90000, standGap = 4, markInMs = 80000, markOutMs = 40000, markOrderMs = 20000, markIdleMs = 20000,
    -- the intruder: its target (P.intruderTarget), its order kept alive, and what a timeout says
    stepMs = 1500, flood = 8, deeper = 2, standClear = 7, renewMs = 10000, renewToMs = 30000, nearGrounds = 2,
    -- base door refused: a lock opened while the raider was more than this from that door isn't the raider's doing
    unlockReach = 3 }

local function R() return J.Residents end
local function S(ctx) return Mv.state(ctx) end

-- ---------------------------------------------------------------- the paths station's cast and places
-- A: the guard (post 1), B: the one who walks, C and D: the rest (stay out of the way on posts or resting).
function P.roles(ctx)
    local s = S(ctx)
    local list = F.residents(ctx)
    local guard = ctx.guard
    if guard == nil and list[1] then guard = list[1].uid end
    local others = {}
    for _, onScreen in ipairs({ true, false }) do
        for _, r in ipairs(list) do
            if r.uid ~= guard and (W.shell(r.uid) ~= nil) == onScreen then others[#others + 1] = r.uid end
        end
    end
    s.A, s.B, s.C, s.D = guard, others[1], others[2], others[3]
    return s
end

function P.upPost(ctx)
    for _, p in ipairs(ctx.posts or {}) do if (p.z or 0) >= 1 then return p end end
    return nil
end

function P.groundPost(ctx)
    local p = (ctx.posts or {})[2]
    if p and (p.z or 0) == 0 then return p end
    return nil
end

function P.layout(ctx) return ctx.ft.layout or (F.base and F.base.newLayout()) or {} end

-- The house's id (to tell whether someone is inside it).
function P.houseId(ctx) return ctx.ft.base and ctx.ft.base.info and ctx.ft.base.info.id end

function P.inHouse(ctx, uid)
    local def = W.buildingOf(uid)
    return def ~= nil and W.defId(def) == P.houseId(ctx)
end

-- Doors / windows of the house on the ground floor (outside ones: ext = true; inside ones: ext = false; nil: all).
function P.openings(ctx, what, ext)
    local L = P.layout(ctx)
    local list = what == "window" and L.windows or L.doors
    local out = {}
    for _, e in ipairs(list or {}) do
        if (e.z or 0) == 0 and (ext == nil or (e.exterior == true) == ext) then out[#out + 1] = e end
    end
    return out
end

-- The ways into the base house A-Life sees that anyone can simply walk through (W.cheapWays): after the test locks the
-- outside doors there must be none. The layout's doors come from the edge scan, which uses A-Life's outside test, so a
-- door onto the covered porch is locked too; this is the check that nothing else is left open. Second: the ways in that
-- are none of the outside doors and windows the test locks (W.uncontrolled: an empty frame, a player-built window), which
-- cost 6 in A-Life's list and beat a locked door at 14, so the locked-door steps would mean nothing.
function P.cheapWays(ctx)
    local info = ctx.ft.base and ctx.ft.base.info
    if info == nil then return {}, {} end
    local g = F.Sites.groundTile(info)
    local _, building = J.call(W.square(g.x, g.y, 0), "getBuilding")
    local cx, cy = F.Sites.centre(info)
    local list = W.aLifeEntrances(building, cx, cy, 0)
    local known = P.openings(ctx, "door", true)
    for _, e in ipairs(P.openings(ctx, "window", true)) do known[#known + 1] = e end
    return W.cheapWays(list, nil), W.uncontrolled(list, known)
end

-- PF-47's verdict, once the walker is within reach of the spot upstairs: nothing until they're on its tile (a tile nobody
-- can stand on: within reach will do); then PASS when a door of the base was unlocked with the key and no window of
-- their own was climbed, else WARN saying which. (The counters are every resident's: a WARN names what moved.)
function P.upstairsJudge(ctx, uid, spot, elapsed, own)
    local x, y, z = W.pos(uid)
    if x == nil then return nil end
    local onTile = math.floor(x) == math.floor(spot.x) and math.floor(y) == math.floor(spot.y) and z == math.floor(tonumber(spot.z) or 0)
    if not onTile and W.standable(spot.x, spot.y, spot.z or 0) then return nil end
    local m = J.BaseProtection.metrics
    local unlocks = W.delta(ctx, "paths:upstairs", m, "residentUnlocks")
    local windows = W.delta(ctx, "paths:upstairs", m, "residentWindows")
    local refused = W.delta(ctx, "paths:upstairs", m, "ownSiteRefused")
    local detail = string.format("%s on %s in %d s (residentUnlocks +%d, own windows climbed %d, refused %d)%s", Mv.name(uid), Mv.xyz(spot),
        math.floor(elapsed / 1000), unlocks, windows, refused, Mv.ownText(own))
    if unlocks >= 1 and windows == 0 then return "PASS", "in by a locked door of their own base and up the stairs: " .. detail end
    if windows > 0 then return "WARN", "upstairs, but a window of their own base was climbed meanwhile: " .. detail end
    return "WARN", "upstairs with no unlock counted (a way in that wasn't locked?): " .. detail
end

-- 0.8.0 tower shot (Residents/TowerShot.lua), read off the house itself: from the tile inside an outside window upstairs a
-- shot out of it and down to the ground 9 tiles off is open, and from 3 tiles further into the room (the window out of
-- reach) it isn't. Map reads only: it checks that the stopgap's window and air reads work on the game's own squares (the
-- offline tests stub them). Up to P.towerWindows windows; a line out that something real blocks (a porch roof, a fence) is
-- a WARN with its reason, not a FAIL.
P.towerWindows = 4
function P.towerShotProbe(ctx)
    local TS = R() and R().towerShot
    if type(TS) ~= "table" then return "FAIL", "Residents/TowerShot.lua isn't loaded" end
    if TS.alifeFixed() then return "SKIP", "A-Life has its own window rule (LineOfFire.windowOut): the stopgap is off" end
    local cell = type(getCell) == "function" and getCell() or nil
    local tried, open, shut, deep, bad = 0, {}, {}, 0, {}
    for _, e in ipairs(P.layout(ctx).windows or {}) do
        if tried < P.towerWindows and (e.z or 0) >= 1 and e.exterior then
            -- (the window sits on its square's north or west edge: the room is on that square's side or the other)
            local here = W.square(e.x, e.y, e.z)
            local inside = here ~= nil and J.roomKey(here) ~= nil
            local dx, dy = 0, 0
            if e.north then dy = inside and -1 or 1 else dx = inside and -1 or 1 end
            local ix, iy = e.x, e.y
            if not inside then ix, iy = e.x - (e.north and 0 or 1), e.y - (e.north and 1 or 0) end
            local tx, ty = ix + dx * 9, iy + dy * 9
            if W.square(tx, ty, 0) ~= nil then
                tried = tried + 1
                local where = string.format("%d,%d,%d", ix, iy, e.z)
                local ok, why = TS.line(cell, ix, iy, e.z, tx, ty, 0)
                if ok then open[#open + 1] = where else shut[#shut + 1] = where .. " (" .. tostring(why) .. ")" end
                local bx, by = ix - dx * 3, iy - dy * 3
                local back = W.square(bx, by, e.z)
                if back ~= nil and J.roomKey(back) ~= nil then
                    deep = deep + 1
                    local okDeep = TS.line(cell, bx, by, e.z, tx, ty, 0)
                    if okDeep then bad[#bad + 1] = string.format("%d,%d,%d", bx, by, e.z) end
                end
            end
        end
    end
    if tried == 0 then return "SKIP", "no outside window upstairs with loaded ground 9 tiles out" end
    local detail = string.format("%d window(s): open from %s; refused from %s; %d tile(s) deeper in", tried,
        #open > 0 and table.concat(open, " ") or "none", #shut > 0 and table.concat(shut, " ") or "none", deep)
    if #bad > 0 then return "FAIL", "a shot opened from 3 tiles behind a window (" .. table.concat(bad, " ") .. "): " .. detail end
    if #open == 0 then return "WARN", "no window gave a line down: " .. detail end
    return "PASS", detail
end

-- PF-48's verdict: the staircases (J.stairsIn's entries) as our map reads see them on the real map. The game's
-- isBlockedTo reads a staircase's sides as open and its stand test is true on a step (42.21 jar), so J.edgeBetween
-- shuts them itself (Core's stairWall); only the game shows what its squares really answer. For each (at most
-- stairProbes): both sides of the middle step and the far edge of the top step must not read "open" (FAIL: a route
-- would go into the steps from the side), a route from one side of the middle step to the other must cross no step
-- (FAIL), and the foot to the bottom step should read "open" or a door (WARN: the way onto the stairs reads shut). The
-- detail gives the game's own answers: isBlockedTo across a side, and whether a step reads as standable.
P.stairProbes = 2
function P.stairProbe(stairs)
    if type(stairs) ~= "table" or #stairs == 0 then return "SKIP", "no staircase standing on the ground floor in the base's outline" end
    local parts, bad, warn = {}, {}, {}
    for i = 1, math.min(#stairs, P.stairProbes) do
        local st = stairs[i]
        local z = st.z or 0
        local ax, ay = st.north and 0 or 1, st.north and 1 or 0   -- (one step down the staircase from its top step)
        local top = { x = st.x, y = st.y }
        local mid = { x = st.x + ax, y = st.y + ay }
        local bottom = { x = st.x + 2 * ax, y = st.y + 2 * ay }
        local foot = { x = st.x + 3 * ax, y = st.y + 3 * ay }
        local far = { x = st.x - ax, y = st.y - ay }
        local sideA, sideB = { x = mid.x - ay, y = mid.y - ax }, { x = mid.x + ay, y = mid.y + ax }
        local function kind(a, b)
            local sa, sb = W.square(a.x, a.y, z), W.square(b.x, b.y, z)
            if sa == nil or sb == nil then return nil end
            return (J.edgeBetween(sa, sb))
        end
        local name = "stairs at " .. Mv.xyz({ x = st.x, y = st.y, z = z })
        local open = {}
        for _, pair in ipairs({ { sideA, mid, "a side" }, { mid, sideA, "a side (from the step)" }, { sideB, mid, "the other side" },
                { mid, sideB, "the other side (from the step)" }, { far, top, "past the top step" }, { top, far, "past the top step (from the step)" } }) do
            if kind(pair[1], pair[2]) == "open" then open[#open + 1] = pair[3] end
        end
        if #open > 0 then bad[#bad + 1] = name .. ": reads open at " .. table.concat(open, ", ") end
        local way = kind(foot, bottom)
        if way ~= nil and way ~= "open" and way ~= "opendoor" and way ~= "door" then
            warn[#warn + 1] = name .. ": the foot to the bottom step reads " .. tostring(way)
        end
        local crossed
        if W.standable(sideA.x, sideA.y, z) and W.standable(sideB.x, sideB.y, z) then
            local path = J.route({ x = sideA.x, y = sideA.y, z = z }, { x = sideB.x, y = sideB.y, z = z })
            crossed = 0
            for _, t in ipairs(path or {}) do
                local _, steps = J.call(W.square(t.x, t.y, z), "HasStairs")
                if steps == true then crossed = crossed + 1 end
            end
            if crossed > 0 then bad[#bad + 1] = name .. ": the route from one side to the other crosses " .. crossed .. " step tile(s)" end
        end
        local _, raw = J.call(W.square(sideA.x, sideA.y, z), "isBlockedTo", W.square(mid.x, mid.y, z))
        parts[#parts + 1] = string.format("%s (%s): sides and top shut, foot %s%s; the game: isBlockedTo across a side %s, a step standable %s",
            name, st.north and "north" or "west", tostring(way), crossed ~= nil and ", round by the foot" or "",
            tostring(raw), tostring(W.standable(mid.x, mid.y, z)))
    end
    if #bad > 0 then return "FAIL", table.concat(bad, "; ") end
    if #warn > 0 then return "WARN", table.concat(warn, "; ") .. "; " .. table.concat(parts, "; ") end
    return "PASS", table.concat(parts, "; ")
end

-- Take back base protection's pending relocks of these doors (layout entries): returns how many.
function P.dropRelocks(doors)
    local list = J.BaseProtection and J.BaseProtection.relocks
    if type(list) ~= "table" then return 0 end
    local n = 0
    for _, d in ipairs(doors or {}) do
        local obj = W.opening({ x = d.x, y = d.y, z = d.z, north = d.north, what = "door" })
        for i = #list, 1, -1 do
            if obj ~= nil and list[i].door == obj then table.remove(list, i) n = n + 1 end
        end
    end
    return n
end

-- Put back every door and window this station changed so far (the undo entries stay for the tidy step). Returns how
-- many, and what couldn't be put back (texts): a door left boarded after "room open again" went unnoticed before.
function P.restoreOpenings(ctx)
    local n, failed = 0, {}
    for _, e in ipairs(F.data().undo) do
        if e.kind == "openings" and e.station == ctx.ft.station then
            local ok, bad = W.restoreOpenings(e.list, ctx.player)
            n = n + #(e.list or {})
            if not ok then for _, b in ipairs(type(bad) == "table" and bad or {}) do failed[#failed + 1] = tostring(b) end end
        end
    end
    return n, failed
end

-- The INFO line of a step that put the doors and windows back: WARN naming what couldn't be.
function P.restoredLine(n, failed, text)
    local line = n .. " door(s) and window(s) put back" .. (text or "")
    if #failed > 0 then return "WARN", line .. "; couldn't put back: " .. table.concat(failed, ", ") end
    return "INFO", line
end

-- A standable tile of the room, clear of the posts; with doors (edges), one on neither side of any of them if there is
-- one (the tile just inside a door: a walker stopping short of it stands in the doorway, still outside the room).
function P.roomTile(ctx, room, doors)
    local L = P.layout(ctx)
    local function byDoor(t)
        for _, d in ipairs(doors or {}) do
            local a, b = Mv.sides(d)
            if (a.x == t.x and a.y == t.y) or (b.x == t.x and b.y == t.y) then return true end
        end
        return false
    end
    local fallback
    for _, t in ipairs(L.open and L.open[room.z] or {}) do
        if t.room == room.id and Mv.clearOfPosts(ctx, t) then
            if not byDoor(t) then return { x = t.x, y = t.y, z = t.z } end
            fallback = fallback or { x = t.x, y = t.y, z = t.z }
        end
    end
    return fallback
end

-- A tile behind a fence or tree line: open ground in the yard whose neighbour towards the house is blocked (and
-- outdoors: a fence, a tree, a hedge - not the house wall).
function P.fenceSpot(ctx)
    local r = ctx.rect
    local cx, cy = F.Sites.centre(r)
    local sides = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    for gap = 3, F.Sites.grounds - 1 do
        for _, d in ipairs(sides) do
            local bx = d[1] > 0 and r.x2 or (d[1] < 0 and r.x1 or cx)
            local by = d[2] > 0 and r.y2 or (d[2] < 0 and r.y1 or cy)
            for off = -6, 6 do
                local x = bx + d[1] * gap + (d[2] ~= 0 and off or 0)
                local y = by + d[2] * gap + (d[1] ~= 0 and off or 0)
                local sq, back = W.square(x, y, 0), W.square(x - d[1], y - d[2], 0)
                if sq and back and W.outdoor(sq) and W.outdoor(back) and W.inBase(x, y) and W.standable(x, y, 0)
                        and not W.standable(x - d[1], y - d[2], 0) and Mv.clearOfPosts(ctx, { x = x, y = y, z = 0 }) then
                    return { x = x, y = y, z = 0 }
                end
            end
        end
    end
    return nil
end

P.yardOut = { 4, 3, 5, 2 }   -- yard posts: tiles out from an outside door or window (its outside tile is 1), tried in this order
P.windowGain = 3             -- "window side": the window's way must be this many steps shorter than any door's

local function inOurBase(ctx, x, y)
    local B = J.BaseAreas
    local base = B and B.baseAt(x, y, 0)
    return base ~= nil and ctx.base ~= nil and base.id == ctx.base.id
end

local function outdoorAt(x, y, z) return W.outdoor(W.square(x, y, z)) end

-- The walker's steps to the grounds' ground-floor squares (W.flood): through doors (open or shut) and over low fences;
-- and the same with windows too. Two tables by "x,y", or nil (position unknown).
function P.yardRoutes(ctx, uid)
    local x, y = W.pos(uid)
    if x == nil then return nil end
    local g, stand = Mv.grounds(ctx), {}
    local byDoor = W.flood(x, y, 0, g, { doors = true, hops = true, stand = stand })
    local byWindow = W.flood(x, y, 0, g, { doors = true, hops = true, windows = true, stand = stand })
    return byDoor, byWindow
end

-- Yard tiles straight out from an opening (P.yardOut), in the order to try them; nil when neither side is outdoors.
function P.outFrom(e)
    local out = Mv.outsideOf(e, outdoorAt)
    if out == nil then return nil end
    local a, b = Mv.sides(e)
    local inside = (a.x == out.x and a.y == out.y) and b or a
    local dx, dy = out.x - inside.x, out.y - inside.y
    local list = {}
    for _, k in ipairs(P.yardOut) do list[#list + 1] = { x = out.x + dx * (k - 1), y = out.y + dy * (k - 1), z = 0 } end
    return list
end

local function yardTile(ctx, t) return outdoorAt(t.x, t.y, 0) and inOurBase(ctx, t.x, t.y) and Mv.clearOfPosts(ctx, t) end

-- Yard post: a tile straight out from an outside ground-floor door that the walker reaches through a door as soon as
-- through any window (the fill with windows finds no shorter way). Returns the spot and the door, or nil, why.
function P.doorYardSpot(ctx, uid)
    local byDoor, byWindow = P.yardRoutes(ctx, uid)
    if byDoor == nil then return nil, "the walker's position is unknown" end
    for _, d in ipairs(P.openings(ctx, "door", true)) do
        for _, t in ipairs(P.outFrom(d) or {}) do
            local k = t.x .. "," .. t.y
            if byDoor[k] ~= nil and byDoor[k] <= (byWindow[k] or math.huge) and yardTile(ctx, t) then return t, d end
        end
    end
    return nil, "no yard tile straight out from an outside door that the walker reaches through a door as soon as through a window"
end

-- Yard post (window side): a tile straight out from an outside window of the house that the walker reaches at least
-- P.windowGain steps sooner through it than through any door (the biggest saving). Returns the spot and the window, or nil, why.
function P.windowYardSpot(ctx, uid)
    local byDoor, byWindow = P.yardRoutes(ctx, uid)
    if byDoor == nil then return nil, "the walker's position is unknown" end
    local best, bestWin, bestGain
    for _, w in ipairs(P.openings(ctx, "window", true)) do
        for _, t in ipairs(P.outFrom(w) or {}) do
            local k = t.x .. "," .. t.y
            local gain = byDoor[k] and byWindow[k] and byDoor[k] - byWindow[k] or nil
            if gain and gain >= P.windowGain and yardTile(ctx, t) then
                if bestGain == nil or gain > bestGain then best, bestWin, bestGain = t, w, gain end
                break
            end
        end
    end
    if best == nil then return nil, "no yard tile the walker reaches " .. P.windowGain .. "+ steps sooner through a window of the house than through a door" end
    return best, bestWin
end

-- Arrived behind the fence: the engine's own pathfinder routes round fences and hedges, so arriving with no detour
-- and no stuck episode says nothing about our detour code (B6): WARN then. own: the walker's own counts (Mv.ownWatch;
-- the mover's counters are every resident's), else the counters since the walk began.
function P.fenceJudge(ctx, uid, spot, elapsed, own)
    local d = own and Mv.ownCounts(own) or Mv.movesDelta(ctx, "walk")
    local detail = string.format("%s got round to %s in %d s (%d detour(s), %d stuck episode(s))", Mv.name(uid), Mv.xyz(spot), math.floor(elapsed / 1000), d.detours, d.stuck)
    if d.detours == 0 and d.stuck == 0 then return "WARN", detail .. ": arrived without a detour (the engine routed round it; the live detour code wasn't exercised)" end
    return "PASS", detail
end

-- Squares either side of an edge: is there a wall, door or window between them? (W.somethingBetween)
function P.somethingBetween(ax, ay, bx, by, z) return W.somethingBetween(ax, ay, bx, by, z) end

-- A ground-floor room with an outside window and a door, not the one the walker is in, and no doorless opening to
-- another room (a hall or kitchen joined through an empty frame: the walker would just walk in): the own-window case.
function P.windowRoom(ctx, avoidRoom)
    local L = P.layout(ctx)
    for _, id in ipairs(L.roomOrder or {}) do
        local room = L.rooms[id]
        if room and room.z == 0 and id ~= avoidRoom and (room.windows or 0) >= 1 and (room.doors or 0) >= 1 and room.open
                and Mv.doorlessGap(L.open and L.open[0] or {}, id, Mv.roomIdAt, P.somethingBetween) == nil then
            local wins = {}
            for _, w in ipairs(Mv.edgesOfRoom(L.windows, id, Mv.roomIdAt)) do if w.exterior then wins[#wins + 1] = w end end
            local tile = P.roomTile(ctx, room)
            if #wins >= 1 and tile then return room, Mv.edgesOfRoom(L.doors, id, Mv.roomIdAt), wins, tile end
        end
    end
    return nil
end

-- Somewhere for the player to stand at least far tiles from each of these points (a yard tile, else open ground).
function P.standClear(ctx, points, far)
    for _, side in ipairs({ "E", "W", "S", "N" }) do
        for _, gap in ipairs({ 5, 7, 3 }) do
            local x, y = Mv.sidePoint(ctx.rect, side, gap)
            local spot = Mv.yardTileNear(ctx, x, y, 3)
            local ok = spot ~= nil
            for _, p in ipairs(points) do if ok and W.dist(spot.x, spot.y, p.x, p.y) < far then ok = false end end
            if ok then W.teleport(ctx.player, spot.x, spot.y, 0) return spot end
        end
    end
    return nil
end

-- Put back the sandbox options this station changed (a step that stopped early leaves them for the next one otherwise).
function P.restoreSandbox(ctx)
    F.runUndo(ctx.player, function(e) return e.kind == "sandbox" and e.station == ctx.ft.station end)
end

function P.nightFlip(ctx, hour)
    local okG, gt = pcall(getGameTime)
    J.call(okG and gt or nil, "setTimeOfDay", hour)
    R().postsDirty[ctx.base.id] = true
end

-- Closed doors' set-up: every inside ground-floor door shut, and a post in a room (bigger than a closet: more than
-- Base.closetTiles) behind shut doors, not the walker's room or post 1's. Returns the post, or nil, why.
function P.closedDoorsGo(ctx, s, uid)
    local L = P.layout(ctx)
    local inner = P.openings(ctx, "door", false)
    if #inner == 0 then return nil, "no inside doors on the ground floor" end
    W.snapshotOpenings(ctx, inner)
    for _, d in ipairs(inner) do W.setDoor(d, { open = false }) end
    local x, y = W.pos(uid)
    local here = x and Mv.roomIdAt(math.floor(x), math.floor(y), 0) or nil
    local p1 = (ctx.posts or {})[1]
    local p1Room = p1 and Mv.roomIdAt(p1.x, p1.y, p1.z or 0) or nil
    local small = F.base and tonumber(F.base.closetTiles) or 8
    for _, id in ipairs(L.roomOrder or {}) do
        local room = L.rooms[id]
        if room and room.z == 0 and id ~= here and id ~= p1Room and (tonumber(room.tiles) or 0) > small then
            local doors, inside, allShut = Mv.edgesOfRoom(L.doors, id, Mv.roomIdAt), 0, true
            for _, d in ipairs(doors) do
                if not d.exterior then inside = inside + 1 end
                local st = W.readOpening(d)
                if st == nil or st.open then allShut = false end
            end
            local tile = P.roomTile(ctx, room, doors)
            if inside >= 1 and allShut and tile then
                s.doorsRoom = { id = id, name = room.name, doors = doors, from = here, fromAt = x and { x = x, y = y } or nil }
                return Mv.postFor(ctx, uid, tile)
            end
        end
    end
    return nil, "no ground-floor room of more than " .. small .. " tiles behind shut doors to send them to"
end

-- Unreachable post: the walker's own set-asides (Mover.unreachable: key -> until), copied.
function P.asideOf(uid)
    local M = R() and R().mover
    local out = {}
    for k, v in pairs(M and type(M.unreachable) == "table" and type(M.unreachable[uid]) == "table" and M.unreachable[uid] or {}) do out[k] = v end
    return out
end

-- A spot set aside for the walker since the step began (not anyone's: the mover's unreachable counter is every
-- resident's, and passed the step on someone else's), the closet post or a tile next to it on its floor (the mover sets
-- aside the tile it walked them to: a replacement for the closet post is one of those). Its key, or nil.
function P.closetAside(s)
    local p = s.closetPost
    local now = P.asideOf(s.B)
    local best
    for key, untilMs in pairs(now) do
        local x, y, z = string.match(key, "^(-?%d+),(-?%d+),(-?%d+)$")
        if x and untilMs ~= (s.closetBefore or {})[key] and tonumber(z) == (p.z or 0)
                and math.max(math.abs(tonumber(x) - p.x), math.abs(tonumber(y) - p.y)) <= 1 and (best == nil or key < best) then best = key end
    end
    return best
end

-- Unreachable post: the walker holding within Mv.arrive of the closet post but outside the closet's room (the far side of
-- its wall: the mover counts straight-line arrival, so no walk fails and nothing is set aside, 2026-09-28). Kept in
-- s.wallHold { since, last, x, y, room } for the timeout.
function P.noteWallHold(s, elapsed)
    local x, y, z = W.pos(s.B)
    local p = s.closetPost
    if x == nil or p == nil or z ~= (p.z or 0) or W.dist(x, y, p.x + 0.5, p.y + 0.5) > Mv.arrive then return end
    local room = Mv.roomIdAt(math.floor(x), math.floor(y), z)
    if room == s.closet.roomId then return end
    s.wallHold = s.wallHold or { since = elapsed }
    s.wallHold.last, s.wallHold.x, s.wallHold.y, s.wallHold.room = elapsed, x, y, room
end

function P.closetTimeout(s)
    local h = s.wallHold
    local wall = h and string.format("; held %d s within %.1f tiles of it on the far side of the closet wall (at %s, room %s, not the closet's): a straight-line arrival through the wall, so no walk failed",
        math.floor(((h.last or 0) - (h.since or 0)) / 1000), W.dist(h.x, h.y, s.closetPost.x + 0.5, s.closetPost.y + 0.5), Mv.xyz({ x = h.x, y = h.y }), tostring(h.room)) or ""
    return "the closet post was never set aside for " .. Mv.name(s.B) .. " in 180 s" .. wall .. ": " .. W.explain(s.B)
end

-- Closed doors: which of the room's doors has read open on a tick of the walk (kept in r.seenOpen, first seen first).
function P.doorsSeen(r)
    if type(r) ~= "table" then return end
    r.seenOpen = r.seenOpen or {}
    for _, d in ipairs(r.doors or {}) do
        local st = W.readOpening(d)
        local k = Mv.key(d)
        if st and st.open and r.seenOpen[k] == nil then r.seenOpen[k] = true r.seenOrder = r.seenOrder or {} r.seenOrder[#r.seenOrder + 1] = d end
    end
end

-- Closed doors, once the walker is in the room: PASS when one of its doors is open or was seen open during the walk;
-- WARN otherwise, saying where they started and how every door of the room reads.
function P.closedDoorsJudge(ctx, s, uid, elapsed)
    local r = s.doorsRoom
    if not P.inRoom(uid, r.id) then return nil end
    P.doorsSeen(r)
    for _, d in ipairs(r.doors) do
        local st = W.readOpening(d)
        if st and st.open then
            return "PASS", string.format("%s opened the door at %s and reached the %s in %d s", Mv.name(uid), Mv.xyz(d), tostring(r.name), math.floor(elapsed / 1000))
        end
    end
    local seen = r.seenOrder and r.seenOrder[1]
    if seen then
        return "PASS", string.format("%s opened the door at %s and reached the %s in %d s (it's shut again since)", Mv.name(uid), Mv.xyz(seen), tostring(r.name), math.floor(elapsed / 1000))
    end
    local states = {}
    for _, d in ipairs(r.doors) do
        local st = W.readOpening(d)
        states[#states + 1] = Mv.xyz(d) .. " " .. (st == nil and "gone" or ((st.open and "open" or "shut") .. (st.locked and ", locked" or "") .. ((st.planks or 0) > 0 and (", " .. st.planks .. " planks") or "")))
    end
    return "WARN", string.format("%s reached the %s but no door of it was seen open on any tick of the walk (started in room %s at %s; its doors: %s)",
        Mv.name(uid), tostring(r.name), tostring(r.from), r.fromAt and Mv.xyz(r.fromAt) or "?", #states > 0 and table.concat(states, "; ") or "none listed")
end

-- ---------------------------------------------------------------- paths
local function pathsSteps()
    local steps = {}

    -- Who's who; B walks to post 2 (ground floor) first, so every walk starts from somewhere known.
    steps[#steps + 1] = { id = "roles", sectionRequired = true, needs = "residents", timeoutMs = 90000, timeoutStatus = "WARN",
        start = function(ctx)
            local s = P.roles(ctx)
            if s.B == nil then return "FAIL", "the test base needs at least 2 residents (it has " .. #F.residents(ctx) .. ")" end
            Mv.snapMoves(ctx, "paths")
            Mv.standAt(ctx, "E", 3)
            local p2 = P.groundPost(ctx)
            s.detail = string.format("guard %s (post 1), walker %s, others %s, %s", Mv.name(s.A), Mv.name(s.B), s.C and Mv.name(s.C) or "-", s.D and Mv.name(s.D) or "-")
            if p2 == nil then return "PASS", s.detail .. "; no second ground-floor post to start from" end
            local post, why = Mv.postFor(ctx, s.B, p2)
            if post == nil then return "FAIL", why end
            s.start = p2
        end,
        check = function(ctx)
            local s = S(ctx)
            if Mv.at(s.B, s.start, 2.5, true) then return "PASS", s.detail .. "; " .. Mv.name(s.B) .. " starts at post 2" end
        end,
        onTimeout = function(ctx) local s = S(ctx) return s.detail .. "; the walker never reached post 2 first: " .. W.explain(s.B) end }

    -- The mover's picks on the real map (PF-8, PF-10): a detour in the open yard, none in a 1-wide corridor, and a post on
    -- furniture moved to the nearest open tile.
    steps[#steps + 1] = { id = "detour probes", needs = "residents", start = function(ctx)
        local M, L = R().mover, P.layout(ctx)
        local parts, bad = {}, {}
        local yard = F.base.yardSpot(ctx, 4)
        if yard then
            local here = { x = yard.x + 0.5, y = yard.y + 0.5, z = 0 }
            local spot
            for _, dx in ipairs({ 8, -8 }) do
                spot = spot or M.detourSpot(here, { x = here.x + dx, y = here.y, z = 0 }, 0, nil)
                spot = spot or M.detourSpot(here, { x = here.x, y = here.y + dx, z = 0 }, 1, nil)
            end
            if spot and W.standable(spot.x, spot.y, 0) and M.lineClear(here, spot) then parts[#parts + 1] = "open yard: a detour to " .. Mv.xyz(spot)
            else bad[#bad + 1] = "no detour spot in the open yard at " .. Mv.xyz(yard) end
        end
        local tile, ahead = Mv.corridor(L.openSet or {}, L.open and L.open[0] or {})
        if tile then
            local spot = M.detourSpot({ x = tile.x + 0.5, y = tile.y + 0.5, z = tile.z }, ahead, 0, nil)
            parts[#parts + 1] = spot == nil and ("corridor " .. Mv.xyz(tile) .. ": no detour, as it should be")
                or ("corridor " .. Mv.xyz(tile) .. ": a detour to " .. Mv.xyz(spot) .. " (wider than it looked?)")
        end
        for _, b in ipairs(L.blocked or {}) do
            if b.z == 0 then
                local open = M.openSpot({ x = b.x + 0.5, y = b.y + 0.5, z = 0 }, nil, J.nowMs())
                local ox, oy = open and math.floor(open.x), open and math.floor(open.y)
                if open and (ox ~= b.x or oy ~= b.y) and W.standable(ox, oy, 0) and math.max(math.abs(ox - b.x), math.abs(oy - b.y)) <= 3 then
                    parts[#parts + 1] = "furniture " .. Mv.xyz(b) .. ": moved to " .. Mv.xyz(open)
                else
                    bad[#bad + 1] = "furniture " .. Mv.xyz(b) .. ": no open tile within 3 (" .. (open and Mv.xyz(open) or "none") .. ")"
                end
                break
            end
        end
        if #bad > 0 then return "FAIL", table.concat(bad, "; ") .. (#parts > 0 and ("; " .. table.concat(parts, "; ")) or "") end
        if #parts == 0 then return "SKIP", "no yard, corridor or furniture tile to try" end
        return "PASS", table.concat(parts, "; ")
    end }

    -- PF-48: the house's staircases as our map reads see them (P.stairProbe): sides and top shut, round by the foot.
    steps[#steps + 1] = { id = "stair probes", start = function(ctx)
        local r = ctx.rect
        if type(r) ~= "table" then return "SKIP", "no base outline" end
        return P.stairProbe((J.stairsIn({ x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 }, 0)))
    end }

    -- 0.8.0: the tower shot's window and air reads on the house's own upstairs windows (P.towerShotProbe: map reads only).
    steps[#steps + 1] = { id = "tower shot windows", start = function(ctx) return P.towerShotProbe(ctx) end }

    -- PF-2: up the stairs to post 3, and back down to post 2.
    steps[#steps + 1] = Mv.walkStep{ id = "stairs up", timeoutMs = 90000,
        skipIf = function(ctx) if P.upPost(ctx) == nil then return "no post upstairs (the house has no standable room above the ground floor)" end end,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid) return Mv.postFor(ctx, uid, P.upPost(ctx)) end }

    steps[#steps + 1] = Mv.walkStep{ id = "stairs down", timeoutMs = 90000,
        skipIf = function(ctx) if P.upPost(ctx) == nil or P.groundPost(ctx) == nil then return "no post upstairs, or none on the ground floor to come back to" end end,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid) return Mv.postFor(ctx, uid, P.groundPost(ctx)) end }

    -- PF-4: every inside door on the ground floor shut; a post in a room behind them. Not a closet (8 tiles or fewer: the
    -- 1x2 closet was picked, where arriving tells nothing), and they're there only once inside the room (2 tiles from
    -- its tile could be the far side of the wall; triage 2026-09-28).
    -- A door of the room seen open on any tick of the walk counts (one opened and shut again behind them is still the way
    -- they came: the 2026-09-28 run WARNed "no door of it is open" without knowing whether one ever was).
    steps[#steps + 1] = Mv.walkStep{ id = "closed doors", timeoutMs = 90000,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid) return P.closedDoorsGo(ctx, s, uid) end,
        watch = function(ctx, s) P.doorsSeen(s.doorsRoom) end,
        judge = function(ctx, s, uid, spot, elapsed) return P.closedDoorsJudge(ctx, s, uid, elapsed) end }

    -- Out to the yard through an outside door: a spot straight out from one, where no window gives a shorter way (the
    -- spot 4 tiles east of the house was nearest through the bedroom's east window, where the walker stuck: a resident's
    -- own windows are refused, and A-Life plans the same way again; that case is "yard post (window side)" below).
    steps[#steps + 1] = Mv.walkStep{ id = "yard post", timeoutMs = 60000,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid)
            local spot, door = P.doorYardSpot(ctx, uid)
            if spot == nil then return nil, door end
            s.yardDoor = door
            return Mv.postFor(ctx, uid, spot)
        end,
        judge = function(ctx, s, uid, spot, elapsed)
            -- (still inside: 2 out is 2.0 tiles from the tile inside the door, so a walker stuck at a shut door counted)
            if W.buildingOf(uid) ~= nil then return nil end
            return "PASS", string.format("%s got out to %s (straight out from the door at %s) in %d s%s", Mv.name(uid), Mv.xyz(spot), Mv.xyz(s.yardDoor),
                math.floor(elapsed / 1000), Mv.ownText(s.walk and s.walk.own))
        end }

    -- PF-47: from the yard to a spot upstairs with every outside door key-locked and the windows as they are (a player's
    -- report on 0.4.6: a resident outdoors whose rest spot was upstairs paced along the wall. The walk to another floor
    -- was A-Life's whole: the engine went for the windows, A-Life refuses a garrison its own, and nothing pressed them
    -- against the locked door for the key). In by the door, up the stairs, onto the spot's tile.
    -- (movesAside: the walker waits on the doors locked on purpose, as locked own door)
    steps[#steps + 1] = Mv.walkStep{ id = "upstairs from the yard", timeoutMs = P.upstairsMs, movesAside = true, tol = 0.75,
        skipIf = function(ctx)
            local s = S(ctx)
            if P.upPost(ctx) == nil then return "no post upstairs (the house has no standable room above the ground floor)" end
            if W.buildingOf(s.B) ~= nil then return Mv.name(s.B) .. " isn't outside (the yard post step didn't get them out)" end
        end,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid)
            local doors = P.openings(ctx, "door", true)
            if #doors == 0 then return nil, "no outside door on the ground floor" end
            local pin = Mv.pinOf(uid)
            s.upstairs = { doors = doors, yard = pin and { x = pin.x, y = pin.y, z = pin.z or 0 } or nil }
            W.snapshotOpenings(ctx, doors)
            for _, d in ipairs(doors) do
                local ok, why = W.setDoor(d, { open = false, locked = true })
                if not ok then return nil, "couldn't lock " .. Mv.xyz(d) .. ": " .. tostring(why) end
            end
            W.snap(ctx, "paths:upstairs", J.BaseProtection.metrics)
            return Mv.postFor(ctx, uid, P.upPost(ctx))
        end,
        judge = function(ctx, s, uid, spot, elapsed) return P.upstairsJudge(ctx, uid, spot, elapsed, s.walk and s.walk.own) end }

    -- (the doors as they were, and the relock of the one they unlocked taken back: it would lock a door that wasn't
    -- locked before, once it's shut, after the doors were put back)
    steps[#steps + 1] = { id = "doors back (upstairs)", skipIf = function(ctx) if S(ctx).upstairs == nil then return "upstairs from the yard didn't lock anything" end end,
        start = function(ctx)
            local dropped = P.dropRelocks(S(ctx).upstairs.doors)
            local n, failed = P.restoreOpenings(ctx)
            return P.restoredLine(n, failed, " after the walk upstairs" .. (dropped > 0 and (" (" .. dropped .. " relock taken back)") or ""))
        end }

    -- ... and the same way back: down the stairs and out by the door, to where the yard post step left them (locked own
    -- door starts from outside).
    steps[#steps + 1] = Mv.walkStep{ id = "back out to the yard", timeoutMs = 90000,
        skipIf = function(ctx)
            local s = S(ctx)
            if s.upstairs == nil or s.upstairs.yard == nil then return "upstairs from the yard didn't run" end
            if W.buildingOf(s.B) == nil then return Mv.name(s.B) .. " is outside already" end
        end,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid) return Mv.postFor(ctx, uid, s.upstairs.yard) end,
        judge = function(ctx, s, uid, spot, elapsed)
            if W.buildingOf(uid) ~= nil then return nil end
            return "PASS", string.format("%s came down and out to %s in %d s%s", Mv.name(uid), Mv.xyz(spot), math.floor(elapsed / 1000), Mv.ownText(s.walk and s.walk.own))
        end }

    -- PF-5: every outside door key-locked (windows perma-locked, so the door is the only way): residents have the keys.
    -- (movesAside: the walker waits on the doors locked on purpose, 110 s in the 2026-09-28 run: not detour trouble)
    steps[#steps + 1] = Mv.walkStep{ id = "locked own door", timeoutMs = 120000, movesAside = true,
        skipIf = function(ctx)
            local s = S(ctx)
            if P.groundPost(ctx) == nil then return "no ground-floor post inside to send them to" end
            if W.buildingOf(s.B) ~= nil then return Mv.name(s.B) .. " isn't outside (the yard post step didn't get them out)" end
        end,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid)
            local doors, wins = P.openings(ctx, "door", true), P.openings(ctx, "window", true)
            if #doors == 0 then return nil, "no outside door on the ground floor" end
            W.snapshotOpenings(ctx, doors)
            W.snapshotOpenings(ctx, wins)
            for _, d in ipairs(doors) do
                local ok, why = W.setDoor(d, { open = false, locked = true })
                if not ok then return nil, "couldn't lock " .. Mv.xyz(d) .. ": " .. tostring(why) end
            end
            local cheap, loose = P.cheapWays(ctx)
            if #cheap > 0 then return nil, "A-Life can still walk straight into the house with its doors locked: " .. W.entranceText(cheap) end
            if #loose > 0 then return nil, "A-Life sees a way into the house the test can't lock: " .. W.entranceText(loose) end
            s.gaps = {}
            for _, w in ipairs(wins) do
                local okW = W.setWindow(w, { open = false, permaLocked = true })
                local st = W.readOpening(w)
                if not okW or (st and (st.smashed or st.glassRemoved)) then s.gaps[#s.gaps + 1] = Mv.xyz(w) end
            end
            s.relocks0 = #J.BaseProtection.relocks
            s.relock = nil
            W.snap(ctx, "paths:protection", J.BaseProtection.metrics)
            return Mv.postFor(ctx, uid, P.groundPost(ctx))
        end,
        watch = function(ctx, s)
            local list = J.BaseProtection.relocks
            if #list > (s.relocks0 or 0) then s.relock = list[#list] end
        end,
        judge = function(ctx, s, uid, spot, elapsed)
            -- (only once inside the house: post 2 is on its last row, and 2 tiles from it reached the far side of the south
            -- wall - "got in with no unlock counted" came 8.7 s in, with no lock picked and no climb, 2026-09-28)
            if not P.inHouse(ctx, uid) then return nil end
            local d = W.delta(ctx, "paths:protection", J.BaseProtection.metrics, "residentUnlocks")
            if d >= 1 then return "PASS", string.format("%s let themselves in through a locked door of their own base in %d s (residentUnlocks +%d)", Mv.name(uid), math.floor(elapsed / 1000), d) end
            return "WARN", Mv.name(uid) .. " got in with no unlock counted" .. (#s.gaps > 0 and (" (windows that wouldn't lock: " .. table.concat(s.gaps, ", ") .. ")") or " (a way in that wasn't locked?)")
        end }

    -- PF-5b: the door they unlocked locks again once it's shut.
    steps[#steps + 1] = { id = "relocked", needs = "residents", timeoutMs = 60000, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).relock == nil then return "no resident unlock to follow (see locked own door)" end end,
        start = function(ctx)
            local door = S(ctx).relock.door
            local _, open = J.call(door, "IsOpen")
            if open == true then
                J.call(door, "ToggleDoorSilent")
                local _, sq = J.call(door, "getSquare")
                J.call(sq, "setSquareChanged")
            end
        end,
        check = function(ctx)
            local _, locked = J.call(S(ctx).relock.door, "isLocked")
            if locked == true then return "PASS", "shut again, it locked itself (base protection's relock)" end
        end,
        onTimeout = function() return "the door they unlocked is shut but still unlocked after 60 s" end }

    steps[#steps + 1] = { id = "doors back", start = function(ctx)
        local n, failed = P.restoreOpenings(ctx)
        return P.restoredLine(n, failed, " for the next walks")
    end }

    -- M2's regression: from inside, a yard spot nearer through a window of their own than through any door. Their own
    -- windows are refused (Protection), so they must go round by a door; in the 2026-09-28 run the walker stood at the
    -- bedroom's east window instead, A-Life planning the same way again.
    steps[#steps + 1] = Mv.walkStep{ id = "yard post (window side)", timeoutMs = 60000,
        skipIf = function(ctx) if not P.inHouse(ctx, S(ctx).B) then return Mv.name(S(ctx).B) .. " isn't inside the house (the case is getting out)" end end,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid)
            local spot, win = P.windowYardSpot(ctx, uid)
            if spot == nil then return nil, win end
            s.yardWindow = win
            return Mv.postFor(ctx, uid, spot)
        end,
        judge = function(ctx, s, uid, spot, elapsed)
            if P.inHouse(ctx, uid) then return nil end
            return "PASS", string.format("%s went round by a door to %s (their own window %s was nearer) in %d s", Mv.name(uid), Mv.xyz(spot),
                s.yardWindow and Mv.xyz(s.yardWindow) or "?", math.floor(elapsed / 1000))
        end }

    -- PF-8: a post on a counter or fridge (addPost doesn't check): they hold on the nearest open tile.
    steps[#steps + 1] = Mv.walkStep{ id = "blocked post tile", timeoutMs = 60000, timeoutStatus = "WARN", tol = 1.5,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid)
            local M = R().mover
            for _, b in ipairs(P.layout(ctx).blocked or {}) do
                if b.z == 0 and Mv.clearOfPosts(ctx, b) then
                    local base = J.BaseAreas.baseAt(b.x, b.y, 0)
                    local open = base and base.id == ctx.base.id and M.openSpot({ x = b.x + 0.5, y = b.y + 0.5, z = 0 }, uid, J.nowMs()) or nil
                    if open and (math.floor(open.x) ~= b.x or math.floor(open.y) ~= b.y) then
                        -- (no snapshot of the mover here: it re-took "paths:mover", the detours verdict's, and cut it short,
                        -- 2026-09-28; its line gives the walker's own counts)
                        local post, why = Mv.postFor(ctx, uid, b)
                        if post == nil then return nil, why end
                        s.blocked = b
                        s.blockedRoom = Mv.roomIdAt(math.floor(open.x), math.floor(open.y), 0)
                        return { x = math.floor(open.x), y = math.floor(open.y), z = 0 }
                    end
                end
            end
            return nil, "no furniture tile in the house with open floor next to it"
        end,
        judge = function(ctx, s, uid, spot, elapsed)
            -- (only in the open tile's room: 1.5 tiles in a straight line reached through a wall, 2026-09-28)
            if s.blockedRoom ~= nil and not P.inRoom(uid, s.blockedRoom) then return nil end
            local drift = Mv.drift(s, uid, Mv.stillMs, elapsed)
            if drift == nil or drift >= Mv.stillTiles then return nil end
            return "PASS", string.format("post on %s: %s holds on %s instead%s", Mv.xyz(s.blocked), Mv.name(uid), Mv.xyz(spot), Mv.ownText(s.walk and s.walk.own))
        end }

    -- PF-9: a post in a closet whose only door is boarded up: A-Life can't get there; the spot is set aside for them.
    -- (You stand within 10 tiles so the out-of-sight snap can't hide it.)
    steps[#steps + 1] = { id = "unreachable post", needs = "residents", timeoutMs = 180000, timeoutStatus = "WARN",
        skipIf = function(ctx) if #(P.layout(ctx).closets or {}) == 0 then return "no closet (a small room with one door and no window) in the house" end end,
        start = function(ctx)
            local s, L = S(ctx), P.layout(ctx)
            local closet
            for _, c in ipairs(L.closets) do if c.door and c.inside and (closet == nil or c.z < closet.z) then closet = c end end
            if closet == nil then return "SKIP", "no closet with a door" end
            W.snapshotOpenings(ctx, { closet.door })
            W.setDoor(closet.door, { open = false })
            local ok, why = W.barricade(closet.door, P.closetPlanks)
            if not ok then return "SKIP", "couldn't board up the closet door: " .. tostring(why) end
            s.closet, s.planks0 = closet, (W.readOpening(closet.door) or {}).planks or P.closetPlanks
            local best, bestD
            for _, t in ipairs(L.open[closet.z] or {}) do
                local d = W.dist(t.x, t.y, closet.inside.x, closet.inside.y)
                if t.room ~= closet.roomId and d <= 8 and (bestD == nil or d < bestD) then best, bestD = t, d end
            end
            if best then W.teleport(ctx.player, best.x, best.y, 0) if closet.z > 0 then W.climb(ctx.player, best.x, best.y, closet.z) end end
            local post, whyP = Mv.postFor(ctx, s.B, closet.inside)
            if post == nil then return "SKIP", whyP end
            s.closetPost, s.wallHold = post, nil
            s.closetBefore = P.asideOf(s.B)
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local st = W.readOpening(s.closet.door)
            if st == nil and W.square(s.closet.door.x, s.closet.door.y, s.closet.door.z) ~= nil then
                return "FAIL", "the closet door is gone: a resident broke into their own base"
            end
            if st and (st.planks or 0) < s.planks0 then return "FAIL", "the closet door lost boards (" .. s.planks0 .. " -> " .. tostring(st.planks) .. ")" end
            local key = P.closetAside(s)
            if key then
                local x, y = W.pos(s.B)
                s.closetSetAside = true
                return "PASS", string.format("%s set the closet post aside as unreachable (%s); waits at %s, %.1f tiles from it; door and boards intact",
                    Mv.name(s.B), key, x and Mv.xyz({ x = x, y = y }) or "?", x and W.dist(x, y, s.closetPost.x + 0.5, s.closetPost.y + 0.5) or -1)
            end
            P.noteWallHold(s, elapsed)
        end,
        onTimeout = function(ctx) return P.closetTimeout(S(ctx)) end }

    -- B7: now step back 13+ tiles from them and the closet: stuck and unseen, the server snaps them to their post
    -- (R.snap), and they should stay there. Only once the closet post was set aside (unreachable post PASSed): otherwise
    -- they aren't stuck at it, and the snap has nothing to show (it WARNed after a fight elsewhere).
    steps[#steps + 1] = { id = "snap", needs = "residents", timeoutStatus = "WARN", timeoutMs = 600000,   -- (backstop: timed by the clock)
        skipIf = function(ctx)
            local s = S(ctx)
            if s.closetPost == nil then return "no closet post (see unreachable post)" end
            if not s.closetSetAside then return "unreachable post didn't pass (the closet post was never set aside): nothing to snap" end
        end,
        start = function(ctx)
            local s = S(ctx)
            local x, y = W.pos(s.B)
            local spot = P.standClear(ctx, { { x = x or s.closetPost.x, y = y or s.closetPost.y }, s.closetPost }, 13)
            if spot == nil then return "SKIP", "nowhere in the yard 13+ tiles from them and the closet" end
            s.snaps0, s.snappedAt = R().server.snapped or 0, nil
            s.limitMs = math.max(90000, F.gm(12))
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local x, y = W.pos(s.B)
            if s.snappedAt == nil then
                if (R().server.snapped or 0) > s.snaps0 and x then s.snappedAt, s.snapX, s.snapY = elapsed, x, y end
                if s.snappedAt == nil and elapsed > s.limitMs then
                    return "WARN", "no snap in " .. math.floor(s.limitMs / 1000) .. " s (a snap needs 5 stuck minutes, 2+ tiles from the spot, nobody within 12): " .. W.explain(s.B)
                end
                return nil
            end
            if x and W.dist(x, y, s.snapX, s.snapY) > 1.5 then
                return "WARN", string.format("snapped to %s, then moved %.1f tiles (the snap didn't hold: R.snap sets the last position too since 0.4.1)",
                    Mv.xyz({ x = s.snapX, y = s.snapY }), W.dist(x, y, s.snapX, s.snapY))
            end
            if elapsed - s.snappedAt >= P.snapWatchMs then
                return "PASS", string.format("stuck and unseen, %s was snapped to %s and stayed there %d s", Mv.name(s.B), Mv.xyz({ x = s.snapX, y = s.snapY }), P.snapWatchMs / 1000)
            end
            return nil
        end,
        onTimeout = function(ctx) return "no snap: " .. W.explain(S(ctx).B) end }

    steps[#steps + 1] = { id = "closet open again", start = function(ctx)
        local n, failed = P.restoreOpenings(ctx)
        local s = S(ctx)
        if s.B and P.groundPost(ctx) then Mv.postFor(ctx, s.B, P.groundPost(ctx)) end
        return P.restoredLine(n, failed, "; the walker is sent to post 2")
    end }

    -- B6: a post behind a fence or tree line in the yard (a real stall: the straight way is blocked).
    steps[#steps + 1] = Mv.walkStep{ id = "behind a fence", timeoutMs = 90000, timeoutStatus = "WARN",
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid)
            local spot = P.fenceSpot(ctx)
            if spot == nil then return nil, "no yard tile behind a fence, tree or hedge" end
            Mv.standAt(ctx, "W", 3)
            return Mv.postFor(ctx, uid, spot)
        end,
        judge = function(ctx, s, uid, spot, elapsed) return P.fenceJudge(ctx, uid, spot, elapsed, s.walk and s.walk.own) end }

    -- PF-6: a room whose doors are boarded up: their own window is the way in. (a) closed but not locked: they may
    -- open it and climb in; (b) perma-locked: it must hold (a resident never breaks their own window).
    steps[#steps + 1] = Mv.walkStep{ id = "own window (open)", timeoutMs = 90000, timeoutStatus = "WARN", tol = 1.0,
        who = function(ctx) return S(ctx).B end,
        go = function(ctx, s, uid)
            local x, y = W.pos(uid)
            local here = x and Mv.roomIdAt(math.floor(x), math.floor(y), 0) or nil
            local room, doors, wins, tile = P.windowRoom(ctx, here)
            if room == nil then return nil, "no ground-floor room with a door, an outside window and no doorless opening to another room" end
            W.snapshotOpenings(ctx, doors)
            W.snapshotOpenings(ctx, wins)
            for _, d in ipairs(doors) do
                W.setDoor(d, { open = false })
                local ok, why = W.barricade(d, P.closetPlanks)
                if not ok then return nil, "couldn't board up " .. Mv.xyz(d) .. ": " .. tostring(why) end
            end
            for i, w in ipairs(wins) do
                local want = i == 1 and { open = false, smashed = false, locked = false, permaLocked = false } or { open = false, permaLocked = true }
                if not W.setWindow(w, want) and i == 1 then return nil, "couldn't close the window " .. Mv.xyz(w) end
            end
            s.win = { room = room, window = wins[1], doors = doors, tile = tile, before = Mv.readAll(wins), doorsBefore = Mv.readAll(doors) }
            W.snap(ctx, "paths:protection", J.BaseProtection.metrics)
            return Mv.postFor(ctx, uid, tile)
        end,
        judge = function(ctx, s, uid, spot, elapsed) return P.ownWindowJudge(ctx, s, uid, elapsed) end }

    steps[#steps + 1] = { id = "own window (locked)", needs = "residents", timeoutMs = 60000,
        skipIf = function(ctx)
            local w = S(ctx).win
            if w == nil then return "no own-window room (see own window (open))" end
            if not w.passed then return "own window (open) didn't pass: nothing shows the walker uses that window" end
        end,
        start = function(ctx)
            local s = S(ctx)
            local w = s.win
            if not W.setWindow(w.window, { open = false, permaLocked = true }) then return "SKIP", "couldn't perma-lock the window " .. Mv.xyz(w.window) end
            w.before = Mv.readAll({ w.window })
            local inside = P.inRoom(s.B, w.room.id)
            w.startedInside, w.nearest = inside, nil
            local target = inside and P.groundPost(ctx) or w.tile
            if target == nil then return "SKIP", "nowhere to send them" end
            local post, why = Mv.postFor(ctx, s.B, target)
            if post == nil then return "SKIP", why end
        end,
        check = function() return nil end,
        sample = function(ctx)
            local s = S(ctx)
            local w = s.win
            local x, y = W.pos(s.B)
            if x then
                local d = W.dist(x, y, w.window.x + 0.5, w.window.y + 0.5)
                if w.nearest == nil or d < w.nearest then w.nearest = d end
            end
        end,
        report = function(ctx) return P.ownWindowHeld(ctx, S(ctx)) end }

    steps[#steps + 1] = { id = "room open again", start = function(ctx)
        local n, failed = P.restoreOpenings(ctx)
        local s = S(ctx)
        if s.B and P.groundPost(ctx) then Mv.postFor(ctx, s.B, P.groundPost(ctx)) end
        return P.restoredLine(n, failed)
    end }

    -- PF-24: a woodcutter works by the materials store.
    steps[#steps + 1] = Mv.walkStep{ id = "worker spot", timeoutMs = 60000, tol = 2.5,
        skipIf = function(ctx)
            if type(ctx.base.materialStore) ~= "table" then return "no materials store at the test base" end
            local s = S(ctx)
            if (s.D or s.C) == nil then return "no spare resident" end
        end,
        who = function(ctx) local s = S(ctx) return s.D or s.C end,
        go = function(ctx, s, uid)
            local ok, why = R().manage.setJob(ctx.player, uid, "woodcutter")
            if not ok then return nil, "couldn't give them a job: " .. tostring(why) end
            F.undo(ctx, { kind = "job", uid = uid })
            s.worker = uid
            local spot = Mv.layoutSpot(ctx, uid)
            if spot == nil then return nil, "the layout gave the worker no spot" end
            return spot
        end,
        judge = function(ctx, s, uid, spot, elapsed)
            local st = ctx.base.materialStore
            return "PASS", string.format("%s works at %s, beside the materials store %s (%d s)", Mv.name(uid), Mv.xyz(spot), Mv.xyz(st), math.floor(elapsed / 1000))
        end,
        finally = function(ctx, s, uid) if uid then pcall(R().manage.setJob, ctx.player, uid, nil) end end }

    -- PF-23: at night the ones resting (no post) sleep beside a bed in their own room.
    steps[#steps + 1] = { id = "night beds", needs = "residents", timeoutMs = 600000, timeoutStatus = "WARN",
        start = function(ctx)
            local s = S(ctx)
            s.resting = {}
            for _, r in ipairs(F.residents(ctx)) do
                local spot, hasPost = Mv.layoutSpot(ctx, r.uid)
                if spot and hasPost == false then s.resting[#s.resting + 1] = r.uid end
            end
            if #s.resting == 0 then return "SKIP", "every resident has a post: nobody rests (more residents than posts needed)" end
            s.tod = J.timeOfDay()
            if s.tod then F.undo(ctx, { kind = "time", hours = s.tod }) end
            P.nightFlip(ctx, P.nightHour)
            s.limitMs = math.max(60000, F.gm(2) + 60000)
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            if not R().night() then return nil end
            local ok, parts = true, {}
            for _, uid in ipairs(s.resting) do
                local record = W.record(uid)
                local spot, hasPost = Mv.layoutSpot(ctx, uid)
                local room = record and R().roomOf(ctx.base, record) or nil
                local c = R().restCandidates(ctx.base, nil, room)
                local byBed = false
                for _, b in ipairs(c and c.beds or {}) do
                    if spot and b.z == math.floor(spot.z or 0) and W.dist(b.x, b.y, math.floor(spot.x), math.floor(spot.y)) <= 1.5 then byBed = true end
                end
                local there = spot and Mv.at(uid, spot, 2, true)
                if hasPost == false and not (byBed and there) then ok = false end
                -- (clock watches: the night watch is on its posts now, not in bed)
                parts[#parts + 1] = hasPost and string.format("%s on watch", Mv.name(uid))
                    or string.format("%s %s%s", Mv.name(uid), byBed and "by a bed" or "not by a bed", there and ", there" or ", not there yet")
            end
            s.parts = parts
            if ok then P.nightFlip(ctx, s.tod or P.dayHour) return "PASS", "at 22:30: " .. table.concat(parts, "; ") end
            if elapsed > s.limitMs then P.nightFlip(ctx, s.tod or P.dayHour) return "WARN", "after " .. math.floor(s.limitMs / 1000) .. " s: " .. table.concat(parts, "; ") end
            return nil
        end,
        onTimeout = function(ctx) local s = S(ctx) P.nightFlip(ctx, s.tod or P.dayHour) return table.concat(s.parts or {}, "; ") end }

    -- R5: by day, off duty, they live their own life within 8 tiles of their rest spot (same floor). Not with the day plan
    -- on: then they relax in their room instead of roaming (the daily station's "no door ping-pong" is its step).
    steps[#steps + 1] = { id = "roaming by day", needs = "residents", timeoutMs = 75000,
        start = function(ctx)
            local s = S(ctx)
            if R().dayPlanOn() then return "SKIP", "the day plan (Residents_DayPlan) is on: off duty they relax in their room, not roam (the daily station's 'no door ping-pong')" end
            s.roam = {}
            for _, r in ipairs(F.residents(ctx)) do
                local spot, hasPost = Mv.layoutSpot(ctx, r.uid)
                if spot and hasPost == false and R().mover.offDuty(r) then s.roam[r.uid] = { spot = spot, worst = 0, floors = 0 } end
            end
            if J.isEmpty(s.roam) then return "SKIP", "nobody off duty" end
        end,
        check = function() return nil end,
        sample = function(ctx) P.roamSample(ctx, S(ctx), J.nowMs()) end,
        -- (a resident with too few samples counted isn't vouched for: an alert, errand or fight all step set every one
        -- aside, and that read PASS "up to 0.0 tiles")
        report = function(ctx)
            local s = S(ctx)
            local bad, unmeasured, n, parts = 0, 0, 0, {}
            for uid, e in pairs(s.roam) do
                n = n + 1
                local few = (e.seen or 0) < P.roamMinSamples
                if e.worst > P.roamTiles or e.floors > 0 then bad = bad + 1 elseif few then unmeasured = unmeasured + 1 end
                parts[#parts + 1] = string.format("%s up to %.1f tiles%s%s%s", Mv.name(uid), e.worst, e.floors > 0 and " (another floor)" or "",
                    (e.busy or 0) > 0 and string.format(" (%d sample(s) set aside: an errand, an alert or a fight)", e.busy) or "",
                    few and string.format(" (not measured: %d sample(s) counted, under %d)", e.seen or 0, P.roamMinSamples) or "")
            end
            local text = table.concat(parts, "; ")
            if bad > 0 then return "WARN", text end
            if unmeasured > 0 and unmeasured >= n then return "SKIP", "nobody measured: " .. text end
            return unmeasured > 0 and "WARN" or "PASS", text
        end }

    -- R6: a pinned guard whose fatigue reaches 70 sits down at the post. With clock watches the pinned guard can be off
    -- watch: then whoever is on a post now.
    steps[#steps + 1] = { id = "tired guard sits", needs = "residents", timeoutMs = P.sitMs, timeoutStatus = "WARN",
        skipIf = function(ctx)
            if J.opt("Residents_Shifts", true) ~= true or J.opt("Needs_Fatigue", true) ~= true then return "Residents_Shifts or Needs_Fatigue is off" end
            if S(ctx).A == nil then return "no guard" end
        end,
        start = function(ctx)
            local s = S(ctx)
            s.tiredOne = s.A
            if R().shifts and R().shifts.on(ctx.base) then
                s.tiredOne = nil
                for _, r in ipairs(F.residents(ctx)) do
                    if s.tiredOne == nil and type(r.memory) == "table" and r.memory.jimmyTargetHold == true and R().heldPost(ctx.base, r) then s.tiredOne = r.uid end
                end
                if s.tiredOne == nil then return "SKIP", "clock watches: nobody is on a post now" end
            end
            local record = W.record(s.tiredOne)
            local needs = Mv.copy(type(record.memory.jimmyNeeds) == "table" and record.memory.jimmyNeeds or {})
            needs.fatigue = 80
            if not Mv.setField(ctx, s.tiredOne, "jimmyNeeds", needs) then return "SKIP", "couldn't make the guard tired (record busy)" end
            s.tired = true
        end,
        check = function(ctx)
            local s = S(ctx)
            local anim = ProjectALife and ProjectALife.Animations
            local shell = W.shell(s.tiredOne)
            local pose = shell and anim and type(anim.current) == "table" and anim.current[shell] or nil
            if R().mover.sitAt[s.tiredOne] ~= nil or pose == "sit_ground" then
                F.runUndo(ctx.player, function(e) return e.kind == "memoryField" and e.uid == s.tiredOne and e.station == ctx.ft.station end)
                return "PASS", Mv.name(s.tiredOne) .. " sat down at the post (fatigue 80)"
            end
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            F.runUndo(ctx.player, function(e) return e.kind == "memoryField" and e.uid == s.tiredOne and e.station == ctx.ft.station end)
            return Mv.name(s.tiredOne) .. " didn't sit in 30 s (at the post: " .. tostring(R().mover.atPost(W.record(s.tiredOne) or {}, W.shell(s.tiredOne))) .. ")"
        end }

    -- PF-21: a body by the door; an off-duty resident carries it to the dump.
    steps[#steps + 1] = { id = "body carried", needs = "residents", zombies = true, timeoutMs = P.bodyMs, timeoutStatus = "WARN",
        skipIf = function(ctx) if J.opt("Residents_ClearBodies", true) ~= true then return "Residents_ClearBodies is off" end end,
        start = function(ctx)
            local s, D = S(ctx), R().bodies
            local dump = D.dumpOf(ctx.base)
            local spot
            for _, d in ipairs(P.openings(ctx, "door", true)) do
                local out = Mv.outsideOf(d, function(x, y, z) return W.outdoor(W.square(x, y, z)) end)
                if out and dump and W.dist(out.x, out.y, dump.x, dump.y) > 4 then spot = out break end
            end
            spot = spot or F.base.yardSpot(ctx, 2)
            if spot == nil or dump == nil then return "SKIP", "no tile by the door for a body, or no dump" end
            local sq = W.square(spot.x, spot.y, 0)
            if type(createRandomDeadBody) == "function" then pcall(createRandomDeadBody, sq, 5) end
            if D.bodyOn(sq) == nil then
                for _, z in ipairs(W.zombies(spot.x, spot.y, 0, 1)) do J.call(z, "Kill", nil) end
            end
            s.body, s.dump, s.bodySince = spot, dump, J.nowMs()
            local _, list = J.call(W.square(dump.x, dump.y, dump.z or 0), "getDeadBodys")
            local _, n = J.call(list, "size")
            s.dump0 = tonumber(n) or 0
            W.snap(ctx, "paths:bodies", D.metrics)
            D.nextScan[ctx.base.id] = 0
        end,
        check = function(ctx, elapsed)
            local s, D = S(ctx), R().bodies
            if elapsed > 15000 and not s.seen and D.bodyOn(W.square(s.body.x, s.body.y, 0)) == nil and D.jobs[ctx.base.id] == nil
                    and W.delta(ctx, "paths:bodies", D.metrics, "moved") == 0 then
                return "SKIP", "no body appeared by the door (createRandomDeadBody and a killed zombie both failed)"
            end
            if D.jobs[ctx.base.id] then s.seen = true s.worker = D.jobs[ctx.base.id].uid end
            local _, list = J.call(W.square(s.dump.x, s.dump.y, s.dump.z or 0), "getDeadBodys")
            local _, n = J.call(list, "size")
            if W.delta(ctx, "paths:bodies", D.metrics, "moved") >= 1 and (tonumber(n) or 0) > s.dump0 then
                return "PASS", string.format("%s carried the body from %s to the dump %s in %d s", s.worker and Mv.name(s.worker) or "a resident",
                    Mv.xyz(s.body), Mv.xyz(s.dump), math.floor(elapsed / 1000))
            end
        end,
        onTimeout = function(ctx) return P.bodyOver(ctx, S(ctx)) end }

    -- PF-22: a zombie in the yard: residents respond and kill it. Judged by who killed it (P.fate): the zombie dead was
    -- enough before, whoever killed it.
    steps[#steps + 1] = { id = "sweep", needs = "residents", zombies = true, timeoutMs = P.sweepMs + 10000,
        skipIf = function(ctx) if ctx.ft.noZombies then return "no zombies can be made in this world" end end,
        start = function(ctx)
            local s = S(ctx)
            local spot = F.base.yardSpot(ctx, 6) or F.base.yardSpot(ctx, 4)
            if spot == nil then return "SKIP", "no yard tile for the zombie" end
            local list = W.testZombies(ctx, spot.x, spot.y, 0, 1)
            if #list == 0 then return "SKIP", "the zombie didn't spawn" end
            s.zombie, s.zspot, s.alert = list[1], spot, false
            s.sweepKill = P.watchKill(ctx, list[1])
            W.snap(ctx, "paths:sweep", R().sweep.metrics)
        end,
        check = function(ctx, elapsed) return P.sweepCheck(ctx, S(ctx), elapsed) end,
        onTimeout = function(ctx) P.unwatch(S(ctx).sweepKill) return "sweep timed out" end }

    -- A zombie upstairs in the quarters: they go up after it (before 0.4.1 the sweep aimed at the ground floor).
    steps[#steps + 1] = { id = "sweep upstairs", needs = "residents", zombies = true, timeoutMs = 90000, timeoutStatus = "WARN",
        skipIf = function(ctx) if ctx.ft.noZombies then return "no zombies can be made in this world" end end,
        start = function(ctx)
            local s, L = S(ctx), P.layout(ctx)
            local tile
            for _, area in ipairs(ctx.rooms or {}) do
                local z = math.floor(tonumber(area.z) or 0)
                if z >= 1 then
                    for _, t in ipairs(L.open and L.open[z] or {}) do if t.room == area.roomId then tile = t break end end
                end
                if tile then break end
            end
            if tile == nil then return "SKIP", "no quarters room upstairs" end
            local list = W.testZombies(ctx, tile.x, tile.y, tile.z, 1)
            if #list == 0 then return "SKIP", "the zombie didn't spawn upstairs" end
            s.upZombie, s.upTile = list[1], tile
            s.upKill = P.watchKill(ctx, list[1])
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local fate, who = P.fate(s.upKill)
            if fate == nil then return nil end
            P.unwatch(s.upKill)
            if fate == "killed" then return "PASS", string.format("the zombie upstairs at %s was killed by %s in %d s", Mv.xyz(s.upTile), P.whoText(who), math.floor(elapsed / 1000)) end
            if fate == "other" then return "FAIL", "the zombie upstairs was killed, but not by a resident: by " .. P.whoText(who) end
            return "FAIL", "the zombie upstairs was removed, not killed (gone from the world with no death seen)"
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            P.unwatch(s.upKill)
            J.call(s.upZombie, "removeFromWorld") J.call(s.upZombie, "removeFromSquare")
            return "the zombie upstairs was still alive after 90 s (removed); the sweep should send them up after it (0.4.1)"
        end }

    -- A zombie on you, just outside the house (god mode keeps you alive), with the residents at rest (the sweeps' alert
    -- over first): a resident must kill it within 60 s (P.fate: in the 2026-09-28 20:00 run it passed on the zombie
    -- being dead, whoever killed it). In the 14:16 run nobody killed the zombie on you for about two minutes, and two
    -- residents died meanwhile.
    steps[#steps + 1] = { id = "zombie on you", needs = "residents", zombies = true, timeoutMs = P.onYouSettleMs + P.onYouMs + 10000,
        skipIf = function(ctx) if ctx.ft.noZombies then return "no zombies can be made in this world" end end,
        start = function(ctx)
            S(ctx).onYou = { phase = "settle" }
            local cx, cy = F.Sites.centre(ctx.rect)
            W.clearZombies(cx, cy, F.keepClearRadius)
        end,
        check = function(ctx, elapsed) return P.onYouCheck(ctx, S(ctx).onYou, elapsed) end,
        onTimeout = function(ctx) return P.onYouOver(ctx, S(ctx).onYou) end }

    -- The same with you at the grounds' edge, 12+ tiles (the Sweep's nearTiles) from every resident: a resident must still
    -- kill it; PASS only once the Sweep sent someone after it ("on one of the base's people"), else WARN (residents can
    -- spot it themselves 16-21 tiles off: A-Life's own pick, and the Sweep untested). The survive fixes' case.
    steps[#steps + 1] = { id = "zombie on you at the fence", needs = "residents", zombies = true, timeoutMs = P.onYouSettleMs + P.onYouMs + 10000,
        skipIf = function(ctx) if ctx.ft.noZombies then return "no zombies can be made in this world" end end,
        start = function(ctx)
            S(ctx).onYouFar = { phase = "settle", far = true }
            local cx, cy = F.Sites.centre(ctx.rect)
            W.clearZombies(cx, cy, F.keepClearRadius)
        end,
        check = function(ctx, elapsed) return P.onYouCheck(ctx, S(ctx).onYouFar, elapsed) end,
        onTimeout = function(ctx) return P.onYouOver(ctx, S(ctx).onYouFar) end }

    -- C10: the alert is over before anything else runs (a routine run now refuses during one).
    steps[#steps + 1] = { id = "sweep over", needs = "residents", timeoutStatus = "WARN",
        timeoutMs = 90000,   -- (the alert ends a minute after the last zombie: Sweep clearMs)
        start = function(ctx)
            local cx, cy = F.Sites.centre(ctx.rect)
            local g = Mv.grounds(ctx)
            W.clearZombies(cx, cy, math.max(g.x2 - g.x1, g.y2 - g.y1) / 2 + 6)
            if R().sweep.alerts[ctx.base.id] == nil then return "PASS", "no zombie alert at the base" end
        end,
        check = function(ctx) if R().sweep.alerts[ctx.base.id] == nil then return "PASS", "the zombie alert is over" end end,
        onTimeout = function() return "the base's zombie alert is still on after 60 s" end }

    -- PF-10, PF-11, PF-41: what the mover and the move watch counted over the whole station.
    -- Episodes waiting to get in or out at a closed door (MoveWatch atDoor) and the walker's own in walks held up on purpose
    -- (locked own door: s.movesAside) aren't detour trouble and don't count (one of the two episodes that made it WARN was that wait).
    steps[#steps + 1] = { id = "detours", needs = "residents", start = function(ctx) return P.detoursJudge(Mv.movesDelta(ctx, "paths"), Mv.asideCounts(S(ctx).movesAside)) end }
    return steps
end

-- aside: the walker's own episodes in walks held up on purpose, with their recoveries (Mv.asideCounts), as both are in d.
function P.detoursJudge(d, aside)
    aside = type(aside) == "table" and aside or {}
    local stuck = d.stuck - (d.atDoor or 0) - (aside.stuck or 0)
    local recovered = d.recovered - (d.recoveredAtDoor or 0) - (aside.recovered or 0)
    local detail = string.format("detours %d, spots moved off furniture %d, set aside %d, leader holds released %d, stuck episodes %d (recovered %d), stuck lines said %d",
        d.detours, d.moved, d.unreachable, d.leaderReleased, stuck, recovered, d.said)
    if (d.atDoor or 0) > 0 then detail = detail .. string.format("; %d more waiting at a closed door to get in or out (not counted)", d.atDoor) end
    if (aside.stuck or 0) > 0 then detail = detail .. string.format("; %d more of the walker's own while the doors were locked on purpose (locked own door, not counted)", aside.stuck) end
    if stuck > 0 and recovered <= 0 then return "WARN", detail .. " - stuck with no recovery (see 'move watch:' lines)" end
    return "PASS", detail
end

-- Body carried, timed out: the job still under way, or why it stopped (Bodies keeps the last stop's reason per base,
-- D.lastStop: "took too long getting there, at 10817,9442 ..." in the 2026-09-28 run, where the line said only "a job
-- started, then stopped"), or nobody sent.
function P.bodyOver(ctx, s)
    local D = R().bodies
    local job = D.jobs[ctx.base.id]
    local why
    if job then
        why = "job: " .. tostring(job.uid) .. (job.item and ", carrying" or ", going for it") .. "; " .. W.explain(job.uid)
    elseif s.seen then
        local stop = type(D.lastStop) == "table" and D.lastStop[ctx.base.id] or nil
        if type(stop) == "table" and (tonumber(stop.atMs) or 0) >= (s.bodySince or 0) then
            why = "a job started, then stopped: " .. tostring(stop.why) .. (stop.uid and (" (" .. Mv.name(stop.uid) .. ")") or "")
        else
            why = "a job started, then stopped (no reason kept)"
        end
    else
        why = "nobody was sent: is anyone off duty?"
    end
    return "the body wasn't carried to the dump in " .. P.bodyMs / 1000 .. " s (" .. why .. ")"
end

-- ---------------------------------------------------------------- who killed a test zombie
P.engageMs = 3000   -- a kill with no attacker (A-Life's Kill(nil)) goes to a resident engaged with the zombie this near the death

-- A test zombie a step judges by who killed it (one at a time: P.watch). The game reuses zombie objects and resetForReuse
-- never clears attackedBy (the zombie on you came back as the sweep's obj:12, still carrying its attacker, 2026-09-28):
-- cleared here. The death is caught by Events.OnZombieDead while this is the step's zombie (P.onZombieDead: at that
-- moment getAttackedBy is this life's killer, set by Kill), or by the poll (P.fate) if the event never came.
function P.watchKill(ctx, zombie, now)
    J.call(zombie, "setAttackedBy", nil)
    local residents = {}
    for _, r in ipairs(F.residents(ctx)) do residents[r.uid] = true end
    P.watch = { zombie = zombie, spawnMs = now or J.nowMs(), residents = residents, player = ctx.player, baseId = ctx.base and ctx.base.id,
        engaged = {}, swept = {} }
    return P.watch
end

function P.unwatch(e) if e ~= nil and P.watch == e then P.watch = nil end end

-- Who a zombie's killer is: { player = true } (you), { uid } (an A-Life NPC's shell), { other = true }, or nil (none).
function P.attackerOf(zombie, player)
    local _, a = J.call(zombie, "getAttackedBy")
    if a == nil then return nil end
    if player ~= nil and a == player then return { player = true } end
    local _, data = J.call(a, "getModData")
    if type(data) == "table" and data.ProjectALifeUID ~= nil then return { uid = tostring(data.ProjectALifeUID) } end
    if J.isa(a, "IsoPlayer") then return { player = true } end
    return { other = true }
end

-- The residents engaged with the watched zombie this life (A-Life's Perception.engagements: target and atMs, refreshed on
-- every pick): e.engaged[uid] = the latest atMs seen.
function P.noteEngaged(e)
    local perception = ProjectALife and ProjectALife.Perception
    local list = perception and type(perception.engagements) == "table" and perception.engagements or nil
    if list == nil then return end
    for uid in pairs(e.residents) do
        local g = list[uid]
        local at = type(g) == "table" and tonumber(g.atMs) or nil
        if at and g.target == e.zombie and at >= e.spawnMs and at > (e.engaged[uid] or -1) then e.engaged[uid] = at end
    end
end

-- The residents the Sweep sent after the watched zombie (its per-base assignments: uid -> zombie object).
function P.noteSwept(e)
    local sweep = R() and R().sweep
    local st = sweep and type(sweep.bases) == "table" and e.baseId and sweep.bases[e.baseId] or nil
    for uid, key in pairs(type(st) == "table" and type(st.assign) == "table" and st.assign or {}) do
        if key == e.zombie then e.swept[uid] = true end
    end
end

function P.onZombieDead(zombie)
    local e = P.watch
    if e == nil or zombie == nil or e.death ~= nil or zombie ~= e.zombie then return end
    P.noteEngaged(e)
    P.noteSwept(e)
    e.death = { atMs = J.nowMs(), attacker = P.attackerOf(zombie, e.player), engaged = e.engaged }
end

if not P.deadHooked and Events ~= nil and Events.OnZombieDead ~= nil then
    P.deadHooked = true
    Events.OnZombieDead.Add(function(zombie) pcall(P.onZombieDead, zombie) end)
end

-- Did a resident kill it (pure)? death = { atMs, attacker = { uid } | { player = true } | { other = true } | nil,
-- engaged = { [uid] = atMs } }, residents = { [uid] = true }. A resident's hit (A-Life kills with Kill(shell)), or with
-- no attacker (its Kill(nil)) a resident engaged with it this life (atMs >= spawnMs) within P.engageMs of the death.
-- Returns true, uid, "hit" | "engaged"; or false, who ("you", an NPC's uid, "unknown").
function P.killJudge(death, residents, spawnMs)
    local a = type(death) == "table" and death.attacker or nil
    residents = residents or {}
    if a and a.uid and residents[a.uid] then return true, a.uid, "hit" end
    if a == nil then
        local best, bestAt
        for uid, at in pairs(type(death) == "table" and death.engaged or {}) do
            if residents[uid] and at >= (spawnMs or 0) and math.abs((death.atMs or 0) - at) <= P.engageMs
                    and (bestAt == nil or at > bestAt or (at == bestAt and tostring(uid) < tostring(best))) then best, bestAt = uid, at end
        end
        if best then return true, best, "engaged" end
        return false, "unknown"
    end
    if a.player then return false, "you" end
    if a.uid then return false, a.uid end
    return false, "unknown"
end

-- The watched zombie now: "killed" (by a resident: uid, how), "other" (killed, not by a resident: who), "removed" (out of
-- the world with no death seen: never a PASS), or nil (alive). A dead zombie leaves the world too, so the death is looked
-- for first.
function P.fate(e, now)
    if type(e) ~= "table" then return nil end
    now = now or J.nowMs()
    if e.death == nil then
        P.noteEngaged(e)
        P.noteSwept(e)
        local _, dead = J.call(e.zombie, "isDead")
        if dead == true then e.death = { atMs = now, attacker = P.attackerOf(e.zombie, e.player), engaged = e.engaged, polled = true } end
    end
    if e.death then
        local ok, who, how = P.killJudge(e.death, e.residents, e.spawnMs)
        return ok and "killed" or "other", who, how
    end
    local okW, here = J.call(e.zombie, "isExistInTheWorld")
    if okW and here == false then return "removed" end
    return nil
end

function P.whoText(who)
    if who == nil or who == "unknown" then return "unknown" end
    if who == "you" then return "you" end
    return Mv.name(who)
end

-- The residents the Sweep sent after it, by name ("" when none).
function P.sweptText(e)
    local names = {}
    for uid in pairs(type(e) == "table" and e.swept or {}) do names[#names + 1] = Mv.name(uid) end
    table.sort(names)
    return table.concat(names, ", ")
end

-- Sweep: PASS once a resident killed it after the alert with a responder sent; killed by anyone else, or removed: FAIL;
-- killed by a resident with no alert or nobody sent: WARN (A-Life's own pick before the Sweep's first look: the Sweep
-- untested; it can't come any more, the Sweep counts live zombies only) - but with no alert only while the Sweep can't
-- have looked yet: it raises its alert on its first look at a zombie in the grounds, and looks every game minute, so a kill
-- later than a game minute (and P.sweepLookSlackMs) after the spawn with no alert is the Sweep never noticing it, a FAIL
-- (main FAILed that at 120 s; review 2026-09-28: a Sweep that never looked gave only WARNs).
P.sweepLookSlackMs = 2000
function P.sweepCheck(ctx, s, elapsed)
    if R().sweep.alerts[ctx.base.id] then s.alert = true end
    local fate, who = P.fate(s.sweepKill)
    local responders = W.delta(ctx, "paths:sweep", R().sweep.metrics, "responders")
    if fate ~= nil then P.unwatch(s.sweepKill) end
    if fate == "other" then return "FAIL", string.format("the zombie in the yard was killed, but not by a resident: by %s (alert %s, %d responder(s))", P.whoText(who), tostring(s.alert), responders) end
    if fate == "removed" then return "FAIL", "the zombie in the yard was removed, not killed (gone from the world with no death seen)" end
    if fate == "killed" then
        if s.alert and responders >= 1 then
            return "PASS", string.format("zombie at %s noticed, %d resident(s) sent, killed by %s in %d s", Mv.xyz(s.zspot), responders, P.whoText(who), math.floor(elapsed / 1000))
        end
        local e = s.sweepKill
        local lived = type(e) == "table" and e.death and e.spawnMs and (e.death.atMs - e.spawnMs) or elapsed
        local minute = tonumber(ctx.ft.minuteMs) or F.minuteMs or W.minuteMs()
        if not s.alert and lived > minute + P.sweepLookSlackMs then
            return "FAIL", string.format("the zombie in the yard was never noticed: killed by %s %d s after it came, with no sweep alert (the Sweep looks every game minute, %.1f s here)",
                P.whoText(who), math.floor(lived / 1000), minute / 1000)
        end
        return "WARN", string.format("killed by %s in %d s, but %s: A-Life's own pick before the Sweep's first look (the Sweep untested)", P.whoText(who),
            math.floor(elapsed / 1000), s.alert and "nobody was sent" or "no sweep alert was raised")
    end
    if elapsed > P.sweepMs then
        P.unwatch(s.sweepKill)
        J.call(s.zombie, "removeFromWorld") J.call(s.zombie, "removeFromSquare")
        if not s.alert then return "FAIL", "the zombie in the yard was never noticed (no sweep alert in " .. P.sweepMs / 1000 .. " s)" end
        return "WARN", string.format("alert raised, %d responder(s), zombie still alive after %d s (removed)", responders, P.sweepMs / 1000)
    end
    return nil
end

-- ---------------------------------------------------------------- zombie on you
P.onYouGap = 3             -- you stand this far outside the house (in the grounds)
P.onYouMs = 60000          -- the zombie on you must be dead within this
P.onYouSettleMs = 90000    -- first, up to this long for the base's zombie alert to end (the residents at rest)
P.onYouNearest = 2         -- the residents a FAIL explains (the nearest to you)
P.farTiles = 12            -- at the fence: you at least this far from every resident (the Sweep's nearTiles when it has one)

-- Where you stand: a yard tile P.onYouGap outside the house, west first (then east, south, north).
function P.onYouSpot(ctx)
    for _, side in ipairs({ "W", "E", "S", "N" }) do
        local x, y = Mv.sidePoint(ctx.rect, side, P.onYouGap)
        local spot = Mv.yardTileNear(ctx, x, y, 2)
        if spot then return spot, side end
    end
    return nil
end

-- At the fence: a yard tile a tile in from the grounds' edge (corners, then sides' middles) farthest from every resident
-- on record, at least P.farTiles (or the Sweep's nearTiles) from each. spot, side, distance; or nil, why.
function P.farSpot(ctx)
    local g = Mv.grounds(ctx)
    local cx, cy = F.Sites.centre(g)
    local far = (R().sweep and tonumber(R().sweep.nearTiles)) or P.farTiles
    local where = {}
    for _, r in ipairs(F.residents(ctx)) do
        local x, y = W.pos(r.uid)
        if x then where[#where + 1] = { x = x, y = y } end
    end
    local list = { { g.x1 + 1, g.y1 + 1, "NW" }, { g.x2 - 1, g.y1 + 1, "NE" }, { g.x1 + 1, g.y2 - 1, "SW" }, { g.x2 - 1, g.y2 - 1, "SE" },
        { g.x1 + 1, cy, "W" }, { g.x2 - 1, cy, "E" }, { cx, g.y1 + 1, "N" }, { cx, g.y2 - 1, "S" } }
    local best, bestSide, bestD
    for _, c in ipairs(list) do
        local spot = Mv.yardTileNear(ctx, c[1], c[2], 2)
        if spot then
            local d = math.huge
            for _, p in ipairs(where) do d = math.min(d, W.dist(spot.x + 0.5, spot.y + 0.5, p.x, p.y)) end
            if d >= far and (bestD == nil or d > bestD) then best, bestSide, bestD = spot, c[3], d end
        end
    end
    if best == nil then return nil, "no yard tile at the grounds' edge " .. far .. "+ tiles from every resident" end
    return best, bestSide, bestD
end

-- o: the step's state ({ phase, far }). Settle (the alert over), then you on the spot with one zombie on you, watched.
function P.onYouCheck(ctx, o, elapsed)
    if o.phase == "settle" then
        local alert = R().sweep.alerts[ctx.base.id] ~= nil
        if alert and elapsed < P.onYouSettleMs then return nil end
        local spot, side, gap
        if o.far then
            spot, side, gap = P.farSpot(ctx)
            if spot == nil then return "SKIP", side end
        else
            spot, side = P.onYouSpot(ctx)
            if spot == nil then return "SKIP", "no yard tile " .. P.onYouGap .. " tiles outside the house to stand on" end
        end
        W.teleport(ctx.player, spot.x, spot.y, 0)
        local list = W.testZombies(ctx, spot.x, spot.y, 0, 1)
        if #list == 0 then return "SKIP", "the zombie didn't spawn" end
        J.call(list[1], "pathToCharacter", ctx.player)
        o.phase, o.at, o.zombie, o.spot, o.side, o.alertOn, o.gap = "zombie", elapsed, list[1], spot, side, alert, gap
        o.kill = P.watchKill(ctx, list[1])
        W.snap(ctx, o.far and "paths:onyoufar" or "paths:onyou", R().sweep.metrics)
        return nil
    end
    local fate, who, how = P.fate(o.kill)
    local where = string.format("the zombie on you at %s (%s)", Mv.xyz(o.spot), o.far and string.format("the grounds' %s edge, %.0f+ tiles from every resident", tostring(o.side), o.gap or P.farTiles)
        or (tostring(o.side) .. " of the house"))
    if fate ~= nil then P.unwatch(o.kill) end
    if fate == "other" then return "FAIL", where .. " was killed, but not by a resident: by " .. P.whoText(who) end
    if fate == "removed" then return "FAIL", where .. " was removed, not killed (gone from the world with no death seen)" end
    if fate == "killed" then
        local swept = P.sweptText(o.kill)
        local detail = string.format("%s was killed by %s in %d s%s; %s; responders sent +%d%s", where, P.whoText(who), math.floor((elapsed - o.at) / 1000),
            how == "engaged" and " (no attacker on the kill: the resident engaged with it)" or "",
            swept ~= "" and ("the Sweep sent " .. swept) or "A-Life's own pick, before the Sweep sent anyone",
            W.delta(ctx, o.far and "paths:onyoufar" or "paths:onyou", R().sweep.metrics, "responders"), o.alertOn and " (the sweeps' alert was still on when it came)" or "")
        if o.far and swept == "" then return "WARN", detail .. ": killed by A-Life's own pick; the Sweep untested" end
        return "PASS", detail
    end
    if elapsed - o.at >= P.onYouMs then return "FAIL", P.onYouOver(ctx, o) end
    return nil
end

-- The zombie on you still alive: it goes, and the nearest residents say what they were doing.
function P.onYouOver(ctx, o)
    o = o or {}
    if o.zombie == nil then return "the base's zombie alert never ended (the residents weren't at rest)" end
    P.unwatch(o.kill)
    J.call(o.zombie, "removeFromWorld")
    J.call(o.zombie, "removeFromSquare")
    local near = {}
    for _, r in ipairs(F.residents(ctx)) do
        local x, y = W.pos(r.uid)
        if x then near[#near + 1] = { uid = r.uid, d = W.dist(x, y, o.spot.x + 0.5, o.spot.y + 0.5), i = #near + 1 } end
    end
    table.sort(near, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.i < b.i end)
    local parts = {}
    for i = 1, math.min(P.onYouNearest, #near) do
        parts[#parts + 1] = string.format("%s (%.1f tiles): %s", Mv.name(near[i].uid), near[i].d, W.explain(near[i].uid))
    end
    local swept = P.sweptText(o.kill)
    return string.format("the zombie on you at %s (%s) was still alive after %d s (removed; responders sent +%d%s); nearest: %s", Mv.xyz(o.spot),
        o.far and ("the grounds' " .. tostring(o.side) .. " edge") or (tostring(o.side) .. " of the house"), P.onYouMs / 1000,
        W.delta(ctx, o.far and "paths:onyoufar" or "paths:onyou", R().sweep.metrics, "responders"), swept ~= "" and ("; the Sweep sent " .. swept) or "",
        #parts > 0 and table.concat(parts, " | ") or "no resident on record")
end

-- Roaming by day: is this resident busy with something other than living their own life (an errand: a body, a weapon to
-- fetch, a mission; an alert, theirs or the base's; a fight)? Those took them past 8 tiles in the 2026-09-28 run.
function P.roamBusy(ctx, record)
    local Rs = R()
    local m = type(record.memory) == "table" and record.memory or {}
    if m.jimmyAlert ~= nil or m.jimmyJob ~= nil or m.jimmyMission ~= nil then return true end
    if Rs.sweep and type(Rs.sweep.alerts) == "table" and ctx.base and Rs.sweep.alerts[ctx.base.id] ~= nil then return true end
    if type(Rs.onErrand) == "function" and ctx.base then
        local ok, busy = pcall(Rs.onErrand, record, ctx.base.id)
        if ok and busy then return true end
    end
    local st = W.stateOf(record.uid)
    if type(st) == "table" and st.kind == "combat" then return true end
    if type(Rs.fighting) == "function" then
        local ok, fighting = pcall(Rs.fighting, record)
        if ok and fighting == true then return true end
    end
    return false
end

-- One roaming sample (after the walk back from the bed spot, P.roamGraceMs): the farthest each is from their rest spot
-- and on which floor, leaving out a busy resident (P.roamBusy) and, after that, the same grace to walk back.
function P.roamSample(ctx, s, now)
    if now - (ctx.stepBegan or 0) < P.roamGraceMs then return end
    for uid, e in pairs(s.roam or {}) do
        local record = W.record(uid)
        if record ~= nil and P.roamBusy(ctx, record) then
            e.busy, e.quietUntil = (e.busy or 0) + 1, now + P.roamGraceMs
        elseif record ~= nil and now >= (e.quietUntil or 0) then
            local spot = Mv.layoutSpot(ctx, uid) or e.spot
            local x, y, z = W.pos(uid)
            if x then
                e.seen = (e.seen or 0) + 1
                if z ~= math.floor(spot.z or 0) then e.floors = e.floors + 1 end
                e.worst = math.max(e.worst, W.dist(x, y, spot.x, spot.y))
            end
        end
    end
end

function P.inRoom(uid, roomId)
    local x, y, z = W.pos(uid)
    return x ~= nil and Mv.roomIdAt(math.floor(x), math.floor(y), z or 0) == roomId
end

P.windowNear = 2   -- "(locked)": the walker must have come this close to the window for "it held" to mean anything

-- PF-6 (a): in the room with its doors boarded. Through the window only when it opened or protection counted a
-- resident window; boarded doors must keep their planks; any other way in is a doorless opening (WARN).
function P.ownWindowJudge(ctx, s, uid, elapsed)
    local w = s.win
    local d = W.delta(ctx, "paths:protection", J.BaseProtection.metrics, "residentWindows")
    local now = Mv.readAll({ w.window })
    local broken = Mv.damage(w.before, now, { unlockOk = true })
    if #broken > 0 then return "FAIL", Mv.name(uid) .. " got in by breaking their own window: " .. table.concat(broken, ", ") end
    local dd = Mv.diff(w.doorsBefore or {}, Mv.readAll(w.doors))
    if #dd.gone > 0 or #dd.planks > 0 then
        return "FAIL", Mv.name(uid) .. " got in through a boarded door: " .. table.concat(dd.gone, ", ") .. (#dd.gone > 0 and #dd.planks > 0 and ", " or "") .. table.concat(dd.planks, ", ") .. " (lost planks or broken down)"
    end
    -- only once they're in the room: 2 tiles from its tile could be the far side of the wall (4 s "through the window",
    -- with nothing opened, was the walker still in the kitchen)
    if not P.inRoom(uid, w.room.id) then return nil end
    local opened = #Mv.diff(w.before, now).windowOpened > 0
    if opened or d >= 1 then
        w.passed = true
        return "PASS", string.format("%s climbed into the %s through its window in %d s (window %s, residentWindows +%d)", Mv.name(uid), tostring(w.room.name),
            math.floor(elapsed / 1000), opened and "opened" or "as it was", d)
    end
    return "WARN", string.format("%s got into the %s (room %s, tile %s) in %d s, but not by its window (not opened, residentWindows +0): another way in (a doorless opening?)",
        Mv.name(uid), tostring(w.room.name), tostring(w.room.id), w.tile and Mv.xyz(w.tile) or "?", math.floor(elapsed / 1000))
end

-- PF-6 (b): the window perma-locked, it must hold; "held" only counts once the walker came to it.
function P.ownWindowHeld(ctx, s)
    local w = s.win
    local broken = Mv.damage(w.before, Mv.readAll({ w.window }))
    if #broken > 0 then return "FAIL", "a resident broke their own window: " .. table.concat(broken, ", ") end
    local inside = P.inRoom(s.B, w.room.id)
    if inside ~= w.startedInside then return "WARN", Mv.name(s.B) .. " got " .. (inside and "in" or "out") .. " with the only window perma-locked and the doors boarded (how?)" end
    if w.nearest == nil or w.nearest > P.windowNear then
        return "WARN", string.format("nothing broken, but %s never came within %d tiles of the window (closest %s): the lock wasn't tried", Mv.name(s.B), P.windowNear,
            w.nearest and string.format("%.1f", w.nearest) or "unknown")
    end
    return "PASS", "the perma-locked window held: " .. Mv.name(s.B) .. " stayed " .. (inside and "inside" or "outside") .. " and nothing was broken"
end

F.station{ id = "paths", nameKey = "IGUI_ALJ_FullTest_Station_Paths", order = 20, part = 2, needs = { "base" }, residents = true, minutes = 27, player = "visible",
    build = function() return pathsSteps() end }

-- ---------------------------------------------------------------- keepout
-- The side outsiders come from (open ground there), and you stand on the other side, in the grounds.
function P.keepSides(ctx)
    local s = S(ctx)
    if s.side then return s.side end
    for _, side in ipairs({ "E", "W", "S", "N" }) do
        local x, y = Mv.sidePoint(Mv.grounds(ctx), side, P.keep.spawnOut)
        if Mv.spawnSpot(x, y, 6) then s.side = side break end
    end
    s.side = s.side or "E"
    return s.side
end

function P.outsider(ctx, dist)
    local x, y = Mv.sidePoint(Mv.grounds(ctx), P.keepSides(ctx), dist)
    return Mv.spawnSpot(x, y, 6)
end

-- Does a spawn refusal name a base (A-Life's SpawnPolicy, or our own Residents wrap)?
function P.baseRefusal(why)
    why = tostring(why or "")
    return string.find(why, "inside_player_base", 1, true) ~= nil or string.find(why, "jimmy_player_base", 1, true) ~= nil
end

-- Is the NPC outside the base's box (every area), by at least gap tiles?
function P.outsideBox(ctx, uid, gap)
    local V = J.Traders and J.Traders.visits
    local box = V and V.box(ctx.base.id) or Mv.grounds(ctx)
    local x, y = W.pos(uid)
    if x == nil then return false, nil end
    local g = math.max(box.x1 - x, x - box.x2, box.y1 - y, y - box.y2)
    return g >= (gap or 1), g
end

-- ---------------------------------------------------------------- the intruder (keepout)
-- Where to send it: two fills over the live squares from its tile (W.flood, the ground floor, a box of the grounds and
-- the NPC plus P.keep.flood tiles): one door-free (no door, gate or window; low fences may be hopped, tall ones never),
-- one that may also pass doors. The target is P.keep.deeper steps (else 1) past the first grounds tile the door-free fill
-- reaches, the deepest in the grounds at that many steps; no way through a door or gate may be shorter to it (each re-path
-- took the gate at this base, and the gate didn't open), and it's more than P.keep.standClear tiles from you (keep-out
-- stands aside within 5 of a base member). The verifier's harness fix for the 2026-09-28 run. Returns the target and
-- { free = its door-free steps, doors = with doors, entry = the first grounds tile }, or nil, why.
function P.intruderTarget(ctx, uid)
    local x, y = W.pos(uid)
    if x == nil then return nil, "the intruder's position is unknown" end
    local g, m = Mv.grounds(ctx), P.keep.flood
    local box = { x1 = math.min(g.x1, math.floor(x)) - m, y1 = math.min(g.y1, math.floor(y)) - m, x2 = math.max(g.x2, math.floor(x)) + m,
        y2 = math.max(g.y2, math.floor(y)) + m }
    local stand = {}
    local free, order = W.flood(x, y, 0, box, { hops = true, stand = stand })
    local doors = W.flood(x, y, 0, box, { hops = true, doors = true, stand = stand })
    local entry
    for _, p in ipairs(order) do if inOurBase(ctx, p.x, p.y) then entry = p break end end
    if entry == nil then return nil, "no way into the grounds from the " .. P.keepSides(ctx) .. " without a door or gate (" .. #order .. " squares reached)" end
    local px, py = W.playerPos(ctx.player)
    local function depth(p) return math.min(p.x - g.x1, g.x2 - p.x, p.y - g.y1, g.y2 - p.y) end
    local refused = {}
    for want = P.keep.deeper, 1, -1 do
        local best
        for _, p in ipairs(order) do
            if p.d == entry.d + want and inOurBase(ctx, p.x, p.y) then
                local k = p.x .. "," .. p.y
                local viaDoor = doors[k] or p.d
                if viaDoor < p.d then refused.door = refused.door or { p = p, doors = viaDoor }
                elseif px ~= nil and W.dist(px, py, p.x + 0.5, p.y + 0.5) <= P.keep.standClear then refused.near = refused.near or p
                elseif best == nil or depth(p) > depth(best) then best = p end
            end
        end
        if best then return { x = best.x, y = best.y, z = 0 }, { free = best.d, doors = doors[best.x .. "," .. best.y] or best.d, entry = entry } end
    end
    local why = {}
    if refused.door then why[#why + 1] = string.format("a way through a door or gate is shorter (%d steps against %d)", refused.door.doors, refused.door.p.d) end
    if refused.near then why[#why + 1] = "it's within " .. P.keep.standClear .. " tiles of you" end
    return nil, string.format("no grounds tile 1-%d steps past the first one the door-free way reaches (%s at %d steps) will do: %s", P.keep.deeper,
        Mv.xyz(entry), entry.d, #why > 0 and table.concat(why, "; ") or "none there")
end

-- While it walks in (every sample): its order kept alive in place (untilMs pushed on: setOrder would reset it to idle and
-- restart its path, cutting off a fence climb), and given again only once A-Life dropped it; the closest it came to the
-- grounds; where the move watch saw it stuck.
function P.intruderWalking(ctx, s, uid, t)
    local k = s.k
    local now = J.nowMs()
    local o = W.orderOf(uid)
    -- (an order from before a put-away is dead: A-Life's orders module skips a generation mismatch without clearing it,
    -- ALifeModuleTravel.lua:19, so pushing it on kept a dead order "alive")
    local record = o and W.record(uid)
    if record ~= nil and o.generation ~= record.generation then o = nil end
    if o == nil then
        k.lapsedAt = k.lapsedAt or t
        local ok, why = W.order(uid, k.target, P.keep.renewToMs)
        if ok then k.lapses[#k.lapses + 1] = t else k.refused = tostring(why) end
    elseif (tonumber(o.untilMs) or 0) - now < P.keep.renewMs then
        o.untilMs = now + P.keep.renewToMs
        k.renewed = k.renewed + 1
    end
    local _, gap = P.outsideBox(ctx, uid, 1)
    if gap ~= nil and (k.closest == nil or gap < k.closest) then k.closest, k.closestAt = gap, t end
    local rec = J.MoveWatch and type(J.MoveWatch.moves) == "table" and J.MoveWatch.moves[uid] or nil
    if type(rec) == "table" and rec.flaggedAtMs ~= nil and (k.stall == nil or k.stall.flaggedAtMs ~= rec.flaggedAtMs) then
        local movement = ProjectALife and ProjectALife.Movement
        local okP, phase = false, nil
        if movement and type(movement.pathPhase) == "function" then okP, phase = pcall(movement.pathPhase, W.shell(uid)) end
        k.stall = { x = rec.x, y = rec.y, flaggedAtMs = rec.flaggedAtMs, t = t, phase = okP and tostring(phase) or "?" }
    end
end

-- It never got in: when the order lapsed (or that it was kept alive), the closest it came, where it stuck. WARN (the set-up
-- failed) only when it never came within P.keep.nearGrounds tiles of the grounds and a stall or a lapse was seen; else FAIL.
function P.intruderNeverIn(ctx, k, uid)
    local parts = { "never got into the grounds (keep-out never saw them)" }
    local lapsed = k.lapsedAt or (k.lapses or {})[1]
    if lapsed then
        parts[#parts + 1] = string.format("the order lapsed at %d s (given again %d time(s)%s)", math.floor(lapsed / 1000), #(k.lapses or {}),
            k.refused and ("; A-Life refused it: " .. k.refused) or "")
    else
        parts[#parts + 1] = string.format("the order was kept alive (renewed %d time(s))", k.renewed or 0)
    end
    parts[#parts + 1] = k.closest and string.format("closest %.1f tiles outside the grounds, at %d s", k.closest, math.floor((k.closestAt or 0) / 1000))
        or "closest approach unknown"
    parts[#parts + 1] = k.stall and string.format("the move watch saw it stuck at %s at %d s (path %s)", Mv.xyz(k.stall), math.floor(k.stall.t / 1000), k.stall.phase)
        or "no stuck episode seen by the move watch"
    if k.target then parts[#parts + 1] = string.format("target %s, %s door-free steps (%s with doors)", Mv.xyz(k.target), tostring(k.free), tostring(k.doors)) end
    local far = k.closest == nil or k.closest > P.keep.nearGrounds
    local status = (far and (k.stall ~= nil or lapsed ~= nil)) and "WARN" or "FAIL"
    return table.concat(parts, "; ") .. ": " .. W.explain(uid), status
end

-- ---------------------------------------------------------------- the raider at the locked base (base door refused)
-- Residents may open their own base's doors with a hostile outside when they'll fight it (the user's decision,
-- 2026-09-29; the combat side comes later), and they have the keys: a raider who walks in through a door a resident
-- opened broke nothing in. Run 5 FAILed that ("inside the locked house", residents' keys used +3, base protection
-- refusing 4 breaches). So the step watches who opened each lock: every sample, a door that reads unlocked where it read
-- locked the sample before is put down to a resident's key (Protection's keyUnlocks rose in that sample), to the raider
-- letting itself out when it was already in, to someone else when the raider's body wasn't within P.keep.unlockReach of
-- that door (farther off - A-Life opening a resident's way from inside - or not in the world at all: dead, put away,
-- purged), else to the raider from outside - the only unlock that fails (a raider can't pick a lock in a base: the pick
-- is refused there). A door seen open is remembered too (a resident opening one from inside needs no unlock).
function P.doorSample(ctx, s, uid)
    local h = s.house
    if type(h) ~= "table" then return end
    local wasIn = h.raiderIn == true
    if P.inHouse(ctx, uid) then h.raiderIn = true end
    local Pm = J.BaseProtection and J.BaseProtection.metrics
    local keyed = W.delta(ctx, "keep:protection", Pm, "keyUnlocks")
    local byKey = keyed > (h.keyedSeen or 0)
    h.keyedSeen = keyed
    local now = Mv.readAll(h.list)
    h.last = h.last or h.before
    h.unlocks, h.openSeen = h.unlocks or {}, h.openSeen or {}
    local rx, ry, _, body = W.pos(uid)
    for _, k in ipairs(Mv.diff(h.last, now).unlocked) do
        local by = byKey and "key" or (wasIn and "inside" or "outside")
        if by == "outside" then
            local near = false
            for _, e in ipairs(h.list or {}) do
                if body ~= nil and Mv.key(e) == k and W.dist(rx, ry, math.floor(e.x) + 0.5, math.floor(e.y) + 0.5) <= P.keep.unlockReach then near = true end
            end
            if not near then by = "away" end
        end
        h.unlocks[#h.unlocks + 1] = { key = k, by = by }
    end
    for k, st in pairs(now) do
        if type(st) == "table" and st.what == "door" and st.open then h.openSeen[k] = true end
    end
    h.last = now
end

-- The verdict: something forced or broken (a door gone, a window smashed or a perma-locked one opened, planks off), or a
-- lock opened from outside with no resident's key: FAIL. The raider inside with neither: in through a door a resident
-- opened, not a break-in - PASS once base protection had refused them (it did its part), WARN when it never had to.
-- Outside: PASS once refused, WARN when base protection never had to refuse.
function P.doorJudge(ctx, s, uid)
    P.doorSample(ctx, s, uid)
    local h = s.house
    local Pm = J.BaseProtection and J.BaseProtection.metrics
    local keyed = W.delta(ctx, "keep:protection", Pm, "keyUnlocks")
    local broken = Mv.damage(h.before, Mv.readAll(h.list), { unlockOk = true })
    local refused = W.delta(ctx, "keep:protection", Pm, "breachesRefused")
    local B = J.Breaching and J.Breaching.metrics
    local outside, inside, away, opened = {}, {}, {}, {}
    for _, u in ipairs(h.unlocks or {}) do
        if u.by == "outside" then outside[#outside + 1] = u.key elseif u.by == "inside" then inside[#inside + 1] = u.key
        elseif u.by == "away" then away[#away + 1] = u.key end
    end
    for k in pairs(h.openSeen or {}) do opened[#opened + 1] = k end
    table.sort(opened)
    -- (A-Life 1.3.14's own courtesy refuses a raider not hostile to you near you too: counted apart, every NPC's)
    local OT = ProjectALife and ProjectALife.ObstacleTraversal
    local courteous = ctx.ft.m and ctx.ft.m["keep:traversal"] ~= nil
        and (W.delta(ctx, "keep:traversal", OT and OT.metrics, "courteousRefusals") + W.delta(ctx, "keep:traversal", OT and OT.metrics, "courteousEntries")) or 0
    local detail = string.format("breaches refused by base protection +%d, by Breaching: window first +%d, other way +%d, set aside +%d%s%s%s%s%s",
        refused, W.delta(ctx, "keep:breach", B, "refusedWindowFirst"), W.delta(ctx, "keep:breach", B, "refusedOtherWay"), W.delta(ctx, "keep:breach", B, "bansSet"),
        courteous > 0 and string.format(", by A-Life's courtesy +%d", courteous) or "",
        keyed > 0 and string.format("; residents' keys used +%d (their unlocks aren't counted)", keyed) or "",
        #inside > 0 and ("; unlocked from inside: " .. table.concat(inside, ", ")) or "",
        #away > 0 and string.format("; unlocked with the raider %d+ tiles off or not in the world (not its doing): %s", P.keep.unlockReach, table.concat(away, ", ")) or "",
        #opened > 0 and ("; doors seen open: " .. table.concat(opened, ", ")) or "")
    if #broken > 0 then return "FAIL", "the raider broke in: " .. table.concat(broken, ", ") .. "; " .. detail end
    if #outside > 0 then return "FAIL", "a locked door was unlocked from outside with no resident's key used (the raider?): " .. table.concat(outside, ", ") .. "; " .. detail end
    if h.raiderIn or P.inHouse(ctx, uid) then
        if keyed == 0 and #opened == 0 and #inside == 0 and #away == 0 then
            return "WARN", Mv.name(uid) .. " got inside the locked house with nothing forced, broken or unlocked, and no resident opened a door: an opening the set-up missed?; " .. detail
        end
        local why = Mv.name(uid) .. " walked in through a door a resident opened (residents may, decided 2026-09-29): nothing forced or broken, no lock opened from outside"
        if refused < 1 then return "WARN", why .. ", but base protection never had to refuse them (it wasn't tested); " .. detail end
        return "PASS", why .. ", after base protection refused them; " .. detail
    end
    if refused < 1 then return "WARN", "nothing broken and they stayed out, but base protection never had to refuse (did they reach a door?); " .. detail end
    return "PASS", "locked out, nothing broken; " .. detail
end

-- Item counts of the base's store containers and the quarters' test container.
function P.stock(ctx)
    local out = {}
    for kind, st in pairs(ctx.ft.base and ctx.ft.base.stores or {}) do
        local box = W.containerAt(st.x, st.y, st.z, st.type)
        if box then out[kind] = W.itemCount(box) end
    end
    local c = ctx.ft.base and ctx.ft.base.control
    local box = c and W.containerAt(c.x, c.y, c.z, c.type)
    if box then out.quarters = W.itemCount(box) end
    return out
end

-- ---------------------------------------------------------------- door markers at the base (M5, M6)
-- The closet (a small room with one door and no window, from the base survey): the only way in is its door.
function P.closet(ctx)
    local best
    for _, c in ipairs(P.layout(ctx).closets or {}) do
        if c.door and c.inside and (best == nil or (c.z or 0) < (best.z or 0)) then best = c end
    end
    return best
end

-- The closet door's two tiles: inside (in the closet: the protected side) and outside.
function P.closetSides(c)
    local a, b = Mv.sides(c.door)
    local z = c.z or c.door.z or 0
    if Mv.roomIdAt(a.x, a.y, z) == c.roomId then return { x = a.x, y = a.y, z = z }, { x = b.x, y = b.y, z = z } end
    return { x = b.x, y = b.y, z = z }, { x = a.x, y = a.y, z = z }
end

-- Is this resident standing in the closet?
function P.inCloset(uid, c)
    local x, y = W.pos(uid)
    return x ~= nil and Mv.roomIdAt(math.floor(x), math.floor(y), c.z or 0) == c.roomId
end

-- M6: walked out markPast tiles past the doorway (A-Life ends a walk up to 0.8 short: still 2+ clear, past the markers'
-- closeReach 1, so the door can be shut behind them), then the door shut (by the markers' shut-behind, else by the
-- test after markShutMs), before they're sent back in; M6b judges an open door the same way M4 does (inGraceMs past the
-- walk-in flag inside is a FAIL).
P.keep.markPast, P.keep.markShutMs, P.keep.markInGraceMs = 3, 10000, 10000
-- M6b: the order keeps sending them at the open door this long after the first refusal (A-Life re-plans on every stall,
-- and the open-door check must hold each time), then it's withdrawn.
P.keep.markHoldMs = 5000

-- Tiles (Chebyshev) from (x, y) to the nearer of the closet door's two tiles.
function P.fromDoorway(m, x, y)
    local function d(t) return math.max(math.abs(math.floor(x) - t.x), math.abs(math.floor(y) - t.y)) end
    return math.min(d(m.inside), d(m.outside))
end

-- A tile n tiles out past the closet door (from the outside tile, away from the closet), standable, n clear of the
-- doorway and not in the closet; else one less clear, down to 2; nil when there's none.
function P.pastDoor(m, n)
    local dx, dy = m.outside.x - m.inside.x, m.outside.y - m.inside.y
    for clear = n, 2, -1 do
        local spot = J.nearestStandable(m.outside.x + dx * clear, m.outside.y + dy * clear, m.outside.z or 0, 2, function(cx, cy)
            return P.fromDoorway(m, cx, cy) >= clear and Mv.roomIdAt(cx, cy, m.outside.z or 0) ~= m.closet.roomId
        end)
        if spot then return { x = math.floor(spot.x), y = math.floor(spot.y), z = spot.z } end
    end
    return nil
end

-- M6b / M4's rule for an open marked door (decided 2026-09-28): refused before the step, never in: PASS; in and walked
-- back out by the walk-in watch: WARN (the refusal missed, the backstop held); still in inGraceMs after the walk-in
-- flag (DM.outMs) runs out: FAIL.
function P.openDoorLimit() return ((J.DoorMarks and J.DoorMarks.outMs) or 20000) + P.keep.markInGraceMs end

-- Was this NPC held back at an open marked edge (the open-door check itself, DM.heldAt) since `since`?
function P.heldSince(uid, since)
    local held = J.DoorMarks and type(J.DoorMarks.heldAt) == "table" and J.DoorMarks.heldAt[uid] or nil
    return held ~= nil and held >= (since or 0)
end

-- M6b's judge, every check (s: the station's state; m = s.m5 the resident and closet, k = s.m6b): nil to keep watching,
-- or status, detail. Refused: the order keeps sending them at the door for markHoldMs, then it's withdrawn (it would
-- keep pushing them at the door) and they should settle; a PASS needs the open-door check's own hold (P.heldSince): a
-- refusal only at a stall (try) isn't the rule this step is about.
function P.m6bJudge(ctx, s, elapsed)
    local m, k = s.m5, s.m6b
    local x, y = W.pos(m.uid)
    if x == nil then return nil end
    local function done(st, detail) Mv.unmark(ctx) W.clearOrder(m.uid) P.restoreSandbox(ctx) return st, detail end
    local inCloset = P.inCloset(m.uid, m.closet)
    local seen = Mv.markSeen(m.uid, k.since)
    if inCloset and k.inAt == nil then k.inAt = elapsed W.clearOrder(m.uid) end
    if k.inAt ~= nil then
        if not inCloset then
            return done("WARN", string.format("stepped into the closet through its open door marked Private (the refusal before the step missed it)"
                .. " and %s after %d s (%s)", seen.walkedOut and "was walked back out" or "came out again", math.floor((elapsed - k.inAt) / 1000),
                Mv.markSeenText(seen)))
        end
        if elapsed - k.inAt > P.openDoorLimit() then
            return done("FAIL", Mv.name(m.uid) .. " went into the closet through its open door marked Private and was still inside "
                .. math.floor(P.openDoorLimit() / 1000) .. " s later: " .. W.explain(m.uid))
        end
        return nil
    end
    if k.refusedAt == nil and (seen.refused or seen.dropped or W.saw(ctx, m.uid, "jimmy_marked_reroute")) then k.refusedAt = elapsed end
    if k.refusedAt == nil then return nil end
    if k.freedAt == nil then
        if elapsed - k.refusedAt < P.keep.markHoldMs then return nil end
        k.freedAt = elapsed
        W.clearOrder(m.uid)
    end
    local state = W.stateOf(m.uid)
    local moving = type(state) == "table" and state.kind == "movement"
    local off = W.dist(x, y, m.outside.x + 0.5, m.outside.y + 0.5) > 2.5
    if not moving or off then
        local settled = string.format("%s %d s after the order was withdrawn", off and "walked off" or "stood idle", math.floor((elapsed - k.freedAt) / 1000))
        if not P.heldSince(m.uid, k.since) then
            return done("WARN", string.format("never stepped into the closet through its open door marked Private, but the open-door check never held"
                .. " them back (refused only at a stall: %s), then %s", Mv.markSeenText(seen), settled))
        end
        return done("PASS", string.format("held back at the closet's open door marked Private before stepping in (%s), %d s of the order"
            .. " sending them at it, then %s", Mv.markSeenText(seen), math.floor(P.keep.markHoldMs / 1000), settled))
    end
    if elapsed - k.freedAt > P.keep.markIdleMs then
        return done("WARN", "refused at the closet's open door marked Private, but still pressing at it " .. P.keep.markIdleMs / 1000
            .. " s after the order was withdrawn: " .. W.explain(m.uid))
    end
    return nil
end

-- A resident on screen to walk, not already in the closet (the paths station's snap can leave one there), not the
-- guard when there's anyone else.
function P.markWalker(ctx)
    local c = P.closet(ctx)
    local pick, guard
    for _, r in ipairs(F.residents(ctx)) do
        if W.shell(r.uid) ~= nil and not (c and P.inCloset(r.uid, c)) then
            if r.uid == ctx.guard then guard = r.uid elseif pick == nil then pick = r.uid end
        end
    end
    return pick or guard
end

local function keepoutSteps()
    local steps = {}

    steps[#steps + 1] = { id = "sides", sectionRequired = true, start = function(ctx)
        local side = P.keepSides(ctx)
        local spot = Mv.standAt(ctx, Mv.opposite[side], P.keep.standGap)
        return "INFO", "outsiders come from the " .. side .. "; you stand in the grounds on the " .. Mv.opposite[side] .. (spot and (" at " .. Mv.xyz(spot)) or " (no yard tile: stayed put)")
    end }

    -- BP1: nobody spawns inside a base (A-Life refuses the grounds plus 8).
    steps[#steps + 1] = { id = "no spawn in base", timeoutMs = 25000, timeoutStatus = "WARN",
        start = function(ctx)
            local s = S(ctx)
            local cx, cy = F.Sites.centre(ctx.rect)
            local ok, why = W.spawn(ctx, "inbase", { mode = "patrol", count = 1, x = cx, y = cy, z = 0, radius = 6, hostileOverride = false })
            if not ok then
                -- (A-Life judges a base later, in the queued job: a refusal now is a full queue, an error... unless it names a base)
                local text = tostring(why)
                if P.baseRefusal(text) then return "PASS", "refused straight away: " .. text end
                return "SKIP", "couldn't spawn the probe: " .. text
            end
            s.inbase = ctx.ft.req.inbase
        end,
        check = function(ctx)
            local s = S(ctx)
            local service = ProjectALife.DebugService
            local ok, outcome = pcall(service.groupStatus, s.inbase.id)
            if not ok or type(outcome) ~= "table" or outcome.completed ~= true then return nil end
            local uids = type(outcome.actorUids) == "table" and outcome.actorUids or {}
            local reasons = {}
            for k, n in pairs(type(outcome.reasons) == "table" and outcome.reasons or {}) do reasons[#reasons + 1] = tostring(k) .. " x" .. tostring(n) end
            local why = tostring(outcome.reason) .. (#reasons > 0 and (" (" .. table.concat(reasons, ", ") .. ")") or "")
            if #uids == 0 then
                return P.baseRefusal(why) and "PASS" or "WARN", "A-Life refused the spawn at the grounds' centre: " .. why
            end
            local inside = {}
            for _, uid in ipairs(uids) do
                F.track(ctx, uid)
                local x, y = W.pos(uid)
                if x and J.BaseAreas.baseAt(x, y, 0) then inside[#inside + 1] = uid end
                W.purge(uid)
            end
            if #inside > 0 then return "FAIL", #inside .. " NPC(s) spawned inside the base's grounds" end
            return "PASS", "spawned outside the grounds only (A-Life moved the spot)"
        end,
        onTimeout = function() return "no answer from A-Life's spawner in 25 s" end }

    -- PF-25/26: a wanderer walked into the grounds (an order, then left to itself) is walked back out after 6 s, and
    -- stays out. Its target is a grounds tile it can reach with no door or gate (P.intruderTarget: at this base the
    -- straight-line target was behind a tall fence, the gate route won each re-path, the gate didn't open, the order ran
    -- out and keep-out never saw it); the order is kept alive while it walks; it goes when the step ends.
    steps[#steps + 1] = Mv.npcStep{ id = "intruder kept out", key = "intruder", friendly = true, needs = "base_protection", watchMs = 120000, purge = true,
        args = function(ctx)
            if J.opt("Base_KeepOut", true) ~= true then return nil, "Base_KeepOut is off in this world" end
            local spot = P.outsider(ctx, P.keep.spawnOut)
            if spot == nil then return nil, "no open ground 20 tiles past the grounds" end
            return { mode = "patrol", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid)
            local target, info = P.intruderTarget(ctx, uid)
            if target == nil then return "SKIP", info end
            local walkMs = info.free * P.keep.stepMs + P.keep.orderExtraMs
            local ok, why = W.order(uid, target, walkMs)
            if not ok then return "SKIP", "A-Life refused the order: " .. tostring(why) end
            W.snap(ctx, "keep:protection", J.BaseProtection.metrics)
            s.k = { target = target, phase = "walking", free = info.free, doors = info.doors, lapses = {}, renewed = 0 }
        end,
        watch = function(ctx, s, uid, t)
            local k = s.k
            local Pr = J.BaseProtection
            if k.phase == "walking" then P.intruderWalking(ctx, s, uid, t) end
            if k.phase == "walking" and Pr.insideSince[uid] ~= nil then
                k.phase, k.insideAt = "inside", t
            elseif k.phase == "inside" then
                if W.delta(ctx, "keep:protection", Pr.metrics, "keptOut") >= 1 then
                    W.clearOrder(uid)   -- keep-out has them walking out: now the order would only bring them back in
                    k.phase = "leaving"
                elseif Pr.insideSince[uid] == nil and P.outsideBox(ctx, uid, 1) then
                    return "WARN", Mv.name(uid) .. " left the grounds on their own before keep-out acted (keptOut +0)"
                end
            elseif k.phase == "leaving" then
                if P.outsideBox(ctx, uid, 1) then k.phase, k.outAt = "watch", t end
            elseif k.phase == "watch" then
                if not P.outsideBox(ctx, uid, 0) then
                    return "WARN", Mv.name(uid) .. " was walked out, then came back into the grounds within " .. P.keep.watchOutMs / 1000 .. " s"
                end
                if t - k.outAt >= P.keep.watchOutMs then
                    return "PASS", string.format("%s walked in, was walked out after %d s (keptOut +%d, destinations moved +%d) and stayed out %d s",
                        Mv.name(uid), math.floor((k.outAt - k.insideAt) / 1000), W.delta(ctx, "keep:protection", Pr.metrics, "keptOut"),
                        W.delta(ctx, "keep:protection", Pr.metrics, "destinationsMoved"), P.keep.watchOutMs / 1000)
                end
            end
            return nil
        end,
        onTimeout = function(ctx, s, uid)
            local k = s.k or {}
            if k.phase == "walking" then return P.intruderNeverIn(ctx, k, uid) end
            local _, g = P.outsideBox(ctx, uid, 1)
            return string.format("phase %s: still %s the grounds after 120 s (%s tiles from the edge): %s", tostring(k.phase),
                (g or 0) >= 1 and "just outside" or "inside", g and string.format("%.1f", g) or "?", W.explain(uid))
        end }

    -- BP2 / PF-30: a raider (motive, not fighting you) at the base's locked doors, with Base_HostileCanBreach off: base
    -- protection must refuse (Breaching would let a raider force a window); nothing forced or broken, no lock opened from
    -- outside. In through a door a resident opened isn't a break-in (P.doorJudge).
    steps[#steps + 1] = Mv.npcStep{ id = "base door refused", key = "raider", friendly = true, motive = "raid", needs = "base_protection",
        report = P.keep.doorReportMs, purge = true,
        args = function(ctx)
            local vars = SandboxVars and SandboxVars.ALifeJimmy
            if type(vars) ~= "table" then return nil, "no sandbox options here" end
            local spot = P.outsider(ctx, P.keep.spawnOut)
            if spot == nil then return nil, "no open ground past the grounds" end
            return { mode = "patrol", profile = "patrol", encounterId = "raid", hostileOverride = false, count = 1, x = spot.x, y = spot.y, z = 0, radius = 6 }
        end,
        ready = function(ctx, s, uid)
            local vars = SandboxVars.ALifeJimmy
            F.undo(ctx, { kind = "sandbox", key = "Base_HostileCanBreach", value = vars.Base_HostileCanBreach })
            F.undo(ctx, { kind = "sandbox", key = "Base_KeepOut", value = vars.Base_KeepOut })
            vars.Base_HostileCanBreach = false
            vars.Base_KeepOut = false   -- (keep-out would walk a raider it may not let in back out before they reach a door)
            local doors, wins = P.openings(ctx, "door", true), P.openings(ctx, "window", true)
            if #doors == 0 then return "SKIP", "no outside door" end
            W.snapshotOpenings(ctx, doors)
            W.snapshotOpenings(ctx, wins)
            local ok, failed = Mv.applyHouse({ doors = doors, windows = wins }, { doors = "locked", windows = "locked" }, ctx.player)
            if not ok then return "SKIP", "couldn't lock the house up: " .. table.concat(failed, "; ") end
            local cheap, loose = P.cheapWays(ctx)
            if #cheap > 0 then return "SKIP", "A-Life can still walk straight into the house with its doors locked: " .. W.entranceText(cheap) end
            if #loose > 0 then return "SKIP", "A-Life sees a way into the house the test can't lock: " .. W.entranceText(loose) end
            s.house = { list = {}, before = nil }
            for _, e in ipairs(doors) do s.house.list[#s.house.list + 1] = e end
            for _, e in ipairs(wins) do s.house.list[#s.house.list + 1] = e end
            s.house.before = Mv.readAll(s.house.list)
            local target
            for _, t in ipairs(P.layout(ctx).open and P.layout(ctx).open[0] or {}) do target = t break end
            if target == nil then return "SKIP", "no open floor inside the house" end
            W.snap(ctx, "keep:protection", J.BaseProtection.metrics)
            W.snap(ctx, "keep:breach", J.Breaching and J.Breaching.metrics)
            W.snap(ctx, "keep:traversal", ProjectALife and ProjectALife.ObstacleTraversal and ProjectALife.ObstacleTraversal.metrics)
            local okO, why = W.order(uid, target, 60000)
            if not okO then return "SKIP", "A-Life refused the order: " .. tostring(why) end
        end,
        watch = function(ctx, s, uid) P.doorSample(ctx, s, uid) return nil end,
        final = function(ctx, s, uid)
            F.runUndo(ctx.player, function(e) return e.kind == "sandbox" and (e.key == "Base_HostileCanBreach" or e.key == "Base_KeepOut") and e.station == ctx.ft.station end)
            return P.doorJudge(ctx, s, uid)
        end }

    -- BP6 / PF-27: a scavenger by the base takes nothing from it.
    steps[#steps + 1] = Mv.npcStep{ id = "scavenger near base", key = "scavenger", friendly = true, needs = "base_protection",
        report = P.keep.scavengeReportMs, purge = true,
        args = function(ctx)
            P.restoreSandbox(ctx)
            local spot = P.outsider(ctx, P.keep.scavengerOut)
            if spot == nil then return nil, "no open ground 10 tiles past the grounds" end
            return { mode = "scavenge", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s)
            P.restoreOpenings(ctx)
            s.stock0 = P.stock(ctx)
            W.snap(ctx, "keep:protection", J.BaseProtection.metrics)
            if J.isEmpty(s.stock0) then return "SKIP", "no store or quarters container loaded to watch" end
        end,
        final = function(ctx, s)
            local now, lost = P.stock(ctx), {}
            for kind, n in pairs(s.stock0) do
                if now[kind] ~= nil and now[kind] < n then lost[#lost + 1] = string.format("%s %d -> %d", kind, n, now[kind]) end
            end
            local refused = W.delta(ctx, "keep:protection", J.BaseProtection.metrics, "scavengesRefused")
            if #lost > 0 then return "FAIL", "the base lost items: " .. table.concat(lost, ", ") .. " (scavenges refused +" .. refused .. ")" end
            return "PASS", "every store and the quarters' container kept their items (scavenges refused +" .. refused .. ")"
        end }

    -- BP3: a raid party may force its way in (Base_HostileCanBreach on).
    steps[#steps + 1] = Mv.npcStep{ id = "raider may force", key = "assault", needs = "base_protection", watchMs = 20000, timeoutStatus = "FAIL", purge = true,
        skipIf = function(ctx)
            P.restoreSandbox(ctx)
            if J.opt("Base_HostileCanBreach", true) ~= true then return "Base_HostileCanBreach is off in this world" end
        end,
        args = function(ctx)
            local spot = P.outsider(ctx, P.keep.raiderOut)
            if spot == nil then return nil, "no open ground 30 tiles past the grounds" end
            return { mode = "assault", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6 }
        end,
        watch = function(ctx, s, uid)
            local motive = J.breachMotive(W.record(uid))
            local may = J.BaseProtection.mayForce(W.shell(uid))
            W.purge(uid)
            if motive == "raid" and may == true then return "PASS", "an assault party counts as raiders (motive raid) and may force in" end
            return "FAIL", "an assault party: motive " .. tostring(motive) .. ", may force " .. tostring(may)
        end,
        onTimeout = function() return "never judged" end }

    -- M5: the closet door marked No trespassing (keep-out off, so only the marker is at work): a resident of the base
    -- ordered into the closet goes through.
    steps[#steps + 1] = Mv.walkStep{ id = "M5 resident through no-trespass door", needs = "door_marks", timeoutMs = P.keep.markInMs + 10000, tol = 1.2,
        skipIf = function(ctx)
            if not J.enabled("residents") then return "residents are switched off" end
            if P.closet(ctx) == nil then return "no closet (a small room with one door and no window) in the house" end
        end,
        who = function(ctx) return P.markWalker(ctx) end,
        go = function(ctx, s, uid)
            P.restoreSandbox(ctx)
            local c = P.closet(ctx)
            local vars = SandboxVars and SandboxVars.ALifeJimmy
            if type(vars) == "table" then
                F.undo(ctx, { kind = "sandbox", key = "Base_KeepOut", value = vars.Base_KeepOut })
                vars.Base_KeepOut = false
            end
            W.snapshotOpenings(ctx, { c.door })
            W.unbarricade(c.door)
            W.setDoor(c.door, { open = false, locked = false })
            local inside, outside = P.closetSides(c)
            local okM, why = Mv.mark(ctx, { c.door }, "keepout", function() return inside end)
            if not okM then return nil, why end
            s.m5 = { closet = c, inside = inside, outside = outside, uid = uid }
            local okO, whyO = W.order(uid, inside, P.keep.markInMs)
            if not okO then return nil, "A-Life refused the order: " .. tostring(whyO) end
            return inside
        end,
        judge = function(ctx, s, uid, spot, elapsed)
            -- (really inside: 1.2 tiles from the inside tile's centre took in the outside doorway tile, 2026-09-28)
            if not P.inCloset(uid, s.m5.closet) then return nil end
            return "PASS", string.format("%s went into the closet through its door marked No trespassing (%s) in %d s: the base's residents may",
                Mv.name(uid), Mv.xyz(s.m5.closet.door), math.floor(elapsed / 1000))
        end,
        finally = function(ctx, s, uid) if uid then W.clearOrder(uid) end end }

    -- M6: the same door marked Private: the resident walks out of the closet (getting out is always allowed) to markPast
    -- tiles past the doorway, the door is shut behind them (the markers' shut-behind, else the test), then they're sent
    -- back in: refused at the shut door, their order cleared, they end idle or walk off within 20 s instead of pressing
    -- at the door. (Before: sent to the outside doorway tile and back in the moment they left the closet, they stood in
    -- the open doorway, where no door is ever shut: the in leg met an open door, 2026-09-28.)
    steps[#steps + 1] = { id = "M6 resident refused at private door", needs = "door_marks",
        timeoutMs = P.keep.markOutMs + P.keep.markShutMs + P.keep.markIdleMs + 60000, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).m5 == nil then return "no resident was sent into the closet (see M5)" end end,
        start = function(ctx)
            local s = S(ctx)
            local m = s.m5
            s.m6out = nil
            local okM, why = Mv.mark(ctx, { m.closet.door }, "private", function() return m.inside end)
            if not okM then return "SKIP", why end
            local past = P.pastDoor(m, P.keep.markPast)
            if past == nil then Mv.unmark(ctx) return "SKIP", "nowhere to stand 2+ tiles past the closet door" end
            s.m6 = { phase = "out", past = past }
            local okO, whyO = W.order(m.uid, past, P.keep.markOutMs)
            if not okO then Mv.unmark(ctx) return "SKIP", "A-Life refused the order: " .. tostring(whyO) end
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local m, k = s.m5, s.m6
            local x, y = W.pos(m.uid)
            if x == nil then return nil end
            local inCloset = P.inCloset(m.uid, m.closet)
            local function done(st, detail)
                if not P.inCloset(m.uid, m.closet) then s.m6out = true end
                Mv.unmark(ctx) W.clearOrder(m.uid) P.restoreSandbox(ctx) return st, detail
            end
            if k.phase == "out" then
                if not inCloset and P.fromDoorway(m, x, y) >= 2 then
                    k.phase, k.outAt = "shut", elapsed   -- (the order holds them out there meanwhile)
                elseif elapsed > P.keep.markOutMs then
                    if inCloset then
                        return done("FAIL", Mv.name(m.uid) .. " couldn't get out of the closet marked Private in " .. P.keep.markOutMs / 1000 .. " s (getting out must always be allowed): " .. W.explain(m.uid))
                    end
                    return done("SKIP", Mv.name(m.uid) .. " got out of the closet but never 2 tiles clear of its door in " .. P.keep.markOutMs / 1000 .. " s: " .. W.explain(m.uid))
                end
                return nil
            end
            if k.phase == "shut" then
                local st = W.readOpening(m.closet.door)
                if st ~= nil and not st.open then
                    k.shutBy = k.shutBy or "the markers (shut behind them)"
                elseif elapsed - k.outAt > P.keep.markShutMs then
                    local okD, whyD = W.setDoor(m.closet.door, { open = false })
                    if not okD then return done("SKIP", "the closet door stayed open and the test couldn't shut it: " .. tostring(whyD)) end
                    k.shutBy = "the test (not shut behind them in " .. P.keep.markShutMs / 1000 .. " s)"
                else
                    return nil
                end
                k.phase, k.since = "in", J.nowMs()
                local okO, whyO = W.order(m.uid, m.inside, P.keep.markOrderMs)
                if not okO then return done("SKIP", "A-Life refused the order: " .. tostring(whyO)) end
                return nil
            end
            if inCloset then return done("FAIL", Mv.name(m.uid) .. " went back into the closet through its shut door marked Private") end
            local seen = Mv.markSeen(m.uid, k.since)
            if k.refusedAt == nil and (seen.refused or seen.dropped or W.saw(ctx, m.uid, "jimmy_marked_reroute")) then
                k.refusedAt = elapsed
                W.clearOrder(m.uid)   -- (the order would keep pushing them at the door)
            end
            if k.refusedAt == nil then return nil end
            local state = W.stateOf(m.uid)
            local moving = type(state) == "table" and state.kind == "movement"
            local off = W.dist(x, y, m.outside.x + 0.5, m.outside.y + 0.5) > 2.5
            if not moving or off then
                return done("PASS", string.format("walked out of the closet marked Private, door shut by %s, was refused going back in (%s), then %s %d s later, not stuck at the door",
                    k.shutBy, Mv.markSeenText(seen), off and "walked off" or "stood idle", math.floor((elapsed - k.refusedAt) / 1000)))
            end
            if elapsed - k.refusedAt > P.keep.markIdleMs then
                return done("WARN", "refused at the closet door marked Private, but still pressing at it " .. P.keep.markIdleMs / 1000 .. " s later: " .. W.explain(m.uid))
            end
            return nil
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            Mv.unmark(ctx)
            P.restoreSandbox(ctx)
            if s.m5 then
                W.clearOrder(s.m5.uid)
                if not P.inCloset(s.m5.uid, s.m5.closet) then s.m6out = true end
            end
            local phase = s.m6 and s.m6.phase or "?"
            return "never refused at the closet door marked Private (" .. phase .. "): " .. (s.m5 and W.explain(s.m5.uid) or "no resident")
        end }

    -- M6b: the same door marked Private and left open, the resident (outside it after M6) sent in again: judged by the
    -- open-door rule (decided 2026-09-28: a marker holds at an open door too), the same as M4. Held back before the step
    -- (the open-door check's own hold) and never in: PASS; in and walked back out by the walk-in watch: WARN; still in
    -- openDoorLimit after: FAIL. M6's pathfinder block on that edge (DM.known, 60 s) is lifted first (its marker is gone:
    -- DM.sweepKnown), so the pathfinder doesn't keep them off the door and a refusal is the check's own.
    steps[#steps + 1] = { id = "M6b resident refused at open private door", needs = "door_marks",
        timeoutMs = P.keep.markOrderMs + P.keep.markHoldMs + P.openDoorLimit() + P.keep.markIdleMs + 20000, timeoutStatus = "WARN",
        skipIf = function(ctx)
            local s = S(ctx)
            if s.m5 == nil or not s.m6out then return "the resident didn't end M6 outside the closet (see M5, M6)" end
        end,
        start = function(ctx)
            local s = S(ctx)
            local m = s.m5
            local DM = J.DoorMarks
            Mv.unmark(ctx)
            if DM and type(DM.sweepKnown) == "function" then pcall(DM.sweepKnown, J.nowMs()) end
            local okM, why = Mv.mark(ctx, { m.closet.door }, "private", function() return m.inside end)
            if not okM then return "SKIP", why end
            local okD, whyD = W.setDoor(m.closet.door, { open = true })
            if not okD then Mv.unmark(ctx) return "SKIP", "couldn't open the closet door: " .. tostring(whyD) end
            s.m6b = { since = J.nowMs() }
            local okO, whyO = W.order(m.uid, m.inside, P.keep.markOrderMs)
            if not okO then Mv.unmark(ctx) return "SKIP", "A-Life refused the order: " .. tostring(whyO) end
        end,
        check = function(ctx, elapsed) return P.m6bJudge(ctx, S(ctx), elapsed) end,
        onTimeout = function(ctx)
            local s = S(ctx)
            Mv.unmark(ctx)
            P.restoreSandbox(ctx)
            if s.m5 then W.clearOrder(s.m5.uid) end
            return "never refused at the closet's open door marked Private: " .. (s.m5 and W.explain(s.m5.uid) or "no resident")
        end }
    return steps
end

F.station{ id = "keepout", nameKey = "IGUI_ALJ_FullTest_Station_Keepout", order = 25, part = 2, needs = { "base" }, residents = true, minutes = 10, player = "visible",
    build = function() return keepoutSteps() end }

return P
