-- Full test, part 2 helpers (J.FullTestMoves, also F.Mv): what the pathfinding, keep-out, break-in, mission and trader
-- stations share (Services/FullTestPaths.lua, FullTestBreach.lua, FullTestTrips.lua).
--   * pure pieces (plain tables in, answers out, for the offline tests): which doors and windows a room has, what a
--     house set-up asks of each opening, what broke between two readings, a spot behind a walker, a corridor tile,
--     whether a far walk's leg was left up in the air;
--   * pins and temporary posts for one resident at a time (the old pin and every post are undo entries);
--   * two step builders: a resident walking somewhere (walkStep), and a test NPC spawned (or reused), checked on
--     screen and for its attitude, then set up and watched (npcStep). A setup that can't be made is a SKIP, never a FAIL.
-- Every number here is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
local J = ProjectALifeJimmy

local F = J.FullTest
local W = F.W
local T = J.SelfTest

local Mv = J.FullTestMoves or {}
J.FullTestMoves = Mv
F.Mv = Mv

Mv.arrive = 2           -- tiles: a walk counts as there
Mv.stillTiles = 0.5     -- moved less than this over stillMs: holding still
Mv.stillMs = 5000
Mv.spawnMs = 45000      -- a test NPC must turn up within this after the spawn (else SKIP: the setup failed, not the feature)
Mv.presentMs = 30000    -- and come on screen within this after that
Mv.clearAround = 25     -- stray zombies removed this far round a test NPC once it's ready (A-Life would go and fight them)
Mv.postGap = 3          -- a temporary post keeps this far (in steps) from every other post (removePost takes the nearest within 2)

local function R() return J.Residents end

-- ---------------------------------------------------------------- small things
function Mv.state(ctx)
    local st = tostring(ctx.ft.station or "?")
    ctx.ft.s[st] = ctx.ft.s[st] or {}
    return ctx.ft.s[st]
end

function Mv.name(uid) return T.nameOf(W.record(uid) or { uid = uid }) end

function Mv.key(e)
    return string.format("%s:%d,%d,%d,%s", tostring(e.what or "?"), math.floor(e.x), math.floor(e.y), math.floor(tonumber(e.z) or 0), e.north and "n" or "w")
end

function Mv.xyz(p) return W.pointsText({ p }) end

-- Is the straight line between two tiles free of walls and closed doors (the engine's movement test, as Residents'
-- mover reads it)? True when the game can't say.
function Mv.lineClear(a, b)
    if LosUtil == nil or type(LosUtil.lineClearCollide) ~= "function" then return true end
    local ok, blocked = pcall(LosUtil.lineClearCollide, math.floor(b.x), math.floor(b.y), math.floor(tonumber(b.z) or 0),
        math.floor(a.x), math.floor(a.y), math.floor(tonumber(a.z) or 0), false)
    return not ok or blocked ~= true
end

-- Is (x, y) on the spot's side of every wall (same floor): its tile, the spot's room, or a clear line to it (an open
-- doorway)? 2 tiles in a straight line reached the spot through a wall: locked own door counted a walker outside the
-- house's south wall as in, unreachable post held on the far side of the closet wall (2026-09-28). Outdoors isn't one room:
-- both tiles with no room need the clear line too (behind a fence's spot is one tile past an unstandable one, so a walker
-- stuck in front of it stood 2.0 tiles off and arrived; review 2026-09-28).
function Mv.sameSide(x, y, z, spot)
    local fx, fy, fz = math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)
    local tx, ty, tz = math.floor(spot.x), math.floor(spot.y), math.floor(tonumber(spot.z) or 0)
    if fx == tx and fy == ty and fz == tz then return true end
    local room = Mv.roomIdAt(fx, fy, fz)
    if room ~= nil and room == Mv.roomIdAt(tx, ty, tz) then return true end
    return Mv.lineClear({ x = fx, y = fy, z = fz }, { x = tx, y = ty, z = tz })
end

-- Is the NPC on screen within tol of the spot's tile centre (and on its floor when sameFloor), on the spot's side of
-- every wall (Mv.sameSide, when on its floor)? ok, distance, x, y, z, walled (in reach but through a wall).
function Mv.at(uid, spot, tol, sameFloor)
    local x, y, z, shell = W.pos(uid)
    if x == nil or shell == nil or type(spot) ~= "table" then return false, nil end
    local d = W.dist(x, y, math.floor(spot.x) + 0.5, math.floor(spot.y) + 0.5)
    local floor = math.floor(tonumber(spot.z) or 0)
    local floorOk = sameFloor == false or z == floor
    local ok = d <= (tol or Mv.arrive) and floorOk
    local walled = false
    if ok and z == floor and not Mv.sameSide(x, y, z, spot) then ok, walled = false, true end
    return ok, d, x, y, z, walled
end

