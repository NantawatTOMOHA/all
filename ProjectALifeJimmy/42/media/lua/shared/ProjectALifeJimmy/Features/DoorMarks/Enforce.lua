-- Door and window markers: enforcement, on the machine running the NPC's AI (Marks.lua has the data and the rule).
-- A-Life has no slot for per-NPC door refusals (its own DoorPolicy.refuse bans an edge for everyone on the machine for
-- 180 s, residents too), so these are wraps on public ObstacleTraversal / Entrances functions:
--   try              a pre-check on the edge it's about to decide on: refused -> "jimmy_marked_reroute" (a soft reroute)
--                    without A-Life (or AlifeFixes' unlock, or Breaching) acting; DM.ctx is set around the original for:
--   doorObstructed   the exact door try picked (closedDoorBetween can pick another edge's door): "obstructed"
--   openingRefusal   windows, window frames and player-built windows, before any open, climb or breach
--   openDoorAhead    a marked door is never simply opened ("door_blocked": Movement stalls, then try refuses); and
--                    (A-Life asks it on every movement check) someone on the outside tile of a marked edge they can
--                    walk straight through (an open or broken door, a doorway; never a window or frame: that's a climb,
--                    refused by openingRefusal and shellBanned), heading in (the protected side; through an outside
--                    door, anywhere in the building), is stopped before the step: their path cancelled the way
--                    Movement cancels one before a re-plan, the same "door_blocked" (DM.stepInRefused, DM.headingIn,
--                    DM.holdBack), and for heldForMs after that every frame (DM.holdTick)
--   openWindowAhead  nor a marked window (it doesn't ask ownSiteObject: base protection's resident rule can't leak in)
--   shellBanned      a native climb through a marked open, smashed or empty window is cut (adoptNative); A-Life's own
--                    ban record is written with it (its detourFor reads the record once shellBanned says yes)
--   Entrances.openings  marked ways in dropped for this NPC ({} is fine: it goes another way or elsewhere)
--   toggleGroup, settleLeaf  A-Life's openDoor calls one of these (through the table) once it has opened a door: a
--                    marked door opened that way is remembered as an NPC's opening (DM.opened)
-- A refusal also puts a MapKnowledge block on the edge for this NPC (cleared after knownMs, or at once when it no longer
-- applies or they're on the protected side; it steers nothing in 42.21: the native pathfinder, the default, never reads
-- known blocked edges, only the unused Java planner does) and drops their travel leg. A marked
-- door left open or broken is crossed with no traversal at all: openDoorAhead stops the step (best effort: it's a
-- check, not a wall), and the walk-in watch sees a crossing that got through anyway and module jimmy_marked_out walks
-- them back out. A marked door an NPC opened is shut behind whoever goes through (never one a
-- player opened or left open, never onto a car or in front of anyone near it). Multiplayer: A-Life opens a door on the
-- machine running that NPC (the owning client; single player: the game), which syncs it through the server; only that
-- machine knows an NPC opened it (DM.opened is never relayed), so only that machine shuts it, the same way (the server
-- sets the state it's sent, it doesn't toggle). A dedicated server runs no NPC AI and never remembers or shuts a door.
-- Load order: Features/DoorMarks sorts after AlifeFixes, BaseAreas and Breaching, so the ObstacleTraversal wraps are
-- the outermost ones (Residents wraps Entrances.openings after us and calls through to ours).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/DoorMarks/Marks"
local J = ProjectALifeJimmy
local DM = J.DoorMarks

DM.reason = "jimmy_marked_reroute"
DM.knownMs = 60000        -- a MapKnowledge block lasts this long
DM.watchMs = 100          -- the walk-in watch looks this often
DM.outMs = 20000          -- a walk-in stays flagged this long
DM.leaveMs = 15000        -- the walk back out (A-Life move timeout)
DM.watchSpan = 3          -- tiles each way between two watch samples it still follows (running, fast-forward)
DM.closeDelayMs = 1500    -- a marked door an NPC opened is shut this long after someone went through, once it's clear
DM.closeReach = 1         -- ... clear: nobody (player or NPC) within this many tiles of the doorway, anything at all in it
DM.closePlayerReach = 2   -- ... nor a player within this many (running for it)
DM.openedMs = 60000       -- a door an NPC opened counts as theirs this long after it was opened or last crossed, while
                          -- it stays open; a queued close waits as long as that (never longer: a player may own it then)
DM.leaveClear = 3         -- the walk back out ends this many tiles clear of the doorway (A-Life stops 0.8 short: 2+ then,
                          -- past closeReach, so they don't hold the door open), else 2, else a step beyond it
DM.stepMs = 800           -- someone stopped at an open marked edge counts as refused once per edge per stall interval
                          -- (DM.stepGap: A-Life's live movement stallMs, which Tuning_StallMs sets; this when it can't be
                          -- read), not on every movement check while they stand there
DM.stepNoted = DM.stepNoted or setmetatable({}, { __mode = "k" })   -- shell -> { [key] = ms }
DM.heldForMs = 2000       -- after being held back at an open marked edge, their path is checked every frame this long
                          -- (renewed by every hold): A-Life re-issues it straight after the refusal, and the next
                          -- openDoorAhead check is a Runtime tick (100 ms) away - long enough to step through
DM.held = DM.held or setmetatable({}, { __mode = "k" })   -- shell -> { key, uid, target (their latest openDoorAhead's), untilMs }
DM.outModule = "jimmy_marked_out"
DM.outPriority = 2        -- ahead of every A-Life module (Robbery 3, TalkPresence 4, Careful 5) and ours
DM.known = DM.known or setmetatable({}, { __mode = "k" })   -- shell -> { [key] = untilMs }
DM.dropLeg = DM.dropLeg or {}
DM.lastTile = DM.lastTile or {}
DM.out = DM.out or {}
DM.walkedOutAt = DM.walkedOutAt or {}
DM.closing = DM.closing or {}   -- key -> { atMs }: marked doors to shut behind an NPC
DM.opened = DM.opened or {}     -- key -> ms: marked doors A-Life opened on this machine, open ever since
-- When each NPC was last refused, had a way in dropped, had a climb cut, was held back at an open marked edge (uid ->
-- ms): a soft reroute never shows in A-Life's move result, so the full test reads these. Entries older than seenMs are
-- dropped every minute.
DM.refusedAt, DM.droppedAt, DM.cutAt = DM.refusedAt or {}, DM.droppedAt or {}, DM.cutAt or {}
DM.heldAt = DM.heldAt or {}
DM.seenMs = 600000

local function enabled() return DM.enabled() end
local function traversal() return ProjectALife and ProjectALife.ObstacleTraversal end
local function hasMarks() return not J.isEmpty(DM.marks()) end
local function dedicated() return type(isServer) == "function" and isServer() == true end

-- Is the thing this NPC collided with marked? (A-Life's openDoorAhead opens a door it bumped wherever that door is: at a
-- frame's corner it's on no edge of the NPC's own tile.)
local function collidedMarked(shell)
    local _, o = J.call(shell, "getCollidedObject")
    return o ~= nil and DM.markAt(DM.keyOfObject(o)) ~= nil
end

-- The edge try (and the door/window helpers) work out: the square they're on and the next one toward target.
function DM.context(shell, target)
    local t = traversal()
    if t == nil or type(t.crossingDirection) ~= "function" or type(target) ~= "table" then return nil end
    local okD, direction = pcall(t.crossingDirection, shell, target)
    local _, square = J.call(shell, "getSquare")
    if not okD or direction == nil or square == nil then return nil end
    local _, nextSquare = J.call(square, "getAdjacentSquare", direction)
    if nextSquare == nil then return nil end
    local aKey
    if type(t.edgeKey) == "function" then
        local ok, k = pcall(t.edgeKey, square, nextSquare)
        if ok then aKey = k end
    end
    return { shell = shell, square = square, next = nextSquare, key = DM.keyOfSquares(square, nextSquare), aKey = aKey }
end

-- ---------------------------------------------------------------- after a refusal
-- The pathfinder's own "known blocked" edge for this NPC, meant to make a re-request go round (only the Java planner
-- reads it; 42.21's native one, the default, doesn't: docs/tuning.md decision 7). Never while they're on the protected
-- side (the block works both ways and would keep them in).
function DM.setKnown(shell, key, now)
    local mark = DM.markAt(key)
    local x, y, z, side = DM.parse(key)
    if mark == nil or x == nil then return false end
    local sx, sy, sz = DM.shellTile(shell)
    if sx == nil or DM.onProtectedSide(key, mark, sx, sy, sz) then return false end
    local _, knowledge = J.call(shell, "getMapKnowledge")
    if knowledge == nil then return false end
    J.call(knowledge, side == "N" and "setKnownBlockedEdgeN" or "setKnownBlockedEdgeW", x, y, z, true)
    DM.known[shell] = DM.known[shell] or {}
    DM.known[shell][key] = (now or J.nowMs()) + DM.knownMs
    DM.metrics.knownSet = DM.metrics.knownSet + 1
    return true
end

local function unblock(shell, key)
    local x, y, z, side = DM.parse(key)
    local _, knowledge = J.call(shell, "getMapKnowledge")
    if knowledge ~= nil and x ~= nil then J.call(knowledge, side == "N" and "setKnownBlockedEdgeN" or "setKnownBlockedEdgeW", x, y, z, false) end
end

-- Blocks that ran out, whose marker is gone, that no longer apply to this NPC, or whose NPC is on the protected side
-- (got in another way: the block would keep them in).
function DM.sweepKnown(now)
    local clear = {}
    for shell, keys in pairs(DM.known) do
        local sx, sy, sz = DM.shellTile(shell)
        local actor, looked = nil, false
        for key, untilMs in pairs(keys) do
            local mark = DM.markAt(key)
            local done = now >= untilMs or mark == nil or not enabled() or (sx ~= nil and DM.onProtectedSide(key, mark, sx, sy, sz))
            if not done then
                if not looked then actor, looked = DM.actorOf(shell), true end
                done = DM.allowed(actor, mark, key)
            end
            if done then clear[#clear + 1] = { shell = shell, key = key } end
        end
    end
    for _, c in ipairs(clear) do
        unblock(c.shell, c.key)
        local keys = DM.known[c.shell]
        if keys then
            keys[c.key] = nil
            if J.isEmpty(keys) then DM.known[c.shell] = nil end
        end
    end
    return #clear
end

-- Every refusal: A-Life's own refusal note (Combat's detours read it), the MapKnowledge block, the travel leg dropped
-- next tick, the count.
function DM.noteRefused(shell, ctx, key)
    key = key or (ctx and ctx.key)
    local now = J.nowMs()
    DM.metrics.refused = DM.metrics.refused + 1
    local t = traversal()
    if t and type(t.noteRefusal) == "function" then
        local aKey = (ctx and key == ctx.key and ctx.aKey) or DM.alifeKey(key)
        pcall(t.noteRefusal, shell, "ban", aKey, now, false)
    end
    pcall(DM.setKnown, shell, key, now)
    local actor = DM.actorOf(shell)
    if actor and actor.uid then DM.dropLeg[actor.uid], DM.refusedAt[actor.uid] = true, now end
end

function DM.pruneSeen(now)
    for _, map in ipairs({ DM.refusedAt, DM.droppedAt, DM.cutAt, DM.walkedOutAt, DM.heldAt }) do
        local old = {}
        for uid, at in pairs(map) do if now - at > DM.seenMs then old[#old + 1] = uid end end
        for _, uid in ipairs(old) do map[uid] = nil end
    end
end

-- Their travel leg (A-Life's roam target) would bring them straight back: drop it so they pick anew. (A copy of base
-- protection's: features never call each other.)
function DM.dropLegs()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.updateTransient) ~= "function" or type(actors.read) ~= "function" then DM.dropLeg = {} return end
    for uid in pairs(DM.dropLeg) do
        local record = actors.read(uid)
        if record and type(record.memory) == "table" and record.memory.travelLeg ~= nil then
            actors.updateTransient(uid, record.revision, function(r) if type(r.memory) == "table" then r.memory.travelLeg = nil end end)
        end
    end
    DM.dropLeg = {}
end

-- ---------------------------------------------------------------- the pre-checks
local function closedDoor(o)
    if o == nil then return false end
    local door = J.isa(o, "IsoDoor") or (J.isa(o, "IsoThumpable") and select(2, J.call(o, "isDoor")) == true)
    if not door then return false end
    local _, open = J.call(o, "IsOpen")
    return open ~= true
end

-- Is any of the four edges of the tile this NPC stands on marked? (The door or window the per-tick helpers look at is
-- always on one: checked before A-Life's direction probes, which cost as much again as its own.)
function DM.nearMark(shell)
    local x, y, z = DM.shellTile(shell)
    if x == nil then return false end
    local marks = DM.marks()
    return marks[DM.key(x, y, z, "N")] ~= nil or marks[DM.key(x, y, z, "W")] ~= nil
        or marks[DM.key(x, y + 1, z, "N")] ~= nil or marks[DM.key(x + 1, y, z, "W")] ~= nil
end

-- The closed door openDoorAhead would open (what it collided with, else the one between), refused? refused, key.
function DM.doorAheadRefused(shell, target)
    local ctx = DM.context(shell, target)
    if ctx == nil then return false end
    local _, collided = J.call(shell, "getCollidedObject")
    local door = closedDoor(collided) and collided or nil
    if door == nil then
        local _, between = J.call(ctx.square, "getDoorTo", ctx.next)
        if closedDoor(between) then door = between end
    end
    if door == nil then return false end
    local key = DM.keyOfObject(door)
    return DM.refusesShell(shell, key), key
end

-- The window openWindowAhead would open, refused?
function DM.windowAheadRefused(shell, target)
    local ctx = DM.context(shell, target)
    if ctx == nil or DM.markAt(ctx.key) == nil then return false end
    local _, window = J.call(ctx.square, "getWindowTo", ctx.next)
    if window == nil then return false end
    return DM.refusesShell(shell, DM.keyOfObject(window))
end

-- Can someone WALK across this edge with nothing to open first: an open door, or a doorway with no door left (not a
-- wall)? Not a shut door (openDoorAhead's own check and try hold those), and never a window or frame, open, smashed or
-- empty: getting through one is a climb, which openingRefusal and shellBanned already refuse; holding at a marked window
-- also held a stranger heading in by the unmarked open door beside it (doorfix delta review, 2026-09-28). Either square
-- not loaded here: no.
function DM.edgePassable(key)
    local ax, ay, bx, by, z = DM.tiles(key)
    if ax == nil then return false end
    local okCell, cell = pcall(getCell)
    local _, a = J.call(okCell and cell or nil, "getGridSquare", ax, ay, z)
    local _, b = J.call(okCell and cell or nil, "getGridSquare", bx, by, z)
    if a == nil or b == nil then return false end   -- (getDoorTo(nil) raises)
    local function yes(o, method) local _, v = J.call(o, method) return v == true end
    local _, door = J.call(a, "getDoorTo", b)
    if door ~= nil then return yes(door, "IsOpen") end
    local _, window = J.call(a, "getWindowTo", b)
    if window ~= nil then return false end
    local _, built = J.call(a, "getWindowThumpableTo", b)
    if built ~= nil then return false end
    local _, frame = J.call(a, "getWindowFrameTo", b)
    if frame ~= nil then return false end
    local okB, blocked = J.call(a, "isBlockedTo", b)
    return not (okB and blocked == true)
end

-- Is the room-less tile (x, y, z) across an outside door (its room side fx, fy) a gap inside that building (a map gap in a
-- hall, so DM.fixedSide took an inside door for an outside one), not outdoors or a porch: can someone walk from it onto
-- another tile of that building, not across the door, with nothing to open (DM.edgePassable)? (doorfix delta review,
-- 2026-09-28: a resident on such a tile by a Private bedroom door was held heading anywhere about the house.)
function DM.gapIn(bld, x, y, fx, fy, z)
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local nx, ny = x + d[1], y + d[2]
        if not (nx == fx and ny == fy) and DM.inBuilding(bld, nx, ny, z)
                and DM.edgePassable(DM.keyOfPair(x, y, nx, ny, z)) then
            return true
        end
    end
    return false
end

-- Is a move's target (tx, ty, tz) in through this marker: on its protected side (DM.onProtectedSide), or, for an
-- outside door (DM.fixedSide is its protected tile, and the tile across it isn't a gap inside the building: DM.gapIn),
-- anywhere in that tile's building, on any floor (fix 2026-09-28: a front door opening into the hall let a stranger
-- heading for the kitchen, a bedroom or upstairs through).
function DM.headingIn(key, mark, tx, ty, tz)
    if DM.onProtectedSide(key, mark, tx, ty, tz) then return true end
    local fx, fy = DM.fixedSide(key)
    if fx == nil or fx ~= mark.ix or fy ~= mark.iy then return false end
    local okCell, cell = pcall(getCell)
    local ax, ay, bx, by, kz = DM.tiles(key)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", fx, fy, kz)
    local _, inside = J.call(sq, "getBuilding")
    if inside == nil or not DM.inBuilding(inside, tx, ty, J.floorOf(tz)) then return false end
    if ax == fx and ay == fy then ax, ay = bx, by end
    return not DM.gapIn(inside, ax, ay, fx, fy, kz)
end

-- The open marked edge an NPC is about to step through, or nil: a marked edge of the tile they stand on (DM.nearMark's
-- four), not from its protected side (looked at first, from the map alone: residents about inside stop there; getting
-- out is always allowed), with the move's target in through it (DM.headingIn: someone walking past along the hall, or
-- heading off elsewhere, isn't stopped), that they can step straight through (DM.edgePassable), and that refuses them
-- (DM.refusesShell). (A diagonal step in from a tile touching none of its edges would cut the corner of the door frame
-- or gate post: nobody passes there, and the watch would see it.)
function DM.stepInRefused(shell, target)
    if type(target) ~= "table" or tonumber(target.x) == nil or tonumber(target.y) == nil then return nil end
    local x, y, z = DM.shellTile(shell)
    if x == nil then return nil end
    local marks = DM.marks()
    local tx, ty, tz = math.floor(target.x), math.floor(target.y), tonumber(target.z) or z
    for _, key in ipairs({ DM.key(x, y, z, "N"), DM.key(x, y, z, "W"), DM.key(x, y + 1, z, "N"), DM.key(x + 1, y, z, "W") }) do
        local mark = marks[key]
        if type(mark) == "table" and not DM.onProtectedSide(key, mark, x, y, z) and DM.headingIn(key, mark, tx, ty, tz)
                and DM.edgePassable(key) and DM.refusesShell(shell, key) then
            return key
        end
    end
    return nil
end

-- A-Life's Movement's own cancel before a re-plan (its local cancelPathOnly, copied): the traversal, the path flag, then
-- the path itself (its test adapter, else the engine's PathFindBehavior2 and the bPathfind variable).
function DM.cancelPath(shell)
    local t = traversal()
    if t and type(t.cancel) == "function" then pcall(t.cancel, shell, "movement_repath") end
    local movement = ProjectALife and ProjectALife.Movement
    if movement and type(movement.setPathActive) == "function" then pcall(movement.setPathActive, shell, false) end
    local adapters = movement and type(movement.adapters) == "table" and movement.adapters or nil
    if adapters and type(adapters.cancelPath) == "function" then
        local ok, cancelled = pcall(adapters.cancelPath, shell)
        return ok and cancelled ~= false
    end
    local _, behavior = J.call(shell, "getPathFindBehavior2")
    if behavior ~= nil then J.call(behavior, "cancel") end
    J.call(shell, "setVariable", "bPathfind", false)
    return true
end

-- The stall interval: A-Life's BehaviorSettings.movement.stallMs (Movement stalls, and try runs, no oftener), else stepMs.
function DM.stepGap()
    local settings = ProjectALife and ProjectALife.BehaviorSettings
    local ms = settings and type(settings.movement) == "table" and tonumber(settings.movement.stallMs) or nil
    return (ms ~= nil and ms > 0) and ms or DM.stepMs
end

-- Stop them at the open marked edge: the path cancelled while there is one (Movement.pathPhase: not "cancelled" or
-- "failed"; A-Life issues a new one on its next stall, and it's cancelled again), and the refusal noted (A-Life's ban
-- note, the pathfinder block, the dropped leg, the count, refusedAt) once per NPC and edge per stall interval. Then
-- watched every frame for heldForMs (DM.holdTick): the pathfinder block does nothing with the game's native
-- pathfinder (it never reads MapKnowledge), so A-Life's re-issued path went straight back at the door, and in the
-- 100 ms before the next check a resident standing at it stepped through (keepout M6b, 2026-09-28).
function DM.holdBack(shell, key, now, target)
    now = now or J.nowMs()
    local movement = ProjectALife and ProjectALife.Movement
    local phase = "unknown"
    if movement and type(movement.pathPhase) == "function" then
        local ok, p = pcall(movement.pathPhase, shell)
        if ok then phase = p end
    end
    local cancelled = false
    if phase ~= "cancelled" and phase ~= "failed" then cancelled = DM.cancelPath(shell) end
    local noted = DM.stepNoted[shell]
    if noted == nil then noted = {} DM.stepNoted[shell] = noted end
    local gap = DM.stepGap()
    if now - (noted[key] or -math.huge) >= gap then
        local old = {}
        for k, at in pairs(noted) do if now - at >= gap then old[#old + 1] = k end end
        for _, k in ipairs(old) do noted[k] = nil end
        noted[key] = now
        DM.metrics.heldBack = (DM.metrics.heldBack or 0) + 1
        DM.noteRefused(shell, nil, key)
        local actor = DM.actorOf(shell)
        if actor and actor.uid then DM.heldAt[actor.uid] = now end
    end
    local h = DM.held[shell]
    if h == nil or h.key ~= key then
        local actor = DM.actorOf(shell)
        h = { key = key, uid = actor and actor.uid or nil }
        DM.held[shell] = h
    end
    h.target, h.untilMs = type(target) == "table" and { x = target.x, y = target.y, z = target.z } or h.target, now + DM.heldForMs
    return cancelled
end

-- Where their current move is going (A-Life's decision state: its movement action's target), or nil.
function DM.moveTarget(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = uid ~= nil and decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    local action = type(state) == "table" and type(state.action) == "table" and state.action or nil
    local t = action and action.target
    return type(t) == "table" and tonumber(t.x) ~= nil and tonumber(t.y) ~= nil and t or nil
end

-- Every frame, for those held back lately (DM.held): a live path (pending or started) from the same tile, heading in
-- through the same edge (DM.stepInRefused with their current move's target, else the one A-Life last asked
-- openDoorAhead about: a fight's action target is the enemy, and its approach asks with each new destination), is
-- cancelled at once. Dropped once they're off that tile, the time is up, or the markers are off. Returns how many
-- paths it cancelled.
function DM.holdTick(now)
    local drop, n = {}, 0
    local movement = ProjectALife and ProjectALife.Movement
    local t = traversal()
    for shell, h in pairs(DM.held) do
        local x, y, z = DM.shellTile(shell)
        local on = x ~= nil and (h.key == DM.key(x, y, z, "N") or h.key == DM.key(x, y, z, "W")
            or h.key == DM.key(x, y + 1, z, "N") or h.key == DM.key(x + 1, y, z, "W"))
        if not enabled() or now >= (h.untilMs or 0) or not on then
            drop[#drop + 1] = shell
        elseif not (t and type(t.active) == "table" and t.active[shell] ~= nil) and movement and type(movement.pathPhase) == "function" then
            local okP, phase = pcall(movement.pathPhase, shell)
            if okP and (phase == "pending" or phase == "started") then
                local okS, key = pcall(DM.stepInRefused, shell, DM.moveTarget(h.uid) or h.target)
                if okS and key == h.key then
                    DM.cancelPath(shell)
                    n = n + 1
                    DM.metrics.heldFrame = (DM.metrics.heldFrame or 0) + 1
                end
            end
        end
    end
    for _, shell in ipairs(drop) do DM.held[shell] = nil end
    return n
end

-- Is (x, y, z) inside this building (A-Life's claimFor then wants a way OUT)?
function DM.inBuilding(bld, x, y, z)
    if bld == nil or tonumber(x) == nil or tonumber(y) == nil then return false end
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    local _, here = J.call(sq, "getBuilding")
    return here ~= nil and here == bld
end

-- The ways through a building's walls this NPC may use. The from-tile is the entry's outside tile, or its inside tile
-- when leaving (outward: getting out is always allowed).
function DM.filterOpenings(list, z, actor, leaving)
    local out, dropped = {}, 0
    for _, e in ipairs(list) do
        local key = type(e) == "table" and tonumber(e.ix) and DM.keyOfPair(e.x, e.y, e.ix, e.iy, e.z or z) or nil
        local fx, fy = key and math.floor(leaving and e.ix or e.x), key and math.floor(leaving and e.iy or e.y)
        if key ~= nil and DM.refuses(actor, key, fx, fy) then dropped = dropped + 1
        else out[#out + 1] = e end
    end
    if dropped > 0 then
        DM.metrics.entrancesDropped = DM.metrics.entrancesDropped + dropped
        if type(actor) == "table" and actor.uid then DM.droppedAt[actor.uid] = J.nowMs() end
    end
    return out
end

-- ---------------------------------------------------------------- the walk-in watch
-- The marked edges a move from tile (lx, ly) to (x, y) on floor z crossed, each { key, mark, fx, fy (the tile before),
-- tx, ty (the tile after) }. A straight move (a step, or a skip of up to watchSpan tiles when the samples fall far apart)
-- crossed every edge on its line; a diagonal one crossed into its last tile through one of that tile's two edges facing
-- where it came from, and out of its first tile through one of that tile's two edges facing where it went (a door
-- frame's corner cut: either way round could be the real one, so a marker on any of them counts).
function DM.crossed(marks, lx, ly, x, y, z)
    local out = {}
    local dx, dy = x - lx, y - ly
    if (dx == 0 and dy == 0) or math.abs(dx) > DM.watchSpan or math.abs(dy) > DM.watchSpan then return out end
    local function take(fx, fy, tx, ty)
        local key = DM.keyOfPair(fx, fy, tx, ty, z)
        local m = key and marks[key]
        if type(m) == "table" then out[#out + 1] = { key = key, mark = m, fx = fx, fy = fy, tx = tx, ty = ty } end
    end
    if dy == 0 or dx == 0 then
        local sx, sy = dx > 0 and 1 or (dx < 0 and -1 or 0), dy > 0 and 1 or (dy < 0 and -1 or 0)
        local cx, cy = lx, ly
        while cx ~= x or cy ~= y do
            take(cx, cy, cx + sx, cy + sy)
            cx, cy = cx + sx, cy + sy
        end
    else
        local sx, sy = dx > 0 and 1 or -1, dy > 0 and 1 or -1
        take(x - sx, y, x, y)
        take(x, y - sy, x, y)
        take(lx, ly, lx + sx, ly)
        take(lx, ly, lx, ly + sy)
    end
    return out
end

-- Shut behind them: queue a marked door someone went through (or was walked out of) to be closed, when an NPC opened it.
-- Every crossing renews the NPC's opening (its stamp, and those on the other edges of its group: a double door's), so
-- a door NPCs keep going through stays theirs, and the queue lives as long as the stamp (openedMs after the last one).
function DM.queueClose(key, now)
    if DM.opened[key] == nil then return false end
    DM.opened[key] = now
    local mark = DM.markAt(key)
    if mark and mark.group ~= nil then
        for k, m in pairs(DM.marks()) do
            if k ~= key and type(m) == "table" and m.group == mark.group and DM.opened[k] ~= nil then DM.opened[k] = now end
        end
    end
    local q = DM.closing[key]
    if q == nil then q = {} DM.closing[key] = q end
    q.atMs = now + DM.closeDelayMs
    return true
end

-- Is this edge's NPC opening still theirs at `now` (stamped, and opened or crossed within openedMs)?
function DM.openedLive(key, now)
    local at = DM.opened[key]
    return at ~= nil and now - at <= DM.openedMs
end

-- The marked edges of the doorway this door closes, or nil: read before A-Life's toggle (a double door's leaves 2 and
-- 3 are new objects once it swings). Never for our own shutting, never on a dedicated server (no NPC AI runs there, so
-- nothing it opens is an NPC's: the picked-over world's doors).
function DM.markedKeysOf(door)
    if J.shuttingDoor or door == nil or dedicated() or not enabled() or not hasMarks() then return nil end
    local out = {}
    for _, k in ipairs(DM.openingKeys(door)) do if DM.markAt(k) ~= nil then out[#out + 1] = k end end
    return out[1] ~= nil and out or nil
end

-- A-Life's openDoor just toggled the door on these edges (on this machine, for an NPC): open now, it's an NPC's opening.
function DM.noteOpened(keys, now)
    if type(keys) ~= "table" or keys[1] == nil then return false end
    local door = DM.doorOf(keys[1])
    local _, open = J.call(door, "IsOpen")
    if open ~= true then return false end
    for _, k in ipairs(keys) do DM.opened[k] = now or J.nowMs() end
    return true
end

-- Forget an NPC's opening once the door is shut (by anyone: opened again later, it's whoever opened it's), gone or no
-- longer marked, or openedMs after it was opened or last crossed (queued or not: a queue never outlives it).
function DM.sweepOpened(now)
    local drop = {}
    for key in pairs(DM.opened) do
        local gone = DM.markAt(key) == nil or not DM.openedLive(key, now)
        if not gone then
            local door = DM.doorOf(key)
            local _, open = J.call(door, "IsOpen")
            gone = door == nil or open ~= true
        end
        if gone then drop[#drop + 1] = key end
    end
    for _, key in ipairs(drop) do DM.opened[key] = nil end
end

-- A marked door left open (or broken) is walked through with no traversal: watch each NPC run here move from tile to
-- tile. Crossing into a protected tile they may not enter flags them (walked back out by jimmy_marked_out); walking out
-- (DM.walkedOut: out of the protected room to outdoors or the room across, or back over the edge's line) clears it and
-- blocks the edge for them. A flag lasts outMs whatever happens. Every crossing of a marked edge an NPC opened also
-- queues it to be shut behind them.
function DM.watchTick(now)
    if not enabled() then return end
    if not J.isEmpty(DM.opened) then DM.sweepOpened(now) end
    local marks = DM.marks()
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local bindings = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings or {}
    local seen = {}
    if not J.isEmpty(marks) then
        for _, uid in ipairs(J.aiUids()) do
            local binding = bindings[uid]
            local shell = type(binding) == "table" and binding.shell or nil
            local x, y, z = DM.shellTile(shell)
            if x ~= nil then
                seen[uid] = true
                local last = DM.lastTile[uid]
                if last and last.z == z and (last.x ~= x or last.y ~= y) then
                    local actor, looked = nil, false
                    for _, c in ipairs(DM.crossed(marks, last.x, last.y, x, y, z)) do
                        if c.mark.ix == c.tx and c.mark.iy == c.ty and DM.out[uid] == nil then
                            if not looked then actor, looked = DM.actorOf(shell), true end
                            if not DM.allowed(actor, c.mark, c.key) then
                                DM.out[uid] = { key = c.key, x = c.fx, y = c.fy, z = z, untilMs = now + DM.outMs }
                                DM.metrics.walkIns = DM.metrics.walkIns + 1
                            end
                        end
                        DM.queueClose(c.key, now)
                    end
                    local o = DM.out[uid]
                    local mark = o and marks[o.key]
                    if type(mark) == "table" and DM.walkedOut(o.key, mark, x, y, z) then
                        DM.out[uid] = nil
                        DM.metrics.walkedOut = DM.metrics.walkedOut + 1
                        DM.walkedOutAt[uid] = now
                        DM.setKnown(shell, o.key, now)
                        DM.queueClose(o.key, now)
                    end
                end
                DM.lastTile[uid] = { x = x, y = y, z = z }
            end
        end
    end
    local gone, expired = {}, {}
    for uid in pairs(DM.lastTile) do if not seen[uid] then gone[#gone + 1] = uid end end
    for _, uid in ipairs(gone) do DM.lastTile[uid] = nil end
    for uid, o in pairs(DM.out) do if now >= o.untilMs then expired[#expired + 1] = uid end end
    for _, uid in ipairs(expired) do DM.out[uid] = nil end
end

-- ---------------------------------------------------------------- shut behind them
-- A-Life opens doors and never closes them: residents let through a No trespassing door would leave it open for
-- anyone. Only a door an NPC opened (DM.opened) is shut; one a player opened or left open is theirs. The door on this
-- edge, or on another edge of its group (an open double door's middle leaves stand elsewhere), and every edge of that
-- group (the doorway to keep clear).
function DM.doorOf(key)
    local okCell, cell = pcall(getCell)
    local mark = DM.markAt(key)
    local keys = { key }
    if mark and mark.group ~= nil then
        for k, m in pairs(DM.marks()) do if k ~= key and type(m) == "table" and m.group == mark.group then keys[#keys + 1] = k end end
    end
    for _, k in ipairs(keys) do   -- (both squares loaded: getDoorTo(nil) raises, and J.call hands back the error text)
        local ax, ay, bx, by, z = DM.tiles(k)
        local _, a = J.call(okCell and cell or nil, "getGridSquare", ax, ay, z)
        local _, b = J.call(okCell and cell or nil, "getGridSquare", bx, by, z)
        if a ~= nil and b ~= nil then
            local ok, door = J.call(a, "getDoorTo", b)
            if ok and door ~= nil then return door, a, keys end
        end
    end
    return nil, nil, keys
end

-- Would shutting this door now hit something or someone? true when a car or a solid square is in the way
-- (J.doorObstructed), or anything stands in the doorway (either tile of any of its edges), a player or an NPC is within
-- closeReach of it, a player within closePlayerReach (running for it), or a square there isn't loaded (J.doorwayBusy).
function DM.closeBlocked(door, keys)
    if J.doorObstructed(door) then return true end
    -- the doorway's tiles (a rectangle: one door's two tiles, a double or garage door's row of pairs), and around it
    local x1, y1, x2, y2, z
    for _, k in ipairs(keys) do
        local ax, ay, bx, by, kz = DM.tiles(k)
        if ax ~= nil then
            x1, y1 = math.min(x1 or ax, ax, bx), math.min(y1 or ay, ay, by)
            x2, y2 = math.max(x2 or ax, ax, bx), math.max(y2 or ay, ay, by)
            z = kz
        end
    end
    if x1 == nil then return true end
    return J.doorwayBusy(x1, y1, x2, y2, z, DM.closeReach, DM.closePlayerReach)
end

-- Shut a door the way A-Life opens one (Core: J.shutDoor). true when it was shut.
function DM.shut(door, square) return J.shutDoor(door, square) end

-- Queued doors: shut once closeDelayMs has passed and nothing blocks it (DM.closeBlocked); dropped when it's shut
-- already, or it's no longer a live NPC's opening (someone shut it since, the marker went, or nobody opened or crossed
-- it for openedMs: blocked all that time, it's left open; a player who opens it after that owns it).
function DM.closeTick(now)
    local done = {}
    for key, q in pairs(DM.closing) do
        if DM.markAt(key) == nil or not enabled() or not DM.openedLive(key, now) then
            done[#done + 1] = key
        elseif now >= q.atMs then
            local door, square, keys = DM.doorOf(key)
            local _, open = J.call(door, "IsOpen")
            if door == nil or open ~= true then
                done[#done + 1] = key
            elseif not DM.closeBlocked(door, keys) then
                if DM.shut(door, square) then
                    DM.metrics.shut = (DM.metrics.shut or 0) + 1
                    for _, k in ipairs(keys) do DM.opened[k] = nil end
                end
                done[#done + 1] = key
            end
        end
    end
    for _, key in ipairs(done) do DM.closing[key] = nil end
end

-- The doorway a marked edge closes: the box round its two tiles and those of every edge of its group (a double door's
-- four): x1, y1, x2, y2, or nil.
function DM.doorwayBox(key)
    local mark = DM.markAt(key)
    local keys = { key }
    if mark and mark.group ~= nil then
        for k, m in pairs(DM.marks()) do if k ~= key and type(m) == "table" and m.group == mark.group then keys[#keys + 1] = k end end
    end
    local x1, y1, x2, y2
    for _, k in ipairs(keys) do
        local ax, ay, bx, by = DM.tiles(k)
        if ax ~= nil then
            x1, y1 = math.min(x1 or ax, ax, bx), math.min(y1 or ay, ay, by)
            x2, y2 = math.max(x2 or ax, ax, bx), math.max(y2 or ay, ay, by)
        end
    end
    return x1, y1, x2, y2
end

-- Where to walk a flagged NPC back out to: leaveClear (3) tiles clear of the doorway, away from the edge beyond the tile
-- they came from, out (DM.walkedOut: outdoors or the room across, never another room of the house) and in the same room
-- as that tile (outdoors when it's outdoors: from a hall 2 tiles wide, 3 out is past its far wall, outdoors, and the
-- walk out went round the house); else 2 clear; else a step beyond that tile (never the protected tile); else that tile
-- itself. 1 tile off, they held the door open they had come in by (the close waits while an NPC is within closeReach
-- 1), and A-Life ends a walk up to 0.8 short.
function DM.leaveSpot(o)
    local mark = DM.markAt(o.key)
    if mark == nil then return { x = o.x + 0.5, y = o.y + 0.5, z = o.z } end
    local dx, dy = o.x - mark.ix, o.y - mark.iy
    local x1, y1, x2, y2 = DM.doorwayBox(o.key)
    local from = DM.roomKeyAt(o.x, o.y, o.z)
    for clear = DM.leaveClear, 2, -1 do
        local spot = J.nearestStandable(o.x + dx * clear, o.y + dy * clear, o.z, 2, function(cx, cy)
            local d = x1 and math.max(math.max(x1 - cx, 0, cx - x2), math.max(y1 - cy, 0, cy - y2)) or clear
            return d >= clear and DM.walkedOut(o.key, mark, cx, cy, o.z) and DM.roomKeyAt(cx, cy, o.z) == from
        end)
        if spot then return spot end
    end
    return J.nearestStandable(o.x + dx, o.y + dy, o.z, 2, function(cx, cy) return not (cx == mark.ix and cy == mark.iy) end)
        or { x = o.x + 0.5, y = o.y + 0.5, z = o.z }
end

-- What module jimmy_marked_out does this think: a move back out, or nil.
function DM.outMove(actor, shell, context, now)
    local uid = type(actor) == "table" and actor.uid or nil
    local o = uid and DM.out[uid] or nil
    if o == nil then return nil end
    if now >= o.untilMs or not DM.refuses(actor, o.key, o.x, o.y) then DM.out[uid] = nil return nil end
    if context == nil or type(context.startMovement) ~= "function" then return nil end
    local ok, moving = pcall(context.startMovement, actor, shell, DM.leaveSpot(o), "leave_marked", { timeoutMs = DM.leaveMs })
    if not ok or moving == nil then return nil end
    DM.dropLeg[uid] = true   -- after this think (A-Life holds their record now)
    return moving
end

function DM.registerOutModule()
    -- ahead of every other module (a trader walking in to talk to you, a careful NPC backing off): the walk out is a few
    -- steps; like every module it only runs when they're not facing a threat
    return J.registerModule({ id = DM.outModule, kind = "upkeep", priority = DM.outPriority, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_MarkedOut"), summary = J.t("IGUI_ALJ_Module_MarkedOutHelp"),
        evaluate = function(actor, shell, context)
            if not enabled() then return nil end
            local ok, moving = pcall(DM.outMove, actor, shell, context, (context and context.now) or J.nowMs())
            return ok and moving or nil
        end })
end

-- ---------------------------------------------------------------- the feature
J.feature{
    id = "door_marks", option = "Doors_Marks", default = true,
    commands = { doorMark = function(player, args) DM.handle(player, args) end },
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        local m = DM.metrics
        return { door_marks_refused = delta("door_marks_refused", m.refused),
            door_marks_entrances_dropped = delta("door_marks_entrances_dropped", m.entrancesDropped),
            door_marks_climbs_cut = delta("door_marks_climbs_cut", m.climbsCut),
            door_marks_walked_out = delta("door_marks_walked_out", m.walkedOut),
            door_marks_walk_ins = delta("door_marks_walk_ins", m.walkIns or 0),
            door_marks_known_set = delta("door_marks_known_set", m.knownSet or 0),
            door_marks_held_back = delta("door_marks_held_back", m.heldBack or 0),
            door_marks_held_frame = delta("door_marks_held_frame", m.heldFrame or 0),
            door_marks_shut = delta("door_marks_shut", m.shut or 0) }
    end,
    status = function()
        local n, keep, private = DM.counts()
        return { title = J.t("IGUI_ALJ_Doors_StatusTitle"), adminOnly = true, order = 82,
            lines = { J.t("IGUI_ALJ_Doors_StatusLine", n, keep, private) } }
    end,
    install = function()
        local t = traversal()
        if t and type(t.routerRefusalKinds) == "table" then t.routerRefusalKinds[DM.reason] = "ban" end

        J.wrap("door_marks", "ProjectALife.ObstacleTraversal", "try", function(original)
            return function(shell, target, doorsOnly, ...)
                if shell == nil or not enabled() or not hasMarks() then return original(shell, target, doorsOnly, ...) end
                local okC, ctx = pcall(DM.context, shell, target)
                if not okC or ctx == nil then return original(shell, target, doorsOnly, ...) end
                local okR, refused = pcall(DM.refusesShell, shell, ctx.key)
                if okR and refused then   -- before AlifeFixes' unlock and Breaching: nobody touches this door or window
                    pcall(DM.noteRefused, shell, ctx, ctx.key)
                    return false, DM.reason
                end
                local previous = DM.ctx
                DM.ctx = ctx
                local ok, crossed, reason = pcall(original, shell, target, doorsOnly, ...)
                DM.ctx = previous
                if not ok then return false, "traversal_exception" end
                if crossed ~= true and ctx.refused then
                    if reason == "door_obstructed_reroute" or reason == DM.reason then
                        reason = DM.reason
                        pcall(DM.noteRefused, shell, ctx, ctx.refusedKey)
                    end
                end
                return crossed, reason
            end
        end)
        J.wrap("door_marks", "ProjectALife.ObstacleTraversal", "doorObstructed", function(original)
            return function(door, ...)
                local r = original(door, ...)
                local ctx = DM.ctx
                if r == true or ctx == nil or not enabled() then return r end
                local key = DM.keyOfObject(door)
                local ok, refused = pcall(DM.refusesShell, ctx.shell, key)
                -- (never a kind from doorBlockKind here: DoorPolicy.refuse would ban the edge for everyone, or a
                -- breach would start)
                if ok and refused then ctx.refused, ctx.refusedKey = true, key return true end
                return r
            end
        end)
        J.wrap("door_marks", "ProjectALife.ObstacleTraversal", "openingRefusal", function(original)
            return function(shell, square, nextSquare, now, ...)
                local r = original(shell, square, nextSquare, now, ...)
                if r ~= nil or shell == nil or not enabled() or not hasMarks() then return r end
                local key = DM.keyOfSquares(square, nextSquare)
                local ok, refused = pcall(DM.refusesShell, shell, key)
                if ok and refused then
                    local ctx = DM.ctx
                    if ctx and ctx.shell == shell then ctx.refused, ctx.refusedKey = true, key end
                    return DM.reason
                end
                return r
            end
        end)
        J.wrap("door_marks", "ProjectALife.ObstacleTraversal", "openDoorAhead", function(original)
            return function(shell, target, ...)
                -- (held lately: where they're going now. The one they were held with went stale in a fight - a zombie
                -- outside, the path to it cancelled every frame while they stood at the door: npcs2 review)
                local h = shell ~= nil and DM.held[shell] or nil
                if h ~= nil and type(target) == "table" then h.target = { x = target.x, y = target.y, z = target.z } end
                if shell ~= nil and enabled() and hasMarks() then
                    local near = DM.nearMark(shell)
                    if near or collidedMarked(shell) then
                        local ok, refused = pcall(DM.doorAheadRefused, shell, target)
                        if ok and refused then return false, "door_blocked" end
                    end
                    -- an open marked edge they may not step through (not mid-traversal: a climb under way is A-Life's)
                    local t = traversal()
                    local busy = t and type(t.active) == "table" and t.active[shell] ~= nil
                    if near and not busy then
                        local okS, key = pcall(DM.stepInRefused, shell, target)
                        if okS and key ~= nil then
                            pcall(DM.holdBack, shell, key, nil, target)
                            return false, "door_blocked"
                        end
                    end
                end
                return original(shell, target, ...)
            end
        end)
        J.wrap("door_marks", "ProjectALife.ObstacleTraversal", "openWindowAhead", function(original)
            return function(shell, target, ...)
                if shell ~= nil and enabled() and hasMarks() and DM.nearMark(shell) then
                    local ok, refused = pcall(DM.windowAheadRefused, shell, target)
                    if ok and refused then return false end
                end
                return original(shell, target, ...)
            end
        end)
        J.wrap("door_marks", "ProjectALife.ObstacleTraversal", "shellBanned", function(original)
            -- A yes here must come with A-Life's own record: its detourFor reads Traversal.shellBans[shell].untilMs
            -- once shellBanned answers true (a stranger refused at a marked door in a fight crashed there). Ours
            -- (why = DM.reason) is decided again on every read, so it never outlives the marker or holds anyone in.
            return function(shell, edgeKey, now, ...)
                local t = traversal()
                local bans = t and type(t.shellBans) == "table" and t.shellBans or nil
                local ban = bans and shell ~= nil and bans[shell] or nil
                local ours = type(ban) == "table" and ban.why == DM.reason and ban.key == edgeKey
                if not ours and original(shell, edgeKey, now, ...) == true then return true end
                local refused = false
                if shell ~= nil and enabled() and hasMarks() then
                    local ok, yes = pcall(DM.refusesShell, shell, DM.keyOfAlife(edgeKey))
                    refused = ok and yes == true
                end
                if not refused then
                    if ours then bans[shell] = nil end
                    return false
                end
                DM.metrics.climbsCut = DM.metrics.climbsCut + 1
                local actor = DM.actorOf(shell)
                if actor and actor.uid then DM.cutAt[actor.uid] = J.nowMs() end
                if bans and (bans[shell] == nil or ours) then
                    bans[shell] = { key = edgeKey, untilMs = (tonumber(now) or J.nowMs()) + DM.knownMs, why = DM.reason }
                end
                return true
            end
        end)
        -- A-Life's openDoor (for try, openDoorAhead and a picked lock) ends in one of these once the door is open
        J.wrap("door_marks", "ProjectALife.ObstacleTraversal", "toggleGroup", function(original)
            return function(object, ...)
                local okK, keys = pcall(DM.markedKeysOf, object)
                local grouped = original(object, ...)
                if grouped == true and okK and keys ~= nil then pcall(DM.noteOpened, keys) end
                return grouped
            end
        end)
        J.wrap("door_marks", "ProjectALife.ObstacleTraversal", "settleLeaf", function(original)
            return function(object, square, ...)
                local okK, keys = pcall(DM.markedKeysOf, object)
                local home = original(object, square, ...)
                if okK and keys ~= nil then pcall(DM.noteOpened, keys) end
                return home
            end
        end)
        J.wrap("door_marks", "ProjectALife.Entrances", "openings", function(original)
            return function(bld, x, y, z, actor, doorsOnly, ...)
                local list = original(bld, x, y, z, actor, doorsOnly, ...)
                if type(list) ~= "table" or type(actor) ~= "table" or not enabled() or not hasMarks() then return list end
                local okIn, leaving = pcall(DM.inBuilding, bld, x, y, z)
                local ok, out = pcall(DM.filterOpenings, list, z, actor, okIn and leaving == true)
                return ok and out or list
            end
        end)
        pcall(DM.registerOutModule)
    end,
}

if Events ~= nil and Events.OnTick and not DM.ticksAdded then
    DM.ticksAdded = true
    local nextWatch, nextSweep, nextPrune = 0, 0, 0
    Events.OnTick.Add(function()
        if not J.isEmpty(DM.dropLeg) then pcall(DM.dropLegs) end
        local now = J.nowMs()
        if not J.isEmpty(DM.held) then pcall(DM.holdTick, now) end   -- (every frame: DM.heldForMs)
        if now >= nextWatch then
            nextWatch = now + DM.watchMs
            pcall(DM.watchTick, now)
            if not J.isEmpty(DM.closing) then pcall(DM.closeTick, now) end
        end
        if now >= nextSweep and not J.isEmpty(DM.known) then
            nextSweep = now + 1000
            pcall(DM.sweepKnown, now)
        end
        if now >= nextPrune then
            nextPrune = now + 60000
            pcall(DM.pruneSeen, now)
        end
    end)
end

return DM
