-- Base areas (store): player bases in world ModData.
--   bases[id] = { id, name, ownerKind = "player"|"faction", owner, createdBy, posts = {{x,y,z}}, siteId,
--                 stores = {{ x, y, z, kinds = { weapons = true, ammo = true, ... } }}, storesV,
--                 quartersStores (true: every container in its quarters is a store too, BaseAreas.usesQuarters) }
--               (stores: containers by kind, StoreKinds.lua; materialStore mirrors the first materials tile for older
--                readers, written only by BaseAreas.syncLegacy; weaponStores, the old weapons mirror, is read once to
--                migrate and no longer written: it repeated every weapons tile in the record sent to every player)
--   areas[]   = { id, baseId, role = "grounds"|"main"|"quarters", name, x1, y1, x2, y2, createdBy,
--                 roomId, roomName, z, drawn }   (room*: a quarters room rather than a whole building - only that
--                 room's tiles on floor z count, BaseAreas.tileIn; up to BaseAreas.roomLimit() a base, outside Base_MaxAreas)
--                 (drawn: a quarters area dragged out anywhere at the base, indoors or out - a tent camp, a building you
--                 built - every tile of its rectangle on a building's floors; it counts toward the rooms' limit, BaseAreas.drawnProblem)
-- Grounds is the base's outline (corners); main and quarters are buildings inside it
-- (right-click a building). Anything in the grounds that isn't a marked building is
-- the yard.
-- A base made by a member of a vanilla faction belongs to the faction: every member
-- manages it. Anyone may make bases (limits: Base_MaxBases, Base_MaxAreas,
-- Base_MaxPosts, Base_MaxSide; the side and the areas grow with the base's residents, BaseAreas.sideLimit /
-- BaseAreas.areaLimit; admins aren't limited). Areas of different bases
-- may not overlap; areas of one base may (buildings inside the grounds), and the
-- smallest one wins at a tile.
-- The server (or single player) owns the data and transmits it; clients keep a
-- copy because NPC AI - and so door/scavenge decisions - runs on clients in MP.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/StoreKinds"
local J = ProjectALifeJimmy
local K = J.StoreKinds

local BaseAreas = {
    KEY = "ProjectALifeJimmy.BaseAreas",
    maxSide = 400,          -- admins
    maxRooms = 12,          -- quarters rooms a base when Base_MaxQuartersRooms is unset (they don't count toward Base_MaxAreas)
    roles = { grounds = true, main = true, quarters = true },
    roleKeys = { grounds = "IGUI_ALJ_Bases_RoleGrounds", main = "IGUI_ALJ_Bases_RoleMain", quarters = "IGUI_ALJ_Bases_RoleQuarters", yard = "IGUI_ALJ_Bases_RoleYard" },
    legacyRoles = { yard = "grounds" },
}
J.BaseAreas = BaseAreas
-- Role names in the player's language (translated when read).
BaseAreas.roleNames = setmetatable({}, { __index = function(_, role)
    local key = BaseAreas.roleKeys[role]
    return key and J.t(key) or nil
end })

local function newBase(data, name, ownerKind, owner, createdBy)
    data.seq = data.seq + 1
    local base = { id = "base:" .. tostring(data.seq), name = string.sub(tostring(name or "Base"), 1, 48),
        ownerKind = ownerKind, owner = tostring(owner or createdBy or "?"), createdBy = tostring(createdBy or "?"),
        posts = {}, stores = {}, storesV = 1 }
    data.bases[base.id] = base
    return base
end

-- Stores saved before kinds existed: each weapon store becomes weapons + ammo (it was where rounds came from), the
-- materials store materials; the same tile is one entry. Limits don't apply to what was already there.
local function migrateStores(base)
    local stores = type(base.stores) == "table" and base.stores or {}
    local function entry(s)
        local x, y, z = math.floor(tonumber(s.x) or 0), math.floor(tonumber(s.y) or 0), math.floor(tonumber(s.z) or 0)
        for _, st in ipairs(stores) do
            if st.x == x and st.y == y and (st.z or 0) == z then st.kinds = type(st.kinds) == "table" and st.kinds or {} return st end
        end
        local st = { x = x, y = y, z = z, kinds = {} }
        stores[#stores + 1] = st
        return st
    end
    for _, s in ipairs(type(base.weaponStores) == "table" and base.weaponStores or {}) do
        local st = entry(s)
        st.kinds.weapons, st.kinds.ammo = true, true
    end
    if type(base.materialStore) == "table" then entry(base.materialStore).kinds.materials = true end
    base.stores, base.storesV = stores, 1
    BaseAreas.syncLegacy(base)
    BaseAreas.migrated = true
end

-- Areas saved before bases existed each become a base of their own (its grounds).
local function migrate(data)
    for _, area in ipairs(data.areas) do
        if area.baseId == nil or data.bases[area.baseId] == nil then
            local base = newBase(data, area.name, "player", area.createdBy, area.createdBy)
            data.seq = data.seq + 1   -- old area ids were "base:N"; give the area its own
            area.id, area.baseId, area.role = "area:" .. tostring(data.seq), base.id, area.role or "grounds"
        end
        area.role = BaseAreas.legacyRoles[area.role] or area.role
    end
    for _, base in pairs(data.bases) do
        if base.storesV == nil then migrateStores(base)
        elseif base.weaponStores ~= nil then   -- (migrated before 0.8.2: the old weapons mirror off the record sent to players)
            BaseAreas.syncLegacy(base)
            BaseAreas.migrated = true
        end
    end
    -- Rooms marked before 0.4.1 ran one row past their east and south walls (see roomBounds): brought in once.
    for _, area in ipairs(data.areas) do
        if area.roomId ~= nil and area.roomEdge == nil then
            area.x2, area.y2 = math.max(area.x1, area.x2 - 1), math.max(area.y1, area.y2 - 1)
            area.roomEdge = 1
            BaseAreas.migrated = true
        end
    end
end

-- Are bases used at all? Only protection and residents make them do anything; with both
-- switched off, the Bases section and menu are left out.
function BaseAreas.inUse()
    return J.enabled("base_protection") or J.enabled("residents")
end

function BaseAreas.data()
    if ModData == nil then return { seq = 0, areas = {}, bases = {} } end
    local data = ModData.getOrCreate(BaseAreas.KEY)
    if type(data.areas) ~= "table" then data.areas = {} end
    if type(data.bases) ~= "table" then data.bases = {} end
    data.seq = tonumber(data.seq) or 0
    if not J.isMultiplayerClient() then migrate(data) end
    if BaseAreas.migrated then BaseAreas.migrated = nil BaseAreas.transmit() end   -- clients get the migrated stores
    return data
end

function BaseAreas.list()
    return BaseAreas.data().areas
end

function BaseAreas.base(id)
    return id ~= nil and BaseAreas.data().bases[id] or nil
end

function BaseAreas.areasOf(baseId)
    local out = {}
    for _, area in ipairs(BaseAreas.list()) do
        if area.baseId == baseId then out[#out + 1] = area end
    end
    return out
end

local function inside(area, x, y, margin)
    return x >= area.x1 - margin and x <= area.x2 + margin and y >= area.y1 - margin and y <= area.y2 + margin
end

local function size(area) return (area.x2 - area.x1 + 1) * (area.y2 - area.y1 + 1) end

-- The smallest area containing (x, y), grown by margin tiles on every side. By the tile a position is on: someone at
-- x 80110.6 stands on tile 80110, inside an area that ends there (compared raw, the east and south edge rows were
-- outside for anyone standing on them).
function BaseAreas.areaAt(x, y, margin)
    x, y, margin = tonumber(x), tonumber(y), tonumber(margin) or 0
    if x == nil or y == nil then return nil end
    x, y = math.floor(x), math.floor(y)
    local best
    for _, area in ipairs(BaseAreas.list()) do
        if inside(area, x, y, margin) and (best == nil or size(area) < size(best)) then best = area end
    end
    return best
end

function BaseAreas.contains(x, y, margin)
    return BaseAreas.areaAt(x, y, margin) ~= nil
end

-- The base at (x, y) and the area there.
function BaseAreas.baseAt(x, y, margin)
    local area = BaseAreas.areaAt(x, y, margin)
    return area and BaseAreas.base(area.baseId) or nil, area
end

-- "main", "quarters", "yard" (grounds not covered by a building), or nil.
function BaseAreas.roleAt(x, y)
    local area = BaseAreas.areaAt(x, y, 0)
    if area == nil then return nil end
    return area.role == "grounds" and "yard" or area.role
end

function BaseAreas.isBuilding(area) return area ~= nil and (area.role == "main" or area.role == "quarters") end

-- Is the square at (x, y, z) indoors as the game knows it: in a room, or in a building (getBuilding)? Unloaded: no.
function BaseAreas.indoorsAt(x, y, z)
    if type(getCell) ~= "function" then return false end
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    if sq == nil then return false end
    if J.roomKey(sq) ~= nil then return true end
    local _, building = J.call(sq, "getBuilding")
    return building ~= nil
end

-- Does building area a stand for a building at (x, y, z), for readers that mean "under a roof" (zombies cleared, a
-- sleeper at home, lights off indoors)? A marked building does, a room on its own floor; a quarters area dragged out
-- (area.drawn) only where the square is indoors (BaseAreas.indoorsAt): its tents and its yard aren't a building, and it
-- may reach past the grounds.
function BaseAreas.coversBuilding(a, x, y, z)
    x, y = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0)
    if not BaseAreas.isBuilding(a) or x < a.x1 or x > a.x2 or y < a.y1 or y > a.y2 then return false end
    if a.roomId ~= nil and math.floor(tonumber(a.z) or 0) ~= math.floor(tonumber(z) or 0) then return false end
    if a.drawn == true then return BaseAreas.indoorsAt(x, y, z) end
    return true
end

-- The square at (x, y, z) if it belongs to area (for a room area: that room, on its floor), else nil.
-- cell: getCell() (passed in by loops). An unloaded square is nil too.
function BaseAreas.tileIn(area, cell, x, y, z)
    if area == nil or x < area.x1 or x > area.x2 or y < area.y1 or y > area.y2 then return nil end
    if area.roomId ~= nil and math.floor(tonumber(z) or 0) ~= math.floor(tonumber(area.z) or 0) then return nil end
    local _, sq = J.call(cell, "getGridSquare", x, y, z)
    if sq == nil then return nil end
    if area.roomId ~= nil and not BaseAreas.inRoom(area, sq) then return nil end
    return sq
end

-- Is this square in the room area's room? A room saved in the old lossy form (see J.roomKey) matches it the old way until
-- BaseAreas.upgradeRooms has found its exact key.
function BaseAreas.inRoom(area, sq)
    if J.isLegacyRoomKey(area.roomId) then return J.roomLegacyKey(sq) == area.roomId end
    return J.roomKey(sq) == area.roomId
end

-- A room's outline: all its rectangles (an L-shaped bedroom has two), as inclusive tiles. x1, y1, x2, y2 or nil.
-- The game's x2 / y2 are one past the room (RoomRect.getX2 is x + w; RoomDef's are the largest of those: read from the
-- jar, 42.20 and 42.21), so an outline taken as is ran one row past the room's east and south walls.
function BaseAreas.roomBounds(def)
    local _, x1 = J.call(def, "getX")
    local _, y1 = J.call(def, "getY")
    local _, x2 = J.call(def, "getX2")
    local _, y2 = J.call(def, "getY2")
    x2, y2 = tonumber(x2) and x2 - 1, tonumber(y2) and y2 - 1
    if tonumber(x1) == nil or tonumber(y1) == nil or tonumber(x2) == nil or tonumber(y2) == nil then return nil end
    local _, rects = J.call(def, "getRects")
    local _, n = J.call(rects, "size")
    for i = 0, (tonumber(n) or 0) - 1 do
        local rect = rects:get(i)
        local _, rx1 = J.call(rect, "getX")
        local _, ry1 = J.call(rect, "getY")
        local _, rx2 = J.call(rect, "getX2")
        local _, ry2 = J.call(rect, "getY2")
        if tonumber(rx1) and tonumber(ry1) and tonumber(rx2) and tonumber(ry2) then
            x1, y1, x2, y2 = math.min(x1, rx1), math.min(y1, ry1), math.max(x2, rx2 - 1), math.max(y2, ry2 - 1)
        end
    end
    return math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2)
end

-- An area was added, removed, given another role or re-keyed: event "baseAreasChanged" { baseId, areaId, why, role,
-- oldRole, rect = { x1, y1, x2, y2 }, z } (z: a room's floor; nil for a building or grounds, every floor). Other features
-- listen (Residents counts again the beds of the quarters around it).
local function areaChanged(area, why, oldRole)
    J.emit("baseAreasChanged", { baseId = area.baseId, areaId = area.id, why = why, role = area.role, oldRole = oldRole,
        rect = { x1 = area.x1, y1 = area.y1, x2 = area.x2, y2 = area.y2 },
        z = area.roomId ~= nil and math.floor(tonumber(area.z) or 0) or nil })
end

-- Rooms marked before 0.4.1 hold a lossy id that a neighbouring room can share. Where the room is loaded, find its exact
-- key: among the rooms in its outline that share the old id, the one whose own outline holds the area's (that's how it
-- was marked; 0.3 took only one of an L-shaped room's rects); failing that, the only one, but only when every square of
-- the outline is loaded (else the one found could be a neighbour's strip). Server (or single player) only; returns how
-- many were fixed.
function BaseAreas.upgradeRooms(baseId, cell)
    if not J.isAuthority() or cell == nil then return 0 end
    local fixed = 0
    for _, area in ipairs(BaseAreas.areasOf(baseId)) do
        if J.isLegacyRoomKey(area.roomId) then
            local z = math.floor(tonumber(area.z) or 0)
            local keys, order, fits, all = {}, {}, {}, true
            for x = area.x1, area.x2 do
                for y = area.y1, area.y2 do
                    local _, sq = J.call(cell, "getGridSquare", x, y, z)
                    if sq == nil then all = false end
                    if sq ~= nil and J.roomLegacyKey(sq) == area.roomId then
                        local key = J.roomKey(sq)
                        if key ~= nil and not J.isLegacyRoomKey(key) and keys[key] == nil then
                            keys[key] = true
                            order[#order + 1] = key
                            local _, def = J.call(sq, "getRoomDef")
                            local x1, y1, x2, y2 = BaseAreas.roomBounds(def)
                            if x1 ~= nil and x1 <= area.x1 and y1 <= area.y1 and x2 >= area.x2 and y2 >= area.y2 then fits[#fits + 1] = key end
                        end
                    end
                end
            end
            local exact = #fits == 1 and fits[1] or (#fits == 0 and #order == 1 and all and order[1]) or nil
            if exact then
                J.log(string.format("base %s: room area %s (%s) now keyed by its exact room id %s (was %s, shared by %d room(s) here)",
                    tostring(baseId), tostring(area.id), tostring(area.roomName), exact, area.roomId, #order))
                area.roomId = exact
                fixed = fixed + 1
                areaChanged(area, "rekeyed")   -- the neighbour's tiles it took in are no longer its own
            end
        end
    end
    if fixed > 0 then BaseAreas.transmit() end
    return fixed
end

-- The base's area for a room (BaseManager.roomAt: id, legacy, outline, z, at = the clicked tile), or nil. An area still
-- under the old lossy id only counts when its outline lies inside this room's (0.3 saved one rect of an L) and holds the
-- tile clicked: a neighbour sharing that id (a bathroom inside an L-shaped hall's outline) isn't this room.
function BaseAreas.roomArea(baseId, room)
    if type(room) ~= "table" then return nil end
    for _, a in ipairs(BaseAreas.areasOf(baseId)) do
        if a.roomId ~= nil and a.roomId == room.id then return a end
    end
    for _, a in ipairs(BaseAreas.areasOf(baseId)) do
        if J.isLegacyRoomKey(a.roomId) and a.roomId == room.legacy and a.x1 >= room.x1 and a.y1 >= room.y1 and a.x2 <= room.x2
                and a.y2 <= room.y2 and math.floor(tonumber(a.z) or 0) == math.floor(tonumber(room.z) or 0)
                and (type(room.at) ~= "table" or (room.at.x >= a.x1 and room.at.x <= a.x2 and room.at.y >= a.y1 and room.at.y <= a.y2)) then
            return a
        end
    end
    return nil
end

-- The floors a whole-building area covers when the map can't say (no building at its tiles, or no map index): from one
-- basement up to the fifth floor (docs/tuning.md, "Floors a quarters building counts").
BaseAreas.fallbackFloors = { -1, 0, 1, 2, 3, 4 }
BaseAreas.floorCache = {}   -- "x1,y1,x2,y2" -> { min, max } read from the map's BuildingDef (a building's levels don't change)
BaseAreas.minTopFloor = 2   -- a building counts at least up to here (floors a player builds on a one-storey house)

-- The lowest and highest floor of the buildings under a rectangle, from the map index's BuildingDefs (it answers for
-- unloaded places too): the footprint's centre and corners are each asked, and the range takes in every building found
-- there, and always floors 0 to BaseAreas.minTopFloor (what a building counted before the map was asked, and what a player
-- can build above a one-storey house). nil when the game names no building at any of them.
function BaseAreas.buildingLevels(area)
    local key = area.x1 .. "," .. area.y1 .. "," .. area.x2 .. "," .. area.y2
    local hit = BaseAreas.floorCache[key]
    if hit == false then return nil end   -- (a quarters area dragged out where the map has no building: asked once)
    if hit ~= nil then return hit[1], hit[2] end
    if type(getWorld) ~= "function" then return nil end
    local okWorld, world = pcall(getWorld)
    local _, grid = J.call(okWorld and world or nil, "getMetaGrid")
    if grid == nil then return nil end
    local cx, cy = math.floor((area.x1 + area.x2) / 2), math.floor((area.y1 + area.y2) / 2)
    local min, max
    for _, at in ipairs({ { cx, cy }, { area.x1, area.y1 }, { area.x2, area.y1 }, { area.x1, area.y2 }, { area.x2, area.y2 } }) do
        local ok, def = J.call(grid, "getBuildingAt", at[1], at[2], 0)
        if ok and def ~= nil then
            local _, lo = J.call(def, "getMinLevel")
            local _, hi = J.call(def, "getMaxLevel")
            if tonumber(lo) ~= nil and tonumber(hi) ~= nil then
                min = math.min(min or 0, math.floor(lo))
                max = math.max(max or BaseAreas.minTopFloor, math.floor(hi))
            end
        end
    end
    if min == nil then
        if area.drawn == true then BaseAreas.floorCache[key] = false end
        return nil
    end
    min = math.min(min, 0)
    BaseAreas.floorCache[key] = { min, max }
    return min, max
end

-- The floors an area covers (a room: its own; a building: the buildings' own levels, basements and upper floors, never
-- fewer than ground to second floor, else BaseAreas.fallbackFloors).
function BaseAreas.floorsOf(area)
    if area.roomId ~= nil then return { math.floor(tonumber(area.z) or 0) } end
    local min, max = BaseAreas.buildingLevels(area)
    if min == nil then return BaseAreas.fallbackFloors end
    local out = {}
    for z = min, max do out[#out + 1] = z end
    return out
end

-- A room area whose saved key matches no tile of its outline (a map update or a save from another version changed the
-- game's room keys): read the key off the outline's tiles on its floor and keep it, so every reader of the area (the bed
-- count, bed assignment, rest spots) agrees on its room. Only when one key covers more than half of the tiles that are in
-- any room (an L-shaped room's outline takes in a neighbour's tiles, but never most of them), and no other area of the base
-- is already that room. Returns the new key, or nil (nothing changed).
function BaseAreas.rekeyRoom(baseId, area, cell)
    if type(area) ~= "table" or area.roomId == nil or cell == nil or not J.isAuthority() then return nil end
    local z = math.floor(tonumber(area.z) or 0)
    local counts, order, total = {}, {}, 0
    for x = area.x1, area.x2 do
        for y = area.y1, area.y2 do
            local _, sq = J.call(cell, "getGridSquare", x, y, z)
            local key = sq ~= nil and J.roomKey(sq) or nil
            if key ~= nil and not J.isLegacyRoomKey(key) then
                if counts[key] == nil then counts[key] = 0 order[#order + 1] = key end
                counts[key] = counts[key] + 1
                total = total + 1
            end
        end
    end
    local best
    for _, key in ipairs(order) do
        if counts[key] * 2 > total then best = key end
    end
    if best == nil then return nil end
    for _, a in ipairs(BaseAreas.areasOf(baseId)) do
        if a ~= area and a.roomId == best and math.floor(tonumber(a.z) or 0) == z then return nil end
    end
    J.log(string.format("base %s: room area %s (%s) re-keyed to room %s on floor %d (it was %s, which no tile of its outline has: %d of %d tiles in a room are this one)",
        tostring(baseId), tostring(area.id), tostring(area.roomName), best, z, tostring(area.roomId), counts[best], total))
    area.roomId = best
    BaseAreas.transmit()
    return best
end

-- A quarters area's name as shown: the room's name ("bedroom"), "Quarters area N" for one dragged out, else "Quarters N".
function BaseAreas.quartersName(area)
    if area.label and area.label ~= "" then return area.label end
    local n = 0
    for _, a in ipairs(BaseAreas.areasOf(area.baseId)) do
        if a.role == "quarters" then n = n + 1 end
        if a == area then break end
    end
    if area.roomId ~= nil then
        return J.t("IGUI_ALJ_Bases_RoomName", area.roomName or J.t("IGUI_ALJ_Bases_Room"), n, math.floor(tonumber(area.z) or 0) + 1)
    end
    return J.t(area.drawn == true and "IGUI_ALJ_Bases_DrawnN" or "IGUI_ALJ_Bases_QuartersN", n)
end

function BaseAreas.quartersOf(baseId)
    local out = {}
    for _, a in ipairs(BaseAreas.areasOf(baseId)) do if a.role == "quarters" then out[#out + 1] = a end end
    return out
end

-- The marked building exactly matching a rectangle, if any.
function BaseAreas.areaMatching(x1, y1, x2, y2)
    for _, area in ipairs(BaseAreas.list()) do
        if area.x1 == x1 and area.y1 == y1 and area.x2 == x2 and area.y2 == y2 then return area end
    end
    return nil
end

-- Ownership ------------------------------------------------------------------

-- The vanilla faction name of a player object (nil in single player or with none).
function BaseAreas.factionName(player)
    if player == nil or Faction == nil or type(Faction.getPlayerFaction) ~= "function" then return nil end
    local ok, faction = pcall(Faction.getPlayerFaction, player)
    if not ok or faction == nil then return nil end
    local _, name = J.call(faction, "getName")
    return type(name) == "string" and name ~= "" and name or nil
end

function BaseAreas.ownerLabel(base)
    if base.ownerKind == "faction" then return J.t("IGUI_ALJ_Bases_OwnerFaction", tostring(base.owner)) end
    return tostring(base.owner)
end

-- May this player (key, faction name) change this base? Creators always may.
function BaseAreas.canManage(base, key, factionName, admin)
    if type(base) ~= "table" then return false end
    if admin == true or not J.isMultiplayer() then return true end
    if key ~= nil and (base.createdBy == key or (base.ownerKind == "player" and base.owner == key)) then return true end
    return base.ownerKind == "faction" and factionName ~= nil and base.owner == factionName
end

-- Bases this player manages, sorted by name.
function BaseAreas.basesFor(key, factionName, admin)
    local out = {}
    for _, base in pairs(BaseAreas.data().bases) do
        if BaseAreas.canManage(base, key, factionName, admin) then out[#out + 1] = base end
    end
    table.sort(out, function(a, b) return a.name < b.name or (a.name == b.name and a.id < b.id) end)
    return out
end

local function ownedBy(ownerKind, owner)
    local n = 0
    for _, base in pairs(BaseAreas.data().bases) do
        if base.ownerKind == ownerKind and base.owner == owner then n = n + 1 end
    end
    return n
end

-- Edits (authority only) -----------------------------------------------------

local function normalize(args)
    local x1, y1 = math.floor(tonumber(args.x1) or 0), math.floor(tonumber(args.y1) or 0)
    local x2, y2 = math.floor(tonumber(args.x2) or 0), math.floor(tonumber(args.y2) or 0)
    if x1 > x2 then x1, x2 = x2, x1 end
    if y1 > y2 then y1, y2 = y2, y1 end
    return x1, y1, x2, y2
end

local function limit(name, default) return tonumber(J.opt(name, default)) or default end

-- Quarters rooms a base may have (sandbox Base_MaxQuartersRooms, 1 to 50), admins included.
function BaseAreas.roomLimit()
    return math.max(1, math.min(50, math.floor(limit("Base_MaxQuartersRooms", BaseAreas.maxRooms))))
end

-- The people living at a base, from the base data every machine holds: base.headcount (Residents keeps it, those away
-- on missions included), else its crew at home (base.crew), else 0. A new base (nil) or one without a crew's site
-- (base.siteId) has nobody.
function BaseAreas.residentsOf(base)
    if type(base) ~= "table" or base.siteId == nil then return 0 end
    local n = tonumber(base.headcount)
    if n == nil and type(base.crew) == "table" then
        n = 0
        for _ in pairs(base.crew) do n = n + 1 end
    end
    return math.max(0, math.floor(n or 0))
end

-- The longest side a player may draw an area at this base (nil: a new base): Base_MaxSide plus Base_SidePerResident a
-- resident, never past BaseAreas.maxSide (admins: that). Read only when an area is drawn: one marked when more lived
-- there stays.
function BaseAreas.sideLimit(base, admin)
    if admin then return BaseAreas.maxSide end
    local per = math.max(0, math.min(100, limit("Base_SidePerResident", 20)))
    local side = math.floor(limit("Base_MaxSide", 80) + per * BaseAreas.residentsOf(base))
    return math.max(1, math.min(BaseAreas.maxSide, side))
end

-- Areas (not counting quarters rooms) a player's base may have: Base_MaxAreas, and one more every Base_ResidentsPerArea
-- residents (0: none). nil for admins (no limit). Checked only when one is added.
function BaseAreas.areaLimit(base, admin)
    if admin then return nil end
    local every = math.floor(math.max(0, math.min(30, limit("Base_ResidentsPerArea", 3))))
    local extra = every > 0 and math.floor(BaseAreas.residentsOf(base) / every) or 0
    return math.floor(limit("Base_MaxAreas", 6)) + extra
end

-- A quarters area dragged out (BaseAreas.drawn): at most this many tiles a side, at least 2 x 2, overlapping the base's
-- grounds (a base with no grounds: any of its areas), counted with the rooms (BaseAreas.roomLimit). Why it can't go on
-- rectangle r at this base (a reason code: BaseAreas.explain), or nil. Shared: the placing bar shows it before the server's
-- check, which adds its own (another base's areas, Base_MaxSide).
BaseAreas.drawnMaxSide = 30
function BaseAreas.drawnProblem(base, r)
    if type(base) ~= "table" or type(r) ~= "table" then return "no_base" end
    local side = BaseAreas.drawnMaxSide
    if r.x2 - r.x1 + 1 > side or r.y2 - r.y1 + 1 > side then return "drawn_too_large" end
    if r.x2 - r.x1 < 1 or r.y2 - r.y1 < 1 then return "zone_too_small" end
    local rooms, grounds, touches, touchesAny = 0, false, false, false
    for _, a in ipairs(BaseAreas.areasOf(base.id)) do
        if a.roomId ~= nil or a.drawn == true then rooms = rooms + 1 end
        local meets = r.x1 <= a.x2 and r.x2 >= a.x1 and r.y1 <= a.y2 and r.y2 >= a.y1
        if a.role == "grounds" then
            grounds = true
            if meets then touches = true end
        elseif meets and a.drawn ~= true then touchesAny = true end
    end
    if rooms >= BaseAreas.roomLimit() then return "too_many_rooms" end
    if not touches and (grounds or not touchesAny) then return "outside_grounds" end
    return nil
end

local function checkRect(x1, y1, x2, y2, baseId, admin)
    local side = BaseAreas.sideLimit(baseId ~= nil and BaseAreas.base(baseId) or nil, admin)
    if x2 - x1 + 1 > side or y2 - y1 + 1 > side then return "too_large" end
    for _, other in ipairs(BaseAreas.list()) do
        if other.baseId ~= baseId and x1 <= other.x2 and x2 >= other.x1 and y1 <= other.y2 and y2 >= other.y1 then
            return "overlaps " .. tostring((BaseAreas.base(other.baseId) or other).name)
        end
    end
    return nil
end

local function pushArea(data, base, x1, y1, x2, y2, role, createdBy)
    data.seq = data.seq + 1
    role = BaseAreas.legacyRoles[role] or role
    local area = { id = "area:" .. tostring(data.seq), baseId = base.id, role = BaseAreas.roles[role] and role or "grounds",
        name = base.name, x1 = x1, y1 = y1, x2 = x2, y2 = y2, createdBy = tostring(createdBy or "?") }
    data.areas[#data.areas + 1] = area
    return area
end

-- A new base with its first area. who = { key, faction, admin }.
-- Returns base, area or nil, reason.
function BaseAreas.createBase(args, who)
    if type(args) ~= "table" then return nil, "invalid" end
    who = type(who) == "table" and who or {}
    local x1, y1, x2, y2 = normalize(args)
    local reason = checkRect(x1, y1, x2, y2, nil, who.admin)
    if reason then return nil, reason end
    local ownerKind, owner = who.faction and "faction" or "player", who.faction or who.key or "?"
    if not who.admin and ownedBy(ownerKind, owner) >= limit("Base_MaxBases", 2) then return nil, "too_many_bases" end
    local data = BaseAreas.data()
    local base = newBase(data, args.name, ownerKind, owner, who.key or "?")
    local area = pushArea(data, base, x1, y1, x2, y2, args.role or "grounds", who.key)
    areaChanged(area, "added")
    BaseAreas.transmit()
    J.log(string.format("base %s '%s' made by %s for %s: %s %d,%d-%d,%d", base.id, base.name, tostring(who.key),
        BaseAreas.ownerLabel(base), area.role, x1, y1, x2, y2))
    return base, area
end

-- Another area for a base.
function BaseAreas.addArea(baseId, args, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil or type(args) ~= "table" then return nil, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    local room = args.roomId ~= nil
    local drawn = not room and args.drawn == true
    local areas, rooms = 0, 0
    for _, a in ipairs(BaseAreas.areasOf(baseId)) do if a.roomId ~= nil or a.drawn == true then rooms = rooms + 1 else areas = areas + 1 end end
    if room and rooms >= BaseAreas.roomLimit() then return nil, "too_many_rooms" end
    local most = BaseAreas.areaLimit(base, who.admin)
    if not room and not drawn and most ~= nil and areas >= most then return nil, "too_many_areas" end
    local x1, y1, x2, y2 = normalize(args)
    if drawn then
        local why = BaseAreas.drawnProblem(base, { x1 = x1, y1 = y1, x2 = x2, y2 = y2 })
        if why ~= nil then return nil, why end
    end
    local reason = checkRect(x1, y1, x2, y2, baseId, who.admin)
    if reason then return nil, reason end
    local role = BaseAreas.legacyRoles[args.role] or args.role
    if role == "grounds" or role == nil then
        for _, a in ipairs(BaseAreas.areasOf(baseId)) do
            if a.role == "grounds" and x1 >= a.x1 and x2 <= a.x2 and y1 >= a.y1 and y2 <= a.y2 then
                return nil, "inside_grounds"
            end
        end
    end
    local area = pushArea(BaseAreas.data(), base, x1, y1, x2, y2, (room or drawn) and "quarters" or args.role, who.key)
    if drawn then area.drawn = true end
    if room then
        area.roomId, area.z, area.roomEdge = tostring(args.roomId), math.floor(tonumber(args.z) or 0), 1   -- (outline already inclusive)
        area.roomName = type(args.roomName) == "string" and string.sub(args.roomName, 1, 32) or nil
    end
    areaChanged(area, "added")
    BaseAreas.transmit()
    J.log(string.format("base %s: %s area %s %d,%d-%d,%d by %s", base.id, area.role, area.id, x1, y1, x2, y2, tostring(who.key)))
    return area
end

-- Legacy (admin menu, tests): a new base with one main area.
function BaseAreas.add(args, createdBy)
    local base, area = BaseAreas.createBase(args, { key = createdBy, admin = true })
    if base == nil then return nil, area end
    return area
end

local function removeBaseRecord(data, baseId)
    for index = #data.areas, 1, -1 do
        if data.areas[index].baseId == baseId then table.remove(data.areas, index) end
    end
    data.bases[baseId] = nil
end

-- Remove an area (by area id), or a whole base (by base id). The last area takes
-- its base with it. who is optional (nil = trusted caller).
function BaseAreas.remove(id, who)
    local data = BaseAreas.data()
    who = type(who) == "table" and who or { admin = true, key = who }
    if data.bases[id] ~= nil then
        local base = data.bases[id]
        if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
        if base.siteId ~= nil then return false, "has_residents" end
        removeBaseRecord(data, id)
        BaseAreas.transmit()
        J.log(string.format("base %s '%s' removed by %s", id, base.name, tostring(who.key)))
        return true
    end
    for index, area in ipairs(data.areas) do
        if area.id == id then
            local base = data.bases[area.baseId]
            if base and not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
            if base and base.siteId ~= nil and #BaseAreas.areasOf(base.id) == 1 then return false, "has_residents" end
            table.remove(data.areas, index)
            if base and #BaseAreas.areasOf(base.id) == 0 then data.bases[base.id] = nil end
            areaChanged(area, "removed")
            BaseAreas.transmit()
            J.log(string.format("base area %s '%s' removed by %s", area.id, area.name, tostring(who.key)))
            return true
        end
    end
    return false, "not_found"
end

function BaseAreas.setRole(areaId, role, who)
    role = BaseAreas.legacyRoles[role] or role
    if not BaseAreas.roles[role] then return false, "invalid" end
    for _, area in ipairs(BaseAreas.list()) do
        if area.id == areaId then
            local base = BaseAreas.base(area.baseId)
            if not BaseAreas.canManage(base, who and who.key, who and who.faction, who and who.admin) then return false, "not_yours" end
            if area.drawn == true and role ~= "quarters" then return false, "invalid" end   -- (a dragged-out area is quarters only)
            local oldRole = area.role
            area.role = role
            areaChanged(area, "role", oldRole)
            BaseAreas.transmit()
            return true
        end
    end
    return false, "not_found"
end

-- A guard post on a tile inside the base.
function BaseAreas.addPost(baseId, x, y, z, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    x, y, z = math.floor(tonumber(x) or -1), math.floor(tonumber(y) or -1), math.floor(tonumber(z) or 0)
    if base == nil then return nil, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    local here = BaseAreas.baseAt(x, y, 0)
    if here ~= base then return nil, "outside_base" end
    for _, post in ipairs(base.posts) do
        if post.x == x and post.y == y and (post.z or 0) == z then return nil, "already_a_post" end
    end
    if not who.admin and #base.posts >= limit("Base_MaxPosts", 8) then return nil, "too_many_posts" end
    local post = { x = x, y = y, z = z }
    base.posts[#base.posts + 1] = post
    BaseAreas.transmit()
    J.emit("basePostsChanged", { baseId = base.id })
    return post
end

-- Remove the post on (or nearest within 2 tiles of) a tile.
-- The post nearest (x, y) on floor z (within 2 tiles), as index, or nil.
function BaseAreas.postNear(base, x, y, z)
    local best, bestD
    z = math.floor(tonumber(z) or 0)
    for index, post in ipairs(base.posts or {}) do
        local d = math.abs(post.x - (tonumber(x) or 0)) + math.abs(post.y - (tonumber(y) or 0))
        if (post.z or 0) == z and d <= 2 and (bestD == nil or d < bestD) then best, bestD = index, d end
    end
    return best
end

-- A guard post's label: "Guard post 2 (Gate), floor 2".
-- As keys (J.keyed) for text the server sends a player; postLabel is it in this machine's language.
function BaseAreas.postLabelKeyed(post, index)
    local named = type(post) == "table" and post.name and post.name ~= ""
    local label = { named and J.keyed("IGUI_ALJ_Bases_PostNamed", tostring(index), tostring(post.name)) or J.keyed("IGUI_ALJ_Bases_Post", tostring(index)) }
    if type(post) == "table" and (tonumber(post.z) or 0) > 0 then label[2] = J.keyed("IGUI_ALJ_Bases_PostFloor", tostring(math.floor(post.z) + 1)) end
    return label
end
function BaseAreas.postLabel(post, index) return J.shown(BaseAreas.postLabelKeyed(post, index)) end

function BaseAreas.namePost(baseId, x, y, z, name, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil then return false, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
    local index = BaseAreas.postNear(base, x, y, z)
    if index == nil then return false, "no_post" end
    local text = string.sub(tostring(name or ""), 1, 24)
    base.posts[index].name = text ~= "" and text or nil
    BaseAreas.transmit()
    return true
end

function BaseAreas.removePost(baseId, x, y, who, z)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil then return false, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
    local best = BaseAreas.postNear(base, x, y, z)
    if best == nil then return false, "no_post" end
    table.remove(base.posts, best)
    BaseAreas.transmit()
    J.emit("basePostsChanged", { baseId = base.id })
    return true
end

-- ---------------------------------------------------------------- work zones
-- A base's work zones (docs/jobs-plan.md J5a): base.zones = { { id, kind, x1, y1, x2, y2, z } }, rectangles where a job
-- works, kept apart from its areas (the base's footprint, which patrols, the overlays, the area cap and keep-out read):
-- a woodlot is where the woodcutter fells trees. A zone may lie outside the grounds, within `reach` tiles of the base's
-- areas, and not over another base's.
BaseAreas.zoneKinds = { woodlot = { maxSide = 40, max = 4, reach = 60 } }

function BaseAreas.zonesOf(base, kind)
    local out = {}
    for _, z in ipairs(type(base) == "table" and type(base.zones) == "table" and base.zones or {}) do
        if kind == nil or z.kind == kind then out[#out + 1] = z end
    end
    return out
end

-- The zone on this tile (kind nil: any kind), or nil.
function BaseAreas.zoneAt(base, x, y, kind)
    x, y = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0)
    for _, z in ipairs(BaseAreas.zonesOf(base, kind)) do
        if x >= z.x1 and x <= z.x2 and y >= z.y1 and y <= z.y2 then return z end
    end
    return nil
end

-- Why a zone of this kind can't go on rectangle r at this base (a reason code: BaseAreas.explain), or nil. Shared: the
-- placing bar shows it before the server's check.
function BaseAreas.zoneProblem(base, kind, r)
    local def = BaseAreas.zoneKinds[kind]
    if def == nil then return "unknown_kind" end
    if type(base) ~= "table" or type(r) ~= "table" then return "no_base" end
    if r.x2 - r.x1 + 1 > def.maxSide or r.y2 - r.y1 + 1 > def.maxSide then return "zone_too_large" end
    if r.x2 - r.x1 < 1 or r.y2 - r.y1 < 1 then return "zone_too_small" end
    if #BaseAreas.zonesOf(base, kind) >= def.max then return "too_many_zones" end
    local near = false
    for _, a in ipairs(BaseAreas.areasOf(base.id)) do
        if r.x2 >= a.x1 - def.reach and r.x1 <= a.x2 + def.reach and r.y2 >= a.y1 - def.reach and r.y1 <= a.y2 + def.reach then near = true end
    end
    if not near then return "too_far" end
    for _, other in ipairs(BaseAreas.list()) do
        if other.baseId ~= base.id and r.x1 <= other.x2 and r.x2 >= other.x1 and r.y1 <= other.y2 and r.y2 >= other.y1 then
            return "overlaps " .. tostring((BaseAreas.base(other.baseId) or other).name)
        end
    end
    return nil
end

-- Mark a zone. args: { kind, x1, y1, x2, y2, z }. Returns the zone, or nil and why.
function BaseAreas.addZone(baseId, args, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil then return nil, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    local x1, y1, x2, y2 = normalize(args)
    local r = { x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
    local why = BaseAreas.zoneProblem(base, args.kind, r)
    if why ~= nil then return nil, why end
    local data = BaseAreas.data()
    data.seq = data.seq + 1
    base.zones = type(base.zones) == "table" and base.zones or {}
    local zone = { id = "zone" .. data.seq, kind = args.kind, x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = math.floor(tonumber(args.z) or 0) }
    base.zones[#base.zones + 1] = zone
    BaseAreas.transmit()
    J.emit("baseZonesChanged", { baseId = base.id, zone = zone })
    J.log(string.format("base %s: %s %s marked (%d x %d) by %s", base.id, tostring(zone.kind), zone.id, x2 - x1 + 1, y2 - y1 + 1, tostring(who.key)))
    return zone
end

-- Remove a zone. Returns true, or false and why.
function BaseAreas.removeZone(baseId, zoneId, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil then return false, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
    for i, z in ipairs(type(base.zones) == "table" and base.zones or {}) do
        if z.id == zoneId then
            table.remove(base.zones, i)
            if #base.zones == 0 then base.zones = nil end
            BaseAreas.transmit()
            J.emit("baseZonesChanged", { baseId = base.id })
            return true
        end
    end
    return false, "no_zone"
end

-- Where residents put the bodies they clear out: a tile in or near the base (within
-- 30 tiles of its areas). nil x clears it.
function BaseAreas.setDump(baseId, x, y, z, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil then return false, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
    if x == nil then base.dump = nil BaseAreas.transmit() return true end
    x, y = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0)
    local near = false
    for _, a in ipairs(BaseAreas.areasOf(baseId)) do
        if x >= a.x1 - 30 and x <= a.x2 + 30 and y >= a.y1 - 30 and y <= a.y2 + 30 then near = true end
    end
    if not near then return false, "too_far" end
    base.dump = { x = x, y = y, z = math.floor(tonumber(z) or 0) }
    BaseAreas.transmit()
    return true
end

-- Is there a container on this tile? true / false, or nil when we can't tell (the
-- square isn't loaded here), so the caller doesn't refuse on a guess.
function BaseAreas.containerAt(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local okCell, cell = pcall(getCell)
    if not okCell then return nil end
    local _, square = J.call(cell, "getGridSquare", x, y, z or 0)
    if square == nil or square.getObjects == nil then return nil end
    local okList, objects = J.call(square, "getObjects")
    local _, n = J.call(objects, "size")
    if not okList or tonumber(n) == nil then return nil end
    for i = 0, n - 1 do
        local _, object = J.call(objects, "get", i)
        local _, count = J.call(object, "getContainerCount")
        if (tonumber(count) or 0) > 0 then return true end
    end
    return false
end

-- Is there a compost bin (a vanilla composter: IsoCompost, its container "composter") on the tile? nil when the square
-- isn't loaded here (the server checks again).
function BaseAreas.composterAt(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local okCell, cell = pcall(getCell)
    if not okCell then return nil end
    local _, square = J.call(cell, "getGridSquare", x, y, z or 0)
    if square == nil or square.getObjects == nil then return nil end
    local okList, objects = J.call(square, "getObjects")
    local _, n = J.call(objects, "size")
    if not okList or tonumber(n) == nil then return nil end
    for i = 0, n - 1 do
        local _, object = J.call(objects, "get", i)
        if J.isa(object, "IsoCompost") then return true end
        local _, container = J.call(object, "getContainer")
        local _, t = J.call(container, "getType")
        if t == "composter" then return true end
    end
    return false
end

-- Stores: containers (by square) inside the base, each with the kinds of goods it holds (StoreKinds.lua).
-- The crew is armed from Weapons, takes rounds from Ammo first, eats from Food (when they need food), heals
-- from Medical and works from Materials; Tools is storage. What they bring home goes to its kind's store.

-- The store tiles of a base holding kind (nil: every store tile): { { x, y, z, kinds } }. A base without the
-- new data (a client that hasn't had it yet) is read from the old mirrors.
function BaseAreas.storesOf(base, kind)
    local out = {}
    if type(base) ~= "table" then return out end
    if type(base.stores) == "table" then
        for _, st in ipairs(base.stores) do
            if type(st) == "table" and type(st.kinds) == "table" and (kind == nil or st.kinds[kind] == true) then
                out[#out + 1] = { x = st.x, y = st.y, z = st.z or 0, kinds = st.kinds }
            end
        end
        return out
    end
    local byTile = {}
    local function add(s, kinds)
        local key = tostring(s.x) .. "," .. tostring(s.y) .. "," .. tostring(s.z or 0)
        local st = byTile[key]
        if st == nil then st = { x = s.x, y = s.y, z = s.z or 0, kinds = {} } byTile[key] = st out[#out + 1] = st end
        for _, k in ipairs(kinds) do st.kinds[k] = true end
    end
    for _, s in ipairs(type(base.weaponStores) == "table" and base.weaponStores or {}) do add(s, { "weapons", "ammo" }) end
    if type(base.materialStore) == "table" then add(base.materialStore, { "materials" }) end
    if kind == nil then return out end
    local only = {}
    for _, st in ipairs(out) do if st.kinds[kind] then only[#only + 1] = st end end
    return only
end

-- "Use every container in Quarters" (base.quartersStores, off by default): every container in the base's quarters
-- (never the Main building or the grounds) is a store for these kinds too, after the marked ones (Residents' Manage.lua
-- and Stores.lua read it).
BaseAreas.quartersKinds = { weapons = true, ammo = true, clothing = true }

-- Does this base use its quarters' containers for kind (nil: for any kind)?
function BaseAreas.usesQuarters(base, kind)
    return type(base) == "table" and base.quartersStores == true and (kind == nil or BaseAreas.quartersKinds[kind] == true)
end

-- Turn the switch on or off. Returns true, or false and why.
function BaseAreas.setQuartersStores(baseId, on, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil then return false, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
    base.quartersStores = on == true or nil
    BaseAreas.transmit()
    J.log(string.format("base %s: every container in Quarters %s by %s", base.id, on == true and "on" or "off", tostring(who.key)))
    return true
end

-- The store on a tile: entry, index (in base.stores), or nil.
function BaseAreas.storeAt(base, x, y, z)
    x, y, z = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0), math.floor(tonumber(z) or 0)
    local list = type(base) == "table" and type(base.stores) == "table" and base.stores or BaseAreas.storesOf(base)
    for index, st in ipairs(list) do
        if st.x == x and st.y == y and (st.z or 0) == z then return st, index end
    end
    return nil
end

-- The old field, kept for what still reads it: materialStore (the first materials tile). weaponStores is no longer
-- written (0.8.2: with no limit per kind it could repeat 64 tiles in the record every player is sent); count weapons
-- stores with storesOf(base, "weapons").
function BaseAreas.syncLegacy(base)
    local materials = nil
    for _, st in ipairs(type(base.stores) == "table" and base.stores or {}) do
        local kinds = type(st.kinds) == "table" and st.kinds or {}
        if kinds.materials and materials == nil then materials = { x = st.x, y = st.y, z = st.z or 0 } end
    end
    base.weaponStores = nil
    base.materialStore = materials
end

-- The base's materials stores ({ x, y, z, kinds }), nearest (x, y, z) first when given (a floor apart counts as 10 tiles),
-- else in the order they were marked. Every reader of materials (jobs, the woodcutter's pile, builders) takes from and
-- puts into all of them. A base whose data has only the old single tile (base.materialStore) reads that.
function BaseAreas.materialStores(base, x, y, z)
    local list = BaseAreas.storesOf(base, "materials")
    if #list == 0 and type(base) == "table" and type(base.materialStore) == "table" and tonumber(base.materialStore.x) then
        local ms = base.materialStore
        list = { { x = ms.x, y = ms.y, z = ms.z or 0, kinds = { materials = true } } }
    end
    if tonumber(x) ~= nil and tonumber(y) ~= nil and #list > 1 then
        local zz = tonumber(z) or 0
        for i, st in ipairs(list) do
            st.order, st.d = i, math.abs(st.x - x) + math.abs(st.y - y) + 10 * math.abs((st.z or 0) - zz)
        end
        table.sort(list, function(a, b) return a.d < b.d or (a.d == b.d and a.order < b.order) end)   -- (ties by index: Kahlua's sort)
    end
    return list
end

-- Would turning kind on for this store entry (nil: none yet) put it beside another kind where one of them holds a container
-- alone (StoreKinds.alone: the drop box, the compost bin)? "alone_kind", or nil.
function BaseAreas.storeClash(entry, kind)
    if type(entry) ~= "table" or type(entry.kinds) ~= "table" then return nil end
    for k, on in pairs(entry.kinds) do
        if on and k ~= kind and (K.alone[k] or K.alone[kind]) then return "alone_kind" end
    end
    return nil
end

-- Turn one kind on or off for the container on a tile ("all" with on = false: it's no longer a store).
-- Up to K.limit(kind) of a kind (no limit by default; the drop box, compost bin and stall one each) and K.maxTiles store
-- containers in all. Since 0.8.2 a new materials store is one more, not a replacement. Returns true, or false and why.
function BaseAreas.setStore(baseId, x, y, z, kind, on, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil then return false, "no_base" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
    if not (kind == "all" and on == false) and not K.known[kind] then return false, "unknown_kind" end
    x, y, z = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0), math.floor(tonumber(z) or 0)
    if type(base.stores) ~= "table" or base.storesV == nil then migrateStores(base) BaseAreas.migrated = nil end
    for _, st in ipairs(base.stores) do if type(st.kinds) ~= "table" then st.kinds = {} end end
    local entry, index = BaseAreas.storeAt(base, x, y, z)
    if on == false then
        if entry == nil then return true end
        if kind == "all" then entry.kinds = {} else entry.kinds[kind] = nil end
        if J.isEmpty(entry.kinds) then table.remove(base.stores, index) end
        BaseAreas.syncLegacy(base)
        BaseAreas.transmit()
        return true
    end
    if entry and entry.kinds[kind] then return true end
    local clash = BaseAreas.storeClash(entry, kind)
    if clash then return false, clash end
    local inside = BaseAreas.baseAt(x, y, 0)
    if inside == nil or inside.id ~= base.id then return false, "outside_base" end
    if BaseAreas.containerAt(x, y, z) == false then return false, "no_container" end
    if kind == "compost" and BaseAreas.composterAt(x, y, z) == false then return false, "not_composter" end
    local most = K.limit(kind)
    if most ~= nil and #BaseAreas.storesOf(base, kind) >= most then return false, "too_many_kind:" .. kind end
    if entry == nil and #base.stores >= K.maxTiles then return false, "too_many_stores" end
    if entry == nil then
        entry = { x = x, y = y, z = z, kinds = {} }
        base.stores[#base.stores + 1] = entry
    end
    entry.kinds[kind] = true
    BaseAreas.syncLegacy(base)
    BaseAreas.transmit()
    return true
end

-- (old calls) A weapons store / the materials store; on = false clears it.
function BaseAreas.setWeaponStore(baseId, x, y, z, on, who)
    return BaseAreas.setStore(baseId, x, y, z, "weapons", on, who)
end

function BaseAreas.setMaterialStore(baseId, x, y, z, on, who)
    local base = BaseAreas.base(baseId)
    local ms = on == false and base and BaseAreas.storesOf(base, "materials")[1] or nil
    if ms then x, y, z = ms.x, ms.y, ms.z end
    return BaseAreas.setStore(baseId, x, y, z, "materials", on, who)
end

-- Hand a player's base to their faction (the creator can still manage it).
function BaseAreas.giveToFaction(baseId, who)
    who = type(who) == "table" and who or {}
    local base = BaseAreas.base(baseId)
    if base == nil then return false, "no_base" end
    if who.faction == nil then return false, "no_faction" end
    if not BaseAreas.canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
    base.ownerKind, base.owner = "faction", who.faction
    BaseAreas.transmit()
    return true
end

function BaseAreas.rename(baseId, name, who)
    local base = BaseAreas.base(baseId)
    if base == nil then return false, "no_base" end
    if not BaseAreas.canManage(base, who and who.key, who and who.faction, who and who.admin) then return false, "not_yours" end
    base.name = string.sub(tostring(name or base.name), 1, 48)
    for _, area in ipairs(BaseAreas.areasOf(baseId)) do area.name = base.name end
    BaseAreas.transmit()
    return true
end

function BaseAreas.transmit()
    if ModData ~= nil and type(isServer) == "function" and isServer() then
        ModData.transmit(BaseAreas.KEY)
    end
end

BaseAreas.isAdmin = J.isAdminPlayer

-- Who is asking, for the edit functions (server side: the faction comes from the game).
function BaseAreas.who(player)
    return { key = J.playerKey(player) or J.username(player) or "local", faction = BaseAreas.factionName(player),
        admin = J.isAdminPlayer(player) == true }
end

local reasons = {
    too_large = "IGUI_ALJ_Bases_ReasonTooLarge",
    too_many_bases = "IGUI_ALJ_Bases_ReasonTooManyBases",
    too_many_areas = "IGUI_ALJ_Bases_ReasonTooManyAreas",
    too_many_rooms = "IGUI_ALJ_Bases_ReasonTooManyRooms",
    too_many_posts = "IGUI_ALJ_Bases_ReasonTooManyPosts",
    not_yours = "IGUI_ALJ_Bases_ReasonNotYours",
    outside_base = "IGUI_ALJ_Bases_ReasonOutsideBase",
    no_faction = "IGUI_ALJ_Bases_ReasonNoFaction",
    has_residents = "IGUI_ALJ_Bases_ReasonHasResidents",
    already_a_post = "IGUI_ALJ_Bases_ReasonAlreadyAPost",
    too_far = "IGUI_ALJ_Bases_ReasonTooFar",
    too_many_stores = "IGUI_ALJ_Bases_ReasonTooManyStores",
    no_container = "IGUI_ALJ_Bases_ReasonNoContainer",
    inside_grounds = "IGUI_ALJ_Bases_ReasonInsideGrounds",
    unknown_kind = "IGUI_ALJ_Bases_ReasonUnknownKind",
    no_house = "IGUI_ALJ_Bases_ReasonNoHouse",
    not_loaded = "IGUI_ALJ_Bases_ReasonNotLoaded",
    zone_too_large = "IGUI_ALJ_Bases_ReasonZoneTooLarge",
    zone_too_small = "IGUI_ALJ_Bases_ReasonZoneTooSmall",
    drawn_too_large = "IGUI_ALJ_Bases_ReasonDrawnTooLarge",
    outside_grounds = "IGUI_ALJ_Bases_ReasonOutsideGrounds",
    too_many_zones = "IGUI_ALJ_Bases_ReasonTooManyZones",
    no_zone = "IGUI_ALJ_Bases_ReasonNoZone",
    not_composter = "IGUI_ALJ_Bases_ReasonNotComposter",
    alone_kind = "IGUI_ALJ_Bases_ReasonAloneKind",
}
function BaseAreas.explain(reason)
    reason = tostring(reason)
    if reasons[reason] then return J.t(reasons[reason], K.maxTiles) end
    local other = string.match(reason, "^overlaps (.+)$")
    if other then return J.t("IGUI_ALJ_Bases_ReasonOverlaps", other) end
    local kind = string.match(reason, "^too_many_kind:(%a+)$")
    if kind then return J.t("IGUI_ALJ_Bases_ReasonTooManyKind", K.nameKeys[kind] or kind, K.limit(kind) or K.maxTiles) end
    return reason
end

BaseAreas.lastAnswer = nil
-- The answer to an edit: key (and its arguments) when it worked, else why not. Shown in the
-- player's language (J.notice); the reason itself is worded here.
local function answer(player, ok, reason, key, ...)
    if ok then
        BaseAreas.lastAnswer = J.t(key, ...)
        return J.notice(player, key, ...)
    end
    local why = BaseAreas.explain(reason)
    BaseAreas.lastAnswer = J.t("IGUI_ALJ_Bases_Refused", why)
    return J.notice(player, "IGUI_ALJ_Bases_Refused", why)
end

-- One command for every edit: { op = "create"|"addArea"|"remove"|"role"|"post"|"unpost"|"give"|"rename"|"store"|"quartersStores"|"fromHouse", ... }
function BaseAreas.handle(player, args)
    if type(args) ~= "table" then return end
    local who = BaseAreas.who(player)
    local op = args.op
    if op == "create" then
        local base, area = BaseAreas.createBase(args, who)
        answer(player, base ~= nil, area, base and (area.role == "grounds" and "IGUI_ALJ_Bases_SavedGrounds" or "IGUI_ALJ_Bases_Saved"), base and base.name,
            base and BaseAreas.roleNames[area.role], base and area.x2 - area.x1 + 1, base and area.y2 - area.y1 + 1, base and BaseAreas.ownerLabel(base))
    elseif op == "addArea" then
        local area, reason = BaseAreas.addArea(args.baseId, args, who)
        answer(player, area ~= nil, reason, "IGUI_ALJ_Bases_AddedArea", area and BaseAreas.roleNames[area.role],
            area and area.x2 - area.x1 + 1, area and area.y2 - area.y1 + 1)
    elseif op == "remove" then
        local ok, reason = BaseAreas.remove(args.id, who)
        answer(player, ok, reason, "IGUI_ALJ_Bases_Removed")
    elseif op == "role" then
        local ok, reason = BaseAreas.setRole(args.id, args.role, who)
        answer(player, ok, reason, "IGUI_ALJ_Bases_RoleSet", tostring(BaseAreas.roleNames[args.role]))
    elseif op == "post" then
        local post, reason = BaseAreas.addPost(args.baseId, args.x, args.y, args.z, who)
        answer(player, post ~= nil, reason, "IGUI_ALJ_Bases_PostSet")
    elseif op == "unpost" then
        local ok, reason = BaseAreas.removePost(args.baseId, args.x, args.y, who, args.z)
        answer(player, ok, reason, "IGUI_ALJ_Bases_PostRemoved")
    elseif op == "postname" then
        local ok, reason = BaseAreas.namePost(args.baseId, args.x, args.y, args.z, args.name, who)
        answer(player, ok, reason, "IGUI_ALJ_Bases_PostNamedDone")
    elseif op == "give" then
        local ok, reason = BaseAreas.giveToFaction(args.baseId, who)
        answer(player, ok, reason, "IGUI_ALJ_Bases_Given", tostring(who.faction))
    elseif op == "dump" then
        local ok, reason = BaseAreas.setDump(args.baseId, args.clear and nil or args.x, args.y, args.z, who)
        answer(player, ok, reason, args.clear and "IGUI_ALJ_Bases_DumpRemoved" or "IGUI_ALJ_Bases_DumpSet")
    elseif op == "weapons" then
        local ok, reason = BaseAreas.setWeaponStore(args.baseId, args.x, args.y, args.z, args.on ~= false, who)
        answer(player, ok, reason, args.on == false and "IGUI_ALJ_Bases_WeaponStoreOff" or "IGUI_ALJ_Bases_WeaponStoreOn")
    elseif op == "materials" then
        local ok, reason = BaseAreas.setMaterialStore(args.baseId, args.x, args.y, args.z, args.on ~= false, who)
        answer(player, ok, reason, args.on == false and "IGUI_ALJ_Bases_MaterialStoreOff" or "IGUI_ALJ_Bases_MaterialStoreOn")
    elseif op == "store" then   -- { baseId, x, y, z, kind (or "all" to clear), on }
        local ok, reason = BaseAreas.setStore(args.baseId, args.x, args.y, args.z, args.kind, args.on ~= false, who)
        local onKey = args.kind == "ammo" and "IGUI_ALJ_Bases_StoreOnAmmo" or "IGUI_ALJ_Bases_StoreOn"   -- (rounds: what really happens)
        answer(player, ok, reason, args.on == false and "IGUI_ALJ_Bases_StoreOff" or onKey,
            K.nameKeys[args.kind] or "IGUI_ALJ_Stores_AllKinds")
    elseif op == "quartersStores" then   -- { baseId, on }
        local ok, reason = BaseAreas.setQuartersStores(args.baseId, args.on == true, who)
        answer(player, ok, reason, args.on == true and "IGUI_ALJ_Bases_QuartersStoresOn" or "IGUI_ALJ_Bases_QuartersStoresOff")
    elseif op == "zone" then   -- { baseId, kind, x1, y1, x2, y2, z }
        local zone, reason = BaseAreas.addZone(args.baseId, args, who)
        answer(player, zone ~= nil, reason, "IGUI_ALJ_Bases_ZoneAdded", zone and zone.x2 - zone.x1 + 1, zone and zone.y2 - zone.y1 + 1)
    elseif op == "unzone" then   -- { baseId, id }
        local ok, reason = BaseAreas.removeZone(args.baseId, args.id, who)
        answer(player, ok, reason, "IGUI_ALJ_Bases_ZoneRemoved")
    elseif op == "rename" then
        local ok, reason = BaseAreas.rename(args.baseId, args.name, who)
        answer(player, ok, reason, "IGUI_ALJ_Bases_Renamed")
    elseif op == "fromHouse" then   -- { name }: a base from the player's house (server Houses.lua)
        if type(BaseAreas.fromHouse) ~= "function" then return answer(player, false, "not_loaded") end
        local base, rooms = BaseAreas.fromHouse(player, args, who)
        answer(player, base ~= nil, rooms, "IGUI_ALJ_Bases_FromHouseDone", base and base.name, base and rooms)
        if base ~= nil then BaseAreas.made(player, base.id) end
    end
end

-- A base was made for this player by the server (from their house): their client opens it on My people's Bases
-- section (the "baseMade" event; the command in MP).
function BaseAreas.made(player, baseId)
    if J.isMultiplayer() then
        J.reply(player, "baseMade", { baseId = baseId })
    else
        J.emit("baseMade", { baseId = baseId })
    end
end

J.feature{
    id = "base_areas",
    diag = function(delta, side)
        if side == "world" then return { base_areas = #BaseAreas.list() } end
    end,
    status = function(ctx)
        local lines, list = {}, {}
        for _, base in pairs(BaseAreas.data().bases) do list[#list + 1] = base end
        table.sort(list, function(a, b) return a.id < b.id end)
        for _, base in ipairs(list) do
            local roles = {}
            for _, a in ipairs(BaseAreas.areasOf(base.id)) do
                roles[#roles + 1] = string.format("%s %d,%d-%d,%d", a.role, a.x1, a.y1, a.x2, a.y2)
            end
            lines[#lines + 1] = J.t(base.siteId and "IGUI_ALJ_Bases_StatusLineCrew" or "IGUI_ALJ_Bases_StatusLine", base.name, BaseAreas.ownerLabel(base),
                table.concat(roles, ", "), #base.posts)
        end
        if #lines == 0 then lines[1] = J.t("IGUI_ALJ_Bases_StatusNone") end
        return { title = J.t("IGUI_ALJ_Bases_StatusTitle"), adminOnly = true, order = 80, lines = lines }
    end,
    commands = {
        base = function(player, args) BaseAreas.handle(player, args) end,
        -- Older clients' admin menu.
        addBaseArea = function(player, args)
            if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_Common_AdminOnly") end
            local area, reason = BaseAreas.add(args, J.username(player) or "?")
            answer(player, area ~= nil, reason, "IGUI_ALJ_Bases_SavedArea", area and area.name, area and area.x2 - area.x1 + 1, area and area.y2 - area.y1 + 1)
        end,
        removeBaseArea = function(player, args)
            if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_Common_AdminOnly") end
            local removed = type(args) == "table" and BaseAreas.remove(args.id, J.username(player) or "?")
            J.notice(player, removed and "IGUI_ALJ_Bases_AreaRemoved" or "IGUI_ALJ_Bases_AreaMissing")
        end,
    },
}

if Events ~= nil then
    -- Clients: take the server's copy whenever it arrives, and ask for it on join.
    -- Only MP clients accept it: this file also loads on the server, where a
    -- client-sent transmit must never replace the server's bases.
    if Events.OnReceiveGlobalModData then
        Events.OnReceiveGlobalModData.Add(function(key, data)
            if not J.isMultiplayerClient() then return end
            if key == BaseAreas.KEY and type(data) == "table" and ModData ~= nil then
                ModData.add(BaseAreas.KEY, data)
            end
        end)
    end
    if Events.OnInitGlobalModData then
        Events.OnInitGlobalModData.Add(function()
            if J.isMultiplayerClient() and ModData ~= nil then ModData.request(BaseAreas.KEY) end
        end)
    end
end

return BaseAreas
