-- Beds (shared): a bed as a group of tiles and its places (docs/daily-life.md §5.3). One bed tile is not one bed: a single
-- bed is two tiles, a double four, a bunk two tiles with two places. A group is the 4-neighbour run of bed tiles with the
-- same name (CustomName and GroupName, the sprite's name when it has none), keyed by its corner "minx,miny,z" - no sprite
-- grid needed (it failed on the dedicated server). Its places are the rounded sum of its tiles' shares (at least 1), so
-- two singles side by side are one group of two places, which counts the same. The server assigns places
-- (Residents/BedAssign.lua); the machine running the NPC maps place k to the k-th bed-length piece of the bed's columns
-- across its facing (Bd.slots: every column's first piece, then every second one, so two singles end to end are two
-- places too) and lies there (DayActs.lua). A bunk is one piece: its second place has none, and sleeps on the floor.
-- The engine is read only through the functions passed in or J.call, never when the file loads.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local Bd = R.bedGroups or {}
R.bedGroups = Bd

-- A group stops growing here: a bound on the flood, not a bed size (a barracks row of touching beds is one group with a
-- place per bed). Past it, the rest of the run is another group, and no tile is ever in two (Bd.groupAt's skip).
Bd.maxTiles = 64
Bd.bedLength = 2   -- tiles along its facing that one bed spans (Bd.slots)
Bd.dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

function Bd.key(x, y, z) return math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(tonumber(z) or 0) end

-- The bed group holding tile (x, y) on floor z: labelAt(x, y) gives a bed tile's name (nil: no bed there) and its share
-- of a bed's places (shareAt, optional: 0.5 a tile when not given); skip(x, y), optional, is true for a tile already in
-- another group, which this one never takes. Returns { key, tiles = { {x, y} }, z, share, label }, or nil when (x, y)
-- holds no bed. Pure: the caller reads the squares.
function Bd.groupAt(labelAt, x, y, z, shareAt, skip)
    x, y, z = math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)
    local label = labelAt(x, y)
    if label == nil or (skip ~= nil and skip(x, y)) then return nil end
    local seen, tiles, queue, share = { [x .. "," .. y] = true }, {}, { { x, y } }, 0
    local minx, miny = x, y
    while #queue > 0 and #tiles < Bd.maxTiles do
        local t = table.remove(queue, 1)
        tiles[#tiles + 1] = { x = t[1], y = t[2] }
        share = share + (shareAt and (tonumber(shareAt(t[1], t[2])) or 0) or 0.5)
        if t[1] < minx or (t[1] == minx and t[2] < miny) then minx, miny = t[1], t[2] end
        for _, d in ipairs(Bd.dirs) do
            local nx, ny = t[1] + d[1], t[2] + d[2]
            local k = nx .. "," .. ny
            if not seen[k] then
                seen[k] = true
                if labelAt(nx, ny) == label and not (skip ~= nil and skip(nx, ny)) then queue[#queue + 1] = { nx, ny } end
            end
        end
    end
    -- the key: the corner tile with the smallest x, then y (the same whichever tile the fill started from)
    for _, t in ipairs(tiles) do
        if t.x < minx or (t.x == minx and t.y < miny) then minx, miny = t.x, t.y end
    end
    return { key = Bd.key(minx, miny, z), tiles = tiles, z = z, share = share, label = label }
end

-- How many people a group sleeps: its shares rounded, at least 1.
function Bd.places(group)
    local share = type(group) == "table" and tonumber(group.share) or 0
    return math.max(1, math.floor((share or 0) + 0.5))
end

-- The places in bed tiles that have no sprite grid on a dedicated server (R.bedPlaces gives each of them half a bed's
-- places: a bed is Bd.bedLength tiles long): loose[z]["x,y"] = { x, y, label, share, owner }. Each 4-neighbour run of tiles
-- with the same label is one group whose places are its shares rounded, at least 1 (Bd.places), so a two-tile bed counts
-- once, a double bed's four tiles twice, a bunk's two tiles twice and a lone mattress tile once - the same groups the beds
-- are assigned in. Returns the groups: { x, y, z (its corner tile: the smallest x, then y), places, owner (that tile's) }.
-- Pure.
function Bd.looseGroups(loose)
    local out = {}
    for z, tiles in pairs(loose or {}) do
        local used = {}
        local function labelAt(x, y) local t = tiles[x .. "," .. y] return t and t.label or nil end
        local function shareAt(x, y) local t = tiles[x .. "," .. y] return t and t.share or 0 end
        local function skip(x, y) return used[x .. "," .. y] == true end
        for _, t in pairs(tiles) do
            if not used[t.x .. "," .. t.y] then
                local group = Bd.groupAt(labelAt, t.x, t.y, z, shareAt, skip)
                if group ~= nil then
                    local corner = group.tiles[1]
                    for _, gt in ipairs(group.tiles) do
                        used[gt.x .. "," .. gt.y] = true
                        if gt.x < corner.x or (gt.x == corner.x and gt.y < corner.y) then corner = gt end
                    end
                    out[#out + 1] = { x = corner.x, y = corner.y, z = z, places = Bd.places(group), owner = tiles[corner.x .. "," .. corner.y].owner }
                end
            end
        end
    end
    return out
end

-- The places in all of them.
function Bd.loosePlaces(loose)
    local total = 0
    for _, group in ipairs(Bd.looseGroups(loose)) do total = total + group.places end
    return total
end

-- The bed's columns across its facing (N / S: one per x, E / W: one per y), in order of that coordinate, each a list of
-- its tiles: place k lies in column k.
function Bd.columns(tiles, facing)
    local across = (facing == "E" or facing == "W") and "y" or "x"
    local byCol, order = {}, {}
    for _, t in ipairs(tiles or {}) do
        local c = t[across]
        if byCol[c] == nil then byCol[c] = {} order[#order + 1] = c end
        table.insert(byCol[c], t)
    end
    -- (built in passes, not with table.sort's quicksort: there are only a few)
    local out = {}
    while #order > 0 do
        local best = 1
        for i = 2, #order do if order[i] < order[best] then best = i end end
        out[#out + 1] = byCol[order[best]]
        table.remove(order, best)
    end
    return out
end

-- The bed's places as tiles (place k lies in the k-th): each column (Bd.columns) cut along the facing into pieces of
-- Bd.bedLength tiles, in order of that coordinate; every column's first piece, then every column's second, and so on. A
-- double is two pieces (its columns), two singles end to end two (one column, two pieces), a bunk one.
function Bd.slots(tiles, facing)
    local along = (facing == "E" or facing == "W") and "x" or "y"
    local pieces, most = {}, 0
    for c, col in ipairs(Bd.columns(tiles, facing)) do
        local rest, list = {}, {}
        for _, t in ipairs(col) do rest[#rest + 1] = t end
        local piece = {}
        while #rest > 0 do
            local best = 1
            for i = 2, #rest do if rest[i][along] < rest[best][along] then best = i end end
            piece[#piece + 1] = rest[best]
            table.remove(rest, best)
            if #piece == Bd.bedLength then list[#list + 1] = piece piece = {} end
        end
        if #piece > 0 then list[#list + 1] = piece end
        pieces[c] = list
        if #list > most then most = #list end
    end
    local out = {}
    for i = 1, most do
        for c = 1, #pieces do if pieces[c][i] ~= nil then out[#out + 1] = pieces[c][i] end end
    end
    return out
end

-- A bed tile's name on the game's square (sq) for grouping: CustomName and GroupName, or the sprite's name when it has
-- neither; nil when nothing on it counts as a bed (isBed(object): the caller's test, R.bedPlaces on the server, the acts'
-- furniture kind on the NPC's machine). Also returns the object.
function Bd.labelOn(sq, isBed)
    local _, objects = J.call(sq, "getObjects")
    local _, size = J.call(objects, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, o = J.call(objects, "get", i)
        if o ~= nil and isBed(o) then
            local _, props = J.call(o, "getProperties")
            local _, name = J.call(props, "get", "CustomName")
            local _, group = J.call(props, "get", "GroupName")
            local label = tostring(name or "") .. "|" .. tostring(group or "")
            if label == "|" then
                local _, sprite = J.call(o, "getSpriteName")
                label = tostring(sprite or "bed")
            end
            return label, o
        end
    end
    return nil
end

-- The group at (x, y, z) in the game's cell: isBed(object) as for Bd.labelOn; shareOf(object) its share of the places
-- (optional); skip as for Bd.groupAt. nil when no bed is there or the square isn't loaded.
function Bd.groupIn(cell, x, y, z, isBed, shareOf, skip)
    local labels, shares = {}, {}
    local function read(ax, ay)
        local k = ax .. "," .. ay
        if labels[k] == nil then
            local _, sq = J.call(cell, "getGridSquare", ax, ay, z)
            local label, o = nil, nil
            if sq ~= nil then label, o = Bd.labelOn(sq, isBed) end
            labels[k] = label or false
            shares[k] = (label ~= nil and shareOf ~= nil) and (tonumber(shareOf(o)) or 0) or 0.5
        end
        return labels[k] or nil
    end
    return Bd.groupAt(read, x, y, z, function(ax, ay) read(ax, ay) return shares[ax .. "," .. ay] end, skip)
end

return Bd
