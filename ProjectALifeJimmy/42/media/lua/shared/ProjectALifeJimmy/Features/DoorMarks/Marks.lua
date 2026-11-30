-- Door and window markers (feature door_marks): the data, edge keys, who may mark, the ops, who may pass, and the
-- ModData sync. J.DoorMarks is read by other features as a shared service (AlifeFixes), the way J.BaseAreas is.
--   "keepout" (No trespassing): NPCs who don't belong keep out - strangers, allies, traders; residents (of the base the
--             edge is in, or of any base the marker's owner manages), anyone on a player's orders and captives pass, and
--             on A-Life 1.4 a visitor a player let into that house (its guest; one still at the door keeps out).
--   "private": everyone keeps out, residents and followers too.
-- Raiders and anyone fighting a player (J.breachMotive "raid") ignore both while Base_HostileCanBreach is on, as with base
-- protection (Protection.mayForce). Only stepping INTO the protected side is refused: getting out is always allowed, so
-- nobody is ever shut in. The server (or single player) owns the data and transmits it; MP clients keep a copy because
-- NPC AI - and so every door decision - runs on the owning client.
-- Enforcement (the A-Life wraps, the walk-in watch) is Enforce.lua; the menu and overlay client/.../DoorMarks/Menu.lua.
-- Numbers and decisions: docs/tuning.md "Door and window markers".

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local DM = J.DoorMarks or {}
J.DoorMarks = DM

DM.KEY = "ProjectALifeJimmy.DoorMarks"
DM.reach = 6              -- tiles (Chebyshev) from the player to an edge they mark; admins anywhere
DM.maxPerOwner = 50       -- markers per owner key (admins uncapped)
DM.maxEdges = 8           -- edges in one op (a double or garage door)
DM.kinds = { keepout = true, private = true }
DM.whats = { door = true, window = true, doorway = true }
DM.kindKeys = { none = "ContextMenu_ALJ_Doors_KindNone", keepout = "ContextMenu_ALJ_Doors_KindKeepOut",
    private = "ContextMenu_ALJ_Doors_KindPrivate" }
DM.whatKeys = { door = "ContextMenu_ALJ_Doors_WhatDoor", window = "ContextMenu_ALJ_Doors_WhatWindow",
    doorway = "ContextMenu_ALJ_Doors_WhatDoorway" }
DM.doneKeys = { keepout = "IGUI_ALJ_Doors_SetKeepOut", private = "IGUI_ALJ_Doors_SetPrivate", remove = "IGUI_ALJ_Doors_Removed" }
DM.metrics = DM.metrics or { refused = 0, entrancesDropped = 0, climbsCut = 0, walkIns = 0, walkedOut = 0, knownSet = 0, heldBack = 0 }

function DM.enabled() return J.enabled("door_marks") end

