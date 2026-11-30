-- Fixes for bugs in A-Life itself (errors, NPCs lost as zombies, recycled clothing, trampled crops) and a few rules of ours
-- on top of its own fixes. Each fix notes the A-Life version it was written against; scripts/check-alife.sh flags the
-- hooked function if A-Life changes it (likely fixed upstream - then drop ours). A-Life now does most of what this file
-- once did itself (docs/alife-1.4-plan.md): broken glass, inside unlock, the server's loaded window, frozen NPCs within
-- 60 tiles of their owner, lost bodies at the edge in single player, driving away and recycled clothing emptied as a
-- zombie is made. Here, where it leaves a gap: glass knocked out on an MP client reaching the server, NPCs frozen 60-72
-- tiles from their owner, a second edge pass on a server after it moves its players, lost bodies noted across restarts,
-- the restart snapshot after A-Life parks someone; and a hit zombie dressed in its own outfit and fallen hats, trampled
-- crops, Panic's threat key, restart ghosts (A-Life never records where bodies were saved), and A-Life's inside unlock
-- kept off our base areas' and marked doors.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Fixes = { metrics = { fearsThis = 0 } }
J.AlifeFixes = Fixes

-- A-Life 1.2.0 (2026-09-23): Panic.fearsThis always calls
-- targetKeyOf(threat, "player"), so for NPC or zombie threats it calls
-- threat:getUsername() on an object without that method. A-Life catches the
-- error and falls back to "actor:<uid>", but the game logs a full stack trace
-- every time (118 in one test session) and pops it up in -debug. Same key
-- logic, checking what the threat is first.
function Fixes.threatKey(threat)
    local okName, name = J.call(threat, "getUsername")
    if okName and name ~= nil then return "player:" .. tostring(name) end
    local okData, data = J.call(threat, "getModData")
    if okData and type(data) == "table" then return "actor:" .. tostring(data.ProjectALifeUID) end
    return tostring(threat)
end

