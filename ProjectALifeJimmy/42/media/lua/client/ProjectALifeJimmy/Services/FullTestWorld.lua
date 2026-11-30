-- Full test: world helpers (J.FullTest.W). Teleporting and waiting for the world to load, squares, the map index,
-- doors and windows (set, read back, put back), barricades, containers, spawning and removing NPCs and zombies,
-- A-Life orders, and reading what an NPC is doing. Single player only, like the full test itself.
-- Every engine call goes through J.call / pcall; everything returned for keeping (undo, ModData) is plain data.
-- B42 facts relied on (checked in projectzomboid.jar): teleportTo(int,int,int) floors x and y and never sets lastZ;
-- BuildingDef / RoomDef x2, y2 are exclusive; doors and windows on a building's south and east walls sit on the
-- square just past x2 / y2; IsoWindow.ToggleWindow clears a plain lock (only a perma-lock holds); a barricade
-- with no planks left removes itself.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/SelfTest"
local J = ProjectALifeJimmy

local W = J.FullTestWorld or {}
J.FullTestWorld = W

W.scanPerTick = 300          -- squares a resumable scan reads per call (a big building would stall a frame)
W.fallbackMinuteMs = 2500    -- real ms per game minute at the default day length (1 real hour a day)
W.nearSearch = 12            -- outdoorTileNear: rings searched

local function reg() return ProjectALife and ProjectALife.ActorRegistry end
local function cell()
    if type(getCell) ~= "function" then return nil end
    local ok, c = pcall(getCell)
    return ok and c or nil
end

