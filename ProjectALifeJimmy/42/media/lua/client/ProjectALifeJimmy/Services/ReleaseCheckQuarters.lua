-- Release check 0.8.1: quarters areas (a quarters area dragged out anywhere at a base, Features/BaseAreas area.drawn) and
-- beds a comfort (J.bedRule). The steps are in ReleaseChecks.lua's 0.8.1 block; here are their setups (RCSu.fns), tests
-- (RCA.checks, readings from the server's "rc_quarters_area": server Services/ReleaseCheckQuartersServer.lua) and verdicts
-- (RCA.judge), kept apart from the shared files so other 0.8.1 work adds its own beside them.
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseChecks"
require "ProjectALifeJimmy/Services/ReleaseCheckSetups"
require "ProjectALifeJimmy/Services/ReleaseCheckAuto"
local J = ProjectALifeJimmy
local RC, RCSu, RCA = J.ReleaseChecks, J.ReleaseCheckSetups, J.ReleaseCheckAuto
local F, V, NS = RCSu.fns, RCA.judge, RC.NOT_SET_UP

RCSu.campW, RCSu.campH = 6, 4   -- "quarters camp": the quarters area it marks, outdoors on the grounds
RCSu.unstaged.IGUI_ALJ_RelCheck_NoCampSpot = true
RCSu.unstaged.IGUI_ALJ_RelCheck_NoCamp = true

-- The first spot (its top-left tile) inside rect where a w x h rectangle has every tile fit (fit(x, y) true: loaded, in
-- no room, free floor, on the grounds and in no marked building), scanning west to east, then north to south; nil when
-- none. Pure: the caller reads the squares.
function RCSu.campSpot(rect, w, h, fit)
    if type(rect) ~= "table" then return nil end
    for y = rect.y1, rect.y2 - h + 1 do
        for x = rect.x1, rect.x2 - w + 1 do
            local ok = true
            for dx = 0, w - 1 do
                for dy = 0, h - 1 do
                    if ok and not fit(x + dx, y + dy) then ok = false end
                end
            end
            if ok then return { x = x, y = y } end
        end
    end
    return nil
end

-- The base's quarters area dragged out, if any.
local function campOf(base)
    for _, a in ipairs(J.BaseAreas.quartersOf(base.id)) do if a.drawn == true then return a end end
    return nil
end

-- A tile object the way the game's moveables make one (cell, square, the sprite itself): (square, name) gave an object
-- with a blank sprite in 42.22, which no bed count sees.
function RCSu.placeTile(cell, x, y, sprite)
    local _, sq = J.call(cell, "getGridSquare", x, y, 0)
    if sq == nil or IsoObject == nil or type(IsoObject.new) ~= "function" or type(getSprite) ~= "function" then return false end
    local okS, spr = pcall(getSprite, sprite)
    if not okS or spr == nil then return false end
    local ok, obj = pcall(IsoObject.new, cell, sq, spr)
    if not ok or obj == nil then return false end
    return J.call(sq, "AddTileObject", obj) == true
end
local place = RCSu.placeTile

-- Quarters camp: at your nearest base (single player), a quarters area marked outdoors on its grounds with a small tent
-- (camping_01_1 / camping_01_0, facing east) and a plaid sleeping bag (camping_02_0 / camping_02_1, facing north) laid in
-- it, its beds counted. One the base already has is used as it is.
function F.quarters_camp(player)
    local base, rect = RCSu.base(player)
    if base == nil then return "IGUI_ALJ_RelCheck_NoBase" end
    local B, R = J.BaseAreas, J.Residents
    local had = campOf(base)
    if had ~= nil then return "IGUI_ALJ_RelCheck_SetupDone_CampHad", B.quartersName(had) end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return "IGUI_ALJ_RelCheck_NoCampSpot" end
    local spot = RCSu.campSpot(rect, RCSu.campW, RCSu.campH, function(x, y)
        local _, sq = J.call(cell, "getGridSquare", x, y, 0)
        return sq ~= nil and J.roomKey(sq) == nil and R.freeFloor(sq) and B.roleAt(x, y) == "yard"
    end)
    if spot == nil then return "IGUI_ALJ_RelCheck_NoCampSpot" end
    local area = B.addArea(base.id, { role = "quarters", drawn = true, x1 = spot.x, y1 = spot.y, x2 = spot.x + RCSu.campW - 1,
        y2 = spot.y + RCSu.campH - 1 }, B.who(player))
    if area == nil then return "IGUI_ALJ_RelCheck_SetupFailed", 0 end
    place(cell, spot.x + 1, spot.y + 1, "camping_01_1")
    place(cell, spot.x + 1, spot.y + 2, "camping_01_0")
    place(cell, spot.x + 3, spot.y + 1, "camping_02_0")
    place(cell, spot.x + 4, spot.y + 1, "camping_02_1")
    pcall(R.beds, base)
    return "IGUI_ALJ_RelCheck_SetupDone_Camp", B.quartersName(area)
end

-- Quarters move: the first resident of your nearest base (single player) moves into its quarters area (beds counted first:
-- an area takes as many as it has beds), then the beds are given out.
function F.quarters_move(player)
    local base = RCSu.base(player)
    if base == nil then return "IGUI_ALJ_RelCheck_NoBase" end
    local R = J.Residents
    local camp = campOf(base)
    if camp == nil then return "IGUI_ALJ_RelCheck_NoCamp" end
    local first = R.residents(base.id)[1]
    if first == nil then return "IGUI_ALJ_RelCheck_NoResidentAtBase" end
    pcall(R.beds, base)
    local ok, done = pcall(R.moveToRoom, first, base, camp.id)
    if not ok or not done then return "IGUI_ALJ_RelCheck_SetupFailed", 0 end
    if R.bedAssign ~= nil then R.bedAssign.cache[base.id] = nil end
    pcall(R.assignBeds, base)
    return "IGUI_ALJ_RelCheck_SetupDone_CampMoved", J.nameOf(first, tostring(first.uid))
end

RCA.checks.quarters_area = { ask = { "rc_quarters_area" } }
RCA.checks.quarters_area_beds = { ask = { "rc_quarters_area" } }
RCA.checks.quarters_area_resident = { ask = { "rc_quarters_area" } }

local function areaText(a) return string.format("%s at %d,%d (%d x %d)", tostring(a.name), a.x1, a.y1, a.x2 - a.x1 + 1, a.y2 - a.y1 + 1) end

-- Marked: your nearest base has a quarters area dragged out.
function V.quarters_area(f)
    local s = f.s.rc_quarters_area or {}
    if s.base == nil then return NS, "no base you manage near you" end
    if #(s.areas or {}) > 0 then return true, areaText(s.areas[1]) end
    return false, "no quarters area marked at " .. tostring(s.base)
end

-- Counted: a quarters area of your nearest base counts 2 beds or more (the tent and the sleeping bag).
function V.quarters_area_beds(f, ctx)
    local s = f.s.rc_quarters_area or {}
    if s.base == nil or #(s.areas or {}) == 0 then return NS, "no quarters area at your base" end
    local parts = {}
    for _, a in ipairs(s.areas) do
        parts[#parts + 1] = string.format("%s: %s", areaText(a), a.beds ~= nil and (tostring(a.beds) .. " beds" .. (a.final and "" or " so far")) or "not counted")
        if (tonumber(a.beds) or 0) >= 2 then return true, table.concat(parts, "; ") end
    end
    if ctx.final then return false, table.concat(parts, "; ") end
    return nil, table.concat(parts, "; ")
end

-- Claimed: someone living in a quarters area has their bed inside it.
function V.quarters_area_resident(f, ctx)
    local s = f.s.rc_quarters_area or {}
    if s.base == nil or #(s.areas or {}) == 0 then return NS, "no quarters area at your base" end
    local byId, seen = {}, {}
    for _, a in ipairs(s.areas) do byId[a.id] = a end
    for _, r in ipairs(s.residents or {}) do
        local a = r.room and byId[r.room] or nil
        if a ~= nil then
            local b = r.bed
            if b ~= nil and b.x >= a.x1 and b.x <= a.x2 and b.y >= a.y1 and b.y <= a.y2 then
                return true, string.format("%s lives in %s, bed at %d,%d", tostring(r.name), tostring(a.name), b.x, b.y)
            end
            seen[#seen + 1] = tostring(r.name) .. (b and string.format(" (bed at %d,%d)", b.x, b.y) or " (no bed yet)")
        end
    end
    local what = #seen > 0 and ("in a quarters area: " .. table.concat(seen, ", ")) or "nobody lives in a quarters area"
    if ctx.final then return false, what end
    return nil, what
end

return RCA