-- ---------------------------------------------------------------- data
-- ModData key DM.KEY: { v = 1, seq, marks = { [key] = { kind, what, owner, faction, ix, iy, group, at } } }.
-- Reads never error and never create anything (nil when there's nothing).
function DM.data()
    if ModData == nil then return nil end
    local read = ModData.get or ModData.getOrCreate
    if type(read) ~= "function" then return nil end
    local ok, data = pcall(read, DM.KEY)
    return ok and type(data) == "table" and data or nil
end

-- Every marker ({} when there are none, or the data is missing or broken).
function DM.marks()
    local data = DM.data()
    return data ~= nil and type(data.marks) == "table" and data.marks or {}
end

function DM.markAt(key)
    if key == nil then return nil end
    local m = DM.marks()[key]
    return type(m) == "table" and m or nil
end

-- The data to write (server or single player).
function DM.store()
    local data = ModData.getOrCreate(DM.KEY)
    if type(data.marks) ~= "table" then data.marks = {} end
    data.v, data.seq = 1, tonumber(data.seq) or 0
    return data
end

function DM.transmit()
    if ModData ~= nil and type(isServer) == "function" and isServer() then ModData.transmit(DM.KEY) end
end

-- ---------------------------------------------------------------- edge keys
-- An opening sits on its own square's north or west edge: "x,y,z,N" is the edge between (x, y-1) and (x, y), "x,y,z,W"
-- the one between (x-1, y) and (x, y). Never an object index, a room id or a long.
function DM.key(x, y, z, side)
    x, y, z = tonumber(x), tonumber(y), tonumber(z or 0)
    if x == nil or y == nil or z == nil or (side ~= "N" and side ~= "W") then return nil end
    return string.format("%d,%d,%d,%s", math.floor(x), math.floor(y), math.floor(z), side)
end

-- x, y, z, side of a key, or nil.
function DM.parse(key)
    if type(key) ~= "string" then return nil end
    local x, y, z, side = string.match(key, "^(%-?%d+),(%-?%d+),(%-?%d+),([NW])$")
    if x == nil then return nil end
    return tonumber(x), tonumber(y), tonumber(z), side
end

-- Both tiles of an edge: the key's own square, then the one across the edge (ax, ay, bx, by, z), or nil.
function DM.tiles(key)
    local x, y, z, side = DM.parse(key)
    if x == nil then return nil end
    if side == "N" then return x, y, x, y - 1, z end
    return x, y, x - 1, y, z
end

-- The edge between two neighbouring tiles (either order), or nil (a diagonal, the same tile, too far).
function DM.keyOfPair(x1, y1, x2, y2, z)
    x1, y1, x2, y2 = tonumber(x1), tonumber(y1), tonumber(x2), tonumber(y2)
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return nil end
    x1, y1, x2, y2 = math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2)
    if x1 == x2 and math.abs(y1 - y2) == 1 then return DM.key(x1, math.max(y1, y2), z, "N") end
    if y1 == y2 and math.abs(x1 - x2) == 1 then return DM.key(math.max(x1, x2), y1, z, "W") end
    return nil
end

local function xyz(object)
    local _, x = J.call(object, "getX")
    local _, y = J.call(object, "getY")
    local _, z = J.call(object, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    return math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)
end
DM.xyz = xyz

function DM.keyOfSquares(a, b)
    local ax, ay, az = xyz(a)
    local bx, by = xyz(b)
    if ax == nil or bx == nil then return nil end
    return DM.keyOfPair(ax, ay, bx, by, az)
end

-- A door, window, window frame or player-built door/window: its square's edge (getNorth), or nil.
function DM.keyOfObject(obj)
    if obj == nil then return nil end
    local _, sq = J.call(obj, "getSquare")
    local x, y, z = xyz(sq)
    if x == nil then return nil end
    local _, north = J.call(obj, "getNorth")
    return DM.key(x, y, z, north == true and "N" or "W")
end

-- A-Life's edge key ("x1:y1|x2:y2@z", Traversal.edgeKey; tonumber on each part, so "10.0" reads) as ours, or nil.
function DM.keyOfAlife(edgeKey)
    if type(edgeKey) ~= "string" then return nil end
    local a, b, c, d, z = string.match(edgeKey, "^([^:|@]+):([^:|@]+)|([^:|@]+):([^:|@]+)@?(.*)$")
    if a == nil then return nil end
    return DM.keyOfPair(tonumber(a), tonumber(b), tonumber(c), tonumber(d), tonumber(z) or 0)
end

-- Our key in A-Life's form (the tiles ordered as text, as Traversal.edgeKey does), for noteRefusal.
function DM.alifeKey(key)
    local ax, ay, bx, by, z = DM.tiles(key)
    if ax == nil then return nil end
    local a, b = tostring(ax) .. ":" .. tostring(ay), tostring(bx) .. ":" .. tostring(by)
    if b < a then a, b = b, a end
    return a .. "|" .. b .. "@" .. tostring(z)
end

-- ---------------------------------------------------------------- the protected side
-- Is (x, y, z) in a room? true / false, or nil when the square isn't loaded here.
function DM.inRoom(x, y, z)
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
    if sq == nil then return nil end
    local _, room = J.call(sq, "getRoom")
    return room ~= nil
end

-- The room side of an edge when exactly one of its tiles is in a room (an outside door or window): x, y; else nil (a
-- door inside a building, a gate outdoors: the player picks the side). roomAt(x, y, z) -> true / false / nil (optional).
function DM.fixedSide(key, roomAt)
    local ax, ay, bx, by, z = DM.tiles(key)
    if ax == nil then return nil end
    roomAt = roomAt or DM.inRoom
    local ra, rb = roomAt(ax, ay, z), roomAt(bx, by, z)
    if ra == true and rb == false then return ax, ay end
    if rb == true and ra == false then return bx, by end
    return nil