function W.dist(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- A Java list (anything with size / get) as a Lua array; a Lua array is copied.
function W.toTable(list)
    local out = {}
    if type(list) == "table" and list.size == nil then for i, v in ipairs(list) do out[i] = v end return out end
    local _, size = J.call(list, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, v = J.call(list, "get", i)
        if v ~= nil then out[#out + 1] = v end
    end
    return out
end

-- ---------------------------------------------------------------- squares
function W.square(x, y, z)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return nil end
    local _, sq = J.call(cell(), "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    return sq
end

-- Someone can stand here. Unlike Residents' mover.standable, an unloaded square is never standable.
function W.standable(x, y, z)
    if W.square(x, y, z) == nil then return false end
    local mover = J.Residents and J.Residents.mover
    if mover == nil or type(mover.standable) ~= "function" then return true end
    local ok, can = pcall(mover.standable, x, y, z)
    return ok and can == true
end

function W.outdoor(sq)
    if sq == nil then return false end
    local okR, room = J.call(sq, "getRoomID")   -- a long; -1 outside
    if okR and tonumber(room) ~= nil then return tonumber(room) == -1 end
    local okO, out = J.call(sq, "isOutside")
    return okO and out == true
end

function W.water(sq)
    if sq == nil then return false end
    local okW, water = J.call(sq, "isWaterSquare")
    if okW and water == true then return true end
    local flag = IsoFlagType and IsoFlagType.water or nil
    if flag == nil then return false end
    local _, props = J.call(sq, "getProperties")
    local okP, has = J.call(props, "has", flag)
    if okP and has == true then return true end
    local okS, sqHas = J.call(sq, "has", flag)
    return okS and sqHas == true
end

function W.inBase(x, y, margin)
    local B = J.BaseAreas
    if B == nil then return false end
    return B.baseAt(x, y, margin or 0) ~= nil
end

-- A loaded outdoor tile near (x, y) someone can stand on, not water, in no building and no base (within opts.baseMargin;
-- opts.allowBase: bases are fine). Nearest ring first. opts: z, baseMargin, allowBase, avoid = { x, y, r } (not within r of it).
function W.outdoorTileNear(x, y, r, opts)
    opts = opts or {}
    x, y = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0)
    local z = opts.z or 0
    local function good(tx, ty)
        local sq = W.square(tx, ty, z)
        if sq == nil or not W.outdoor(sq) or W.water(sq) then return false end
        local _, building = J.call(sq, "getBuilding")
        if building ~= nil then return false end
        if not opts.allowBase and W.inBase(tx, ty, opts.baseMargin or 0) then return false end
        if opts.avoid and W.dist(tx, ty, opts.avoid.x, opts.avoid.y) < (opts.avoid.r or 0) then return false end
        return W.standable(tx, ty, z)
    end
    for ring = 0, math.max(0, math.floor(r or W.nearSearch)) do
        for dx = -ring, ring do
            for dy = -ring, ring do
                if math.max(math.abs(dx), math.abs(dy)) == ring and good(x + dx, y + dy) then return { x = x + dx, y = y + dy, z = z } end
            end
        end
    end
    return nil
end

-- ---------------------------------------------------------------- walking distances (one floor, loaded squares)
-- The edge rule and the fill live in Core (J.passable, J.flood), shared with Residents' door-first routes.
W.floodCap = 6000   -- squares one fill takes at most (a box round a base and an NPC 20 tiles out is about 2000)

-- Can someone step from square a to its neighbour b? (J.passable: a shut door only with opts.doors, a window or an empty
-- frame only with opts.windows, a low fence only with opts.hops, a tall fence or a wall never.)
function W.passable(a, b, opts) return J.passable(a, b, opts) end

-- Steps (4 ways, W.passable with opts) from (x, y) on floor z to every square it reaches inside box { x1, y1, x2, y2 }
-- that someone can stand on (J.flood, at most W.floodCap squares). Returns the steps by "x,y", and the squares in the
-- order reached ({ x, y, d }: nearest first, the same order every time).
function W.flood(x, y, z, box, opts)
    local o = {}
    for k, v in pairs(opts or {}) do o[k] = v end
    o.cap = o.cap or W.floodCap
    return J.flood(x, y, z, box, o)
end

-- ---------------------------------------------------------------- the map index (answers for unloaded places too)
function W.metaGrid()
    if type(getWorld) ~= "function" then return nil end
    local ok, world = pcall(getWorld)
    local _, grid = J.call(ok and world or nil, "getMetaGrid")
    return grid
end

-- The BuildingDef at a tile (room there, else its building's outside part), or nil.
function W.buildingAt(x, y, z)
    local ok, def = J.call(W.metaGrid(), "getBuildingAt", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    return ok and def or nil
end

-- A BuildingDef's footprint with x2 / y2 made inclusive (the game's are one past the last tile).
function W.defRect(def)
    local okX, x1 = J.call(def, "getX")
    local okY, y1 = J.call(def, "getY")
    local okX2, x2 = J.call(def, "getX2")
    local okY2, y2 = J.call(def, "getY2")
    if not (okX and okY and okX2 and okY2 and tonumber(x1) and tonumber(y1) and tonumber(x2) and tonumber(y2)) then return nil end
    return { x1 = math.floor(x1), y1 = math.floor(y1), x2 = math.floor(x2) - 1, y2 = math.floor(y2) - 1 }
end

function W.defId(def)
    local ok, id = J.call(def, "getID")
    return ok and tostring(id) or nil
end

-- The building defs overlapping a box: the map index's own list, else its rooms' buildings (one each), else {}.
function W.buildingsIn(x, y, w, h)
    local grid = W.metaGrid()
    if grid == nil or ArrayList == nil then return {} end
    local okL, list = pcall(ArrayList.new)
    if okL and list ~= nil then
        local ok = J.call(grid, "getBuildingsIntersecting", math.floor(x), math.floor(y), math.floor(w), math.floor(h), list)
        if ok then return W.toTable(list) end
    end
    local okR, rooms = pcall(ArrayList.new)
    if not okR or rooms == nil or not J.call(grid, "getRoomsIntersecting", math.floor(x), math.floor(y), math.floor(w), math.floor(h), rooms) then return {} end
    local seen, out = {}, {}
    for _, room in ipairs(W.toTable(rooms)) do
        local _, def = J.call(room, "getBuilding")
        local id = W.defId(def)
        if def ~= nil and id ~= nil and not seen[id] then seen[id] = true out[#out + 1] = def end
    end
    return out
end

-- ---------------------------------------------------------------- the player
function W.playerPos(player)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    local _, z = J.call(player, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    return tonumber(x), tonumber(y), math.floor(tonumber(z) or 0)
end

-- Teleport to a tile on the ground floor, centred on it. A higher floor is W.climb once its square has loaded
-- (a floor that isn't there yet could drop you).
function W.teleport(player, x, y, z)
    x, y = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0)
    local ok = J.call(player, "teleportTo", x, y, 0)
    J.call(player, "setX", x + 0.5)
    J.call(player, "setY", y + 0.5)
    J.call(player, "setLastX", x + 0.5)
    J.call(player, "setLastY", y + 0.5)
    J.call(player, "setLastZ", 0)
    if (tonumber(z) or 0) > 0 and W.square(x, y, z) ~= nil then W.climb(player, x, y, z) end
    return ok
end

function W.climb(player, x, y, z)
    x, y, z = math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)
    local ok = J.call(player, "teleportTo", x, y, z)
    J.call(player, "setX", x + 0.5)
    J.call(player, "setY", y + 0.5)
    J.call(player, "setLastX", x + 0.5)
    J.call(player, "setLastY", y + 0.5)
    J.call(player, "setLastZ", z)
    return ok
end

-- Are these points loaded here (their chunk in memory and their square present)? ok, missing points.
function W.loaded(points)
    local missing, grid = {}, W.metaGrid()
    for _, p in ipairs(points or {}) do
        local x, y = tonumber(p.x), tonumber(p.y)
        local okC, chunk = false, nil
        if x ~= nil then okC, chunk = J.call(grid, "isChunkLoaded", math.floor(x / 8), math.floor(y / 8)) end
        if x == nil or (okC and chunk ~= true) or W.square(x, y, p.z or 0) == nil then missing[#missing + 1] = p end
    end
    return #missing == 0, missing
end

function W.pointsText(points, max)
    local out = {}
    for i, p in ipairs(points or {}) do
        if i > (max or 6) then out[#out + 1] = "..." break end
        out[#out + 1] = string.format("%d,%d,%d", math.floor(tonumber(p.x) or 0), math.floor(tonumber(p.y) or 0), math.floor(tonumber(p.z) or 0))
    end
    return table.concat(out, " ")
end

-- Real milliseconds per game minute: the world's day length (real minutes a game day), else the default.
function W.minuteMs()
    if type(getGameTime) ~= "function" then return W.fallbackMinuteMs end
    local ok, gt = pcall(getGameTime)
    local okM, minutes = J.call(ok and gt or nil, "getMinutesPerDay")
    minutes = okM and tonumber(minutes) or nil
    if minutes == nil or minutes <= 0 then return W.fallbackMinuteMs end
    return minutes * 60000 / 1440
end

-- ---------------------------------------------------------------- NPCs
function W.shell(uid) return J.SelfTest.shellOf(uid) end
function W.record(uid) local r = reg() return r and r.read(uid) or nil end

-- x, y, z, shell: from the shell when they're on screen, else the record.
function W.pos(uid)
    local shell = W.shell(uid)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if tonumber(x) and tonumber(y) then return tonumber(x), tonumber(y), math.floor(tonumber(z) or 0), shell end
    local record = W.record(uid)
    local rx, ry = J.xy(record and record.worldPosition)
    if rx == nil then return nil end
    return rx, ry, math.floor(tonumber(record.worldPosition.z) or 0), nil
end

function W.stateOf(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    return decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
end

function W.orderOf(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    return decisions and type(decisions.orders) == "table" and decisions.orders[uid] or nil
end

-- The BuildingDef of the building the NPC stands in, or nil (outside).
function W.buildingOf(uid)
    local shell = W.shell(uid)
    local _, sq = J.call(shell, "getCurrentSquare")
    local _, building = J.call(sq, "getBuilding")
    local _, def = J.call(building, "getDef")
    return def
end

-- ---------------------------------------------------------------- A-Life 1.3.14's rim of the loaded area
-- A-Life 1.3.14 refuses a spawn within Population.edgeDehydrate (10) + SpawnPolicy.rimMargin (4) tiles of the loaded
-- window's edge ("window_rim": SpawnPolicy.clearOfRim, ALifeSpawnPolicy.lua:418-424, checked at :526-529) unless the
-- spawn is allowProtected, or adminPlaced with no keep-out - never ours: spawnEncounter marks every call directed
-- (ALifeDebugService.lua:3852), which turns both off (:1929-1937), and a directed job is never retried elsewhere
-- (:2264). Run 5 (0.4.2 on 1.3.14) lost keepout/raider may force that way (30 tiles past the grounds, you on the far
-- side: SKIP "window_rim") and one social/raid spawn. So W.spawn pulls a spot inside the rim in towards you, a tile at
-- a time, to the first open-ground tile W.rimPad clear of it (never within W.rimBaseMargin of a base, as the
-- stations' own spots), and says so; when there's none it spawns where asked and the failure says why.
W.rimPad = 3            -- tiles past A-Life's own 14, for its placement search and a group's spread
W.rimPull = 60          -- at most this many tiles in (the window is about 120 across)
W.rimBaseMargin = 10    -- as Mv.spawnSpot and the crew's spot: 10+ tiles from any base

-- A-Life's rim: how many tiles from the loaded window's edge it refuses a spawn.
function W.rimNeed()
    local P = ProjectALife and ProjectALife.Population
    local SP = ProjectALife and ProjectALife.SpawnPolicy
    return (tonumber(type(P) == "table" and P.edgeDehydrate or nil) or 10) + (tonumber(type(SP) == "table" and SP.rimMargin or nil) or 4)
end

-- Tiles (x, y) has past the point where A-Life's rim check passes (negative: inside the rim, refused), or nil when
-- A-Life can't say (no window: a dedicated server; an A-Life without windowEdge).
function W.rimRoom(x, y)
    local P = ProjectALife and ProjectALife.Population
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil or type(P) ~= "table" or type(P.windowEdge) ~= "function" then return nil end
    local ok, edge = pcall(P.windowEdge, { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5, z = 0 }, J.nowMs())
    if not ok or tonumber(edge) == nil then return nil end
    return edge - W.rimNeed()
end

-- Where to spawn instead of (x, y): the spot itself when it's W.rimPad clear of the rim (or A-Life can't say), else the
-- first tile pulled in towards the player that is, snapped to open ground. Returns spot, tiles moved; nil when there's
-- none (from, the player's position, missing too).
function W.rimSpot(player, x, y)
    local room = W.rimRoom(x, y)
    if room == nil or room >= W.rimPad then return { x = x, y = y }, 0 end
    local px, py = W.playerPos(player)
    if px == nil then return nil end
    local len = W.dist(x, y, px, py)
    if len < 1 then return nil end
    local ux, uy = (px - x) / len, (py - y) / len
    for step = 1, math.min(W.rimPull, math.floor(len)) do
        local tx, ty = math.floor(x + ux * step), math.floor(y + uy * step)
        local r = W.rimRoom(tx, ty)
        if r ~= nil and r >= W.rimPad then
            local spot = W.outdoorTileNear(tx, ty, 3, { baseMargin = W.rimBaseMargin })
            if spot ~= nil and (W.rimRoom(spot.x, spot.y) or W.rimPad) >= W.rimPad then return spot, W.dist(x, y, spot.x, spot.y) end
        end
    end
    return nil
end

-- Spawn through A-Life's admin spawner: args as DebugService.spawnEncounter takes them. Fills in a request id,
-- no keep-out ring, no distance, and (two or fewer) no auto-leader, whose orders would overwrite ours. A spot inside
-- A-Life's rim of the loaded area is pulled in first (W.rimSpot; an INFO line says from where).
-- Returns true, or false and why. Collect them with W.spawned(ctx, key, want).
function W.spawn(ctx, key, args)
    local service = ProjectALife and ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" then return false, "A-Life's spawn service isn't here" end
    local a = {}
    for k, v in pairs(args or {}) do a[k] = v end
    local station = ctx.ft and ctx.ft.station or "test"
    a.requestId = a.requestId or ("aljfull:" .. tostring(station) .. ":" .. tostring(key) .. ":" .. tostring(J.nowMs()))
    if a.playerKeepOut == nil then a.playerKeepOut = 0 end
    if a.distance == nil then a.distance = 0 end
    if (tonumber(a.count) or 1) <= 2 then
        local overrides = {}
        for k, v in pairs(type(a.moduleOverrides) == "table" and a.moduleOverrides or {}) do overrides[k] = v end
        if overrides.leader == nil then overrides.leader = "off" end
        a.moduleOverrides = overrides
    end
    local rimNote
    if tonumber(a.x) ~= nil and tonumber(a.y) ~= nil then
        local fx, fy = math.floor(a.x), math.floor(a.y)
        local spot, moved = W.rimSpot(ctx.player, a.x, a.y)
        if spot == nil and (W.rimRoom(a.x, a.y) or 0) < 0 then
            rimNote = string.format("%d,%d is within A-Life's rim of the loaded area (%d tiles from its edge refused: window_rim) and no open ground nearer you clears it",
                fx, fy, W.rimNeed())
        elseif spot ~= nil and moved > 0 then
            a.x, a.y = spot.x, spot.y
            rimNote = string.format("spot moved %.0f tiles in towards you, %d,%d -> %d,%d: A-Life refuses a spawn within %d tiles of the loaded area's edge (window_rim)",
                moved, fx, fy, spot.x, spot.y, W.rimNeed())
        end
        if rimNote ~= nil and type(ctx.lines) == "table" and J.FullTest and type(J.FullTest.info) == "function" then
            pcall(J.FullTest.info, ctx, tostring(key) .. " spawn: " .. rimNote)
        end
    end
    local util = J.ScenarioTest and J.ScenarioTest.util
    local known = util and util.allUids() or {}
    local ok, accepted, why = pcall(service.spawnEncounter, ctx.player, a, true)
    if not ok then return false, "spawn failed: " .. tostring(accepted) end
    if accepted ~= true then return false, "A-Life refused the spawn: " .. tostring(why) .. (rimNote and ("; " .. rimNote) or "") end
    ctx.ft.req = ctx.ft.req or {}
    ctx.ft.req[key] = { id = a.requestId, known = known, x = a.x, y = a.y, z = a.z or 0, atMs = J.nowMs(), want = tonumber(a.count) or 1, rimNote = rimNote }
    return true
end

-- The uids a spawn produced, once want of them are there (or any after 20 s): from A-Life's group outcome,
-- else new records near the spawn point. nil while waiting; nil, why when it failed outright. Each one found is
-- tracked for removal (F.track: by the station's tidy step, or with the base when track = { base = true }).
function W.spawned(ctx, key, want, track)
    local req = ctx.ft.req and ctx.ft.req[key]
    if req == nil then return nil, "never spawned" end
    want = want or req.want or 1
    local elapsed = J.nowMs() - (req.atMs or 0)
    local service = ProjectALife and ProjectALife.DebugService
    local uids = {}
    if service and type(service.groupStatus) == "function" then
        local ok, outcome = pcall(service.groupStatus, req.id)
        if ok and type(outcome) == "table" and outcome.completed == true then
            for _, uid in ipairs(type(outcome.actorUids) == "table" and outcome.actorUids or {}) do
                if W.record(uid) ~= nil then uids[#uids + 1] = uid end
            end
            if #uids == 0 then return nil, "the spawn failed: " .. tostring(outcome.reason or "no one arrived") .. (req.rimNote and ("; " .. req.rimNote) or "") end
            W.trackAll(ctx, uids, track)
            return uids
        end
    end
    if #uids == 0 and (elapsed >= 20000 or service == nil or type(service.groupStatus) ~= "function") then
        local r = reg()
        if r and type(r.each) == "function" and req.x ~= nil then
            pcall(r.each, function(record)
                if type(record) == "table" and record.uid and not req.known[record.uid] and record.lifecycle == "active" then
                    local x, y = J.xy(record.worldPosition)
                    if x and W.dist(x, y, req.x, req.y) <= 30 then uids[#uids + 1] = record.uid end
                end
            end)
        end
    end
    table.sort(uids)
    if #uids >= want or (elapsed >= 20000 and #uids >= 1) then W.trackAll(ctx, uids, track) return uids end
    return nil
end

-- Put an NPC away now. A-Life's dehydrate says no by returning false, why (it never raises), so a pcall alone
-- would count a refusal as done. Returns true, or false and why.
function W.putAway(uid, reason)
    local service = ProjectALife and ProjectALife.SpawnService
    if service == nil or type(service.dehydrate) ~= "function" then return false, "A-Life's spawn service isn't here" end
    local ok, done, why = pcall(service.dehydrate, uid, reason or "jimmy_fulltest")
    if not ok then return false, "error: " .. tostring(done) end
    if done ~= true then return false, tostring(why or "refused") end
    local record = W.record(uid)
    if record == nil or record.lifecycle ~= "dormant" then return false, "still " .. tostring(record and record.lifecycle or "no record") end
    return true
end

function W.trackAll(ctx, uids, track)
    local F = J.FullTest
    if F == nil or type(F.track) ~= "function" then return end
    for _, uid in ipairs(uids) do F.track(ctx, uid, track) end
end

-- Remove an NPC for good: A-Life's own admin purge, step by step (unbind, clean up and remove the shell, put
-- away with "admin_purge" - the only reason that works for persistent and unbound actors - and remove the record).
function W.purge(uid)
    local AL = ProjectALife
    local r = reg()
    if r == nil or type(r.read) ~= "function" then return false, "no actor registry" end
    local record = r.read(uid)
    if record == nil then return true, "already gone" end
    local watchdog = AL.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    if watchdog and type(watchdog.unbind) == "function" then pcall(watchdog.unbind, uid, record.generation, "admin_purge") end
    if shell ~= nil then
        local adapter, fence = AL.ShellAdapter, AL.AIFence
        if adapter and type(adapter.cleanupShell) == "function" then pcall(adapter.cleanupShell, shell) end
        if fence and type(fence.untrack) == "function" then pcall(fence.untrack, shell) end
        J.call(shell, "removeFromWorld")
        J.call(shell, "removeFromSquare")
    end
    local service = AL.SpawnService
    if service and type(service.dehydrate) == "function" then pcall(service.dehydrate, uid, "admin_purge") end
    local fresh = r.read(uid) or record
    if type(r.remove) ~= "function" then return false, "A-Life lacks ActorRegistry.remove" end
    local ok, removed, why = pcall(r.remove, uid, fresh.revision, "admin_purge")
    if ok and removed then return true end
    if r.read(uid) == nil then return true, "already gone" end
    return false, tostring(ok and why or removed)
end

-- A-Life order: walk to a spot (follow a target that stays put), or hold there. Returns ok, why.
local function order(uid, spot, ms, kind)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    if decisions == nil or type(decisions.setOrder) ~= "function" then return false, "A-Life lacks DecisionLoop.setOrder" end
    local record = W.record(uid)
    if record == nil then return false, "no record" end
    local x, y, z = tonumber(spot.x) or 0, tonumber(spot.y) or 0, math.floor(tonumber(spot.z) or 0)
    local o = { kind = kind, untilMs = J.nowMs() + (ms or 60000), source = "player", quiet = true }
    if kind == "follow" then
        local mover = J.Residents and J.Residents.mover
        local at = { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5, z = z }
        o.player = mover and type(mover.spotTarget) == "function" and mover.spotTarget(at)
            or { getX = function() return at.x end, getY = function() return at.y end, getZ = function() return at.z end, isDead = function() return false end,
                jimmySpot = true }   -- (to the spot itself, not A-Life 1.3.14's follow gap: Core's J.exactFollow)
    else
        o.anchor = { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5, z = z }
    end
    local ok, done, why = pcall(decisions.setOrder, uid, record.generation, o)
    if not ok then return false, tostring(done) end
    return done == true, why
end
function W.order(uid, spot, ms) return order(uid, spot, ms, "follow") end
function W.hold(uid, spot, ms) return order(uid, spot, ms, "hold") end

-- There's no public call to clear an order: the orders module itself sets it to nil.
function W.clearOrder(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    if decisions and type(decisions.orders) == "table" then decisions.orders[uid] = nil end
end

-- Sample what an NPC's move is doing (call every tick): keeps the last movement action table (its final status
-- survives the state changing), whether a breach or lock-pick was ever under way, the last traversal reason, and
-- every result and reason seen (cap.reasons: a later one doesn't hide an earlier refusal), every state/intent A-Life
-- had it in (cap.intents: whether it ever walked our order, run 5's T1), and the last walk A-Life refused it
-- (cap.refusedGoal: Movement.refusedGoals lasts 60 s, 15 s for a frozen walk, and isn't renewed while honoured, so a
-- case's timeout can outlast it).
-- Never consumes ObstacleTraversal.results (Movement does).
function W.capture(ctx, uid)
    ctx.ft.capture = ctx.ft.capture or {}
    local cap = ctx.ft.capture[uid] or { modes = {} }
    ctx.ft.capture[uid] = cap
    cap.reasons = cap.reasons or {}
    local state = W.stateOf(uid)
    if type(state) == "table" and type(state.action) == "table" then cap.action = state.action end
    if type(state) == "table" and state.kind ~= nil then
        cap.intents = cap.intents or {}
        cap.intents[tostring(state.kind) .. "/" .. tostring(state.intent)] = true
    end
    local M = ProjectALife and ProjectALife.Movement
    local refused = M and type(M.refusedGoals) == "table" and M.refusedGoals[uid] or nil
    if type(refused) == "table" and tonumber(refused.x) and tonumber(refused.y) and tonumber(refused.untilMs) then
        cap.refusedGoal = { x = tonumber(refused.x), y = tonumber(refused.y), untilMs = tonumber(refused.untilMs) }
    end
    if type(cap.action) == "table" then cap.status, cap.result = cap.action.status, cap.action.result end
    if cap.result ~= nil then cap.reasons[tostring(cap.result)] = true end
    local shell = W.shell(uid)
    local traversal = ProjectALife and ProjectALife.ObstacleTraversal
    local active = shell ~= nil and traversal and type(traversal.active) == "table" and traversal.active[shell] or nil
    if type(active) == "table" and active.mode ~= nil then
        cap.modes[tostring(active.mode)] = true
        if active.mode == "breach" then cap.breach = true elseif active.mode == "picking" then cap.picking = true end
    end
    local _, data = J.call(shell, "getModData")
    if type(data) == "table" and data.ProjectALifeLastTraversalReason ~= nil then
        cap.reason, cap.traversal = tostring(data.ProjectALifeLastTraversalReason), tostring(data.ProjectALifeLastTraversalResult)
        cap.reasons[cap.reason] = true
    end
    return cap
end

-- Did this NPC's capture ever show this reason (a movement result or a traversal reason)?
function W.saw(ctx, uid, reason)
    local cap = ctx.ft.capture and ctx.ft.capture[uid]
    if type(cap) ~= "table" then return false end
    return (type(cap.reasons) == "table" and cap.reasons[reason] == true) or cap.result == reason or cap.reason == reason
end

-- Why an NPC isn't where it should be: what A-Life has it doing, where it is, stuck time, its task line, the
-- move watch, and the last door or window it tried.
function W.explain(uid)
    local x, y, z, shell = W.pos(uid)
    local parts = { J.SelfTest.explainOf(uid, shell) }
    parts[#parts + 1] = x and string.format("at %.1f,%.1f,%d", x, y, z) or "position unknown"
    local mover = J.Residents and J.Residents.mover
    if mover and type(mover.stuckFor) == "table" and mover.stuckFor[uid] then parts[#parts + 1] = "stuck " .. tostring(math.floor((tonumber(mover.stuckFor[uid]) or 0) / 1000)) .. " s" end
    local tag = J.Residents and J.Residents.taskTag
    if tag and type(tag.line) == "function" then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        local ok, line = pcall(tag.line, W.record(uid), player, shell)
        if ok and type(line) == "table" and line.text then parts[#parts + 1] = "task line: " .. tostring(line.text) end
    end
    local watch = J.MoveWatch
    if watch and type(watch.moves) == "table" and watch.moves[uid] then parts[#parts + 1] = "move watch: tracking a move" end
    -- A-Life 1.3.14's refused goal (any walk within 1.5 tiles of it is turned down while it lasts) and the last door or
    -- window base protection saw refused to them: the 2026-10-02 Full test's step named neither, and the goal refused
    -- had to be guessed from the own-site line 12 s before
    local movement = ProjectALife and ProjectALife.Movement
    local refused = movement and type(movement.refusedGoals) == "table" and movement.refusedGoals[uid] or nil
    if type(refused) == "table" and tonumber(refused.x) then
        parts[#parts + 1] = string.format("A-Life refuses walks near %d,%d,%d for %d s more", math.floor(refused.x), math.floor(refused.y),
            math.floor(tonumber(refused.z) or 0), math.max(0, math.floor(((tonumber(refused.untilMs) or 0) - J.nowMs()) / 1000)))
    end
    local protection = J.BaseProtection
    local last = protection and type(protection.lastRefusal) == "table" and protection.lastRefusal[uid] or nil
    if type(last) == "table" then
        parts[#parts + 1] = string.format("last refused opening: %s at %s,%s,%s (%s) %d s ago", tostring(last.what), tostring(last.x), tostring(last.y),
            tostring(last.z), tostring(last.why), math.max(0, math.floor((J.nowMs() - (tonumber(last.atMs) or 0)) / 1000)))
    end
    local _, data = J.call(shell, "getModData")
    -- (A-Life writes the last traversal's reason and time and never clears them: a lock picked a station ago still shows,
    -- so it says how long ago)
    if type(data) == "table" and data.ProjectALifeLastTraversalReason then
        local at = tonumber(data.ProjectALifeLastTraversalAtMs)
        local age = at and J.nowMs() - at or nil
        parts[#parts + 1] = "last door/window: " .. tostring(data.ProjectALifeLastTraversalReason)
            .. (age and age >= 0 and string.format(" %d s ago", math.floor(age / 1000)) or " (when: unknown)")
    end
    return table.concat(parts, "; ")
end

-- ---------------------------------------------------------------- metrics (global counters: read deltas)
function W.snap(ctx, name, tbl)
    local copy = {}
    for k, v in pairs(type(tbl) == "table" and tbl or {}) do if type(v) == "number" then copy[k] = v end end
    ctx.ft.m = ctx.ft.m or {}
    ctx.ft.m[name] = copy
    return copy
end

-- How much tbl[key] rose since W.snap (a counter that starts nil counts as 0).
function W.delta(ctx, name, tbl, key)
    local snap = ctx.ft.m and ctx.ft.m[name] or {}
    local now = type(tbl) == "table" and tonumber(tbl[key]) or 0
    return (now or 0) - (tonumber(snap[key]) or 0)
end

-- ---------------------------------------------------------------- zombies
function W.zombies(x, y, z, n)
    if type(addZombiesInOutfit) ~= "function" then return {} end
    local ok, list = pcall(addZombiesInOutfit, math.floor(x), math.floor(y), math.floor(z or 0), n or 1, nil, 50,
        false, false, false, false, false, false, 1.0, false, 0, false, false)
    if not ok then ok, list = pcall(addZombiesInOutfit, math.floor(x), math.floor(y), math.floor(z or 0), n or 1, nil, 50) end
    return ok and W.toTable(list) or {}
end

-- Zombies the test made (W.testZombies), by undo id: this session's objects, so the undo removes the one made
-- wherever it went (after a reload only the spot is known).
W.made = W.made or {}
W.madeCount = W.madeCount or 0
W.zombieUndoRadius = 8   -- after a reload: real zombies this near the spot go

-- n zombies at (x, y, z), each an undo entry (kind "zombie") the station's tidy step removes: a Stop or a failed check
-- skips the step's own removal, and god mode goes off at the end of the run.
function W.testZombies(ctx, x, y, z, n)
    local list = W.zombies(x, y, z, n)
    local F = J.FullTest
    for _, zombie in ipairs(list) do
        W.madeCount = W.madeCount + 1
        local id = tostring(J.nowMs()) .. ":" .. W.madeCount
        W.made[id] = zombie
        if F and F.undo then
            F.undo(ctx, { kind = "zombie", id = id, x = math.floor(x), y = math.floor(y), z = math.floor(tonumber(z) or 0), r = W.zombieUndoRadius })
        end
    end
    return list
end

-- Is this zombie an A-Life NPC's shell? (A brand-new shell may not have its mod data yet: ask A-Life too. For a plain
-- zombie shellIdentity falls back to GetVariable("ALifeUID"), which the game answers with "" for an unset variable.)
function W.isShell(zombie)
    local _, data = J.call(zombie, "getModData")
    if type(data) == "table" and data.ProjectALifeUID ~= nil then return true end
    local adapter = ProjectALife and ProjectALife.ShellAdapter
    if adapter and type(adapter.shellIdentity) == "function" then
        local ok, uid = pcall(adapter.shellIdentity, zombie)
        if ok and type(uid) == "string" and uid ~= "" then return true end
    end
    return false
end

-- Remove the real zombies (never NPC shells) within r of (x, y). Returns how many.
function W.clearZombies(x, y, r)
    local _, list = J.call(cell(), "getZombieList")
    local doomed = {}
    for _, zombie in ipairs(W.toTable(list)) do
        local _, zx = J.call(zombie, "getX")
        local _, zy = J.call(zombie, "getY")
        if tonumber(zx) and W.dist(zx, zy, x, y) <= r and not W.isShell(zombie) then doomed[#doomed + 1] = zombie end
    end
    for _, zombie in ipairs(doomed) do
        J.call(zombie, "removeFromWorld")
        J.call(zombie, "removeFromSquare")
    end
    return #doomed
end

-- ---------------------------------------------------------------- doors and windows
local function rectOf(target)
    if type(target) == "table" and target.x1 ~= nil then return target end
    return W.defRect(target)
end

-- A-Life's inside and outside (Entrances.openings, Breaching): a square with no building is outside, whatever the game's
-- exterior flag says. An IsoDoor / IsoWindow's isExterior() needs a side flagged exterior, and the game clears that flag
-- on a roofed square with no room (a covered porch, a carport): a door onto a porch read "inside", so the full test
-- never locked it while A-Life listed it as a closed door costing 2 (breach T3, T4 and the lock-pick went that way; the
-- base house has a porch too). true: one side has no building and the other has one; false: known, and not that; nil:
-- can't tell (a side not loaded, or no getBuilding).
function W.aLifeOutside(sq, other)
    if sq == nil or other == nil then return nil end
    local okA, a = J.call(sq, "getBuilding")
    local okB, b = J.call(other, "getBuilding")
    if not (okA and okB) then return nil end
    return (a == nil) ~= (b == nil)
end

-- The doors and windows of a building on floor z: { doors = { {x,y,z,north,what,exterior} }, windows = {...} }.
-- Coordinates only (the objects are found again when used). all = true: interior ones too. exterior: the game's flag,
-- or A-Life's outside test (W.aLifeOutside: porch = true when only that one says so).
-- Scans one past the inclusive x2 / y2: doors and windows on the south and east walls live there.
function W.edgesOnSquare(sq, x, y, z, out, all)
    local _, specials = J.call(sq, "getSpecialObjects")
    for _, obj in ipairs(W.toTable(specials)) do
        local what = (J.isa(obj, "IsoDoor") and "door") or (J.isa(obj, "IsoWindow") and "window") or nil
        if what ~= nil then
            local _, north = J.call(obj, "getNorth")
            local _, exterior = J.call(obj, "isExterior")
            north = north == true
            -- (it sits on its square's north or west edge: the other side is the square north or west)
            local aOut = W.aLifeOutside(sq, W.square(north and x or x - 1, north and y - 1 or y, z))
            local ext = exterior == true or aOut == true
            if all or ext then
                local list = what == "door" and out.doors or out.windows
                list[#list + 1] = { x = x, y = y, z = z, north = north, what = what, exterior = ext, porch = (aOut == true and exterior ~= true) or nil }
            end
        end
    end
end

-- Squares either side of an edge: is there a wall, door or window between them (IsoGridSquare.isSomethingTo: isWallTo,
-- isWindowTo or isDoorTo, so an empty door frame is nothing)? An unloaded square counts as blocked (unknown).
function W.somethingBetween(ax, ay, bx, by, z)
    local a, b = W.square(ax, ay, z), W.square(bx, by, z)
    if a == nil or b == nil then return true end
    local okA, ab = J.call(a, "isSomethingTo", b)
    if okA and ab == true then return true end
    local okB, ba = J.call(b, "isSomethingTo", a)
    if okB and ba == true then return true end
    return not (okA or okB)   -- (neither answered: assume a wall)
end

-- A way into a building on floor z with no door, window or wall in it (an empty door frame, a missing wall): a square
-- of the building within its rectangle next to a square that isn't the building's, with nothing between them. Returns
-- { inside = {x, y, z}, outside = {x, y, z} }, or nil. A-Life's entrance list has only doors and windows, so it never
-- shows one, and an NPC walks straight through it.
function W.doorlessWayIn(target, building, z)
    local r = rectOf(target)
    if r == nil or building == nil then return nil end
    z = math.floor(tonumber(z) or 0)
    local function ours(x, y)
        local _, b = J.call(W.square(x, y, z), "getBuilding")
        return b ~= nil and b == building
    end
    for x = r.x1, r.x2 do
        for y = r.y1, r.y2 do
            if ours(x, y) then
                for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                    local nx, ny = x + d[1], y + d[2]
                    if W.square(nx, ny, z) ~= nil and not ours(nx, ny) and not W.somethingBetween(x, y, nx, ny, z) then
                        return { inside = { x = x, y = y, z = z }, outside = { x = nx, y = ny, z = z } }
                    end
                end
            end
        end
    end
    return nil
end

-- A-Life's whole entrance list for a building, as its NPCs would see it from (x, y) on floor z: Entrances.openings with
-- its 12-entry cap and 14-tile search lifted for this one call (put back straight after). nil when A-Life can't say.
function W.aLifeEntrances(building, x, y, z)
    local E = ProjectALife and ProjectALife.Entrances
    if E == nil or type(E.openings) ~= "function" or building == nil or tonumber(x) == nil or tonumber(y) == nil then return nil end
    local st = type(E.settings) == "table" and E.settings or nil
    local cap, radius = st and st.maximumOpenings, st and st.searchRadius
    if st then st.maximumOpenings, st.searchRadius = W.entranceCap, W.entranceSearch end
    local ok, list = pcall(E.openings, building, x, y, z or 0, nil, false)
    if st then st.maximumOpenings, st.searchRadius = cap, radius end
    return ok and type(list) == "table" and list or nil
end
W.entranceCap, W.entranceSearch = 400, 80

-- The squares either side of an edge entry, as a key both ways round ("x,y|x,y").
local function sidesKey(ax, ay, bx, by) return math.floor(ax) .. "," .. math.floor(ay) .. "|" .. math.floor(bx) .. "," .. math.floor(by) end

-- The entries of A-Life's list (W.aLifeEntrances) that are none of these edges (matched by the squares either side):
-- ways in the test doesn't know about, so can't lock or set aside (an empty frame, a player-built window, a door
-- the scan missed).
function W.uncontrolled(list, edges)
    local known = {}
    for _, e in ipairs(edges or {}) do
        local ox, oy = e.north and e.x or e.x - 1, e.north and e.y - 1 or e.y
        known[sidesKey(e.x, e.y, ox, oy)], known[sidesKey(ox, oy, e.x, e.y)] = true, true
    end
    local out = {}
    for _, o in ipairs(list or {}) do
        if tonumber(o.x) and tonumber(o.ix) and not known[sidesKey(o.x, o.y, o.ix, o.iy)] then out[#out + 1] = o end
    end
    return out
end

-- Entries of A-Life's list anyone can simply walk through (an open or shut, unlocked door: cost at most closedDoor),
-- except those of these edges (left open on purpose). After a house is locked up there must be none.
function W.cheapWays(list, except)
    local E = ProjectALife and ProjectALife.Entrances
    local limit = E and type(E.cost) == "table" and tonumber(E.cost.closedDoor) or 2
    local skip = {}
    for _, o in ipairs(W.uncontrolled(list, except)) do skip[o] = true end
    local out = {}
    for _, o in ipairs(list or {}) do
        if skip[o] and (tonumber(o.cost) or math.huge) <= limit then out[#out + 1] = o end
    end
    return out
end

function W.entranceText(list, max)
    local out = {}
    for i, o in ipairs(list or {}) do
        if i > (max or 4) then out[#out + 1] = "..." break end
        out[#out + 1] = string.format("%d,%d -> %d,%d (cost %s)", math.floor(o.x), math.floor(o.y), math.floor(tonumber(o.ix) or 0), math.floor(tonumber(o.iy) or 0), tostring(o.cost))
    end
    return table.concat(out, ", ")
end

function W.edges(target, z, all)
    local out = { doors = {}, windows = {} }
    local r = rectOf(target)
    if r == nil then return out end
    z = math.floor(tonumber(z) or 0)
    for x = r.x1, r.x2 + 1 do
        for y = r.y1, r.y2 + 1 do
            local sq = W.square(x, y, z)
            if sq ~= nil then W.edgesOnSquare(sq, x, y, z, out, all) end
        end
    end
    return out
end

-- The door or window a coordinate entry names, found again: among the square's special objects, by class and edge.
-- (Not getDoor(north) / getWindow(north): 42.21 replaced those with edge-enum versions, and calling the old ones raised.)
function W.opening(e)
    local sq = W.square(e.x, e.y, e.z)
    if sq == nil then return nil, sq end
    local class = e.what == "window" and "IsoWindow" or "IsoDoor"
    local _, specials = J.call(sq, "getSpecialObjects")
    for _, o in ipairs(W.toTable(specials)) do
        local _, north = J.call(o, "getNorth")
        if J.isa(o, class) and (north == true) == (e.north == true) then return o, sq end
    end
    return nil, sq
end

local function planks(obj)
    local n = 0
    for _, getter in ipairs({ "getBarricadeOnSameSquare", "getBarricadeOnOppositeSquare" }) do
        local _, bar = J.call(obj, getter)
        local _, count = J.call(bar, "getNumPlanks")
        n = n + (tonumber(count) or 0)
    end
    return n
end

-- What state a door or window is in, or nil when it isn't there (not loaded, or gone: broken down).
function W.readOpening(e)
    local obj = W.opening(e)
    if obj == nil then return nil end
    local function b(method) local _, v = J.call(obj, method) return v == true end
    local s = { open = b("IsOpen"), locked = b("isLocked"), barricaded = b("isBarricaded"), planks = planks(obj) }
    if e.what == "window" then
        s.permaLocked, s.smashed, s.glassRemoved = b("isPermaLocked"), b("isSmashed"), b("isGlassRemoved")
    else
        s.byKey = b("isLockedByKey")
    end
    return s
end

local function changed(sq) J.call(sq, "setSquareChanged") end   -- the pathfinder, lighting and regions see it

-- Set a door: { open = bool, locked = bool, byKey = bool (default: a key lock like the house's own) }.
-- Returns ok (the read-back matches), why.
function W.setDoor(e, want)
    local obj, sq = W.opening({ x = e.x, y = e.y, z = e.z, north = e.north, what = "door" })
    if obj == nil then return false, "no door at " .. W.pointsText({ e }) end
    if want.open ~= nil then
        local _, open = J.call(obj, "IsOpen")
        if (open == true) ~= (want.open == true) then J.call(obj, "ToggleDoorSilent") end
    end
    if want.locked ~= nil then
        local byKey = want.byKey
        if byKey == nil then byKey = want.locked end
        J.call(obj, "setLockedByKey", byKey == true)
        J.call(obj, "setIsLocked", want.locked == true)
    end
    changed(sq)
    local s = W.readOpening({ x = e.x, y = e.y, z = e.z, north = e.north, what = "door" }) or {}
    if want.open ~= nil and s.open ~= (want.open == true) then return false, "the door didn't " .. (want.open and "open" or "close") .. (s.barricaded and " (barricaded)" or "") end
    if want.locked ~= nil and s.locked ~= (want.locked == true) then return false, "the door didn't " .. (want.locked and "lock" or "unlock") end
    return true
end

-- Set a window: { smashed, glassRemoved, open, locked, permaLocked }. A plain lock doesn't hold against anyone
-- opening it (ToggleWindow clears it); a window that must stay shut needs permaLocked. Opening or closing uses
-- the player as the one toggling it (by = player). Returns ok, why.
function W.setWindow(e, want, by)
    local key = { x = e.x, y = e.y, z = e.z, north = e.north, what = "window" }
    local obj, sq = W.opening(key)
    if obj == nil then return false, "no window at " .. W.pointsText({ e }) end
    local s = W.readOpening(key) or {}
    if want.smashed ~= nil and s.smashed ~= (want.smashed == true) then J.call(obj, "setSmashed", want.smashed == true) end
    if want.glassRemoved ~= nil then J.call(obj, "setGlassRemoved", want.glassRemoved == true) end
    if want.open ~= nil and s.open ~= (want.open == true) then
        J.call(obj, "setPermaLocked", false)
        J.call(obj, "setIsLocked", false)
        local who = by or (type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil)
        J.call(obj, "ToggleWindow", who)
        if want.locked == nil then J.call(obj, "setIsLocked", s.locked == true) end
        if want.permaLocked == nil then J.call(obj, "setPermaLocked", s.permaLocked == true) end
    end
    if want.locked ~= nil then J.call(obj, "setIsLocked", want.locked == true) end
    if want.permaLocked ~= nil then J.call(obj, "setPermaLocked", want.permaLocked == true) end
    changed(sq)
    local now = W.readOpening(key) or {}
    for _, k in ipairs({ "smashed", "glassRemoved", "open", "locked", "permaLocked" }) do
        if want[k] ~= nil and now[k] ~= (want[k] == true) then return false, "the window's " .. k .. " stayed " .. tostring(now[k]) end
    end
    return true
end

-- Board it up with n planks. Returns ok, why.
function W.barricade(e, n)
    local obj, sq = W.opening(e)
    if obj == nil then return false, "nothing to barricade at " .. W.pointsText({ e }) end
    if IsoBarricade == nil or type(IsoBarricade.AddBarricadeToObject) ~= "function" then return false, "no barricade API here" end
    local ok, bar = pcall(IsoBarricade.AddBarricadeToObject, obj, true)
    if not ok or bar == nil then return false, "the barricade wasn't placed" end
    for _ = 1, math.max(1, math.min(4, n or 2)) do J.call(bar, "addPlank", nil, nil) end
    changed(sq)
    local _, done = J.call(obj, "isBarricaded")
    if done ~= true then return false, "it didn't read back as barricaded" end
    return true
end

-- Take every plank off (a barricade with none left removes itself). Returns ok.
function W.unbarricade(e)
    local obj, sq = W.opening(e)
    if obj == nil then return false end
    for _, getter in ipairs({ "getBarricadeOnSameSquare", "getBarricadeOnOppositeSquare" }) do
        for _ = 1, 8 do
            local _, bar = J.call(obj, getter)
            local _, count = J.call(bar, "getNumPlanks")
            if bar == nil or (tonumber(count) or 0) <= 0 then break end
            J.call(bar, "removePlank", nil)
        end
    end
    changed(sq)
    local _, still = J.call(obj, "isBarricaded")
    return still ~= true
end

-- Remember how these doors and windows are now (an undo entry, put back by the station's tidy step). Returns the snapshot.
function W.snapshotOpenings(ctx, list)
    local snap = {}
    for _, e in ipairs(list or {}) do
        local s = W.readOpening(e)
        if s ~= nil then
            snap[#snap + 1] = { x = e.x, y = e.y, z = e.z, north = e.north == true, what = e.what, open = s.open, locked = s.locked,
                byKey = s.byKey, permaLocked = s.permaLocked, smashed = s.smashed, glassRemoved = s.glassRemoved, planks = s.planks }
        end
    end
    if #snap > 0 and J.FullTest and J.FullTest.undo then J.FullTest.undo(ctx, { kind = "openings", list = snap }) end
    return snap
end

-- Put doors and windows back as a snapshot has them. Returns ok, what couldn't be put back (text), and the
-- entries that weren't loaded (to try again later, from nearer).
function W.restoreOpenings(list, by)
    local failed, unloaded = {}, {}
    for _, e in ipairs(list or {}) do
        local now = W.readOpening(e)
        if now == nil then
            if W.square(e.x, e.y, e.z) == nil then
                unloaded[#unloaded + 1] = e
                failed[#failed + 1] = e.what .. " " .. W.pointsText({ e }) .. " (not loaded)"
            else
                failed[#failed + 1] = e.what .. " " .. W.pointsText({ e }) .. " (gone: broken?)"
            end
        else
            if (tonumber(e.planks) or 0) == 0 and now.barricaded then W.unbarricade(e) end
            local ok, why
            if e.what == "window" then
                ok, why = W.setWindow(e, { smashed = e.smashed == true, glassRemoved = e.glassRemoved == true, open = e.open == true,
                    locked = e.locked == true, permaLocked = e.permaLocked == true }, by)
            else
                ok, why = W.setDoor(e, { open = e.open == true, locked = e.locked == true, byKey = e.byKey == true })
            end
            if not ok then failed[#failed + 1] = e.what .. " " .. W.pointsText({ e }) .. " (" .. tostring(why) .. ")" end
        end
    end
    return #failed == 0, failed, unloaded
end

-- ---------------------------------------------------------------- containers
local function roomName(sq)
    local _, room = J.call(sq, "getRoom")
    local _, name = J.call(room, "getName")
    return type(name) == "string" and name or nil
end

-- The containers on one square: { { x, y, z, obj, container, type, room, roomId } }.
function W.containersOn(sq, x, y, z)
    local out = {}
    local _, objects = J.call(sq, "getObjects")
    for _, obj in ipairs(W.toTable(objects)) do
        local _, count = J.call(obj, "getContainerCount")
        if (tonumber(count) or 0) > 0 then
            local _, container = J.call(obj, "getContainerByIndex", 0)
            if container ~= nil then
                local _, kind = J.call(container, "getType")
                local _, rid = J.call(sq, "getRoomID")
                out[#out + 1] = { x = x, y = y, z = z, obj = obj, container = container, type = type(kind) == "string" and kind or "?",
                    room = roomName(sq), roomId = rid ~= nil and tostring(rid) or nil }
            end
        end
    end
    return out
end

function W.containers(rect, z)
    local out = {}
    for x = rect.x1, rect.x2 do
        for y = rect.y1, rect.y2 do
            local sq = W.square(x, y, z)
            if sq ~= nil then for _, c in ipairs(W.containersOn(sq, x, y, z)) do out[#out + 1] = c end end
        end
    end
    return out
end

-- The first container on a tile (of containerType, if given), or nil.
function W.containerAt(x, y, z, containerType)
    local sq = W.square(x, y, z)
    if sq == nil then return nil end
    for _, c in ipairs(W.containersOn(sq, x, y, z)) do
        if containerType == nil or c.type == containerType then return c.container end
    end
    return nil
end

-- How many of an item type ("Base.TinnedBeans") a container holds (compared by full type, or short type).
function W.count(container, fullType)
    local _, items = J.call(container, "getItems")
    local short = string.match(fullType, "%.(.+)$") or fullType
    local n = 0
    for _, item in ipairs(W.toTable(items)) do
        local _, ft = J.call(item, "getFullType")
        local _, t = J.call(item, "getType")
        if ft == fullType or (ft == nil and t == short) then n = n + 1 end
    end
    return n
end

function W.itemCount(container)
    local _, items = J.call(container, "getItems")
    local _, n = J.call(items, "size")
    return tonumber(n) or 0
end

-- Add n of an item type. Returns how many went in (0: the type doesn't exist here).
function W.add(container, fullType, n)
    local added = 0
    for _ = 1, n or 1 do
        local ok, item = J.call(container, "AddItem", fullType)
        if ok and item ~= nil and item ~= false then added = added + 1 end
    end
    return added
end

function W.clear(container)
    return J.call(container, "removeAllItems")
end

-- ---------------------------------------------------------------- scanning in slices
-- Read every square of rect on floors, at most perTick a call, calling fn(x, y, z, square) for the loaded ones.
-- State is kept in ctx.ft.scans[key]; returns true once done (call it from a check until then).
function W.scan(ctx, key, rect, floors, perTick, fn)
    ctx.ft.scans = ctx.ft.scans or {}
    local s = ctx.ft.scans[key]
    if s == nil then s = { f = 1, x = rect.x1, y = rect.y1, read = 0 } ctx.ft.scans[key] = s end
    if s.done then return true end
    local budget = perTick or W.scanPerTick
    while budget > 0 do
        local z = floors[s.f]
        if z == nil then s.done = true return true end
        local sq = W.square(s.x, s.y, z)
        if sq ~= nil then fn(s.x, s.y, z, sq) end
        s.read, budget = s.read + 1, budget - 1
        s.y = s.y + 1
        if s.y > rect.y2 then
            s.y, s.x = rect.y1, s.x + 1
            if s.x > rect.x2 then s.x, s.f = rect.x1, s.f + 1 end
        end
    end
    if floors[s.f] == nil then s.done = true end
    return s.done == true
end

return W