-- A trail of positions (call every tick with the step's clock): how far it moved within the last ms (nil: not watched
-- that long yet).
function Mv.track(s, key, x, y, now)
    if x == nil then return end
    s.trail = s.trail or {}
    local t = s.trail[key] or {}
    s.trail[key] = t
    t[#t + 1] = { x = x, y = y, at = now }
    while #t > 2 and now - t[1].at > 30000 do table.remove(t, 1) end
end

function Mv.drift(s, key, ms, now)
    local t = s.trail and s.trail[key]
    if t == nil or #t == 0 or now - t[1].at < ms then return nil end
    local last, most = t[#t], 0
    for i = #t, 1, -1 do
        if now - t[i].at > ms then break end
        most = math.max(most, W.dist(t[i].x, t[i].y, last.x, last.y))
    end
    return most
end

-- Hostile to you (A-Life's own answer), or (withBase) between it and one of the test base's residents, either way round:
-- a test NPC must be neither. Relations.status reads the first one's faction relations and grudges
-- (ALifeRelations.lua:107-133): the keepout intruder counted the residents hostile while they didn't count it so, and
-- would have started a fight keep-out stands aside for (triage 2026-09-28). Its own view is asked only within
-- Mv.hostileReach of that resident: an NPC at the break-in house, far from them, can't pick a fight with them, and a
-- respawn there would only cost a SKIP.
Mv.hostileReach = 60
function Mv.hostile(ctx, uid, withBase)
    local relations = ProjectALife and ProjectALife.Relations
    local record = W.record(uid)
    if relations == nil or record == nil then return false end
    if type(relations.hostileToPlayer) == "function" then
        local ok, h = pcall(relations.hostileToPlayer, record, ctx.player)
        if ok and h == true then return true, "you" end
    end
    if withBase and type(relations.status) == "function" then
        local x, y = W.pos(uid)
        for _, r in ipairs(F.residents(ctx)) do
            local ok, st = pcall(relations.status, r, record)
            if ok and st == "hostile" then return true, "the residents" end
            local rx, ry = W.pos(r.uid)
            if x and rx and W.dist(x, y, rx, ry) <= Mv.hostileReach then
                local okT, theirs = pcall(relations.status, record, r)
                if okT and theirs == "hostile" then return true, "the residents (in its eyes)" end
            end
        end
    end
    return false
end

-- Global counters, snapshotted together: Residents' mover, the move watch and the stuck announcements.
function Mv.snapMoves(ctx, name)
    local mover = R() and R().mover
    W.snap(ctx, name .. ":mover", mover and mover.metrics)
    W.snap(ctx, name .. ":watch", J.MoveWatch and J.MoveWatch.metrics)
    W.snap(ctx, name .. ":announce", R() and R().announce and R().announce.metrics)
end

function Mv.movesDelta(ctx, name)
    local mover = R() and R().mover
    local mm = mover and mover.metrics
    local wm = J.MoveWatch and J.MoveWatch.metrics
    local am = R() and R().announce and R().announce.metrics
    return { detours = W.delta(ctx, name .. ":mover", mm, "detours"), moved = W.delta(ctx, name .. ":mover", mm, "moved"),
        unreachable = W.delta(ctx, name .. ":mover", mm, "unreachable"), leaderReleased = W.delta(ctx, name .. ":mover", mm, "leaderReleased"),
        stuck = W.delta(ctx, name .. ":watch", wm, "stuck"), recovered = W.delta(ctx, name .. ":watch", wm, "recovered"),
        atDoor = W.delta(ctx, name .. ":watch", wm, "atDoor"), recoveredAtDoor = W.delta(ctx, name .. ":watch", wm, "recoveredAtDoor"),
        said = W.delta(ctx, name .. ":announce", am, "stuck") }
end

function Mv.movesText(d)
    local parts = {}
    for _, k in ipairs({ "detours", "moved", "unreachable", "stuck", "recovered" }) do
        if (d[k] or 0) ~= 0 then parts[#parts + 1] = k .. " " .. d[k] end
    end
    return #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or ""
end

-- One resident's own share of those counters (they're every resident's: a second resident moving during a walk was
-- counted in the walker's line, triage 2026-09-28). Sampled every tick from the walker's own state: a new detour
-- (Mover.detours), a spot newly set aside for them (Mover.unreachable: new, or noted again), and a move watch stuck episode
-- of theirs begun since the watch started (kept as its record and flaggedAtMs: it recovered once the move watch cleared
-- that flaggedAtMs, which it does only on a recovery). Start with Mv.ownWatch(uid, now); call Mv.noteOwn(c) every tick.
function Mv.ownWatch(uid, now)
    local c = { uid = uid, startMs = now or J.nowMs(), detours = 0, unreachable = 0, aside = {}, episodes = {} }
    local M = R() and R().mover
    local mine = M and type(M.unreachable) == "table" and M.unreachable[uid] or nil
    for key, untilMs in pairs(type(mine) == "table" and mine or {}) do c.aside[key] = untilMs end   -- (set aside before: not theirs to count)
    c.lastDetour = M and type(M.detours) == "table" and M.detours[uid] or nil
    return c
end

function Mv.noteOwn(c)
    if type(c) ~= "table" or c.uid == nil then return end
    local M = R() and R().mover
    local detour = M and type(M.detours) == "table" and M.detours[c.uid] or nil
    if detour ~= nil and detour ~= c.lastDetour then c.detours = c.detours + 1 end
    c.lastDetour = detour
    local mine = M and type(M.unreachable) == "table" and M.unreachable[c.uid] or nil
    for key, untilMs in pairs(type(mine) == "table" and mine or {}) do
        if c.aside[key] ~= untilMs then c.aside[key] = untilMs c.unreachable = c.unreachable + 1 end
    end
    local moves = J.MoveWatch and J.MoveWatch.moves
    local rec = type(moves) == "table" and moves[c.uid] or nil
    local at = type(rec) == "table" and tonumber(rec.flaggedAtMs) or nil
    if at ~= nil and at >= c.startMs then
        local seen = false
        for _, e in ipairs(c.episodes) do if e.rec == rec and e.at == at then seen = true end end
        if not seen then c.episodes[#c.episodes + 1] = { rec = rec, at = at, atDoor = rec.atDoor and true or nil } end
    end
end

-- { detours, unreachable, stuck, recovered, atDoor } from Mv.noteOwn's samples.
function Mv.ownCounts(c)
    local out = { detours = 0, unreachable = 0, stuck = 0, recovered = 0, atDoor = 0 }
    if type(c) ~= "table" then return out end
    out.detours, out.unreachable = c.detours or 0, c.unreachable or 0
    for _, e in ipairs(c.episodes or {}) do
        out.stuck = out.stuck + 1
        if e.atDoor then out.atDoor = out.atDoor + 1 end
        if e.rec.flaggedAtMs ~= e.at then out.recovered = out.recovered + 1 end
    end
    return out
end

-- " (their own: detours 1, set aside 2, stuck 1, recovered 0)", or "" when nothing happened.
function Mv.ownText(c)
    local n = Mv.ownCounts(c)
    if n.detours == 0 and n.unreachable == 0 and n.stuck == 0 then return "" end
    local parts = {}
    if n.detours > 0 then parts[#parts + 1] = "detours " .. n.detours end
    if n.unreachable > 0 then parts[#parts + 1] = "set aside " .. n.unreachable end
    if n.stuck > 0 then parts[#parts + 1] = string.format("stuck %d%s, recovered %d", n.stuck, n.atDoor > 0 and (" (" .. n.atDoor .. " at a closed door)") or "", n.recovered) end
    return " (their own: " .. table.concat(parts, ", ") .. ")"
end

-- ---------------------------------------------------------------- pure geometry
-- A point back tiles behind a walker, on the line from where it's heading (the base) through it.
function Mv.behind(walker, goal, back)
    local dx, dy = walker.x - goal.x, walker.y - goal.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then return { x = math.floor(walker.x), y = math.floor(walker.y) } end
    return { x = math.floor(walker.x + dx / len * back), y = math.floor(walker.y + dy / len * back) }
end

-- A tile in a 1-wide corridor (open itself and both ways along, blocked both sides across), and a point 5 along it.
-- openSet: "x,y,z" -> true; tiles: candidates { x, y, z }.
function Mv.corridor(openSet, tiles)
    for _, t in ipairs(tiles or {}) do
        local function open(dx, dy) return openSet[(t.x + dx) .. "," .. (t.y + dy) .. "," .. t.z] == true end
        if open(1, 0) and open(-1, 0) and open(2, 0) and not open(0, 1) and not open(0, -1) then return t, { x = t.x + 5, y = t.y, z = t.z } end
        if open(0, 1) and open(0, -1) and open(0, 2) and not open(1, 0) and not open(-1, 0) then return t, { x = t.x, y = t.y + 5, z = t.z } end
    end
    return nil
end

-- The room of a square as the game's exact text (J.roomKey), or nil outdoors / not loaded. Never tostring(getRoomID()):
-- a room id is a long past 2^53, and neighbouring rooms' ids read as one double (the base house's five rooms surveyed as
-- three, and a walker a wall away passed P.inRoom).
function Mv.roomIdAt(x, y, z)
    return J.roomKey(W.square(x, y, z))
end

-- The squares either side of a door or window edge (it sits on its square's north or west edge).
function Mv.sides(e)
    if e.north then return { x = e.x, y = e.y }, { x = e.x, y = e.y - 1 } end
    return { x = e.x, y = e.y }, { x = e.x - 1, y = e.y }
end

-- The doors (or windows) of a room: roomAt(x, y, z) -> room id or nil.
function Mv.edgesOfRoom(list, roomId, roomAt)
    local out = {}
    for _, e in ipairs(list or {}) do
        local a, b = Mv.sides(e)
        if roomAt(a.x, a.y, e.z) == roomId or roomAt(b.x, b.y, e.z) == roomId then out[#out + 1] = e end
    end
    return out
end

-- A doorless way out of a room: one of its tiles (tiles: { x, y, z, room }) next to a square of another room, or
-- outdoors, with no wall, door or window between them. roomAt(x, y, z) -> room id or nil; somethingBetween(ax, ay,
-- bx, by, z) -> bool. Returns that other square, or nil.
function Mv.doorlessGap(tiles, roomId, roomAt, somethingBetween)
    for _, t in ipairs(tiles or {}) do
        if t.room == roomId then
            for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                local nx, ny = t.x + d[1], t.y + d[2]
                if roomAt(nx, ny, t.z) ~= roomId and not somethingBetween(t.x, t.y, nx, ny, t.z) then return { x = nx, y = ny, z = t.z } end
            end
        end
    end
    return nil
end

-- The outside square of an exterior door or window (the side that's outdoors), or nil. outdoorAt(x, y, z) -> bool.
function Mv.outsideOf(e, outdoorAt)
    local a, b = Mv.sides(e)
    if outdoorAt(a.x, a.y, e.z) then return { x = a.x, y = a.y, z = e.z or 0 } end
    if outdoorAt(b.x, b.y, e.z) then return { x = b.x, y = b.y, z = e.z or 0 } end
    return nil
end

-- A far walk's leg left up in the air: a spot above the ground floor with no building under it (Server.lua R.walk
-- keeps the target's z for every leg). buildingAt(x, y) -> anything or nil.
function Mv.legInAir(spot, buildingAt)
    if type(spot) ~= "table" or math.floor(tonumber(spot.z) or 0) <= 0 then return false end
    return buildingAt(math.floor(spot.x), math.floor(spot.y)) == nil
end

-- ---------------------------------------------------------------- doors and windows of a house
-- What a house set-up asks of each opening: spec = { doors = "closed" | "locked" | "open", windows = "closed" | "locked",
-- keep = { [Mv.key(e)] = want } }. A "locked" window is perma-locked (a plain lock doesn't stop anyone: ToggleWindow
-- clears it). Returns { { e = entry, want = {...} } }.
function Mv.houseWants(edges, spec)
    local out = {}
    local keep = spec.keep or {}
    for _, e in ipairs(edges.doors or {}) do
        local want
        if spec.doors == "locked" then want = { open = false, locked = true }
        elseif spec.doors == "open" then want = { open = true, locked = false }
        else want = { open = false, locked = false } end
        out[#out + 1] = { e = e, want = keep[Mv.key(e)] or want }
    end
    for _, e in ipairs(edges.windows or {}) do
        local want
        if spec.windows == "locked" then want = { open = false, smashed = false, locked = true, permaLocked = true }
        else want = { open = false, smashed = false, locked = false, permaLocked = false } end
        out[#out + 1] = { e = e, want = keep[Mv.key(e)] or want }
    end
    return out
end

-- Set a house up. Returns ok, what couldn't be set (text list).
function Mv.applyHouse(edges, spec, by)
    local failed = {}
    for _, item in ipairs(Mv.houseWants(edges, spec)) do
        local e = item.e
        local ok, why
        if e.what == "window" then ok, why = W.setWindow(e, item.want, by) else ok, why = W.setDoor(e, item.want) end
        if not ok then failed[#failed + 1] = Mv.key(e) .. " (" .. tostring(why) .. ")" end
    end
    return #failed == 0, failed
end

-- How every opening is now: { [key] = state (with what) | false (gone: broken down) }; unloaded ones are left out.
function Mv.readAll(list)
    local out = {}
    for _, e in ipairs(list or {}) do
        local st = W.readOpening(e)
        if st ~= nil then st.what = e.what out[Mv.key(e)] = st
        elseif W.square(e.x, e.y, e.z) ~= nil then out[Mv.key(e)] = false end
    end
    return out
end

-- What changed between two readings (Mv.readAll): lists of keys by what happened. Pure.
function Mv.diff(before, now)
    local d = { gone = {}, unlocked = {}, doorOpened = {}, windowOpened = {}, smashed = {}, glassOut = {}, planks = {} }
    for key, b in pairs(before or {}) do
        local n = now[key]
        if n == false and b ~= false then d.gone[#d.gone + 1] = key
        elseif type(n) == "table" and type(b) == "table" then
            if b.what == "door" then
                if b.locked and not n.locked then d.unlocked[#d.unlocked + 1] = key end
                if n.open and not b.open then d.doorOpened[#d.doorOpened + 1] = key end
            else
                if n.smashed and not b.smashed then d.smashed[#d.smashed + 1] = key end
                if n.open and not b.open then d.windowOpened[#d.windowOpened + 1] = key end
                if n.glassRemoved and not b.glassRemoved then d.glassOut[#d.glassOut + 1] = key end
            end
            if (tonumber(b.planks) or 0) > (tonumber(n.planks) or 0) then d.planks[#d.planks + 1] = key end
        end
    end
    for _, list in pairs(d) do table.sort(list) end
    return d
end

-- Damage: anything gone or smashed, planks pulled off, a locked door unlocked (unless unlocking is allowed there),
-- a perma-locked window opened. Returns a list of texts (empty: nothing broken).
function Mv.damage(before, now, opts)
    opts = opts or {}
    local d = Mv.diff(before, now)
    local out = {}
    for _, k in ipairs(d.gone) do out[#out + 1] = k .. " gone (broken down)" end
    for _, k in ipairs(d.smashed) do out[#out + 1] = k .. " smashed" end
    for _, k in ipairs(d.planks) do out[#out + 1] = k .. " lost planks" end
    if not opts.unlockOk then for _, k in ipairs(d.unlocked) do out[#out + 1] = k .. " unlocked" end end
    for _, k in ipairs(d.windowOpened) do
        if type(before[k]) == "table" and before[k].permaLocked then out[#out + 1] = k .. " opened though perma-locked" end
    end
    return out
end

-- ---------------------------------------------------------------- door and window markers (DoorMarks)
-- The edge of a door or window entry (it sits on its square's north or west edge), with the tile NPCs mustn't step
-- into (ix, iy).
function Mv.markEdge(e, ix, iy)
    return { x = math.floor(e.x), y = math.floor(e.y), z = math.floor(tonumber(e.z) or 0), side = e.north and "N" or "W", ix = ix, iy = iy }
end

-- Mark these doors and windows as kind ("keepout" | "private"), as an admin; protectedOf(e) -> { x, y } is the side NPCs
-- mustn't step into. Every marker is an undo entry. Returns ok, why.
function Mv.mark(ctx, list, kind, protectedOf)
    local DM = J.DoorMarks
    if DM == nil or type(DM.apply) ~= "function" then return false, "door markers aren't loaded" end
    local who = DM.who(ctx.player)
    who.admin = true
    for _, e in ipairs(list or {}) do
        local p = protectedOf(e)
        local edge = Mv.markEdge(e, math.floor(p.x), math.floor(p.y))
        local ok, why = DM.apply("set", { edge }, kind, e.what == "window" and "window" or "door", who, ctx.player)
        if not ok then return false, "couldn't mark " .. Mv.key(e) .. ": " .. tostring(why) end
        F.undo(ctx, { kind = "doorMarks", edges = { edge } })
    end
    return true
end

-- This station's markers removed now (their undo entries run).
function Mv.unmark(ctx)
    return F.runUndo(ctx.player, function(e) return e.kind == "doorMarks" and e.station == ctx.ft.station end)
end

-- What the markers did to this NPC since `since` (ms): refused at a marked door or window, a marked way in dropped, a
-- native climb cut, walked back out. (A refusal is a soft reroute: it never shows in A-Life's move result.)
function Mv.markSeen(uid, since)
    local DM = J.DoorMarks or {}
    local function after(map) local t = type(map) == "table" and map[uid] or nil return t ~= nil and t >= (since or 0) end
    return { refused = after(DM.refusedAt), dropped = after(DM.droppedAt), cut = after(DM.cutAt), walkedOut = after(DM.walkedOutAt) }
end

function Mv.markSeenText(seen)
    local parts = {}
    for _, k in ipairs({ "refused", "dropped", "cut", "walkedOut" }) do if seen[k] then parts[#parts + 1] = k end end
    return #parts > 0 and table.concat(parts, ", ") or "no marker refusal seen"
end

-- ---------------------------------------------------------------- pins and temporary posts
-- The post a resident is pinned to (plain data), or nil.
function Mv.pinOf(uid)
    local res = R() and R().residentOf(W.record(uid))
    local p = res and res.post
    return type(p) == "table" and { x = p.x, y = p.y, z = p.z or 0 } or nil
end

-- Their old pin comes back with the station's tidy step (once per resident and station). On the schedule a pin (and a
-- watch picked) is a locked row written through Manage.setRoster, and jimmyResident.post is nil for everyone (one store
-- per mode, §4.2): their row is remembered instead - a pin entry would reset a pin the flip to tiredness gave a locked
-- row's holder, and the flip back would then rebuild their row from nothing.
function Mv.rememberPin(ctx, uid)
    local s = Mv.state(ctx)
    s.pinned = s.pinned or {}
    if s.pinned[uid] then return end
    s.pinned[uid] = true
    if Mv.rememberRow(ctx, uid) then return end
    F.undo(ctx, { kind = "pin", uid = uid, post = Mv.pinOf(uid) or false })
end

-- Their schedule row as it is now (a copy, auto flag included, or false for none) comes back with the tidy step: once per
-- resident and station, and only where the schedule runs at the base (docs/schedule.md §2.2; one store per mode, §4.2).
function Mv.rememberRow(ctx, uid)
    local Ro = R() and R().roster
    if Ro == nil or type(Ro.on) ~= "function" or not Ro.on(ctx.base) then return false end
    local s = Mv.state(ctx)
    s.rowed = s.rowed or {}
    if s.rowed[uid] then return true end
    s.rowed[uid] = true
    local res = R().residentOf(W.record(uid))
    F.undo(ctx, { kind = "roster", uid = uid, row = res and type(res.roster) == "table" and Mv.copy(res.roster) or false })
    return true
end

function Mv.pinTo(ctx, uid, post)
    local idx = post and F.postIndex(ctx.base, post.x, post.y, post.z) or nil
    if post and idx == nil then return false, "no post at " .. Mv.xyz(post) end
    Mv.rememberPin(ctx, uid)
    local ok, why = R().manage.pin(ctx.player, uid, idx)
    return ok == true, why
end

-- Far enough (in steps) from every post of the base?
function Mv.clearOfPosts(ctx, t, gap)
    for _, p in ipairs(ctx.base and ctx.base.posts or {}) do
        if (p.z or 0) == math.floor(tonumber(t.z) or 0) and math.abs(p.x - math.floor(t.x)) + math.abs(p.y - math.floor(t.y)) < (gap or Mv.postGap) then return false end
    end
    return true
end

-- Drop the undo entries filter picks (a temporary post removed by hand: its entry would remove the nearest post).
function Mv.dropUndo(filter)
    local data = F.data()
    local keep = {}
    for _, e in ipairs(data.undo) do if not filter(e) then keep[#keep + 1] = e end end
    data.undo = keep
end

function Mv.removeTemp(ctx, uid)
    local s = Mv.state(ctx)
    local old = s.temp and s.temp[uid]
    if old == nil then return end
    local B = J.BaseAreas
    B.removePost(ctx.base.id, old.x, old.y, B.who(ctx.player), old.z)
    Mv.dropUndo(function(e) return e.kind == "post" and e.baseId == ctx.base.id and e.x == old.x and e.y == old.y and (e.z or 0) == (old.z or 0) end)
    s.temp[uid] = nil
end

local function samePoint(a, b)
    return type(a) == "table" and type(b) == "table" and math.floor(a.x) == math.floor(b.x) and math.floor(a.y) == math.floor(b.y)
        and math.floor(tonumber(a.z) or 0) == math.floor(tonumber(b.z) or 0)
end

-- The real post a resident leaves (not a temporary one) is taken off the base while they're away (parked), and put back
-- when they're sent to it again, or by the station's tidy step (undo kind "postBack"): R.layout hands a free post to the
-- first resting resident, so every walk also moved a second resident (post 2 went to Scott or Ruth each time), whose
-- moves went into the walker's counts and the detours verdict, and who could be sent into a room the step had sealed
-- (triage 2026-09-28, "a temporary post frees post 2"). Every real post a resident leaves stays parked (a list per
-- resident: with one, stairs down parked post 3 and the next walk couldn't park post 2, which went to a resting resident
-- again; review 2026-09-28); its name, and its place in the list (s.postOrder: the base's posts in order when the first was
-- parked), go back with it.
local function postKey(p) return math.floor(p.x) .. "," .. math.floor(p.y) .. "," .. math.floor(tonumber(p.z) or 0) end

function Mv.parkedAt(ctx, uid, spot)
    local s = Mv.state(ctx)
    for i, keep in ipairs(s.parked and s.parked[uid] or {}) do if samePoint(keep, spot) then return keep, i end end
    return nil
end

function Mv.park(ctx, uid, post)
    local s = Mv.state(ctx)
    s.parked = s.parked or {}
    local B = J.BaseAreas
    local i = F.postIndex(ctx.base, post.x, post.y, post.z or 0)
    if i == nil then return false end
    s.postOrder = s.postOrder or {}
    local order = s.postOrder[ctx.base.id]
    if order == nil then
        order = {}
        for _, q in ipairs(ctx.base.posts) do order[#order + 1] = postKey(q) end
        s.postOrder[ctx.base.id] = order
    end
    local p = ctx.base.posts[i]
    local key, known = postKey(p), false
    for _, k in ipairs(order) do if k == key then known = true end end
    if not known then order[#order + 1] = key end
    local keep = { x = p.x, y = p.y, z = p.z or 0, name = p.name, order = order }
    local ok = B.removePost(ctx.base.id, p.x, p.y, B.who(ctx.player), p.z or 0)
    if not ok then return false end
    s.parked[uid] = s.parked[uid] or {}
    table.insert(s.parked[uid], keep)
    F.undo(ctx, { kind = "postBack", baseId = ctx.base.id, x = keep.x, y = keep.y, z = keep.z, name = keep.name, order = Mv.copy(order) })
    return true
end

-- Put a parked post back in its place (spot: that one; nil: the last parked; its undo entry goes). Returns the post, or nil.
function Mv.unpark(ctx, uid, spot)
    local s = Mv.state(ctx)
    local list = s.parked and s.parked[uid] or {}
    local keep, i
    if spot ~= nil then keep, i = Mv.parkedAt(ctx, uid, spot) else keep, i = list[#list], #list end
    if keep == nil then return nil end
    table.remove(list, i)
    Mv.dropUndo(function(e) return e.kind == "postBack" and e.baseId == ctx.base.id and e.x == keep.x and e.y == keep.y and (e.z or 0) == (keep.z or 0) end)
    return F.undoKinds.postBack({ baseId = ctx.base.id, x = keep.x, y = keep.y, z = keep.z, name = keep.name, order = keep.order }, ctx.player) and keep or nil
end

-- Send a resident to a spot as their pinned post: an existing post there, or a temporary one (their last temporary one
-- goes first, so nobody else takes it). Post and pin in one go, so no unpinned resident fills the new post first. The real
-- post they leave is parked (Mv.park) until they're sent back to it. Returns the post, or nil, why.
function Mv.postFor(ctx, uid, spot)
    local s = Mv.state(ctx)
    s.temp = s.temp or {}
    local from = Mv.pinOf(uid)
    if samePoint(from, s.temp[uid]) then from = nil end   -- (a temporary one: removed, never parked)
    Mv.removeTemp(ctx, uid)
    if Mv.parkedAt(ctx, uid, spot) then Mv.unpark(ctx, uid, spot) end
    local post
    if F.postIndex(ctx.base, spot.x, spot.y, spot.z or 0) then
        post = { x = math.floor(spot.x), y = math.floor(spot.y), z = math.floor(tonumber(spot.z) or 0) }
    else
        local why
        post, why = F.addPost(ctx, spot.x, spot.y, spot.z or 0)
        if post == nil then return nil, "couldn't add a post there: " .. tostring(why) end
        s.temp[uid] = { x = post.x, y = post.y, z = post.z or 0 }
    end
    -- (parked before the pin: the pin's reassign runs at once, and would hand the free post out first)
    local parked = from ~= nil and not samePoint(from, post) and Mv.park(ctx, uid, from)
    local ok, whyP = Mv.pinTo(ctx, uid, post)
    if not ok then
        if parked then Mv.unpark(ctx, uid) end
        return nil, "couldn't pin " .. Mv.name(uid) .. ": " .. tostring(whyP)
    end
    return post
end

-- The spot the base's layout gives a resident now.
function Mv.layoutSpot(ctx, uid)
    local list = {}
    for _, r in ipairs(F.residents(ctx)) do
        if type(r.memory) == "table" and r.memory.jimmyMission == nil then list[#list + 1] = r end
    end
    local ok, layout = pcall(R().layout, ctx.base, list)
    local place = ok and type(layout) == "table" and layout[uid] or nil
    return place and place.spot, place and place.hasPost
end

-- ---------------------------------------------------------------- undo kinds (part 2)
-- A schedule row back as it was: written straight into the record under its revision - with its auto flag, which
-- Manage.setRoster's validate strips (an edit locks a row, §2A.2): going through it brought every auto row the deal step
-- had recorded back Locked - then one light retag (Sh.retagChanged), as an Apply ends. false: no row.
F.undoKinds.roster = function(e)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = reg and reg.read(e.uid)
    local res = record and R() and R().residentOf(record)
    if res == nil then return true, "not a resident any more" end
    local row = type(e.row) == "table" and Mv.copy(e.row) or nil
    local ok = reg.update(e.uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory.jimmyResident = type(r.memory.jimmyResident) == "table" and r.memory.jimmyResident or {}
        r.memory.jimmyResident.roster = row
    end) ~= nil
    if ok then
        local base = J.BaseAreas and J.BaseAreas.base(res.baseId)
        if base ~= nil and R().shifts ~= nil and type(R().shifts.retagChanged) == "function" then pcall(R().shifts.retagChanged, base) end
    end
    return ok, ok and nil or "record busy", not ok
end

F.undoKinds.pin = function(e)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = reg and reg.read(e.uid)
    local res = record and R() and R().residentOf(record)
    if res == nil then return true, "not a resident any more" end
    local post = type(e.post) == "table" and e.post or nil
    local ok = reg.update(e.uid, record.revision, function(r)
        r.memory.jimmyResident.post = post and { x = post.x, y = post.y, z = post.z or 0 } or nil
    end) ~= nil
    if ok then pcall(R().reassign, res.baseId) end
    return ok, ok and nil or "record busy", not ok
end

-- A parked post back on the base, in its place (its name too): addPost puts it at the end, and a post 2 that came back
-- after post 3 was post 3 from then on - on a kept base P.groundPost (ctx.posts[2], rebuilt from the live list) read the
-- upstairs post and the ground-floor steps SKIPped, and the "Guard post N" labels swapped (review 2026-09-28). It goes
-- before the first post that came after it in e.order. Already there counts as done.
F.undoKinds.postBack = function(e, player)
    local B = J.BaseAreas
    local base = B and B.base(e.baseId)
    if base == nil then return true, "base gone" end
    if F.postIndex(base, e.x, e.y, e.z) then return true, "already there" end
    local post, why = B.addPost(e.baseId, e.x, e.y, e.z or 0, B.who(player))
    if post == nil then return false, tostring(why) end
    local rank = {}
    for i, k in ipairs(type(e.order) == "table" and e.order or {}) do rank[k] = i end
    local mine, at = rank[postKey(e)], F.postIndex(base, e.x, e.y, e.z)
    if mine and at then
        for i, p in ipairs(base.posts) do
            if i ~= at and (rank[postKey(p)] or math.huge) > mine then
                if i < at then table.insert(base.posts, i, table.remove(base.posts, at)) end
                break
            end
        end
    end
    if e.name ~= nil and type(B.namePost) == "function" then pcall(B.namePost, e.baseId, e.x, e.y, e.z or 0, e.name, B.who(player)) end
    return true
end

-- One memory field put back as it was (only what a step changed on purpose, e.g. jimmyNeeds for a tired guard).
F.undoKinds.memoryField = function(e)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = reg and reg.read(e.uid)
    if record == nil then return true, "gone" end
    local ok = reg.update(e.uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory[e.field] = e.value ~= false and e.value or nil
    end) ~= nil
    return ok, ok and nil or "record busy", not ok
end

F.undoKinds.job = function(e, player)
    local M = R() and R().manage
    if M == nil or W.record(e.uid) == nil then return true, "gone" end
    pcall(M.setJob, player, e.uid, nil)
    return true
end

function Mv.copy(v, depth)
    if type(v) ~= "table" or (depth or 0) > 6 then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = Mv.copy(x, (depth or 0) + 1) end
    return out
end

-- Change one memory field of an NPC (fresh read, revision-checked), remembering its old value for the tidy step.
function Mv.setField(ctx, uid, field, value)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = reg and reg.read(uid)
    if record == nil then return false end
    local memory = type(record.memory) == "table" and record.memory or {}
    local s = Mv.state(ctx)
    s.fields = s.fields or {}
    local key = uid .. "." .. field
    if not s.fields[key] then
        s.fields[key] = true
        F.undo(ctx, { kind = "memoryField", uid = uid, field = field, value = memory[field] ~= nil and Mv.copy(memory[field]) or false })
    end
    return reg.update(uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory[field] = Mv.copy(value)
    end) ~= nil
end

-- ---------------------------------------------------------------- places
-- A tile on open ground near (x, y) that A-Life will spawn on: outdoors, standable, dry, 10+ tiles from every base.
function Mv.spawnSpot(x, y, r)
    return W.outdoorTileNear(x, y, r or 6, { baseMargin = 10 })
end

-- A point dist tiles out from a rectangle's side (E, W, S, N), level with its middle.
function Mv.sidePoint(rect, side, dist)
    local cx, cy = F.Sites.centre(rect)
    if side == "E" then return rect.x2 + dist, cy end
    if side == "W" then return rect.x1 - dist, cy end
    if side == "S" then return cx, rect.y2 + dist end
    return cx, rect.y1 - dist
end
Mv.opposite = { E = "W", W = "E", S = "N", N = "S" }

-- The base's grounds (the building plus Sites.grounds).
function Mv.grounds(ctx) return F.Sites.grow(ctx.rect, F.Sites.grounds) end

-- An outdoor tile in the test base's grounds near (x, y).
function Mv.yardTileNear(ctx, x, y, r)
    local B = J.BaseAreas
    for ring = 0, r or 3 do
        local spot = W.outdoorTileNear(x, y, ring, { allowBase = true })
        if spot then
            local base = B.baseAt(spot.x, spot.y, 0)
            if base and base.id == ctx.base.id then return spot end
        end
    end
    return nil
end

-- The player somewhere in the grounds on a side (visible; residents and keep-out see you there).
function Mv.standAt(ctx, side, gap)
    local x, y = Mv.sidePoint(ctx.rect, side, gap or 4)
    local spot = Mv.yardTileNear(ctx, x, y, 4)
    if spot then W.teleport(ctx.player, spot.x, spot.y, 0) end
    return spot
end

-- ---------------------------------------------------------------- stuck episodes set aside
-- A walk held up on purpose (walkStep movesAside): its walker's own move watch stuck episode, if one began during the
-- walk (s.walk.startMs), kept once in s.movesAside.episodes as its move watch record and flaggedAtMs. Not one from before
-- the walk (moving again during it is an ordinary recovery), not one waiting at a closed door (the detours verdict leaves
-- those out already), and nobody else's: the move watch's counters are everyone's, so a time window dropped them all.
function Mv.noteAside(s)
    local w = s.walk
    if w == nil or w.uid == nil or w.startMs == nil then return end   -- (only a walk that got going)
    local moves = J.MoveWatch and J.MoveWatch.moves
    local rec = type(moves) == "table" and moves[w.uid] or nil
    local at = type(rec) == "table" and tonumber(rec.flaggedAtMs) or nil
    if at == nil or at < w.startMs or rec.atDoor then return end
    s.movesAside = s.movesAside or { episodes = {} }
    local list = s.movesAside.episodes
    for _, e in ipairs(list) do if e.rec == rec and e.at == at then return end end
    list[#list + 1] = { rec = rec, at = at }
end

-- The episodes set aside, counted for the detours verdict: { stuck, recovered }. The move watch clears a record's
-- flaggedAtMs only when that episode recovers (counting it in metrics.recovered); an episode that ended, or whose record
-- a new shell replaced, keeps it. So these match what the station's counters hold for them, whenever they're read.
function Mv.asideCounts(aside)
    local out = { stuck = 0, recovered = 0 }
    for _, e in ipairs(type(aside) == "table" and aside.episodes or {}) do
        out.stuck = out.stuck + 1
        if e.rec.flaggedAtMs ~= e.at then out.recovered = out.recovered + 1 end
    end
    return out
end

-- ---------------------------------------------------------------- step builders
-- A resident walks somewhere. opts: id, who(ctx, s) -> uid, go(ctx, s, uid) -> spot | nil, why (the set-up: posts,
-- pins, doors), tol (tiles), sameFloor (default true), timeoutMs, timeoutStatus, needs, skipIf,
-- watch(ctx, s, uid, elapsed) (every tick), judge(ctx, s, uid, spot, elapsed) -> nil (keep watching) | status, detail
-- (once there; without one: PASS), finally(ctx, s, uid) (after the step, whatever happened); movesAside = true: the
-- walk is held up on purpose (doors locked), so the walker's own move watch stuck episodes that begin during it are kept
-- in s.movesAside (Mv.noteAside) for the station's detours verdict to leave out (Mv.asideCounts).
-- The counts a walk's lines give are the walker's own (s.walk.own: Mv.ownWatch / Mv.noteOwn), and a walker within tol
-- but through a wall (Mv.at's walled) isn't there: the timeout says how long they stood so.
function Mv.walkStep(opts)
    local step = { id = opts.id, needs = opts.needs == nil and "residents" or opts.needs or nil, skipIf = opts.skipIf,
        timeoutMs = opts.timeoutMs or 90000, timeoutStatus = opts.timeoutStatus, opts = opts }   -- (opts: for the offline tests)
    local function done(ctx, st, detail)
        local s = Mv.state(ctx)
        if opts.finally then pcall(opts.finally, ctx, s, s.walk and s.walk.uid) end
        return st, detail
    end
    step.start = function(ctx)
        local s = Mv.state(ctx)
        s.walk = {}
        local okW, uid = pcall(opts.who, ctx, s)
        if not okW or uid == nil or W.record(uid) == nil then return done(ctx, "SKIP", "nobody to walk" .. (okW and "" or (": " .. tostring(uid)))) end
        s.walk.uid = uid
        if type(F.keepClear) == "function" then pcall(F.keepClear, ctx, true) end   -- (no stray zombie at the base to pull them off the walk)
        local ok, spot, why = pcall(opts.go, ctx, s, uid)
        if not ok then return done(ctx, "FAIL", "error setting up: " .. tostring(spot)) end
        if type(spot) ~= "table" then return done(ctx, "SKIP", "couldn't set up: " .. tostring(why)) end
        s.walk.spot, s.walk.startMs = spot, J.nowMs()   -- (the move watch's clock)
        s.walk.own = Mv.ownWatch(uid, s.walk.startMs)
        Mv.snapMoves(ctx, "walk")
    end
    step.check = function(ctx, elapsed)
        local s = Mv.state(ctx)
        local w = s.walk
        if opts.movesAside then Mv.noteAside(s) end
        Mv.noteOwn(w.own)
        local x, y = W.pos(w.uid)
        Mv.track(s, w.uid, x, y, elapsed)
        if opts.watch then pcall(opts.watch, ctx, s, w.uid, elapsed) end
        local there, _, ax, ay, _, walled = Mv.at(w.uid, w.spot, opts.tol or Mv.arrive, opts.sameFloor ~= false)
        if walled then
            w.walled = w.walled or { since = elapsed }
            w.walled.x, w.walled.y, w.walled.last = ax, ay, elapsed
        end
        if not there then return nil end
        if opts.judge then
            local okJ, st, detail = pcall(opts.judge, ctx, s, w.uid, w.spot, elapsed)
            if not okJ then return done(ctx, "FAIL", "error: " .. tostring(st)) end
            if st == nil then return nil end
            return done(ctx, st, detail)
        end
        return done(ctx, "PASS", string.format("%s reached %s in %d s%s", Mv.name(w.uid), Mv.xyz(w.spot), math.floor(elapsed / 1000),
            Mv.ownText(w.own)))
    end
    step.onTimeout = function(ctx)
        local s = Mv.state(ctx)
        local w = s.walk or {}
        local _, d = Mv.at(w.uid, w.spot, 0, false)
        if opts.movesAside then Mv.noteAside(s) end
        Mv.noteOwn(w.own)
        if opts.finally then pcall(opts.finally, ctx, s, w.uid) end
        local wall = w.walled and string.format("; within %.1f tiles but through a wall (another room, no clear line) at %s for %d s", opts.tol or Mv.arrive,
            Mv.xyz({ x = w.walled.x, y = w.walled.y }), math.floor((w.walled.last - w.walled.since) / 1000)) or ""
        return string.format("%s not at %s after %d s (%s tiles off%s%s): %s", Mv.name(w.uid), Mv.xyz(w.spot or { x = 0, y = 0 }),
            math.floor(step.timeoutMs / 1000), d and string.format("%.1f", d) or "?", Mv.ownText(w.own), wall, W.explain(w.uid))
    end
    return step
end

-- A test NPC. opts: id, key, args(ctx, s) -> spawn args (x, y, z, mode...) | nil, why; reuse(ctx, s) -> uid (skip the
-- spawn); friendly = true (never hostile to you or the residents: respawned once, then SKIP; "you": to you only, away from
-- the base); motive = "raid" | "loot"
-- (SKIP unless J.breachMotive says so); ready(ctx, s, uid) -> nil | status, detail (the set-up once it's on screen:
-- orders, locks); watch(ctx, s, uid, t) -> nil | status, detail (t: ms since ready); report = ms (then final(ctx, s, uid)
-- judges); watchMs = ms (then onTimeout(ctx, s, uid) -> detail[, status], with timeoutStatus unless it names one); needs,
-- skipIf; purge = true: the test NPC is removed as soon as the step ends, however it ends (a leftover intruder fought the
-- next steps' NPCs, spawned 4 tiles from it; triage 2026-09-28).
function Mv.npcStep(opts)
    local observe = opts.report or opts.watchMs or 60000
    local step = { id = opts.id, needs = opts.needs, skipIf = opts.skipIf, timeoutStatus = opts.timeoutStatus, zombies = opts.zombies,
        timeoutMs = Mv.spawnMs + Mv.presentMs + observe + 10000, opts = opts }   -- (opts: for the offline tests)
    local function over(ctx, s, uid)
        local okT, detail, st = pcall(opts.onTimeout or function() return "nothing happened" end, ctx, s, uid)
        return (okT and st) or opts.timeoutStatus or "FAIL", okT and detail or ("error: " .. tostring(detail))
    end
    -- (purge: the NPC it made goes with the step's verdict, and one that turned up just as the step gave up on it; one
    -- that turns up later still isn't tracked: an older gap, see docs/tuning.md Open)
    local function ended(ctx, st, detail)
        if opts.purge and st ~= nil then
            local n = Mv.state(ctx).npc or {}
            local uids = n.uid and { n.uid } or (n.key and W.spawned(ctx, n.key, 1)) or {}
            for _, uid in ipairs(uids) do W.purge(uid) end
        end
        return st, detail
    end
    step.start = function(ctx)
        local s = Mv.state(ctx)
        local n = { key = opts.key, tries = 1 }
        s.npc = n
        if opts.reuse then
            local okR, uid = pcall(opts.reuse, ctx, s)
            if okR and uid ~= nil and W.record(uid) ~= nil then n.uid, n.since = uid, 0 return nil end
        end
        local ok, args, why = pcall(opts.args, ctx, s)
        if not ok then return "FAIL", "error: " .. tostring(args) end
        if type(args) ~= "table" then return "SKIP", "couldn't set up: " .. tostring(why) end
        n.args = args
        local okS, whyS = W.spawn(ctx, opts.key, args)
        if not okS then return "SKIP", "couldn't spawn the test NPC: " .. tostring(whyS) end
    end
    local function check(ctx, elapsed)
        local s = Mv.state(ctx)
        local n = s.npc
        if n.uid == nil then
            local uids, why = W.spawned(ctx, n.key, 1)
            if uids == nil then
                if why then return "SKIP", "couldn't spawn the test NPC: " .. tostring(why) end
                if elapsed > Mv.spawnMs then return "SKIP", "the test NPC never turned up (A-Life's spawn queue?)" end
                return nil
            end
            n.uid, n.since = uids[1], elapsed
            for i = 2, #uids do W.purge(uids[i]) end   -- (count 1: never more than one)
        end
        if not n.ready then
            if W.shell(n.uid) == nil then
                if elapsed - n.since > Mv.presentMs then return "SKIP", Mv.name(n.uid) .. " never came on screen" end
                return nil
            end
            if opts.friendly then
                local hostile, to = Mv.hostile(ctx, n.uid, opts.friendly ~= "you")
                if hostile then
                    W.purge(n.uid)
                    if n.tries >= 2 or n.args == nil then return "SKIP", "the test NPC came hostile to " .. tostring(to) .. " twice (their faction's standing)" end
                    n.tries, n.uid = n.tries + 1, nil
                    local okS, whyS = W.spawn(ctx, n.key, n.args)
                    if not okS then return "SKIP", tostring(whyS) end
                    return nil
                end
            end
            if opts.motive then
                local motive = J.breachMotive(W.record(n.uid))
                if motive ~= opts.motive then return "SKIP", Mv.name(n.uid) .. " has no " .. opts.motive .. " motive (it's " .. tostring(motive) .. ")" end
            end
            n.ready, n.readyAt = true, elapsed
            local x, y = W.pos(n.uid)
            if x then W.clearZombies(x, y, Mv.clearAround) end
            if opts.ready then
                local okR, st, detail = pcall(opts.ready, ctx, s, n.uid)
                if not okR then return "FAIL", "error: " .. tostring(st) end
                if st ~= nil then return st, detail end
            end
            return nil
        end
        W.capture(ctx, n.uid)
        local x, y = W.pos(n.uid)
        local t = elapsed - n.readyAt
        Mv.track(s, n.uid, x, y, t)
        if opts.watch then
            local okW, st, detail = pcall(opts.watch, ctx, s, n.uid, t)
            if not okW then return "FAIL", "error: " .. tostring(st) end
            if st ~= nil then return st, detail end
        end
        if opts.report and t >= opts.report then
            local okF, st, detail = pcall(opts.final, ctx, s, n.uid)
            if not okF then return "FAIL", "error: " .. tostring(st) end
            return st, detail
        end
        if opts.watchMs and t >= opts.watchMs then return over(ctx, s, n.uid) end
        return nil
    end
    step.check = function(ctx, elapsed)
        local st, detail = check(ctx, elapsed)
        return ended(ctx, st, detail)
    end
    step.onTimeout = function(ctx)
        local s = Mv.state(ctx)
        local n = s.npc or {}
        local detail = "the test NPC never got ready"
        if n.ready then detail = select(2, over(ctx, s, n.uid)) end
        local _, out = ended(ctx, "timeout", detail)
        return out
    end
    return step
end

return Mv