end

-- The edge's two tiles as seen from (px, py): the one on the player's side, then the far one (nearX, nearY, farX, farY).
-- Colinear leaves of a double or garage door all agree (only the distance across the edge differs).
function DM.sides(key, px, py)
    local ax, ay, bx, by = DM.tiles(key)
    if ax == nil then return nil end
    px, py = tonumber(px), tonumber(py)
    if px == nil or py == nil then return bx, by, ax, ay end
    local da = (ax + 0.5 - px) ^ 2 + (ay + 0.5 - py) ^ 2
    local db = (bx + 0.5 - px) ^ 2 + (by + 0.5 - py) ^ 2
    if db > da then return ax, ay, bx, by end
    return bx, by, ax, ay
end

-- The tile NPCs may not step into: the room side of an outside door or window (DM.fixedSide), else the side the player
-- chose from where they stand (px, py): which "near" (this side) or "far" (the default).
function DM.protectedSide(key, px, py, roomAt, which)
    local fx, fy = DM.fixedSide(key, roomAt)
    if fx ~= nil then return fx, fy end
    local nx, ny, ox, oy = DM.sides(key, px, py)
    if nx == nil then return nil end
    if which == "near" then return nx, ny end
    return ox, oy
end

-- Is (x, y) on the protected tile's side of the edge's line (a half-plane, no map read)?
function DM.halfOf(key, mark, x, y)
    local kx, ky, _, side = DM.parse(key)
    if kx == nil or type(mark) ~= "table" or tonumber(x) == nil or tonumber(y) == nil then return false end
    if side == "N" then
        if mark.iy == ky then return y >= ky end
        return y <= ky - 1
    end
    if mark.ix == kx then return x >= kx end
    return x <= kx - 1
end

DM.sideReach = 2          -- tiles: with no room on the protected tile (a gate outdoors), how far its side reaches

-- The room key of the square at (x, y, z) (J.roomKey), or nil (outdoors, or not loaded here).
local function roomKeyAt(x, y, z)
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
    if sq == nil then return nil end
    return J.roomKey(sq)
end
DM.roomKeyAt = roomKeyAt

-- The protected tile's room when that room decides the protected side (the tile across the edge isn't in it: an outside
-- door, a door between two rooms), else nil (no room there: a gate outdoors; the same room both sides: a player-built wall).
function DM.protectedRoom(key, mark)
    local ax, ay, bx, by, kz = DM.tiles(key)
    if kz == nil or type(mark) ~= "table" or tonumber(mark.ix) == nil or tonumber(mark.iy) == nil then return nil end
    local room = roomKeyAt(mark.ix, mark.iy, kz)
    if room == nil then return nil end
    local ox, oy = ax, ay
    if ax == mark.ix and ay == mark.iy then ox, oy = bx, by end
    if roomKeyAt(ox, oy, kz) == room then return nil end
    return room
end

-- Is (x, y, z) on the protected side of this marker, where getting out is always allowed: on the marker's floor, the
-- protected tile, anywhere in its room (DM.protectedRoom), or (no such room) within sideReach tiles of it on its side
-- of the edge. (Not just the one tile: someone who got in another way stands anywhere in the room.)
function DM.onProtectedSide(key, mark, x, y, z)
    if type(mark) ~= "table" or tonumber(x) == nil or tonumber(y) == nil or tonumber(mark.ix) == nil then return false end
    local _, _, _, _, kz = DM.tiles(key)
    if kz == nil or J.floorOf(z) ~= kz then return false end
    if x == mark.ix and y == mark.iy then return true end
    local room = DM.protectedRoom(key, mark)
    if room ~= nil then return roomKeyAt(x, y, kz) == room end
    if math.max(math.abs(x - mark.ix), math.abs(y - mark.iy)) > DM.sideReach then return false end
    return DM.halfOf(key, mark, x, y)
end

