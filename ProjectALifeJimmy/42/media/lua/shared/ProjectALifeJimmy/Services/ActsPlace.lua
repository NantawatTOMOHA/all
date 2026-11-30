-- ActsPlace: where to walk and what to play to use a bed or a seat with our acts (Services/Acts.lua). Moved out of the
-- spike's debug menu (client Services/ActsDebugMenu.lua, which calls it) in daily-life S2, so a day module on the NPC's
-- machine can place residents the same way. Shared and loadable anywhere: engine reads (the furniture, its facing,
-- standable tiles) go through J.call / pcall when a function runs, never when the file loads.
--   J.ActsPlace.plan(kind, f, z, wanted, seated)   -> { act, place, walkTo, ... }, or nil and why

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Acts"
local J = ProjectALifeJimmy
local A = J.Acts

local P = J.ActsPlace or {}
J.ActsPlace = P

P.edgeIn = 0.3   -- sitting on a bed's edge: this far in from the tile's middle toward the side they got on from

-- The middle of tile t when someone can stand there (strict: an unloaded square above ground is open air), else nil.
function P.standableTile(t, z)
    if type(t) ~= "table" or tonumber(t.x) == nil then return nil end
    if not J.standable(t.x + 0.5, t.y + 0.5, z, true) then return nil end
    return { x = math.floor(t.x) + 0.5, y = math.floor(t.y) + 0.5, z = z }
end

-- The tile to walk to beside a bed at (fx, fy): vanilla's own four (ISGetOnBedAction): beside the head on the wanted
-- side, the head on the other, then the foot on either, the clip for that piece and side playing; nil when none is free
-- (the first run walked up from a diagonal and got in crooked). Returns tile, side, piece ("head" / "foot"), head, and
-- the tile of the piece they stand beside.
function P.bedApproach(fx, fy, z, facing, side)
    local head, foot = A.bedHead(fx, fy, z, facing)
    local other = side == "right" and "left" or "right"
    local tries = { { head, side, "head" }, { head, other, "head" } }
    if foot ~= nil then tries[#tries + 1] = { foot, side, "foot" } tries[#tries + 1] = { foot, other, "foot" } end
    for _, t in ipairs(tries) do
        local tile = P.standableTile(A.sideTile(t[1].x, t[1].y, facing, t[2]), z)
        if tile ~= nil then return tile, t[2], t[3], head, t[1] end
    end
    return nil
end

-- The tile to walk to for a seat at (fx, fy): the one in front of it, else the nearest standable within 2.
function P.seatApproach(fx, fy, z, facing)
    return P.standableTile(A.frontTile(fx, fy, facing), z) or J.nearestStandable(fx, fy, z, 2)
end

-- The get-in for a side and piece: vanilla's (GetOnBed_HeadLeft / FootLeft / HeadRight / FootRight: the right side has
-- one clip for both).
function P.bedIn(side, piece)
    if side == "right" then return "bed_in_right" end
    return piece == "foot" and "bed_in_left_foot" or "bed_in_left"
end

-- Where someone sits on a bed's edge (the user, 2026-09-30: "Sitting on bed too"): the bed tile they stand beside, facing
-- the tile they stand on (their feet on the floor), where the game seats a player resting there (its seating data for
-- that bed tile and facing: the game sits players on beds too, ISRestAction); P.edgeIn from its middle toward that tile
-- when the game has none. The chair's sit-down and stand-up.
function P.edgeSpot(beside, side, z, object)
    local dx, dy = side.x - beside.x, side.y - beside.y
    local dir = A.facingToward(dx, dy) or "S"
    local d = A.seatData(object, dir)
    if d ~= nil then return { x = beside.x + 0.5 + d.x, y = beside.y + 0.5 + d.y, z = z, dir = dir, height = d.h } end
    return { x = beside.x + 0.5 + dx * P.edgeIn, y = beside.y + 0.5 + dy * P.edgeIn, z = z, dir = dir }
end

local function furnitureAt(x, y, z, kind)
    local okCell, cell = false, nil
    if type(getCell) == "function" then okCell, cell = pcall(getCell) end
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
    return sq ~= nil and A.furnitureOn(sq, kind) or nil