function Fixes.fearsThis(shell, threat)
    if threat == nil then return false end
    local okData, data = J.call(shell, "getModData")
    local of = okData and type(data) == "table" and data.ProjectALifeFearOf or nil
    if type(of) ~= "string" or of == "" then return false end
    local key = Fixes.threatKey(threat) .. ":"
    Fixes.metrics.fearsThis = Fixes.metrics.fearsThis + 1
    return string.sub(of, 1, #key) == key
end

local function ask(object, method, ...)
    local ok, value = J.call(object, method, ...)
    return ok and value or nil
end

-- A-Life unlocks a key-locked door from the inside itself (Traversal.unlockFromInside) and leaves player bases and
-- safehouses shut, but not our base areas (a base drawn in the faction window) or a door marked against that NPC
-- (DoorMarks): those stay locked, as ours kept them. True to keep it locked.
function Fixes.keepLocked(shell, door)
    local B = J.BaseAreas
    local _, dsq = J.call(door, "getSquare")
    local x, y = ask(dsq, "getX"), ask(dsq, "getY")
    if B ~= nil and tonumber(x) and B.contains(x, y, 1) then return true end
    if J.DoorMarks ~= nil and J.DoorMarks.refusesObject(shell, door) then return true end
    return false
end

-- ---------------------------------------------------------------- broken glass on an MP client
-- A-Life knocks the glass out of a smashed window before an NPC climbs it (Traversal.knockOutGlass). On an MP client,
-- where the NPC's AI runs, that only marks the glass gone there: the server and every other player keep it, and the
-- engine still cuts whoever climbs it on the server's say. So a client asks the server to take it out for everyone
-- (clearGlass), which syncs it. A window marked against that NPC (DoorMarks) is left alone: they may not use it.
Fixes.glassTiles = 10   -- (the server only takes it out near the player asking)
Fixes.metrics.glassSent, Fixes.metrics.glassMarkedKept = 0, 0

function Fixes.glassy(window)
    return window ~= nil and ask(window, "isSmashed") == true and ask(window, "isGlassRemoved") ~= true
end

-- Windows on and around (x, y, z) that still have glass in them.
function Fixes.glassyWindowsAt(x, y, z)
    local okCell, cell = pcall(getCell)
    local found = {}
    if not okCell or cell == nil then return found end
    for _, d in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
        local sq = ask(cell, "getGridSquare", math.floor(x) + d[1], math.floor(y) + d[2], math.floor(z or 0))
        local objects = ask(sq, "getObjects")
        local size = tonumber(ask(objects, "size")) or 0
        for i = 0, size - 1 do
            local o = objects:get(i)
            if J.isa(o, "IsoWindow") and Fixes.glassy(o) then found[#found + 1] = o end
        end
    end
    return found
end

J.command("clearGlass", function(player, args)
    if type(args) ~= "table" or not tonumber(args.x) or not tonumber(args.y) then return end
    local px, py = ask(player, "getX"), ask(player, "getY")
    if player ~= nil and tonumber(px) and (px - args.x) ^ 2 + (py - args.y) ^ 2 > Fixes.glassTiles * Fixes.glassTiles then return end
    for _, window in ipairs(Fixes.glassyWindowsAt(args.x, args.y, args.z)) do
        J.call(window, "removeBrokenGlass")
        J.call(window, "sync")
    end
end)

-- The client's ask for one window.
function Fixes.sendClearGlass(window)
    local sq = ask(window, "getSquare")
    local x, y, z = ask(sq, "getX"), ask(sq, "getY"), ask(sq, "getZ")
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or not tonumber(x) or type(sendClientCommand) ~= "function" then return false end
    sendClientCommand(player, J.MODULE, "clearGlass", { x = x, y = y, z = z })
    Fixes.metrics.glassSent = Fixes.metrics.glassSent + 1
    return true
end

function Fixes.knockWrap(original)
    return function(window, shell, ...)
        if not J.enabled("alife_fixes") then return original(window, shell, ...) end
        if shell ~= nil and J.DoorMarks ~= nil and J.DoorMarks.refusesObject(shell, window) then
            Fixes.metrics.glassMarkedKept = Fixes.metrics.glassMarkedKept + 1
            return false
        end
        local done = original(window, shell, ...)
        if done == true and J.isMultiplayerClient() then pcall(Fixes.sendClearGlass, window) end
        return done
    end
end

-- ---------------------------------------------------------------- frozen NPCs 60-72 tiles from their owner (MP server)
-- In MP an NPC only moves while a client runs it. A-Life's own audit (Executor.auditOwner) recovers one nobody reports
-- within 60 tiles of its owner (recoverUnreported: replica resends, then a park) and parks one 72+ tiles off, or past 60
-- once its owner dropped it (ownerDroppedAtMs, set only when the client releases it); between 60 and 72 otherwise it does
-- nothing, and the NPC stands frozen. There, once nobody has reported it for `frozen.afterMs`, it's rebuilt in place
-- (Watchdog.forceRecovery: a new shell the engine hands out again), at most `frozen.rebuilds` times, `frozen.gapMs`
-- apart; after that it's parked (A-Life's own parkForOwner). A report from its owner clears the count.
Fixes.frozen = { afterMs = 30000, gapMs = 60000, rebuilds = 2, tries = {} }
Fixes.metrics.rebuilt, Fixes.metrics.parked = 0, 0

function Fixes.unfreeze(binding, now)
    local ex = ProjectALife and ProjectALife.Executor
    local shell = type(binding) == "table" and binding.shell or nil
    if ex == nil or shell == nil or type(ex.serverDelegates) ~= "function" or not ex.serverDelegates() then return false end
    local _, dead = J.call(shell, "isDead")
    if dead == true then return false end
    local _, owner = J.call(shell, "getOwnerPlayer")
    if owner == nil then return false end   -- (no owner: A-Life's own recovery)
    local settings = type(ex.settings) == "table" and ex.settings or {}
    local _, ox = J.call(owner, "getX")
    local _, oy = J.call(owner, "getY")
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local reach = math.max(math.abs((tonumber(ox) or 0) - (tonumber(sx) or 0)), math.abs((tonumber(oy) or 0) - (tonumber(sy) or 0)))
    if reach <= (tonumber(settings.ownerWindowIn) or 60) or reach >= (tonumber(settings.ownerWindowOut) or 72) then return false end
    local uid = binding.uid
    local last = type(ex.lastReportAtMs) == "table" and tonumber(ex.lastReportAtMs[uid]) or nil
    local since = math.max(tonumber(binding.boundAtMs) or now, last or -math.huge)
    if now - since < Fixes.frozen.afterMs then return false end
    local t = Fixes.frozen.tries[uid] or { n = 0, atMs = -math.huge }
    if now - t.atMs < Fixes.frozen.gapMs then return false end
    t.n, t.atMs = t.n + 1, now
    Fixes.frozen.tries[uid] = t
    local why = string.format("owner %.0f tiles away not running it", reach)
    local watchdog = ProjectALife.Watchdog
    if t.n <= Fixes.frozen.rebuilds and type(watchdog) == "table" and type(watchdog.forceRecovery) == "function" then
        local ok, rebuilt = pcall(watchdog.forceRecovery, uid, "jimmy_frozen")
        if ok and rebuilt == true then
            Fixes.metrics.rebuilt = Fixes.metrics.rebuilt + 1
            J.log("alife fixes: " .. tostring(uid) .. " stood frozen (" .. why .. "); rebuilt in place")
            return true
        end
    end
    if type(ex.parkForOwner) == "function" then
        local ok, parked = pcall(ex.parkForOwner, binding, owner, reach, now)
        if ok and parked == true then
            Fixes.metrics.parked = Fixes.metrics.parked + 1
            Fixes.frozen.tries[uid] = nil
            J.log("alife fixes: " .. tostring(uid) .. " stood frozen (" .. why .. "); put away to come back")
            return true
        end
    end
    return false
end

local function singlePlayer()
    return not (type(isServer) == "function" and isServer()) and not (type(isClient) == "function" and isClient())
end

-- ---------------------------------------------------------------- lost bodies
-- An NPC body saved with its area as a plain zombie loads back as one, before A-Life brings the NPC back. Where it was is
-- noted (the restart snapshot below; on a server, the safety net's unloads too), and when that spot loads again the zombie that
-- comes back on it (same floor, within `reach` tiles counted by tile - the game may sit a restored zombie by a wall up to
-- 3 tiles off - within graceMs of the load) is removed in the frame it's made, before any client is sent it
-- (NetworkZombiePacker sends new zombies only after the frame's updates). Only zombies made near a waiting body are queued.
Fixes.unload = { reach = 3, graceMs = 15000, pollMs = 1000, ttlHours = 168, cap = 200, queueCap = 256, nearPad = 6 }
Fixes.metrics.bodiesNoted, Fixes.metrics.bodiesRemoved, Fixes.metrics.bodiesExpired = 0, 0, 0
Fixes.metrics.skippedMarked, Fixes.metrics.restartMissed = 0, 0
Fixes.lostKey = "ProjectALifeJimmy.LostBodies"
Fixes.queue, Fixes.nextPollMs = {}, 0
Fixes.armed = nil   -- (lost bodies waiting for their spot to load; nil until the first poll counts them: anything made is looked at)
Fixes.armedChunks = nil   -- (chunks, 8 tiles, within one of a waiting body's spot: only zombies made there are looked at)
Fixes.entryLoaded = setmetatable({}, { __mode = "k" })   -- lost entry -> when its spot was first seen loaded, this session

local function onServer() return type(isServer) == "function" and isServer() end

local function shellUid(shell)
    local _, data = J.call(shell, "getModData")
    return type(data) == "table" and data.ProjectALifeUID ~= nil and tostring(data.ProjectALifeUID) or nil
end

local function squareLoaded(x, y, z)
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    return sq ~= nil
end

-- A dedicated server unloads a 64-tile cell in the frame no player covers it any more and stores the NPC bodies in it as
-- plain zombies. A-Life parks anyone near a player's window edge (Population.edgeSweep), on a server only on
-- OnTickEvenPaused, before the server moves its players that frame: a teleport or a hitch's burst of moves slipped past.
-- So on a server edgeSweep runs again on OnTick, after the players moved. A body lost anyway (an admin-held NPC, a failed
-- put-away) is noted where it was in world ModData (A-Life's own note, Watchdog.lostSquares, lasts the session only), for
-- the match below when that spot loads again, up to unload.ttlHours later.
function Fixes.serverOn() return onServer() and J.enabled("alife_fixes") end
Fixes.seen = {}   -- uid -> { shell, x, y, z }: the bound shells in the world at the last look (the safety net)

-- The second edge pass (OnTick, a server).
function Fixes.edgePass(now)
    local runtime, pop = ProjectALife and ProjectALife.Runtime, ProjectALife and ProjectALife.Population
    if type(runtime) ~= "table" or runtime.started ~= true or type(pop) ~= "table" or type(pop.edgeSweep) ~= "function" then return 0 end
    local ok, n = pcall(pop.edgeSweep, now)
    return ok and (tonumber(n) or 0) or 0
end

-- Each frame: the bound shells in the world now, with their spots.
function Fixes.noteSeen()
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local seen = {}
    if watchdog ~= nil and type(watchdog.bindings) == "table" then
        for uid, binding in pairs(watchdog.bindings) do
            local shell = type(binding) == "table" and binding.shell or nil
            local _, square = J.call(shell, "getCurrentSquare")
            local _, x = J.call(shell, "getX")
            local _, y = J.call(shell, "getY")
            local _, z = J.call(shell, "getZ")
            if square ~= nil and tonumber(x) and tonumber(y) then seen[uid] = { shell = shell, x = x, y = y, z = tonumber(z) or 0 } end
        end
    end
    Fixes.seen = seen
    return seen
end

-- The lost bodies: { uid, x, y, z, atH, reason } in world ModData, kept until their zombie is removed, their spot has
-- been loaded graceMs without one, ttlHours pass (A-Life's own ghost memory), or cap newer ones push them out. A restart
-- spot too: 0.6.0 to 0.7.0 dropped one after 6 world hours, loaded or not, so a base nobody came back to within that time
-- (an MP player logging in elsewhere and travelling: about 15 real minutes at a one-hour day) kept its saved ghost, which
-- loaded on the guard's post later and bit him. The spot loading is what ends an entry (graceMs); the hours are a backstop.
function Fixes.lostData()
    local d = ModData.getOrCreate(Fixes.lostKey)
    if type(d.lost) ~= "table" then d.lost = {} end
    return d
end

-- The chunks within one of every waiting body's spot (OnZombieCreate looks only at zombies made there).
function Fixes.indexBodies(now)
    local idx, U = {}, Fixes.unload
    for _, e in ipairs(Fixes.lostData().lost) do
        local at = Fixes.entryLoaded[e]
        if at == nil or now == nil or now - at <= U.graceMs then
            local cx, cy = math.floor(e.x / 8), math.floor(e.y / 8)
            for dx = -1, 1 do for dy = -1, 1 do idx[(cx + dx) .. "," .. (cy + dy)] = true end end
        end
    end
    Fixes.armedChunks = idx
    return idx
end

-- outfit: the shell's persistent outfit id (single player only matches a zombie by it, Fixes.outfitFits); quiet: no line each.
function Fixes.noteBody(uid, x, y, z, reason, outfit, quiet)
    local d = Fixes.lostData()
    local entry = { uid = uid, x = x, y = y, z = z, atH = J.worldHours(), reason = reason, outfit = tonumber(outfit) }
    d.lost[#d.lost + 1] = entry
    while #d.lost > Fixes.unload.cap do table.remove(d.lost, 1) end
    Fixes.armed = (Fixes.armed or 0) + 1
    Fixes.metrics.bodiesNoted = Fixes.metrics.bodiesNoted + 1
    Fixes.indexBodies(nil)
    if quiet then return entry end
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = reg and (reg.peek or reg.read)(uid) or nil
    J.log(string.format("alife fixes: %s was lost with their area at %d,%d (%s); the zombie their body comes back as will be removed",
        J.nameOf(record, tostring(uid)), math.floor(x), math.floor(y), tostring(reason)))
    return entry
end

-- The safety net, each frame before the next look: one of last frame's bound shells whose area has gone (same binding and
-- body, no square, its spot unloaded, not dead). A-Life's own put-aways unbind (skipped), a recovery rebinds another body
-- (skipped), a body culled in a loaded area keeps its spot loaded (skipped).
function Fixes.noteLost(now)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return 0 end
    local n = 0
    for uid, s in pairs(Fixes.seen) do
        local binding = watchdog.bindings[uid]
        if type(binding) == "table" and binding.shell == s.shell and shellUid(s.shell) == tostring(uid) then
            local _, square = J.call(s.shell, "getCurrentSquare")
            local _, dead = J.call(s.shell, "isDead")
            if square == nil and dead ~= true and not squareLoaded(s.x, s.y, s.z) then
                Fixes.noteBody(uid, s.x, s.y, s.z, "unloaded")
                n = n + 1
            end
        end
    end
    Fixes.seen = {}
    return n
end

-- Every pollMs: which lost bodies are waiting (their spot unloaded, or loaded less than graceMs ago); the rest go.
function Fixes.pollBodies(now)
    local d, U = Fixes.lostData(), Fixes.unload
    local keep, armed, hours = {}, 0, J.worldHours()
    for _, e in ipairs(d.lost) do
        if hours - (tonumber(e.atH) or hours) > U.ttlHours then
            Fixes.metrics.bodiesExpired = Fixes.metrics.bodiesExpired + 1
        elseif squareLoaded(e.x, e.y, e.z) then
            local at = Fixes.entryLoaded[e]
            -- (the window starts once the game runs: OnTick, where the match is, doesn't on a load or pause screen)
            if at == nil and Fixes.ticked then Fixes.entryLoaded[e], at = now, now end
            if at == nil or now - at <= U.graceMs then keep[#keep + 1], armed = e, armed + 1
            else   -- (loaded, and nothing came back there)
                Fixes.metrics.bodiesExpired = Fixes.metrics.bodiesExpired + 1
                Fixes.reportMissed(e)
            end
        else
            Fixes.entryLoaded[e] = nil
            keep[#keep + 1], armed = e, armed + 1
        end
    end
    d.lost, Fixes.armed = keep, armed
    Fixes.indexBodies(now)
    return armed
end

-- How near a made zombie must be to a waiting spot: unload.reach for an unloaded body, restart.reach for a restart spot.
function Fixes.reachOf(e)
    if e.reason ~= "restart" then return Fixes.unload.reach end
    return Fixes.restart.reach
end

-- A restart spot of an NPC that was walking: where the walk would have taken them by the save (the snapshot can be up to
-- everyMs older than the body the game saved): the spot plus their last walk (dx, dy), shortened to restart.moveCap
-- tiles. nil for one standing still. A zombie made within reach of it but not of the spot (the band ahead) is taken only
-- when it's the only one there and none was made within reach of the spot itself (Fixes.matchBodies): a zombie chasing
-- them, or one wandering ahead, is never guessed at.
function Fixes.projected(e)
    local moved, dx, dy = tonumber(e.moved), tonumber(e.dx), tonumber(e.dy)
    if e.reason ~= "restart" or moved == nil or moved <= 0 or dx == nil or dy == nil then return nil end
    local k = math.min(moved, tonumber(Fixes.restart.moveCap) or 0) / moved
    return math.floor(e.x) + math.floor(dx * k + 0.5), math.floor(e.y) + math.floor(dy * k + 0.5)
end

-- What came near a waiting spot this session without being taken: how many zombies made within reach were A-Life's own
-- (stamped: "marked"; or bound to an NPC: "bound"), how many were in another outfit (single player), and the nearest
-- one made beyond reach (up to unload.nearPad more tiles).
Fixes.entryNear = setmetatable({}, { __mode = "k" })
function Fixes.noteNear(e, why, tiles)
    local n = Fixes.entryNear[e] or { marked = 0, bound = 0, outfit = 0 }
    Fixes.entryNear[e] = n
    if why == "far" then
        if n.nearest == nil or tiles < n.nearest then n.nearest = tiles end
    elseif tiles <= Fixes.reachOf(e) then
        n[why] = (n[why] or 0) + 1
        if why == "marked" then Fixes.metrics.skippedMarked = Fixes.metrics.skippedMarked + 1 end
    end
end

-- A spot that loaded and passed its window with no zombie removed: one line saying what was made near it, so a ghost
-- that got through can be told apart (A-Life's own body skipped, the ghost too far off, nothing made at all).
function Fixes.reportMissed(e)
    local n = Fixes.entryNear[e] or { marked = 0, bound = 0, outfit = 0 }
    Fixes.entryNear[e] = nil
    if e.reason == "restart" then Fixes.metrics.restartMissed = Fixes.metrics.restartMissed + 1 end
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local okRecord, record = pcall(function() return reg and (reg.peek or reg.read)(e.uid) or nil end)
    J.log(string.format("alife fixes: %s spot of %s at %d,%d loaded and no zombie was removed in %d s (within %d tiles: %d A-Life's own skipped, %d bound to an NPC, %d in another outfit; nearest other made: %s)",
        tostring(e.reason), J.nameOf(okRecord and record or nil, tostring(e.uid)), math.floor(e.x), math.floor(e.y),
        math.floor(Fixes.unload.graceMs / 1000), Fixes.reachOf(e), n.marked or 0, n.bound or 0, n.outfit or 0,
        n.nearest ~= nil and (tostring(n.nearest) .. " tiles") or "none"))
end

-- Several zombies made in a restart spot's band ahead and none by the spot itself: none is taken (the ghost may be among
-- them, or a zombie chasing the NPC), logged once a spot.
Fixes.metrics.restartAmbiguous = 0
function Fixes.reportAmbiguous(e, n)
    if type(e) ~= "table" then return end
    local near = Fixes.entryNear[e] or { marked = 0, bound = 0, outfit = 0 }
    Fixes.entryNear[e] = near
    if near.ambiguous then return end
    near.ambiguous = true
    Fixes.metrics.restartAmbiguous = Fixes.metrics.restartAmbiguous + 1
    local px, py = Fixes.projected(e)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local okRecord, record = pcall(function() return reg and (reg.peek or reg.read)(e.uid) or nil end)
    J.log(string.format("alife fixes: restart spot of %s at %d,%d: %d zombies made ahead on their line of travel (around %s,%s) and none by the spot itself; none removed rather than guess",
        J.nameOf(okRecord and record or nil, tostring(e.uid)), math.floor(e.x), math.floor(e.y), n, tostring(px), tostring(py)))
end

-- A-Life's markings on a body: a mod data key starting "ProjectALif" (ProjectALifeUID / Owned / Generation /
-- SpawnedAtMs, stamped as A-Life makes the shell) or its ALifeActor animation variable. A made zombie carrying them is
-- A-Life's own new shell (it brings an NPC back at its last spot, the very spot waiting here, and stamps the body before
-- binding it), never taken for a ghost. A restart ghost doesn't carry them: the game saves a zombie through its population
-- manager with its place, state and outfit only (no mod data, no animation variables), and a marked body A-Life doesn't
-- own is A-Life's own to remove (OrphanGuard.tick: a uid not owned by the runtime).
local function marked(z)
    local guard = ProjectALife and ProjectALife.OrphanGuard
    if guard ~= nil and type(guard.marked) == "function" then
        local ok, yes = pcall(guard.marked, z)
        if ok then return yes == true end
    end
    local _, data = J.call(z, "getModData")
    if type(data) == "table" then
        for key in pairs(data) do if type(key) == "string" and string.sub(key, 1, 11) == "ProjectALif" then return true end end
    end
    local _, actor = J.call(z, "GetVariable", "ALifeActor")
    return tostring(actor) == "true"
end

-- A persistent outfit id without the engine's fallen-hat bit (0x8000, PersistentOutfits.setFallenHat): a hat lost since
-- doesn't make it another outfit.
function Fixes.plainOutfit(id)
    id = tonumber(id)
    if id == nil then return nil end
    id = math.floor(id)
    if J.mod(id, 65536) >= 32768 then id = id - 32768 end
    return id
end

-- Is a zombie in outfit `got` the body noted with `want`? Only asked in single player, where a saved zombie keeps its id:
-- A-Life's shells have id 0, so its ghost loads with 0 and an ordinary zombie (a real outfit) is never taken for it. On a
-- server the reloaded zombie is given a random outfit as it's made (VirtualZombieManager.createZombieOutsideWorld), so
-- the id says nothing there (onServer: always yes). Unknown (nil) on either side says yes.
function Fixes.outfitFits(want, got)
    if onServer() then return true end
    want, got = Fixes.plainOutfit(want), Fixes.plainOutfit(got)
    return want == nil or got == nil or want == got
end

-- The shells A-Life has bound to an NPC right now (never taken for a lost body, stamped or not).
local function boundShells()
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local set = {}
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return set end
    for _, binding in pairs(watchdog.bindings) do
        if type(binding) == "table" and binding.shell ~= nil then set[binding.shell] = true end
    end
    return set
end

-- The zombies made this frame (OnZombieCreate, queued while any body waits), matched on OnTick of the same frame to the
-- waiting bodies nearest them (same floor, within reach - Fixes.reachOf: tighter for a restart spot - and in single player the
-- shell's outfit for a restart spot), each body and each zombie
-- once; the matched zombies removed. A restart spot of a walking NPC also takes the one zombie in its band ahead
-- (Fixes.projected) when none came within reach of the spot; two or more there, none. Never one of A-Life's own bodies (stamped when made, or bound to an NPC), a dead one,
-- or a player turned.
function Fixes.matchBodies(now)
    if #Fixes.queue == 0 then return 0 end
    local zs, U = Fixes.queue, Fixes.unload
    Fixes.queue = {}
    local d = Fixes.lostData()
    local pairsFound = {}
    local plainE, bandE = {}, {}   -- (entries with a zombie within reach of the spot; the band ahead's zombies, by entry)
    local bound = boundShells()
    for zi, z in ipairs(zs) do
        local _, dead = J.call(z, "isDead")
        local _, square = J.call(z, "getCurrentSquare")
        local _, turned = J.call(z, "isReanimatedPlayer")
        local _, x = J.call(z, "getX")
        local _, y = J.call(z, "getY")
        local _, zz = J.call(z, "getZ")
        x, y = tonumber(x), tonumber(y)
        -- (why a zombie made by a waiting spot was passed over, for the spot's line if nothing is removed there)
        local skip = (bound[z] and "bound") or (marked(z) and "marked") or nil
        if dead ~= true and square ~= nil and turned ~= true and x ~= nil and y ~= nil then
            local _, outfit = J.call(z, "getPersistentOutfitID")
            for ei, e in ipairs(d.lost) do
                local at = Fixes.entryLoaded[e]
                if (at == nil or now - at <= U.graceMs) and math.floor(tonumber(zz) or 0) == math.floor(tonumber(e.z) or 0) then
                    local tiles = math.max(math.abs(math.floor(x) - math.floor(e.x)), math.abs(math.floor(y) - math.floor(e.y)))
                    local restart = e.reason == "restart"
                    local reach = Fixes.reachOf(e)
                    local fits = not restart or Fixes.outfitFits(e.outfit, outfit)
                    local px, py = Fixes.projected(e)
                    local ahead = px ~= nil and math.max(math.abs(math.floor(x) - px), math.abs(math.floor(y) - py)) or nil
                    if skip == nil and tiles <= reach and fits then
                        pairsFound[#pairsFound + 1] = { dist = math.max(math.abs(x - e.x), math.abs(y - e.y)), zi = zi, ei = ei }
                        plainE[ei] = true
                    elseif skip == nil and fits and ahead ~= nil and ahead <= reach then
                        bandE[ei] = bandE[ei] or {}
                        table.insert(bandE[ei], { zi = zi, dist = math.max(math.abs(x - px - 0.5), math.abs(y - py - 0.5)) })
                    elseif tiles <= reach + Fixes.unload.nearPad then
                        Fixes.noteNear(e, skip or (fits and "far") or "outfit", tiles)
                    end
                end
            end
        end
    end
    -- the band ahead: only the one zombie there, and only with none made within reach of the spot itself
    for ei, list in pairs(bandE) do
        if not plainE[ei] then
            if #list == 1 then
                pairsFound[#pairsFound + 1] = { dist = 1000 + list[1].dist, zi = list[1].zi, ei = ei, ahead = true }
            else
                Fixes.reportAmbiguous(d.lost[ei], #list)
            end
        end
    end
    table.sort(pairsFound, function(a, b)   -- (a full order: Kahlua's sort isn't stable)
        if a.dist ~= b.dist then return a.dist < b.dist end
        if a.zi ~= b.zi then return a.zi < b.zi end
        return a.ei < b.ei
    end)
    local usedZ, usedE, n = {}, {}, 0
    local reg = ProjectALife and ProjectALife.ActorRegistry
    for _, p in ipairs(pairsFound) do
        if not usedZ[p.zi] and not usedE[p.ei] then
            usedZ[p.zi], usedE[p.ei] = true, true
            local z, e = zs[p.zi], d.lost[p.ei]
            J.call(z, "removeFromWorld")
            J.call(z, "removeFromSquare")   -- (both: removeFromWorld lets go of its population record, so it isn't saved again)
            n = n + 1
            Fixes.metrics.bodiesRemoved = Fixes.metrics.bodiesRemoved + 1
            local record = reg and (reg.peek or reg.read)(e.uid) or nil
            Fixes.entryNear[e] = nil
            if e.reason == "restart" then
                Fixes.metrics.restartGhosts = Fixes.metrics.restartGhosts + 1
                J.log(string.format("alife fixes: removed a restart ghost of %s at %d,%d%s (their body was saved as a zombie when the game stopped)",
                    J.nameOf(record, tostring(e.uid)), math.floor(e.x), math.floor(e.y), p.ahead and " (ahead on their line of travel)" or ""))
            else
                J.log(string.format("alife fixes: removed the zombie %s's lost body came back as at %d,%d (%s)", J.nameOf(record, tostring(e.uid)),
                    math.floor(e.x), math.floor(e.y), tostring(e.reason)))
            end
        end
    end
    if n > 0 then
        local keep = {}
        for ei, e in ipairs(d.lost) do if not usedE[ei] then keep[#keep + 1] = e end end
        d.lost = keep
        Fixes.armed = math.max(0, (Fixes.armed or n) - n)
        Fixes.indexBodies(now)
    end
    return n
end

-- Restart ghosts (two reports from dedicated servers, 2026-10: after a restart or a reconnect "a zombie appears next to
-- every NPC", a real one that bites). The NPC bodies loaded when the game stops are saved with their area as plain zombies.
-- On boot A-Life puts every NPC that was out back to dormant at its last position (ActorRegistry restore), right where that
-- zombie loads, and brings the NPC back beside it. A-Life's cleanup for this (OrphanGuard.savedGhost) reads squares
-- OrphanGuard.recordSaved writes on OnSave, which never fires on a dedicated server; A-Life doesn't call recordSaved at
-- all now, and its reload sweep only knows losses of the running session (Watchdog.lostSquares, not saved). So this runs
-- on a server and in single player (a crash, or any quit).
-- Every everyMs, and whenever A-Life puts an NPC away (SpawnService.dehydrate, wrapped) or one dies (or the game saves), one snapshot of each bound shell's spot (uid, tile, outfit) goes
-- in world ModData, replacing the last one: one spot per NPC, never a trail. The world saves it together with the zombies
-- (the same save, so a crash matches too). On the next session's start that snapshot becomes lost bodies (reason
-- "restart", kept until their spot loads: unload.ttlHours at most), then is cleared: the zombie that loads nearest a spot (same floor, within reach, within
-- graceMs of the spot loading, one per spot, never one bound to an NPC; in single player only one with the shell's outfit,
-- 0) is removed as it's made, by the lost bodies' match.
Fixes.restart = { everyMs = 2000, nextMs = 0, booted = false, count = 0, reach = 2, moveCap = 3, lastRegular = {}, regularAtMs = nil }
Fixes.snapKey = "ProjectALifeJimmy.ShellSnapshot"
Fixes.ticked = false      -- (OnTick has run this session: a lost body's window starts only then)
Fixes.metrics.restartGhosts, Fixes.metrics.restartNoted = 0, 0

-- On the machine that owns the NPC bodies' saving: a server, or single player (never an MP client).
function Fixes.restartOn() return J.enabled("alife_fixes") and (onServer() or singlePlayer()) end

-- Write this moment's snapshot over the last one. The number of shells in it. Each spot also keeps the NPC's last walk:
-- `dx`, `dy` from where the last regular snapshot (regular: the everyMs cadence) had them to here, and `moved` (the larger
-- of the two, tiles), for the restart match's band ahead on their line of travel (Fixes.projected). A rewrite (a put-away,
-- a death, a save) within everyMs of the last regular snapshot keeps that snapshot's walk when it was the longer, so the
-- rewrite doesn't hide it; later, only what moved since the last regular snapshot counts. The regular snapshots' spots
-- are kept in memory (restart.lastRegular), apart from the ModData copy every write replaces.
function Fixes.snapshot(regular)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return 0 end
    local R = Fixes.restart
    local now = J.nowMs()
    R.lastRegular = type(R.lastRegular) == "table" and R.lastRegular or {}
    local keepOld = regular ~= true and tonumber(R.regularAtMs) ~= nil and now - R.regularAtMs < R.everyMs
    local list, nextRegular = {}, {}
    for uid, binding in pairs(watchdog.bindings) do
        local shell = type(binding) == "table" and binding.shell or nil
        local _, square = J.call(shell, "getCurrentSquare")
        local _, dead = J.call(shell, "isDead")
        if square ~= nil and dead ~= true and shellUid(shell) == tostring(uid) and #list < Fixes.unload.cap then
            local _, x = J.call(shell, "getX")
            local _, y = J.call(shell, "getY")
            local _, z = J.call(shell, "getZ")
            local _, outfit = J.call(shell, "getPersistentOutfitID")
            if tonumber(x) ~= nil and tonumber(y) ~= nil then
                local e = { uid = uid, x = math.floor(x), y = math.floor(y), z = math.floor(tonumber(z) or 0), outfit = tonumber(outfit) }
                local last = R.lastRegular[tostring(uid)]
                local dx, dy = 0, 0
                if last ~= nil then dx, dy = e.x - last.x, e.y - last.y end
                if keepOld and last ~= nil and (tonumber(last.moved) or 0) > math.max(math.abs(dx), math.abs(dy)) then
                    dx, dy = last.dx, last.dy
                end
                local moved = math.max(math.abs(dx), math.abs(dy))
                if moved > 0 then e.moved, e.dx, e.dy = moved, dx, dy end
                list[#list + 1] = e
                nextRegular[tostring(uid)] = { x = e.x, y = e.y, moved = moved, dx = dx, dy = dy }
            end
        end
    end
    ModData.getOrCreate(Fixes.snapKey).shells = list
    if regular == true then R.lastRegular, R.regularAtMs = nextRegular, now end
    R.count = #list
    return #list
end

-- Once a session, before the first snapshot is written: the last session's snapshot becomes lost bodies, then is cleared.
-- (After world ModData has loaded: OnInitGlobalModData, or the first tick.)
function Fixes.restartBoot()
    local R = Fixes.restart
    if R.booted then return 0 end
    R.booted = true
    local d = ModData.getOrCreate(Fixes.snapKey)
    local list = type(d.shells) == "table" and d.shells or {}
    d.shells = {}
    local lost = Fixes.lostData()
    Fixes.armed = #lost.lost   -- (waiting bodies indexed from the start: zombies loading elsewhere don't fill the queue)
    Fixes.indexBodies(nil)
    local n = 0
    for _, e in ipairs(list) do
        if type(e) == "table" and e.uid ~= nil and tonumber(e.x) ~= nil and tonumber(e.y) ~= nil then
            local keep = {}   -- (an older restart spot of the same NPC, from a session whose spot never loaded, makes way)
            for _, old in ipairs(lost.lost) do
                if not (old.reason == "restart" and tostring(old.uid) == tostring(e.uid)) then keep[#keep + 1] = old end
            end
            lost.lost = keep
            local entry = Fixes.noteBody(e.uid, e.x + 0.5, e.y + 0.5, tonumber(e.z) or 0, "restart", e.outfit, true)
            if (tonumber(e.moved) or 0) > 0 and tonumber(e.dx) ~= nil and tonumber(e.dy) ~= nil then
                entry.moved, entry.dx, entry.dy = math.floor(tonumber(e.moved)), tonumber(e.dx), tonumber(e.dy)
            end
            n = n + 1
        end
    end
    Fixes.metrics.restartNoted = Fixes.metrics.restartNoted + n
    if n > 0 then
        J.log(string.format("alife fixes: %d NPCs were out when the game last stopped; the zombie that loads on one of their spots will be removed as a restart ghost", n))
    end
    return n
end

function Fixes.restartTick(regular)
    Fixes.restartBoot()
    return Fixes.snapshot(regular)
end

-- An NPC put away or dead: write the snapshot again now, so its spot isn't armed if the game stops before the next one.
function Fixes.resnap()
    if not Fixes.restartOn() then return 0 end
    local ok, n = pcall(Fixes.restartTick)
    return ok and n or 0
end

J.on("actorDied", function() Fixes.resnap() end)

if Events ~= nil then
    if Events.OnInitGlobalModData then
        Events.OnInitGlobalModData.Add(function()
            if Fixes.restartOn() then pcall(Fixes.restartBoot) end
        end)
    end
    if Events.OnSave then Events.OnSave.Add(function() Fixes.resnap() end) end   -- (single player and hosts; never a dedicated server)
    if Events.OnTickEvenPaused then
        Events.OnTickEvenPaused.Add(function()
            local now = J.nowMs()
            if Fixes.serverOn() then
                local ok, err = pcall(Fixes.noteLost, now)
                if not ok then J.log("alife fixes: lost-body note failed: " .. tostring(err)) end
                pcall(Fixes.noteSeen)
            end
            if not Fixes.restartOn() then return end
            if now >= Fixes.restart.nextMs then
                Fixes.restart.nextMs = now + Fixes.restart.everyMs
                local ok, err = pcall(Fixes.restartTick, true)
                if not ok then J.log("alife fixes: shell snapshot failed: " .. tostring(err)) end
            end
            if now >= Fixes.nextPollMs then
                Fixes.nextPollMs = now + Fixes.unload.pollMs
                pcall(Fixes.pollBodies, now)
            end
        end)
    end
    if Events.OnZombieCreate then
        Events.OnZombieCreate.Add(function(zombie)
            if (Fixes.armed == nil or Fixes.armed > 0) and #Fixes.queue < Fixes.unload.queueCap and Fixes.restartOn() then
                -- (only near a waiting body; a zombie whose spot isn't set yet, or before the first poll, is looked at anyway)
                local _, x = J.call(zombie, "getX")
                local _, y = J.call(zombie, "getY")
                x, y = tonumber(x), tonumber(y)
                if Fixes.armedChunks == nil or x == nil or y == nil or (x == 0 and y == 0)
                        or Fixes.armedChunks[math.floor(x / 8) .. "," .. math.floor(y / 8)] == true then
                    Fixes.queue[#Fixes.queue + 1] = zombie
                end
            end
        end)
    end
    if Events.OnTick then
        Events.OnTick.Add(function()
            Fixes.ticked = true
            if not Fixes.restartOn() then Fixes.queue = {} return end
            local now = J.nowMs()
            if Fixes.serverOn() then Fixes.edgePass(now) end   -- (after the server moved its players this frame)
            if #Fixes.queue == 0 then return end
            local ok, err = pcall(Fixes.matchBodies, now)
            if not ok then Fixes.queue = {} J.log("alife fixes: lost-body match failed: " .. tostring(err)) end
        end)
    end
end

-- ---------------------------------------------------------------- no zombies made inside a base (sandbox, off by default)
-- A guard on a tower post was bitten by a zombie that "spawned in the tower" (2026-10-09). Most such zombies are a restart
-- ghost (above) or a lost body, but the game itself also makes zombies inside a base while nobody is there to
-- see: the population manager fills an area as it loads, stories dress a building, and a body the restart snapshot missed
-- loads as one. Sandbox AlifeFixes_NoZombiesInBase (with "Fix A-Life bugs"), on the machine that makes zombies (a server,
-- or single player; never an MP client, where OnZombieCreate also fires for every zombie the server sends): a zombie made
-- (OnZombieCreate, only fired from VirtualZombieManager.createRealZombieAlways: chunk loads, the population manager,
-- stories, the sleeping event, admin and mod spawns - read from the 42.21 jar) is removed on OnTick of the same frame
-- (before any client is sent it, and before single player draws it) when it stands
--   * inside a building area (main or quarters; a quarters room on its own floor) of a base, or
--   * on any floor above the ground inside any area of a base (a tower, a roof).
-- Never one that walked in: a zombie already in the world never comes through OnZombieCreate - but a saved one does each
-- time its area loads again (a player came back, the server restarted), so the zombies inside each base are noted while
-- it's loaded (Fixes.noteBaseZombies, every game minute: their tiles, in ModData) and one made again on or beside a noted
-- tile is left alone, once per tile (Fixes.inBase.keepTiles). Never a body that turned: the engine reanimates a corpse
-- through IsoDeadBody (reanimateNow / reanimateLater), not createRealZombieAlways, and isReanimatedPlayer /
-- isUsingWornItems (a turned player or NPC, also once saved and loaded again) are left alone, as are A-Life's own shells
-- (stamped, or bound to an NPC, by the same frame's OnTick). Zombies spawned there by an admin or another mod go too
-- (they come the same way). Yard zombies on the ground floor are left: they can wander in from the street, and the base
-- sweep (Residents) deals with them.
Fixes.inBase = { cap = 128, queue = {}, key = "ProjectALifeJimmy.BaseZombies", keepTiles = 2, perBase = 64, scanCap = 2000 }
Fixes.metrics.baseZombiesRemoved = 0

function Fixes.noZombiesOn()
    return J.enabled("alife_fixes") and J.opt("AlifeFixes_NoZombiesInBase", false) == true and (onServer() or singlePlayer())
end

-- The base whose building, or upper floor, the tile (x, y) on floor z is in, or nil. A quarters area dragged out counts
-- only where the square is indoors (BaseAreas.indoorsAt): an outdoor camp, which may reach past the grounds, keeps nothing.
function Fixes.baseKeeps(x, y, z)
    local B = J.BaseAreas
    if B == nil or type(B.list) ~= "function" then return nil end
    x, y, z = math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)
    for _, a in ipairs(B.list()) do
        if x >= a.x1 and x <= a.x2 and y >= a.y1 and y <= a.y2 then
            if a.drawn == true then
                if B.indoorsAt(x, y, z) then return a.baseId end
            else
                if B.isBuilding(a) and (a.roomId == nil or math.floor(tonumber(a.z) or 0) == z) then return a.baseId end
                if z >= 1 and a.roomId == nil then return a.baseId end
            end
        end
    end
    return nil
end

-- The zombies made this frame inside a base, removed; how many.
function Fixes.clearBases()
    local list = Fixes.inBase.queue
    if #list == 0 then return 0 end
    Fixes.inBase.queue = {}
    local bound = boundShells()
    local byBase, n = {}, 0
    for _, z in ipairs(list) do
        local _, dead = J.call(z, "isDead")
        local _, square = J.call(z, "getCurrentSquare")
        local _, turned = J.call(z, "isReanimatedPlayer")
        local _, worn = J.call(z, "isUsingWornItems")
        if dead ~= true and square ~= nil and turned ~= true and worn ~= true and not bound[z] and not marked(z) and J.shellUid(z) == nil then
            local _, x = J.call(z, "getX")
            local _, y = J.call(z, "getY")
            local _, zz = J.call(z, "getZ")
            local baseId = tonumber(x) ~= nil and tonumber(y) ~= nil and Fixes.baseKeeps(x, y, zz) or nil
            if baseId ~= nil and Fixes.wasInside(baseId, x, y, zz) then
                Fixes.metrics.baseZombiesKept = (Fixes.metrics.baseZombiesKept or 0) + 1
            elseif baseId ~= nil then
                J.call(z, "removeFromWorld")
                J.call(z, "removeFromSquare")
                n = n + 1
                byBase[baseId] = (byBase[baseId] or 0) + 1
                Fixes.metrics.baseZombiesRemoved = Fixes.metrics.baseZombiesRemoved + 1
            end
        end
    end
    local B = J.BaseAreas
    for baseId, count in pairs(byBase) do
        local base = B and type(B.base) == "function" and B.base(baseId) or nil
        J.log(string.format("alife fixes: removed %d zombie(s) the game made inside base %s", count, tostring(base and base.name or baseId)))
    end
    return n
end

-- The zombies noted inside each base when it was last loaded: ModData baseId -> { { x, y, z } }.
function Fixes.baseZombies()
    local d = ModData.getOrCreate(Fixes.inBase.key)
    if type(d.bases) ~= "table" then d.bases = {} end
    return d.bases
end

-- Was a zombie noted inside this base on or beside (x, y, z) (Fixes.inBase.keepTiles) when it was last loaded? The tile
-- is used up: each noted zombie lets one through.
function Fixes.wasInside(baseId, x, y, z)
    local list = Fixes.baseZombies()[baseId]
    if type(list) ~= "table" then return false end
    local reach, floor = Fixes.inBase.keepTiles, math.floor(tonumber(z) or 0)
    for i, t in ipairs(list) do
        if type(t) == "table" and t.z == floor and math.abs(t.x - math.floor(x)) <= reach and math.abs(t.y - math.floor(y)) <= reach then
            table.remove(list, i)
            return true
        end
    end
    return false
end

-- Is the tile of a note loaded here (its ground-floor square: upstairs has squares only where something is built)?
function Fixes.noteLoaded(cell, t)
    local _, sq = J.call(cell, "getGridSquare", t.x, t.y, 0)
    return sq ~= nil
end

-- Once a game minute on the machine that makes zombies, with the option on: the live zombies (not A-Life's) inside each
-- base's buildings or upper floors, noted per base (at most inBase.perBase). Tile by tile: a note on a square loaded now
-- is replaced by what's seen, one on a square not loaded stays (until 0.8.2 a base was noted only while both corners of
-- every area were loaded, which a base bigger than the loaded window never is, so its notes never changed). Returns how
-- many bases' notes changed.
function Fixes.noteBaseZombies()
    local B = J.BaseAreas
    if B == nil or type(B.data) ~= "function" then return 0 end
    local okCell, cell = pcall(getCell)
    local okList, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(okList and list or nil, "size")
    local found = {}
    local bound = boundShells()
    for i = 0, math.min(tonumber(size) or 0, Fixes.inBase.scanCap) - 1 do
        local z = list:get(i)
        local _, dead = J.call(z, "isDead")
        if dead ~= true and not bound[z] and J.shellUid(z) == nil then
            local _, x = J.call(z, "getX")
            local _, y = J.call(z, "getY")
            local _, zz = J.call(z, "getZ")
            local baseId = tonumber(x) ~= nil and tonumber(y) ~= nil and Fixes.baseKeeps(x, y, zz) or nil
            if baseId ~= nil then
                found[baseId] = found[baseId] or {}
                local t = found[baseId]
                if #t < Fixes.inBase.perBase then t[#t + 1] = { x = math.floor(x), y = math.floor(y), z = math.floor(tonumber(zz) or 0) } end
            end
        end
    end
    local saved, n = Fixes.baseZombies(), 0
    for baseId in pairs(B.data().bases or {}) do
        local fresh, dropped = found[baseId] or {}, false
        local keep = {}
        for _, t in ipairs(fresh) do keep[#keep + 1] = t end
        for _, t in ipairs(type(saved[baseId]) == "table" and saved[baseId] or {}) do
            if type(t) == "table" and tonumber(t.x) and tonumber(t.y) and okCell and cell ~= nil and Fixes.noteLoaded(cell, t) then dropped = true
            elseif type(t) == "table" and #keep < Fixes.inBase.perBase then keep[#keep + 1] = t end
        end
        if #fresh > 0 or dropped then
            saved[baseId] = #keep > 0 and keep or nil
            n = n + 1
        end
    end
    for baseId in pairs(saved) do if B.base(baseId) == nil then saved[baseId] = nil end end
    return n
end

if Events ~= nil then
    if Events.EveryOneMinute then
        Events.EveryOneMinute.Add(function()
            if not Fixes.noZombiesOn() then return end
            local ok, err = pcall(Fixes.noteBaseZombies)
            if not ok then J.log("alife fixes: noting the zombies inside bases failed: " .. tostring(err)) end
        end)
    end
    if Events.OnZombieCreate then
        Events.OnZombieCreate.Add(function(zombie)
            if #Fixes.inBase.queue < Fixes.inBase.cap and Fixes.noZombiesOn() then
                Fixes.inBase.queue[#Fixes.inBase.queue + 1] = zombie
            end
        end)
    end
    if Events.OnTick then
        Events.OnTick.Add(function()   -- (after the lost-body match above: a ghost is counted as one)
            if #Fixes.inBase.queue == 0 then return end
            if not Fixes.noZombiesOn() then Fixes.inBase.queue = {} return end
            local ok, err = pcall(Fixes.clearBases)
            if not ok then Fixes.inBase.queue = {} J.log("alife fixes: base zombie check failed: " .. tostring(err)) end
        end)
    end
end

-- ---------------------------------------------------------------- recycled clothing (multiplayer server)
-- 42.21 MP (a player: zombies "endlessly" dropping gas masks they weren't visibly wearing and didn't carry; the investigation,
-- 2026-10-01, read from the 42.21 jar): the engine reuses zombie objects, and neither the reuse
-- (VirtualZombieManager.createZombieOutsideWorld) nor IsoZombie.resetForReuse empties the clothing list (itemVisuals), so on
-- the server a reused zombie still has the clothes of whoever had that object last: an A-Life NPC (A-Life writes its NPCs'
-- clothes there and never empties it: the cordon's Hat_GasMask and Hat_Army) or a corpse. The server never dresses a living
-- ordinary zombie (clients draw it from its outfit id; the server dresses it at death, DoZombieInventory), yet it decides
-- hits: WeaponHit.process calls Hit (which fires OnHitZombie), then helmetFall, which rolls on that list (a zombie drops when
-- the roll is above ChanceToFall: a gas mask on ~94 percent of body hits) and drops a new item the zombie isn't drawn wearing.
-- So, on the server only, for a living zombie whose outfit isn't set up (not A-Life's, not drawn from worn items):
--   made: A-Life empties its leftover list itself (RecycledClothing.clearOnCreate, on OnZombieCreate); a reused body we
--     were watching for a fallen hat is another zombie now.
--   hit (OnHitZombie, before helmetFall): it's dressed in its outfit (dressInPersistentOutfitID, the call DoZombieInventory
--     makes at death), so the server drops a hat players see, and the corpse wears that outfit less a hat that fell (not
--     one on the ground and another on the body). OnHitZombie is the first thing IsoZombie.Hit does, so the hit's own
--     blood lands on the new clothes, and with the outfit set up vanilla doesn't dress it again at death: the corpse keeps
--     the fight's blood, as in single player (vanilla's death dressing wiped it). With no outfit (id 0) the list is emptied.
--   a hat that fell (a real one can, now): the engine doesn't say so in the zombie's outfit id (helmetFall records it for
--     players only, and the hit packet's "helmet fell" flag is never set: helmetFall answers false on a client), so a client
--     shown the zombie later would draw the hat again, and an unload and reload would put it back to fall once more. A
--     zombie dressed in something that can fall is watched (`watch`); once its list is shorter, the id gets the bit the
--     engine's own PersistentOutfits.setFallenHat sets (0x8000, `hatBit`), which the zombie packet and the unloaded
--     record both carry.
Fixes.stale = { logEveryMs = 60000, nextLogMs = 0, since = 0, names = 8,
    hatBit = 32768, sweepMs = 1000, nextSweepMs = 0, watch = {}, watching = 0 }   -- watch: zombie -> { id, size } as dressed
Fixes.metrics.staleCleared, Fixes.metrics.dressedOnHit, Fixes.metrics.hatsRecorded = 0, 0, 0

-- A living zombie whose clothing the server never set, so whatever is on its list is a reused body's. Not dead, not one the
-- engine draws from its worn items (isUsingWornItems: a reanimated player - a turned NPC or player - or a fake-dead one),
-- not one whose outfit is set up (A-Life's NPCs, story zombies, one already dressed), not an A-Life NPC (J.shellUid).
-- (Most hits stop at the first question: a zombie is dressed on its first.)
function Fixes.undressed(zombie)
    local _, init = J.call(zombie, "isPersistentOutfitInit")
    if init ~= false then return false end
    local _, dead = J.call(zombie, "isDead")
    if dead ~= false then return false end
    local _, worn = J.call(zombie, "isUsingWornItems")
    if worn ~= false then return false end
    return J.shellUid(zombie) == nil
end

local function visualTypes(list)
    local out = {}
    local _, n = J.call(list, "size")
    for i = 0, (tonumber(n) or 0) - 1 do
        local _, visual = J.call(list, "get", i)
        local _, kind = J.call(visual, "getItemType")
        if kind ~= nil then out[#out + 1] = { kind = tostring(kind), visual = visual } end
    end
    return out
end

-- What was on the list before and isn't after (by item type, each copy once).
local function goneFrom(before, after)
    local left, gone = {}, {}
    for _, e in ipairs(after) do left[e.kind] = (left[e.kind] or 0) + 1 end
    for _, e in ipairs(before) do
        if (left[e.kind] or 0) > 0 then left[e.kind] = left[e.kind] - 1 else gone[#gone + 1] = e end
    end
    return gone
end

-- Can a hit knock it off (what helmetFallFromVisuals rolls on, and what a "hat fell" outfit id leaves out)?
local function canFall(visual)
    local _, item = J.call(visual, "getScriptItem")
    local _, chance = J.call(item, "getChanceToFall")
    return (tonumber(chance) or 0) > 0
end

-- The items for the log, the ones a hit could knock off (ChanceToFall) first, at most `names` of them.
local function describe(entries)
    local falls, rest = {}, {}
    for _, e in ipairs(entries) do
        if canFall(e.visual) then falls[#falls + 1] = e.kind .. " (can fall off)" else rest[#rest + 1] = e.kind end
    end
    local names = {}
    for _, list in ipairs({ falls, rest }) do
        for _, name in ipairs(list) do if #names < Fixes.stale.names then names[#names + 1] = name end end
    end
    local more = #falls + #rest - #names
    return table.concat(names, ", ") .. (more > 0 and (", +" .. more .. " more") or "")
end

-- Counted, and one line a minute at most naming what went (removed: nil when no line was due to be written).
local function noteStale(removed, how)
    local S = Fixes.stale
    Fixes.metrics.staleCleared = Fixes.metrics.staleCleared + 1
    S.since = S.since + 1
    local now = J.nowMs()
    if removed == nil or now < S.nextLogMs then return end
    S.nextLogMs = now + S.logEveryMs
    J.log(string.format("alife fixes: a recycled zombie still had a previous user's clothing on the server (%s): %s; %d such zombies since the last line",
        describe(removed), how, S.since))
    S.since = 0
end

local function unwatch(zombie)
    local S = Fixes.stale
    if S.watch[zombie] == nil then return end
    S.watch[zombie] = nil
    S.watching = S.watching - 1
end

-- Just dressed in outfit `id`: watched while it wears something that can fall, unless the id says a hat fell already (the
-- outfit is then dressed without those). The id can be negative (its top bit: female), hence J.mod.
function Fixes.watchHat(zombie, id)
    local S = Fixes.stale
    if J.mod(math.floor(id / S.hatBit), 2) ~= 0 then return false end
    local _, list = J.call(zombie, "getItemVisuals")
    local _, n = J.call(list, "size")
    n = tonumber(n) or 0
    for i = 0, n - 1 do
        local _, visual = J.call(list, "get", i)
        if canFall(visual) then
            if S.watch[zombie] == nil then S.watching = S.watching + 1 end
            S.watch[zombie] = { id = id, size = n }
            return true
        end
    end
    return false
end

-- The watched zombies whose list is shorter than it was dressed (only helmetFall takes from it): the fall goes into the
-- outfit id. Dead ones, ones the engine took back (reuse unsets the outfit) or gave another outfit are let go, their
-- list not read (for one drawn from its worn items, a dead one, reading it rewrites it).
function Fixes.recordFallen()
    local S, done, n = Fixes.stale, {}, 0
    for zombie, w in pairs(S.watch) do
        local _, init = J.call(zombie, "isPersistentOutfitInit")
        local _, dead = J.call(zombie, "isDead")
        local _, worn = J.call(zombie, "isUsingWornItems")
        local _, id = J.call(zombie, "getPersistentOutfitID")
        local size = nil
        if init == true and dead == false and worn == false and tonumber(id) == w.id then
            local _, list = J.call(zombie, "getItemVisuals")
            local _, count = J.call(list, "size")
            size = tonumber(count)
        end
        if size == nil then
            done[#done + 1] = zombie
        elseif size < w.size then
            done[#done + 1] = zombie
            if J.call(zombie, "setPersistentOutfitID", w.id + S.hatBit, true) then n = n + 1 end
        end
    end
    for _, zombie in ipairs(done) do unwatch(zombie) end
    Fixes.metrics.hatsRecorded = Fixes.metrics.hatsRecorded + n
    return n
end

function Fixes.onZombieCreate(zombie)
    unwatch(zombie)   -- (a reused body is another zombie now)
end

function Fixes.dressOnHit(zombie)
    if not Fixes.undressed(zombie) then return false end
    local _, list = J.call(zombie, "getItemVisuals")
    local _, n = J.call(list, "size")
    local before = (tonumber(n) or 0) > 0 and visualTypes(list) or nil
    local _, id = J.call(zombie, "getPersistentOutfitID")
    id = tonumber(id) or 0
    if id ~= 0 then
        if not J.call(zombie, "dressInPersistentOutfitID", id) then return false end
        Fixes.metrics.dressedOnHit = Fixes.metrics.dressedOnHit + 1
        if before ~= nil then
            local _, now = J.call(zombie, "getItemVisuals")
            local gone = goneFrom(before, visualTypes(now))
            if #gone > 0 then noteStale(gone, "dressed in its own outfit when hit") end
        end
        Fixes.watchHat(zombie, id)
        return true
    end
    if before == nil or not J.call(list, "clear") then return false end
    noteStale(before, "emptied when hit (it has no outfit to dress it in)")
    return true
end

if Events ~= nil then
    if Events.OnZombieCreate then
        Events.OnZombieCreate.Add(function(zombie)
            if onServer() then pcall(Fixes.onZombieCreate, zombie) end
        end)
    end
    if Events.OnHitZombie then
        Events.OnHitZombie.Add(function(zombie)
            if onServer() and J.enabled("alife_fixes") then pcall(Fixes.dressOnHit, zombie) end
        end)
    end
    if Events.OnTick then
        Events.OnTick.Add(function()
            local S = Fixes.stale
            if S.watching <= 0 or not onServer() then return end
            local now = J.nowMs()
            if now < S.nextSweepMs then return end
            S.nextSweepMs = now + S.sweepMs
            if not J.enabled("alife_fixes") then S.watch, S.watching = {}, 0 return end
            pcall(Fixes.recordFallen)
        end)
    end
end

-- Crops trampled by NPCs. The engine destroys a plant under any zombie body (IsoZombie.updateInternal ->
-- IsoGridSquare.destroyFarmingPlant, about 1 percent a tick), and an A-Life NPC is a zombie body, so residents and
-- passers-by walking a player's field ruined it. Java looks the Lua global up by name on every call
-- (CFarmingSystem.destroyPlant on an MP client, SFarmingSystem.destroyPlant otherwise), so both are wrapped: the
-- client's sends the vanilla destroy command, which the server can't tell from a player's, so every client running or
-- watching the NPC has to skip it itself. Skipped only when an NPC is on the square and no real zombie or vehicle is.
Fixes.metrics.trampleSkipped = 0
Fixes.farmGuards = {}

function Fixes.npcOnlyOn(square)
    if square == nil then return false end
    local _, vehicle = J.call(square, "getVehicleContainer")
    if vehicle ~= nil then return false end
    local ok, list = J.call(square, "getMovingObjects")
    if not ok or list == nil then return false end
    local npc = false
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if J.isa(o, "IsoZombie") then
            if J.shellUid(o) == nil then return false end
            npc = true
        end
    end
    return npc
end

function Fixes.guardFarming()
    for _, name in ipairs({ "SFarmingSystem", "CFarmingSystem" }) do
        local system = J.resolve(name)
        local current = type(system) == "table" and system.destroyPlant or nil
        -- wrap again only if something replaced ours (a reload, another mod), never on top of our own
        if type(current) == "function" and not Fixes.farmGuards[current] then
            local guard = function(square, ...)
                if J.enabled("alife_fixes") then
                    local ok, skip = pcall(Fixes.npcOnlyOn, square)
                    if ok and skip == true then
                        Fixes.metrics.trampleSkipped = Fixes.metrics.trampleSkipped + 1
                        return
                    end
                end
                return current(square, ...)
            end
            Fixes.farmGuards[guard] = true
            system.destroyPlant = guard
        end
    end
end

if Events ~= nil and Events.OnGameStart then
    Events.OnGameStart.Add(function() pcall(Fixes.guardFarming) end)
end

J.feature{
    id = "alife_fixes", option = "AlifeFixes_Enabled",
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local M = Fixes.metrics
        return { frozen_rebuilt = delta("frozen_rebuilt", M.rebuilt), frozen_parked = delta("frozen_parked", M.parked),
            glass_sent = delta("glass_sent", M.glassSent), lost_bodies_noted = delta("lost_noted", M.bodiesNoted), lost_bodies_removed = delta("lost_removed", M.bodiesRemoved),
            lost_bodies_waiting = Fixes.armed or 0, restart_ghosts_removed = delta("restart_removed", M.restartGhosts),
            restart_spots_noted = delta("restart_noted", M.restartNoted), restart_spots_missed = delta("restart_missed", M.restartMissed),
            lost_skipped_alife_own = delta("skipped_marked", M.skippedMarked), restart_spots_ambiguous = delta("restart_ambiguous", M.restartAmbiguous),
            shells_in_snapshot = Fixes.restart.count, stale_clothing_cleared = delta("stale_cleared", M.staleCleared),
            zombies_dressed_on_hit = delta("dressed_on_hit", M.dressedOnHit),
            fallen_hats_recorded = delta("hats_recorded", M.hatsRecorded), trample_skipped = delta("trample_skipped", M.trampleSkipped),
            base_zombies_removed = delta("base_zombies_removed", M.baseZombiesRemoved),
            base_zombies_kept = delta("base_zombies_kept", M.baseZombiesKept or 0) }
    end,
    install = function()
        pcall(Fixes.guardFarming)
        J.wrap("alife_fixes", "ProjectALife.ObstacleTraversal", "knockOutGlass", Fixes.knockWrap)
        -- (A-Life's server Lua: the server, single player and, once a world runs, MP clients)
        if J.resolve("ProjectALife.SpawnService") ~= nil then
            J.wrap("alife_fixes", "ProjectALife.SpawnService", "dehydrate", function(original)
                return function(uid, reason, ...)
                    local a, b, c = original(uid, reason, ...)
                    if a == true then Fixes.resnap() end   -- (its spot out of the restart snapshot at once)
                    return a, b, c
                end
            end)
        end
        if type(isServer) == "function" and isServer() then
            J.wrap("alife_fixes", "ProjectALife.Executor", "applyReport", function(original)
                return function(player, message, ...)
                    local ex = ProjectALife.Executor
                    local uid = type(message) == "table" and message.uid or nil
                    local before = uid and type(ex.lastReportAtMs) == "table" and ex.lastReportAtMs[uid] or nil
                    local a, b, c = original(player, message, ...)
                    -- (a report taken: it isn't frozen)
                    if uid and type(ex.lastReportAtMs) == "table" and ex.lastReportAtMs[uid] ~= before then Fixes.frozen.tries[uid] = nil end
                    return a, b, c
                end
            end)
            J.wrap("alife_fixes", "ProjectALife.Executor", "auditOwner", function(original)
                return function(binding, now, ...)
                    local acted = original(binding, now, ...)
                    if acted or not J.enabled("alife_fixes") then return acted end
                    local ok, fixed = pcall(Fixes.unfreeze, binding, tonumber(now) or J.nowMs())
                    return (ok and fixed == true) or acted
                end
            end)
        end
        J.wrap("alife_fixes", "ProjectALife.ObstacleTraversal", "unlockFromInside", function(original)
            return function(shell, object, square, ...)
                if J.enabled("alife_fixes") then
                    local ok, keep = pcall(Fixes.keepLocked, shell, object)
                    if ok and keep == true then
                        Fixes.metrics.keptLocked = (Fixes.metrics.keptLocked or 0) + 1
                        return false
                    end
                end
                return original(shell, object, square, ...)
            end
        end)
        J.wrap("alife_fixes", "ProjectALife.ModulePanic", "fearsThis", function(original)
            return function(shell, threat, ...)
                if not J.enabled("alife_fixes") then return original(shell, threat, ...) end
                return Fixes.fearsThis(shell, threat)
            end
        end)
    end,
}

return Fixes