-- Has someone flagged for walking in walked back out, now at (x, y, z)? On the marker's floor (upstairs in the house
-- isn't out), off the protected side, and out of the protected room (by any way out) to outdoors or into the room across
-- the edge (another room of the house isn't out) or, with no room deciding it, back over the edge's line (going deeper
-- into a yard isn't out).
function DM.walkedOut(key, mark, x, y, z)
    local ax, ay, bx, by, kz = DM.tiles(key)
    if kz == nil or J.floorOf(z) ~= kz or DM.onProtectedSide(key, mark, x, y, z) then return false end
    if DM.protectedRoom(key, mark) == nil then return not DM.halfOf(key, mark, x, y) end
    local ox, oy = ax, ay
    if ax == mark.ix and ay == mark.iy then ox, oy = bx, by end
    local here = roomKeyAt(x, y, kz)
    return here == nil or here == roomKeyAt(ox, oy, kz)
end

-- ---------------------------------------------------------------- the objects
-- IsoDoor's double-door layout (from 42.21's class initialiser), leaf i = 1..4 as (x, y) offsets from leaf 1. Opening a
-- double door removes leaves 2 and 3 and re-creates them on other squares; leaves 1 and 4 stay put.
DM.doubleClosed = { N = { x = { 0, 1, 2, 3 }, y = { 0, 0, 0, 0 } }, W = { x = { 0, 0, 0, 0 }, y = { 0, -1, -2, -3 } } }
DM.doubleOpen = { N = { x = { 0, 0, 3, 3 }, y = { 0, 1, 1, 0 } }, W = { x = { 0, 1, 1, 0 }, y = { 0, 0, -3, -3 } } }
DM.maxLeaves = 8

-- The edges a door, window, frame or player-built one closes, each key once: a double door's four doorway edges (where
-- the leaves sit when shut, open or not), every leaf of a garage door, else its own edge. {} when it has no square.
function DM.openingKeys(o)
    local out, seen = {}, {}
    local function add(key) if key ~= nil and not seen[key] then seen[key] = true out[#out + 1] = key end end
    if o == nil then return out end
    if IsoDoor ~= nil then
        local okD, index = pcall(function() return tonumber(IsoDoor.getDoubleDoorIndex(o)) or -1 end)
        if okD and index > 0 then
            local okL, first = pcall(function() return IsoDoor.getDoubleDoorObject(o, 1) end)
            local base = okL and first or nil
            local _, sq = J.call(base or o, "getSquare")
            local x, y, z = xyz(sq)
            local _, north = J.call(base or o, "getNorth")
            local side = north == true and "N" or "W"
            if x ~= nil then
                if base == nil then   -- leaf 1 gone: back from this leaf's own offset
                    local i = ((index - 1) % 4) + 1
                    local _, open = J.call(o, "IsOpen")
                    local off = (open == true and DM.doubleOpen or DM.doubleClosed)[side]
                    x, y = x - off.x[i], y - off.y[i]
                end
                local closed = DM.doubleClosed[side]
                for i = 1, 4 do add(DM.key(x + closed.x[i], y + closed.y[i], z, side)) end
                return out
            end
        end
        local okG, garage = pcall(function() return tonumber(IsoDoor.getGarageDoorIndex(o)) or -1 end)
        if okG and garage > -1 then   -- (garage doors only swap sprites: the leaves never move)
            local ok, leaf = pcall(function() return IsoDoor.getGarageDoorFirst(o) end)
            local n = 0
            while ok and leaf ~= nil and n < DM.maxLeaves do
                n = n + 1
                add(DM.keyOfObject(leaf))
                local current = leaf
                ok, leaf = pcall(function() return IsoDoor.getGarageDoorNext(current) end)
            end
            if #out > 0 then return out end
        end
    end
    add(DM.keyOfObject(o))
    return out
end

-- The door, window, frame or player-built window standing on this edge (the squares it's between must be loaded), or
-- nil; loaded is false when either square isn't loaded here.
function DM.openingOn(key)
    local ax, ay, bx, by, z = DM.tiles(key)
    if ax == nil then return nil, false end
    local okCell, cell = pcall(getCell)
    local _, a = J.call(okCell and cell or nil, "getGridSquare", ax, ay, z)
    local _, b = J.call(okCell and cell or nil, "getGridSquare", bx, by, z)
    if a == nil or b == nil then return nil, false end
    for _, getter in ipairs({ "getDoorTo", "getWindowTo", "getWindowFrameTo", "getWindowThumpableTo" }) do
        local _, o = J.call(a, getter, b)
        if o ~= nil then return o, true end
    end
    return nil, true
end

-- ---------------------------------------------------------------- who is asking, who may edit
-- { key, faction, admin } for the edit checks (BaseAreas' own when bases are loaded).
function DM.who(player)
    local B = J.BaseAreas
    if B ~= nil and type(B.who) == "function" then return B.who(player) end
    return { key = J.playerKey(player) or J.username(player) or "local", faction = nil, admin = J.isAdminPlayer(player) == true }
end

-- The base either tile of an edge is in, or nil (bases switched off or not loaded: nil).
function DM.baseOfKey(key)
    local B = J.BaseAreas
    local ax, ay, bx, by = DM.tiles(key)
    if B == nil or ax == nil then return nil end
    local base = B.baseAt(ax, ay, 0)
    if base == nil then base = B.baseAt(bx, by, 0) end
    return base
end

-- A vanilla safehouse on either tile that this player isn't allowed in, or nil.
function DM.foreignSafehouse(key, player)
    if SafeHouse == nil or type(SafeHouse.getSafeHouse) ~= "function" then return nil end
    local ax, ay, bx, by, z = DM.tiles(key)
    local okCell, cell = pcall(getCell)
    for _, t in ipairs({ { ax, ay }, { bx, by } }) do
        local _, sq = J.call(okCell and cell or nil, "getGridSquare", t[1], t[2], z)
        if sq ~= nil then
            local ok, safe = pcall(SafeHouse.getSafeHouse, sq)
            if ok and safe ~= nil then
                local okA, allowed = J.call(safe, "playerAllowed", player)
                if not (okA and allowed == true) then return safe end
            end
        end
    end
    return nil
end

local function sameSide(owner, key)
    return owner ~= nil and key ~= nil and (owner == key or J.sameSide(owner, key))
end

-- May who (on player) make this op on these edges ({ key } each), against the current markers? true, or false, the
-- refusal key and its argument. Shared: the server decides with it, the client menu greys out with it.
--   admin or single player: always
--   in a base:      set on an empty edge or replace your own: a manager of it; remove, or replace someone else's: the
--                   marker's owner, their side, or a manager
--   a safehouse you're not allowed in: refused
--   elsewhere:      anyone sets; remove or replace someone else's: the owner or their side
function DM.mayEdit(who, player, edges, op)
    who = type(who) == "table" and who or {}
    if who.admin == true or not J.isMultiplayer() then return true end
    local B = J.BaseAreas
    local marks = DM.marks()
    for _, e in ipairs(type(edges) == "table" and edges or {}) do
        local key = type(e) == "table" and (e.key or DM.key(e.x, e.y, e.z, e.side)) or e
        local existing = type(marks[key]) == "table" and marks[key] or nil
        local own = existing ~= nil and sameSide(existing.owner, who.key)
        local takeOver = op == "remove" or (existing ~= nil and not own)
        local base = DM.baseOfKey(key)
        if base ~= nil then
            local manager = B.canManage(base, who.key, who.faction, false)
            if takeOver then
                if not (own or manager) then return false, "IGUI_ALJ_Doors_RefusedNotYourBase" end
            elseif not manager then
                return false, "IGUI_ALJ_Doors_RefusedNotYourBase"
            end
        else
            if DM.foreignSafehouse(key, player) ~= nil then return false, "IGUI_ALJ_Doors_RefusedSafehouse" end
            if takeOver and existing ~= nil and not own then return false, "IGUI_ALJ_Doors_RefusedNotYours", tostring(existing.owner) end
        end
    end
    return true
end

-- ---------------------------------------------------------------- the ops (server or single player)
local function isInt(v) return type(v) == "number" and v == v and math.floor(v) == v end

-- Edges from a command, checked: { { key, x, y, z, side, ix, iy } } or nil. ix, iy (the protected tile) must be one of
-- the edge's two tiles; needed to set, optional to remove.
function DM.cleanEdges(edges, needSide)
    if type(edges) ~= "table" then return nil end
    local out, n = {}, 0
    for _, e in pairs(edges) do
        n = n + 1
        if n > DM.maxEdges or type(e) ~= "table" then return nil end
        if not isInt(e.x) or not isInt(e.y) or (e.z ~= nil and not isInt(e.z)) then return nil end
        if e.side ~= "N" and e.side ~= "W" then return nil end
        local key = DM.key(e.x, e.y, e.z or 0, e.side)
        local ax, ay, bx, by = DM.tiles(key)
        local ix, iy = e.ix, e.iy
        if ix ~= nil or iy ~= nil or needSide then
            if not isInt(ix) or not isInt(iy) then return nil end
            if not ((ix == ax and iy == ay) or (ix == bx and iy == by)) then return nil end
        end
        out[#out + 1] = { key = key, x = e.x, y = e.y, z = e.z or 0, side = e.side, ix = ix, iy = iy }
    end
    if n == 0 then return nil end
    return out
end

-- The server's own look at the protected side: where it has both squares loaded and exactly one is in a room, that one
-- (an outside door or window); otherwise the marker's choice stands.
local function recheckSide(e)
    local ax, ay, bx, by, z = DM.tiles(e.key)
    local ra, rb = DM.inRoom(ax, ay, z), DM.inRoom(bx, by, z)
    if ra == true and rb == false then e.ix, e.iy = ax, ay end
    if rb == true and ra == false then e.ix, e.iy = bx, by end
end

local function withinReach(player, edges)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    if tonumber(px) == nil or tonumber(py) == nil then return false end
    local fx, fy, floor = math.floor(px), math.floor(py), J.floorOf(pz)
    for _, e in ipairs(edges) do
        local ax, ay, bx, by, z = DM.tiles(e.key)
        if z ~= floor then return false end
        local d = math.min(math.max(math.abs(fx - ax), math.abs(fy - ay)), math.max(math.abs(fx - bx), math.abs(fy - by)))
        if d > DM.reach then return false end
    end
    return true
end

-- Every edge of a set is closed by a door, window or frame standing there, or belongs to one that does (an open double
-- door's middle leaves stand on other squares, where they're no doorway): never open floor, where a marker would be an
-- invisible wall. Squares not loaded here pass only for an admin (reach keeps everyone else where the server has them).
function DM.openingsCovered(list, who)
    local covered = {}
    for _, e in ipairs(list) do
        local o, loaded = DM.openingOn(e.key)
        if not loaded then
            if type(who) ~= "table" or who.admin ~= true then return false end
            covered[e.key] = true
        elseif o ~= nil then
            for _, k in ipairs(DM.openingKeys(o)) do covered[k] = true end
        end
    end
    for _, e in ipairs(list) do if not covered[e.key] then return false end end
    return true
end

-- Set or remove markers. op "set" | "remove"; kind "keepout" | "private" (set); what "door" | "window" | "doorway";
-- who { key, faction, admin }; player (reach, safehouses). Returns ok, key (the notice), arg. Pure store function: the
-- command, the tests and the full test's undo all use it. Never raises on bad input.
function DM.apply(op, edges, kind, what, who, player)
    who = type(who) == "table" and who or {}
    if op ~= "set" and op ~= "remove" then return false, "IGUI_ALJ_Doors_RefusedBad" end
    if op == "set" and (not DM.kinds[kind] or (what ~= "door" and what ~= "window")) then return false, "IGUI_ALJ_Doors_RefusedBad" end
    local list = DM.cleanEdges(edges, op == "set")
    if list == nil then return false, "IGUI_ALJ_Doors_RefusedBad" end
    if who.admin ~= true and not withinReach(player, list) then return false, "IGUI_ALJ_Doors_RefusedTooFar" end
    local data = DM.store()
    local marks = data.marks
    if op == "remove" then
        -- a marker's whole group (every leaf of a double or garage door) goes with it
        local keys, seen = {}, {}
        local function take(key) if not seen[key] and type(marks[key]) == "table" then seen[key] = true keys[#keys + 1] = { key = key } end end
        for _, e in ipairs(list) do
            local m = marks[e.key]
            take(e.key)
            if type(m) == "table" and m.group ~= nil then
                for k, other in pairs(marks) do if type(other) == "table" and other.group == m.group then take(k) end end
            end
        end
        if #keys == 0 then return false, "IGUI_ALJ_Doors_RefusedNoMarker" end
        local ok, why, arg = DM.mayEdit(who, player, keys, "remove")
        if not ok then return false, why, arg end
        for _, e in ipairs(keys) do marks[e.key] = nil end
    else
        for _, e in ipairs(list) do recheckSide(e) end
        if not DM.openingsCovered(list, who) then return false, "IGUI_ALJ_Doors_RefusedNoOpening" end
        local ok, why, arg = DM.mayEdit(who, player, list, "set")
        if not ok then return false, why, arg end
        if who.admin ~= true then
            local mine, replaced = 0, {}
            for _, e in ipairs(list) do replaced[e.key] = true end
            for k, m in pairs(marks) do
                if type(m) == "table" and m.owner == who.key and not replaced[k] then mine = mine + 1 end
            end
            if mine + #list > DM.maxPerOwner then return false, "IGUI_ALJ_Doors_RefusedTooMany", DM.maxPerOwner end
        end
        local group = #list > 1 and ("g" .. tostring(data.seq + 1)) or nil
        for _, e in ipairs(list) do
            marks[e.key] = { kind = kind, what = what, owner = tostring(who.key or "?"), faction = who.faction,
                ix = e.ix, iy = e.iy, group = group, at = J.worldHours() }
        end
    end
    data.seq = data.seq + 1
    DM.transmit()
    J.log(string.format("door marks: %s %s (%d edge(s)) by %s", op, tostring(op == "set" and kind or ""), #list, tostring(who.key)))
    return true, op == "set" and DM.doneKeys[kind] or DM.doneKeys.remove
end

DM.lastAnswer, DM.lastArg = nil, nil
-- Every notice is one literal key (J.notice arguments aren't translated on the client).
local function answer(player, ok, key, arg)
    key = key or "IGUI_ALJ_Doors_RefusedBad"
    DM.lastAnswer, DM.lastArg = key, arg
    if arg ~= nil then return J.notice(player, key, arg) end
    return J.notice(player, key)
end

-- The doorMark command: { op, kind, what, edges = { { x, y, z, side, ix, iy }, ... } }.
function DM.handle(player, args)
    if not J.isAuthority() or not DM.enabled() then return end
    if type(args) ~= "table" then return answer(player, false, "IGUI_ALJ_Doors_RefusedBad") end
    local okA, ok, key, arg = pcall(DM.apply, args.op, args.edges, args.kind, args.what, DM.who(player), player)
    if not okA then
        J.log("door marks: refused a bad request: " .. tostring(ok))
        return answer(player, false, "IGUI_ALJ_Doors_RefusedBad")
    end
    return answer(player, ok, key, arg)
end

-- ---------------------------------------------------------------- who may pass
-- May this actor (an A-Life record) step into the protected side of this marker? A pure function; unknown means yes,
-- so nobody is stuck on missing data.
function DM.allowed(actor, mark, key)
    if not DM.enabled() or type(actor) ~= "table" or type(mark) ~= "table" then return true end
    -- raiders, assaults, manhunts, anyone fighting a player: as base protection's mayForce, only while attackers may breach
    if J.breachMotive(actor) == "raid" and J.opt("Base_HostileCanBreach", true) == true then return true end
    if mark.kind == "private" then return false end
    if mark.kind ~= "keepout" then return true end
    local m = type(actor.memory) == "table" and actor.memory or {}
    if type(m.jimmyOrder) == "table" or type(m.jimmySurrender) == "table" then return true end   -- on orders, captives
    if J.alifeCompanion(m) then return true end   -- (A-Life 1.5: with a player as their companion)
    if DM.guestIn(m, key) then return true end   -- (A-Life 1.4: let into that house by a player)
    local resident = m.jimmyResident
    if type(resident) == "table" and resident.baseId ~= nil then
        if not J.isMultiplayer() then return true end
        local B = J.BaseAreas
        if B == nil then return false end
        local ax, ay, bx, by = DM.tiles(key)
        for _, t in ipairs(ax and { { ax, ay }, { bx, by } } or {}) do   -- the base either tile of the edge is in
            local base = B.baseAt(t[1], t[2], 1)
            if base ~= nil and base.id == resident.baseId then return true end
        end
        -- outside any base: residents of any base the marker's owner (or their faction) manages
        if B.canManage(B.base(resident.baseId), mark.owner, mark.faction, false) then return true end
    end
    return false
end

-- A-Life 1.4's guest (memory.guest: a player let this visitor in, J.visitorOf) at an edge of the house they were let
-- into (its box, 1 tile round, as A-Life's own invitation reaches). A visitor still at the door is no guest.
function DM.guestIn(memory, key)
    local kind, stamp = J.visitorOf(memory)
    if kind ~= "guest" then return false end
    local x1, y1, x2, y2 = tonumber(stamp.x1), tonumber(stamp.y1), tonumber(stamp.x2), tonumber(stamp.y2)
    local ax, ay, bx, by = DM.tiles(key)
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil or ax == nil then return false end
    for _, t in ipairs({ { ax, ay }, { bx, by } }) do
        if t[1] >= x1 - 1 and t[1] <= x2 + 1 and t[2] >= y1 - 1 and t[2] <= y2 + 1 then return true end
    end
    return false
end

-- Refused stepping from tile (fx, fy) across this edge? Only inward: from the protected tile out is always fine.
function DM.refuses(actor, key, fx, fy)
    local mark = DM.markAt(key)
    if mark == nil then return false end
    if tonumber(fx) and tonumber(fy) and math.floor(fx) == mark.ix and math.floor(fy) == mark.iy then return false end
    return not DM.allowed(actor, mark, key)
end

local function actorOf(shell)
    local policy = ProjectALife and ProjectALife.DoorPolicy
    if shell == nil or policy == nil or type(policy.actorOf) ~= "function" then return nil end
    local ok, actor = pcall(policy.actorOf, shell)
    return ok and type(actor) == "table" and actor or nil
end
DM.actorOf = actorOf

-- The tile an NPC's shell is on: x, y, z (floored), or nil.
function DM.shellTile(shell)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    return math.floor(x), math.floor(y), J.floorOf(z)
end

-- Is this NPC (its shell) refused crossing this edge? Never from the protected side (DM.onProtectedSide: the tile, its
-- room); else the from-tile is the one it stands on when that's one of the edge's tiles, or the nearer of the two. The
-- record is looked up only once a marker is found.
function DM.refusesShell(shell, key)
    if key == nil or shell == nil or not DM.enabled() then return false end
    local mark = DM.markAt(key)
    if mark == nil then return false end
    local ax, ay, bx, by = DM.tiles(key)
    local _, px = J.call(shell, "getX")
    local _, py = J.call(shell, "getY")
    if tonumber(px) == nil or tonumber(py) == nil then return false end
    local sx, sy = math.floor(px), math.floor(py)
    local _, pz = J.call(shell, "getZ")
    if DM.onProtectedSide(key, mark, sx, sy, pz) then return false end
    local fx, fy
    if (sx == ax and sy == ay) or (sx == bx and sy == by) then
        fx, fy = sx, sy
    elseif (ax + 0.5 - px) ^ 2 + (ay + 0.5 - py) ^ 2 <= (bx + 0.5 - px) ^ 2 + (by + 0.5 - py) ^ 2 then
        fx, fy = ax, ay
    else
        fx, fy = bx, by
    end
    if fx == mark.ix and fy == mark.iy then return false end
    return not DM.allowed(actorOf(shell), mark, key)
end

function DM.refusesObject(shell, obj)
    return DM.refusesShell(shell, DM.keyOfObject(obj))
end

-- Counts for the status window: total, no trespassing, private.
function DM.counts()
    local n, keep, private = 0, 0, 0
    for _, m in pairs(DM.marks()) do
        if type(m) == "table" then
            n = n + 1
            if m.kind == "private" then private = private + 1 elseif m.kind == "keepout" then keep = keep + 1 end
        end
    end
    return n, keep, private
end

-- ---------------------------------------------------------------- sync
if Events ~= nil and not DM.syncAdded then
    DM.syncAdded = true
    -- Only MP clients take a copy: this file loads on the server too, where a client's transmit must never replace it.
    if Events.OnReceiveGlobalModData then
        Events.OnReceiveGlobalModData.Add(function(key, data)
            if not J.isMultiplayerClient() then return end
            if key == DM.KEY and type(data) == "table" and ModData ~= nil then ModData.add(DM.KEY, data) end
        end)
    end
    if Events.OnInitGlobalModData then
        Events.OnInitGlobalModData.Add(function()
            if ModData == nil then return end
            if J.isMultiplayerClient() then ModData.request(DM.KEY)
            -- (the server has the table before anyone asks: a join's request for a missing table logs
            -- "received request for non-existing table" until the first marker is set)
            elseif type(isServer) == "function" and isServer() then pcall(DM.store) end
        end)
    end
end

return DM