end

-- How to use the furniture at f ({ x, y, z }: any tile of a bed, or a seat's tile) on floor z (J.floorOf(f.z) when nil).
-- kind: "bed" (lying in it, got into on the wanted side, "left" or "right", when that one is free), "seat" (sat on) or
-- "bedseat" (sat on a bed's edge); seated: the sit-down a seat or an edge plays (an entry with furniture = "seat", such as
-- chair_in_read), else chair_in. The facing is this machine's (A.facingAt). Returns { act, place (A.play's opts.place),
-- walkTo, facing, at (the furniture's tile: a bed's head), side, piece }, or nil and why ("bad_furniture", "no_bed",
-- "no_seat", "no_room": nowhere beside it to stand) and the facing.
function P.plan(kind, f, z, wanted, seated)
    if type(f) ~= "table" or tonumber(f.x) == nil then return nil, "bad_furniture" end
    local furn = kind == "seat" and "seat" or "bed"   -- (bedseat: a bed, sat on)
    if z == nil then z = J.floorOf(f.z) end
    local facing, object = A.facingAt(f.x, f.y, z, furn)
    if object == nil then return nil, furn == "bed" and "no_bed" or "no_seat" end
    facing = facing or "S"
    wanted = wanted == "right" and "right" or "left"
    local approach, side, piece, head, beside
    if furn == "bed" then approach, side, piece, head, beside = P.bedApproach(f.x, f.y, z, facing, wanted)
    else approach = P.seatApproach(f.x, f.y, z, facing) end
    if approach == nil then return nil, "no_room", facing end
    local at = furn == "bed" and head or { x = math.floor(f.x), y = math.floor(f.y) }
    local sideTile = { x = math.floor(approach.x), y = math.floor(approach.y) }
    local spot
    if kind == "bedseat" then
        spot = P.edgeSpot(beside, sideTile, z, furnitureAt(beside.x, beside.y, z, "bed"))
        spot.seat = { x = beside.x, y = beside.y, z = z, kind = "bed" }
    elseif kind == "bed" then spot = A.bedSpot(at.x, at.y, z, facing)
    else
        spot = A.seatSpot(f.x, f.y, z, facing, object)
        spot.seat = { x = at.x, y = at.y, z = z, kind = "seat" }
    end
    spot.side = sideTile
    if kind == "bed" then   -- (lying: lifted by the bed's seat height, A.seatOn; its edge is sat on, not lain in)
        spot.bed, spot.seat = { x = at.x, y = at.y, z = z }, { x = at.x, y = at.y, z = z, kind = "bed" }
    end
    if spot.seat ~= nil and kind ~= "bed" then
        -- walked to where the sit-down starts (in front of the seat, as the game paths a player), when they can stand there
        local f2 = A.facings[spot.dir] or A.facings.S
        local sx, sy = spot.x + f2[1] * A.sitReach, spot.y + f2[2] * A.sitReach
        if J.standable(sx, sy, z, true) then approach = { x = sx, y = sy, z = z } end
    end
    local act
    if kind == "bed" then
        act = P.bedIn(side, piece)
        spot.across = A.facingToward(beside.x - spot.side.x, beside.y - spot.side.y)
        local _, foot = A.bedHead(at.x, at.y, z, facing)
        spot.foot = foot
        -- walked to the point of the tile beside the bed nearest where the get-in starts (that's on the bed's edge)
        local sx, sy = A.getInStart(spot.x, spot.y, spot.across, A.def(act).entry)
        local t = spot.side
        approach = { x = math.max(t.x + 0.1, math.min(t.x + 0.9, sx)), y = math.max(t.y + 0.1, math.min(t.y + 0.9, sy)), z = z }
    else
        -- a seat's sit-down: plain, or chaining into a seated activity
        local def = A.def(seated)
        act = (def ~= nil and def.furniture == "seat") and seated or "chair_in"
    end
    return { act = act, place = spot, walkTo = approach, facing = facing, at = at, side = side, piece = piece }
end

return P
