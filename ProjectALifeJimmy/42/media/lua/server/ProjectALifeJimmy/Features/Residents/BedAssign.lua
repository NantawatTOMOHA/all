-- Bed assignment (server, docs/daily-life.md §5.3, S6): each resident gets a place in a bed of their own quarters
-- (jimmyResident.bed = { key, place, places, x, y, z, tiles }), which their sleep block lies in (DayActs.lua) and sleeps
-- beside (R.restSpotFor, DayPlan's DP.spotFor). Run from the stores tick after R.assignRooms (every ten game minutes).
--   Groups  the bed groups of each quarters area loaded here (Beds.lua: 4-neighbour runs of the same bed, places from
--           R.bedPlaces' shares), read again every BA.cacheHours or when the quarters change.
--   Keep    a place stays theirs while its bed is still there in their room (their quarters area; every quarters area
--           when they have none) and the place still exists; where that area isn't loaded here nothing is known, so it's
--           kept. Two residents on one place (an edit, a move): the first in arrival order keeps it.
--   Spread  the others get a free place: every bed's first place before any second one (nobody shares a double while a
--           bed stands empty, and a bunk's second place, which has no piece of its own, comes last), in the order the
--           area's tiles are read. People away on a mission keep theirs (their snapshot's), as their room is kept.
--   None    no free place: no bed (they sit and doze, DayActs.lua). jimmyResident.rough = true only when that is known:
--           every quarters area they may sleep in was loaded and scanned (or the base has no quarters at all); with any of
--           them not loaded it's left as it was (a crew arriving while the base isn't loaded isn't sleeping rough, only
--           not placed yet). A base with its beds set by hand (bedsOverride: beds the count can't see) has nobody rough.
--           Beds a comfort reads it (J.restFactor, RoughSleep.lua, My people).
-- Moving to another base clears it (R.move), as does leaving (the record goes).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Beds"
require "ProjectALifeJimmy/Features/Residents/Server"
local J = ProjectALifeJimmy
local R = J.Residents
local Bd = R.bedGroups

local BA = R.bedAssign or {}
R.bedAssign = BA
BA.cacheHours = 0.5
BA.cache = BA.cache or {}   -- base id -> { at, areas = { areaId -> list of groups } }
BA.metrics = BA.metrics or { assigned = 0, kept = 0, cleared = 0, scans = 0 }

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function isBed(o) return (tonumber((R.bedPlaces(o))) or 0) > 0 end   -- (bedPlaces returns a second value)
local function shareOf(o) return tonumber((R.bedPlaces(o))) or 0 end

-- The bed groups of one quarters area (it must be loaded), in the order its tiles are read.
function BA.groupsIn(area, cell)
    local out, seen = {}, {}
    for _, z in ipairs(B().floorsOf(area)) do
        local function taken(ax, ay) return seen[Bd.key(ax, ay, z)] == true end
        for x = area.x1, area.x2 do
            for y = area.y1, area.y2 do
                if not seen[Bd.key(x, y, z)] then
                    local sq = B().tileIn(area, cell, x, y, z)
                    if sq ~= nil and Bd.labelOn(sq, isBed) ~= nil then
                        local g = Bd.groupIn(cell, x, y, z, isBed, shareOf, taken)
                        if g ~= nil then
                            for _, t in ipairs(g.tiles) do seen[Bd.key(t.x, t.y, z)] = true end
                            g.places = Bd.places(g)
                            out[#out + 1] = g
                        end
                    end
                end
            end
        end
    end
    return out
end

-- areaId -> the area's groups, for each quarters area loaded here (kept BA.cacheHours; an area not loaded is left out).
function BA.groups(base, hours)
    hours = tonumber(hours) or J.worldHours()
    local kept = BA.cache[base.id]
    if kept ~= nil and hours >= kept.at and hours - kept.at < BA.cacheHours then return kept.areas end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return {} end
    local areas = {}
    for _, a in ipairs(B().quartersOf(base.id)) do
        if R.areaLoaded(a, cell) then areas[a.id] = BA.groupsIn(a, cell) end
    end
    BA.metrics.scans = BA.metrics.scans + 1
    BA.cache[base.id] = { at = hours, areas = areas }
    return areas
end

-- Does area hold the tile (x, y, z)? (by its outline and floor: no square needed)
local function holds(area, x, y, z)
    if x < area.x1 or x > area.x2 or y < area.y1 or y > area.y2 then return false end
    return area.roomId == nil or math.floor(tonumber(area.z) or 0) == z
end

-- The quarters areas a resident sleeps in: their room, else every quarters area.
function BA.scope(base, record)
    local room = R.roomOf(base, record)
    if room ~= nil then return { room } end
    return B().quartersOf(base.id)
end

-- Their place as it stands: "keep" (still there, or in an area not loaded here) with the group when it's known, or nil
-- (gone, out of their room, a place the bed no longer has).
function BA.check(bed, scope, areas)
    if type(bed) ~= "table" or type(bed.key) ~= "string" or tonumber(bed.place) == nil then return nil end
    local x, y, z = tonumber(bed.x), tonumber(bed.y), math.floor(tonumber(bed.z) or 0)
    if x == nil or y == nil then return nil end
    for _, a in ipairs(scope) do
        if holds(a, x, y, z) then
            local list = areas[a.id]
            if list == nil then return "keep", nil end   -- (not loaded here: nothing known, kept)
            for _, g in ipairs(list) do
                if g.key == bed.key then
                    if bed.place <= g.places then return "keep", g end
                    return nil
                end
            end
            return nil
        end
    end
    return nil
end

-- The stored form of place k of group g.
function BA.entry(g, k)
    local tiles = {}
    for _, t in ipairs(g.tiles) do tiles[#tiles + 1] = { x = t.x, y = t.y } end
    local first = g.tiles[1]
    for _, t in ipairs(g.tiles) do if t.x < first.x or (t.x == first.x and t.y < first.y) then first = t end end
    return { key = g.key, place = k, places = g.places, x = first.x, y = first.y, z = g.z, tiles = tiles }
end

local function sameEntry(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    return a.key == b.key and a.place == b.place and a.places == b.places and #(a.tiles or {}) == #(b.tiles or {})
end

-- One base's pass (see the header). Returns how many records it wrote.
function R.assignBeds(base, hours)
    local reg = actors()
    if type(base) ~= "table" or reg == nil or type(reg.update) ~= "function" then return 0 end
    local residents = R.residents(base.id)
    if #residents == 0 then return 0 end
    local areas = BA.groups(base, hours)
    local taken, want, writes = {}, {}, {}
    local Ms = R.missions
    for _, a in ipairs(Ms and type(Ms.awayRecords) == "function" and Ms.awayRecords(base.id) or {}) do
        local bed = R.residentOf(a) and R.residentOf(a).bed or nil
        if type(bed) == "table" and bed.key ~= nil then taken[bed.key .. ":" .. tostring(bed.place)] = "away" end
    end
    for _, r in ipairs(residents) do
        local bed = R.residentOf(r).bed
        local scope = BA.scope(base, r)
        local verdict, g = BA.check(bed, scope, areas)
        local k = verdict and (bed.key .. ":" .. tostring(bed.place)) or nil
        if verdict == "keep" and not taken[k] then
            taken[k] = r.uid
            BA.metrics.kept = BA.metrics.kept + 1
            local fresh = g ~= nil and BA.entry(g, bed.place) or nil
            if fresh ~= nil and not sameEntry(fresh, bed) then writes[#writes + 1] = { r = r, bed = fresh } end
        else
            want[#want + 1] = { r = r, scope = scope, had = bed }
        end
    end
    local byHand = tonumber(base.bedsOverride) ~= nil
    -- (every area of their scope scanned here; no quarters at all is known too: there is no bed for anyone)
    local function scanned(scope)
        for _, a in ipairs(scope) do if areas[a.id] == nil then return false end end
        return true
    end
    for _, w in ipairs(want) do
        local pick
        local groups = {}
        for _, a in ipairs(w.scope) do for _, g in ipairs(areas[a.id] or {}) do groups[#groups + 1] = g end end
        local most = 0
        for _, g in ipairs(groups) do if g.places > most then most = g.places end end
        for k = 1, most do
            for _, g in ipairs(groups) do
                if pick == nil and k <= g.places and not taken[g.key .. ":" .. k] then pick = BA.entry(g, k) end
            end
            if pick ~= nil then break end
        end
        local wasRough = R.residentOf(w.r).rough == true
        if pick ~= nil then
            taken[pick.key .. ":" .. pick.place] = w.r.uid
            if not sameEntry(pick, w.had) or wasRough then writes[#writes + 1] = { r = w.r, bed = pick } end
        else
            local rough = wasRough
            if byHand then rough = false elseif scanned(w.scope) then rough = true end
            if w.had ~= nil or rough ~= wasRough then writes[#writes + 1] = { r = w.r, bed = false, rough = rough or nil } end
        end
    end
    local n = 0
    for _, e in ipairs(writes) do
        local record = type(reg.read) == "function" and reg.read(e.r.uid) or e.r
        if record ~= nil and reg.update(e.r.uid, record.revision, function(x)
            if type(x.memory.jimmyResident) == "table" then x.memory.jimmyResident.bed, x.memory.jimmyResident.rough = e.bed or nil, e.rough end
        end) ~= nil then
            n = n + 1
            if e.bed then BA.metrics.assigned = BA.metrics.assigned + 1 else BA.metrics.cleared = BA.metrics.cleared + 1 end
        end
    end
    if n > 0 then J.log(string.format("residents: beds at %s: %d resident(s) given a bed place or moved off one", tostring(base.id), n)) end
    return n
end

-- ---------------------------------------------------------------- where they sleep
-- Their bed place (jimmyResident.bed), or nil.
function R.bedOf(record)
    local res = R.residentOf(record)
    local bed = res and res.bed or nil
    return type(bed) == "table" and type(bed.tiles) == "table" and tonumber(bed.x) ~= nil and bed or nil
end

-- The tiles of list ({ x, y, z }: bed-side tiles, R.restCandidates' beds) beside their own bed (a 4-neighbour of one of its
-- tiles, on its floor), in list order; the list rotated to start at their place among them, so two people of a double bed
-- take different sides. Empty when they have no bed.
function R.bedSideTiles(record, list)
    local bed = R.bedOf(record)
    if bed == nil then return {} end
    local z = math.floor(tonumber(bed.z) or 0)
    local near = {}
    for _, t in ipairs(bed.tiles) do
        for _, d in ipairs(Bd.dirs) do near[(t.x + d[1]) .. "," .. (t.y + d[2])] = true end
    end
    local out = {}
    for _, t in ipairs(list or {}) do
        if math.floor(tonumber(t.z) or 0) == z and near[math.floor(t.x) .. "," .. math.floor(t.y)] then out[#out + 1] = t end
    end
    local k = (math.floor(tonumber(bed.place) or 1) - 1)
    if #out > 1 and k > 0 then
        local rotated = {}
        for i = 0, #out - 1 do rotated[#rotated + 1] = out[(i + k) % #out + 1] end
        out = rotated
    end
    return out
end

-- A sleep block's furniture (memory.jimmyDay.furn, read on the NPC's machine): their bed place, when sleeping in beds is
-- on and the block's spot is beside it (on its floor, within BA.besideTiles of one of its tiles). nil: the doze.
BA.besideTiles = 3
function R.bedFurn(record, spot)
    if not R.bedsOn() or type(spot) ~= "table" then return nil end
    local bed = R.bedOf(record)
    if bed == nil then return nil end
    local z = math.floor(tonumber(bed.z) or 0)
    if math.floor(tonumber(spot.z) or 0) ~= z then return nil end
    local sx, sy, close = tonumber(spot.x), tonumber(spot.y), false
    for _, t in ipairs(bed.tiles) do
        if sx ~= nil and math.abs(t.x - math.floor(sx)) <= BA.besideTiles and math.abs(t.y - math.floor(sy)) <= BA.besideTiles then close = true end
    end
    if not close then return nil end
    local tiles = {}
    for _, t in ipairs(bed.tiles) do tiles[#tiles + 1] = { x = t.x, y = t.y } end
    return { kind = "bed", x = bed.x, y = bed.y, z = z, key = bed.key, place = bed.place, places = bed.places, tiles = tiles }
end

J.on("baseAreasChanged", function(event)
    if type(event) == "table" and event.baseId ~= nil then BA.cache[event.baseId] = nil end
end)

return BA
