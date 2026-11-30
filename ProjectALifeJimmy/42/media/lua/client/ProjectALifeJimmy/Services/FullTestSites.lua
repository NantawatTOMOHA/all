-- Full test: where it goes (J.FullTest.Sites). The base house, a house to test break-ins at, open ground and a far
-- point, chosen from the game's map index (it answers for places that aren't loaded) before teleporting there.
-- The scoring functions are pure (plain tables in, numbers out) so the offline tests can check them.
-- Candidate base houses are vanilla spawn points checked against the map data (docs/tuning.md "Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTestWorld"
local J = ProjectALifeJimmy

local Sites = J.FullTestSites or {}
J.FullTestSites = Sites

-- Spawn points inside two-storey houses with bedrooms (the tile is the first floor, z its level).
Sites.candidates = {
    { town = "Muldraugh", x = 10715, y = 9532, z = 0 },
    { town = "Muldraugh", x = 10656, y = 10137, z = 0 },
    { town = "West Point", x = 11945, y = 7049, z = 0 },
    { town = "Riverside", x = 6762, y = 5372, z = 0 },
    { town = "March Ridge", x = 9883, y = 12812, z = 0 },
    { town = "Ekron", x = 411, y = 9761, z = 0 },
    { town = "Rosewood", x = 7911, y = 11409, z = 1 },   -- spawns upstairs: we land in a ground-floor room instead
}
Sites.grounds = 8                  -- a base's grounds: its building plus this many tiles each side (like the scenario test)
Sites.maxSide = 40                 -- a base house no wider or longer than this
Sites.nearby = 150                 -- last resort: the best house within this many tiles of you
Sites.breach = { box = 240, minGap = 30, maxGap = 110, baseClear = 10, minSide = 5, maxSide = 20, minRooms = 2, top = 5,
    landing = { 12, 14, 16 } }
Sites.field = { dists = { 75, 85 }, half = 12, step = 5, clear = 10, hostileClear = 50 }
Sites.far = { dist = 140 }
local D = 0.7071
Sites.dirs = { { 1, 0, "E" }, { D, D, "SE" }, { 0, 1, "S" }, { -D, D, "SW" }, { -1, 0, "W" }, { -D, -D, "NW" }, { 0, -1, "N" }, { D, -D, "NE" } }

local function W() return J.FullTestWorld end

-- ---------------------------------------------------------------- pure helpers
-- Distance between two rectangles (0 when they touch or overlap).
function Sites.gap(a, b)
    local dx = math.max(0, math.max(a.x1 - b.x2, b.x1 - a.x2))
    local dy = math.max(0, math.max(a.y1 - b.y2, b.y1 - a.y2))
    return math.sqrt(dx * dx + dy * dy)
end

function Sites.overlaps(a, b)
    return a.x1 <= b.x2 and a.x2 >= b.x1 and a.y1 <= b.y2 and a.y2 >= b.y1
end

function Sites.grow(r, n)
    return { x1 = r.x1 - n, y1 = r.y1 - n, x2 = r.x2 + n, y2 = r.y2 + n }
end

function Sites.centre(r)
    return math.floor((r.x1 + r.x2) / 2), math.floor((r.y1 + r.y2) / 2)
end

function Sites.residential(info)
    for _, room in ipairs(info.rooms or {}) do
        if room.name == "bedroom" or room.name == "kidsbedroom" then return true end
    end
    return false
end

-- A house for the test base: a bedroom, not too big, grounds clear of every other base and outpost (areas).
-- Returns a score (higher is better), or nil and why not.
function Sites.scoreBase(info, areas)
    if type(info) ~= "table" then return nil, "no building" end
    if not Sites.residential(info) then return nil, "no bedroom" end
    if (info.w or 0) > Sites.maxSide or (info.h or 0) > Sites.maxSide then return nil, "too big" end
    local grounds = Sites.grow(info, Sites.grounds)
    for _, a in ipairs(areas or {}) do
        if Sites.overlaps(grounds, a) then return nil, "overlaps " .. tostring(a.name or "a base") end
    end
    return ((info.maxLevel or 0) >= 1 and 10 or 0) + math.min(10, #(info.rooms or {}))
end

-- A house to try break-ins at: 30-110 tiles from the base's grounds, clear of every base, small, with rooms,
-- never visited (a player inside marks it). Prefers one floor, unvisited, lived-in, near.
function Sites.scoreBreach(info, grounds, areas, cx, cy)
    local b = Sites.breach
    if type(info) ~= "table" then return nil, "no building" end
    local gap = Sites.gap(grounds, info)
    if gap < b.minGap or gap > b.maxGap then return nil, "distance" end
    for _, a in ipairs(areas or {}) do
        if Sites.gap(a, info) < b.baseClear then return nil, "near " .. tostring(a.name or "a base") end
    end
    if (info.w or 0) < b.minSide or (info.h or 0) < b.minSide or (info.w or 0) > b.maxSide or (info.h or 0) > b.maxSide then return nil, "size" end
    if #(info.rooms or {}) < b.minRooms then return nil, "rooms" end
    if info.visited == true then return nil, "visited" end
    local x, y = Sites.centre(info)
    local dist = math.sqrt((x - (cx or x)) ^ 2 + (y - (cy or y)) ^ 2)
    return ((info.maxLevel or 0) == 0 and 10 or 0) + (info.visited == false and 5 or 0) + (Sites.residential(info) and 3 or 0) - dist / 20
end

-- Where to land for a building: a ground-floor room's centre (the spawn point may be upstairs).
function Sites.groundTile(info)
    for _, room in ipairs(info.rooms or {}) do
        if (room.z or 0) == 0 and room.x ~= nil then return { x = room.x, y = room.y, z = 0 } end
    end
    local x, y = Sites.centre(info)
    return { x = x, y = y, z = 0 }
end

-- One tile in a room on each floor (lot data only stores squares that have tiles: a corner upstairs may not exist).
function Sites.floorTiles(info)
    local seen, out = {}, {}
    for _, room in ipairs(info.rooms or {}) do
        local z = room.z or 0
        if room.x ~= nil and not seen[z] then seen[z] = true out[#out + 1] = { x = room.x, y = room.y, z = z } end
    end
    return out
end

-- The points that must be loaded before a building can be used: corners and centre on the ground, a room per floor.
function Sites.needFor(info)
    local cx, cy = Sites.centre(info)
    local out = { { x = info.x1, y = info.y1, z = 0 }, { x = info.x2, y = info.y1, z = 0 }, { x = info.x1, y = info.y2, z = 0 },
        { x = info.x2, y = info.y2, z = 0 }, { x = cx, y = cy, z = 0 } }
    for _, p in ipairs(Sites.floorTiles(info)) do if p.z > 0 then out[#out + 1] = p end end
    return out
end

-- ---------------------------------------------------------------- reading the map index
-- A BuildingDef as plain data: { id, x1, y1, x2, y2 (inclusive), w, h, minLevel, maxLevel, rooms = { {name, z, x, y} }, visited }.
function Sites.info(def)
    local r = W().defRect(def)
    if r == nil then return nil end
    local info = { id = W().defId(def), x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2, w = r.x2 - r.x1 + 1, h = r.y2 - r.y1 + 1, rooms = {} }
    local _, maxL = J.call(def, "getMaxLevel")
    local _, minL = J.call(def, "getMinLevel")
    info.maxLevel, info.minLevel = tonumber(maxL) or 0, tonumber(minL) or 0
    local _, rooms = J.call(def, "getRooms")
    for _, room in ipairs(W().toTable(rooms)) do
        local _, name = J.call(room, "getName")
        local _, z = J.call(room, "getZ")
        local _, rects = J.call(room, "getRects")
        local first = W().toTable(rects)[1]
        local _, rx = J.call(first, "getX")
        local _, ry = J.call(first, "getY")
        local _, rw = J.call(first, "getW")
        local _, rh = J.call(first, "getH")
        local entry = { name = type(name) == "string" and name or "?", z = math.floor(tonumber(z) or 0) }
        if tonumber(rx) and tonumber(ry) then
            entry.x, entry.y = math.floor(rx + math.max(0, (tonumber(rw) or 1) - 1) / 2), math.floor(ry + math.max(0, (tonumber(rh) or 1) - 1) / 2)
        end
        info.rooms[#info.rooms + 1] = entry
    end
    local okV, visited = J.call(def, "isHasBeenVisited")
    if okV then info.visited = visited == true end
    return info
end

-- Every base area (except the test base's own) and every A-Life outpost, as rectangles to keep clear of.
function Sites.avoid(exceptName)
    local out = {}
    local B = J.BaseAreas
    for _, a in ipairs(B and B.list() or {}) do
        local base = B.base(a.baseId)
        if not (base and exceptName and base.name == exceptName) then
            out[#out + 1] = { x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2, name = base and base.name or a.name }
        end
    end
    local outposts = ProjectALife and ProjectALife.OutpostRegistry
    if outposts and type(outposts.list) == "function" then
        local ok, list = pcall(outposts.list)
        for _, site in ipairs(ok and type(list) == "table" and list or {}) do
            local b = type(site) == "table" and site.bounds or nil
            if type(b) == "table" and tonumber(b.x1) and tonumber(b.x2) and (b.x2 > b.x1 or b.y2 > b.y1) then
                out[#out + 1] = { x1 = b.x1, y1 = b.y1, x2 = b.x2, y2 = b.y2, name = "outpost " .. tostring(site.id) }
            end
        end
    end
    return out
end

-- The nearest thing within r tiles of (x, y) that is hostile to you: a live A-Life outpost hostile to players (its
-- preset, or its faction's standing with you) or an NPC A-Life calls hostile to you. { name, dist } or nil. Field sites
-- keep 50 tiles from these: an alife_slaughter outpost 20 tiles from the open ground pulled the longwalk recruits and
-- the escort into a standoff there (triage 2026-09-28). A-Life's encounters can spawn one mid-run, so the field travel
-- asks again on arrival.
function Sites.hostileNear(x, y, r, player)
    x, y, r = tonumber(x), tonumber(y), tonumber(r) or Sites.field.hostileClear
    if x == nil or y == nil then return nil end
    local best
    local function consider(name, dist)
        if dist <= r and (best == nil or dist < best.dist) then best = { name = name, dist = dist } end
    end
    local standing, key = J.StandingService, player and J.playerKey(player) or nil
    local outposts = ProjectALife and ProjectALife.OutpostRegistry
    if outposts and type(outposts.list) == "function" then
        local ok, list = pcall(outposts.list)
        for _, site in ipairs(ok and type(list) == "table" and list or {}) do
            local b = type(site) == "table" and site.bounds or nil
            if type(b) == "table" and tonumber(b.x1) and tonumber(b.y1) and tonumber(b.x2) and tonumber(b.y2) and site.state ~= "expired" then
                local hostile = site.hostileToPlayers == true
                if not hostile and standing and key and site.factionId ~= nil then
                    local okL, label = pcall(standing.labelFor, key, site.factionId)
                    hostile = okL and label == "hostile"
                end
                if hostile then consider("outpost " .. tostring(site.id) .. " (" .. tostring(site.factionId) .. ")", Sites.gap(b, { x1 = x, y1 = y, x2 = x, y2 = y })) end
            end
        end
    end
    local actors, relations = ProjectALife and ProjectALife.ActorRegistry, ProjectALife and ProjectALife.Relations
    if player and actors and type(actors.each) == "function" and relations and type(relations.hostileToPlayer) == "function" then
        pcall(actors.each, function(record)
            if type(record) == "table" and record.lifecycle ~= "dead" then
                local ax, ay = J.xy(record.worldPosition)
                if ax and (ax - x) ^ 2 + (ay - y) ^ 2 <= r * r then
                    local okH, h = pcall(relations.hostileToPlayer, record, player)
                    if okH and h == true then consider(J.nameOf(record, tostring(record.uid)) .. " (" .. tostring(record.factionId) .. ")", math.sqrt((ax - x) ^ 2 + (ay - y) ^ 2)) end
                end
            end
        end)
    end
    return best
end

-- Why a field site won't do now (something hostile to you within hostileClear), or nil. i: its place in the list; the
-- last one the travel can try is taken anyway (a WARN-worthy note beats no station at all).
function Sites.fieldHostile(ctx, t, i, tries)
    local list = ctx.ft and ctx.ft.sites and ctx.ft.sites.field or {}
    if list[(i or 1) + 1] == nil or (i or 1) >= (tries or 3) then return nil end
    local h = Sites.hostileNear(t.x, t.y, Sites.field.hostileClear, ctx.player)
    if h == nil then return nil end
    return string.format("%s is %.0f tiles away and hostile to you (keep %d)", h.name, h.dist, Sites.field.hostileClear)
end

-- Candidate base houses, best first: the house you stand in (if it will do - that's how you pick one), then the
-- spawn-point houses, then the best house near you. Each: { town, x, y, z (0), info, need, why }.
function Sites.findBase(ctx, exceptName)
    local list, seen, areas = {}, {}, Sites.avoid(exceptName)
    local function add(info, town, tile)
        if info == nil or info.id == nil or seen[info.id] then return end
        local score = Sites.scoreBase(info, areas)
        if score == nil then return end
        seen[info.id] = true
        list[#list + 1] = { town = town, x = tile.x, y = tile.y, z = 0, info = info, score = score, need = Sites.needFor(info) }
    end
    local _, sq = J.call(ctx.player, "getCurrentSquare")
    local _, building = J.call(sq, "getBuilding")
    local _, here = J.call(building, "getDef")
    if here ~= nil then
        local info = Sites.info(here)
        local px, py, pz = W().playerPos(ctx.player)
        if info then add(info, "here", (pz or 0) == 0 and { x = math.floor(px), y = math.floor(py) } or Sites.groundTile(info)) end
    end
    for _, c in ipairs(Sites.candidates) do
        local info = Sites.info(W().buildingAt(c.x, c.y, c.z))
        if info then add(info, c.town, c.z == 0 and c or Sites.groundTile(info)) end
    end
    if #list < 3 then
        local px, py = W().playerPos(ctx.player)
        local near = {}
        for _, def in ipairs(px and W().buildingsIn(px - Sites.nearby, py - Sites.nearby, Sites.nearby * 2, Sites.nearby * 2) or {}) do
            local info = Sites.info(def)
            local score = info and Sites.scoreBase(info, areas)
            if score then near[#near + 1] = { info = info, score = score } end
        end
        table.sort(near, function(a, b) return a.score > b.score end)
        for i = 1, math.min(3, #near) do add(near[i].info, "nearby", Sites.groundTile(near[i].info)) end
    end
    return list
end

-- Open ground around (x, y): no building at any sampled point, and no base or outpost within clear tiles.
local function clearAt(x, y, half, step, areas, clear)
    for gx = -half, half, step do
        for gy = -half, half, step do
            if W().buildingAt(x + gx, y + gy, 0) ~= nil then return false end
        end
    end
    local box = { x1 = x - half, y1 = y - half, x2 = x + half, y2 = y + half }
    for _, a in ipairs(areas) do if Sites.gap(a, box) < clear then return false end end
    return true
end

-- A landing tile 12-16 tiles outside a building, on a side with no other building there. nil if none.
function Sites.landing(info)
    local cx, cy = Sites.centre(info)
    local sides = { { info.x2, cy, 1, 0, "E" }, { info.x1, cy, -1, 0, "W" }, { cx, info.y2, 0, 1, "S" }, { cx, info.y1, 0, -1, "N" } }
    for _, s in ipairs(sides) do
        local free = true
        for _, d in ipairs(Sites.breach.landing) do
            if W().buildingAt(s[1] + s[3] * d, s[2] + s[4] * d, 0) ~= nil then free = false end
        end
        if free then
            local d = Sites.breach.landing[2]
            return { x = s[1] + s[3] * d, y = s[2] + s[4] * d, z = 0, side = s[5] }
        end
    end
    return nil
end

-- Houses to try break-ins at, best first (up to 5): { info, x, y (landing), side, score }.
function Sites.findBreach(ctx, baseInfo, exceptName)
    local b = Sites.breach
    local grounds = Sites.grow(baseInfo, Sites.grounds)
    local cx, cy = Sites.centre(baseInfo)
    local areas = Sites.avoid(exceptName)
    areas[#areas + 1] = grounds
    local found = {}
    for _, def in ipairs(W().buildingsIn(cx - b.box / 2, cy - b.box / 2, b.box, b.box)) do
        local info = Sites.info(def)
        if info and info.id ~= baseInfo.id then
            local score = Sites.scoreBreach(info, grounds, areas, cx, cy)
            if score then found[#found + 1] = { info = info, score = score } end
        end
    end
    table.sort(found, function(a, c) return a.score > c.score end)
    local out = {}
    for _, f in ipairs(found) do
        local land = Sites.landing(f.info)
        if land then out[#out + 1] = { info = f.info, score = f.score, x = land.x, y = land.y, z = 0, side = land.side } end
        if #out >= b.top then break end
    end
    return out
end

-- Open ground 75-85 tiles from the base (no building within 12 tiles, no base or outpost within 10). Best first; a site
-- with something hostile to you within hostileClear (Sites.hostileNear) only after all the others, marked hostile.
function Sites.findField(ctx, baseInfo, exceptName)
    local f = Sites.field
    local cx, cy = Sites.centre(baseInfo)
    local areas = Sites.avoid(exceptName)
    local out, later = {}, {}
    for _, d in ipairs(f.dists) do
        for _, dir in ipairs(Sites.dirs) do
            local x, y = math.floor(cx + dir[1] * d), math.floor(cy + dir[2] * d)
            if clearAt(x, y, f.half, f.step, areas, f.clear) then
                local site = { x = x, y = y, z = 0, dir = dir[3] }
                site.hostile = Sites.hostileNear(x, y, f.hostileClear, ctx and ctx.player)
                if site.hostile then later[#later + 1] = site else out[#out + 1] = site end
            end
        end
    end
    for _, site in ipairs(later) do out[#out + 1] = site end
    return out
end

-- A far point 140 tiles from the base, opposite the field first (out of reach of everything at the base).
function Sites.findFar(ctx, baseInfo, fieldDir)
    local cx, cy = Sites.centre(baseInfo)
    local start = 1
    for i, dir in ipairs(Sites.dirs) do if dir[3] == fieldDir then start = J.mod(i - 1 + 4, #Sites.dirs) + 1 end end
    local out = {}
    for k = 0, #Sites.dirs - 1 do
        local dir = Sites.dirs[J.mod(start - 1 + k, #Sites.dirs) + 1]
        out[#out + 1] = { x = math.floor(cx + dir[1] * Sites.far.dist), y = math.floor(cy + dir[2] * Sites.far.dist), z = 0, dir = dir[3] }
    end
    return out
end

function Sites.describe(site)
    if site == nil then return "none" end
    local i = site.info
    if i then
        return string.format("%s %d,%d (building %d,%d-%d,%d, %d floor(s), %d rooms)", tostring(site.town or site.side or ""), site.x, site.y,
            i.x1, i.y1, i.x2, i.y2, (i.maxLevel or 0) + 1, #(i.rooms or {}))
    end
    return string.format("%d,%d%s%s", site.x, site.y, site.dir and (" (" .. site.dir .. ")") or "",
        site.hostile and string.format(", %s %.0f tiles away is hostile to you", tostring(site.hostile.name), site.hostile.dist) or "")
end

return Sites
