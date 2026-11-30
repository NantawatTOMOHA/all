-- The roof is placed from the ground, on a square one level above. Two things in ISBuildIsoEntity assume otherwise:
-- a dedicated server doesn't render a cursor, so the upper square may not exist there (isValid fails), and walkTo
-- would path next to the upper square, which nobody on the ground can reach.

require "BuildingObjects/ISBuildIsoEntity"
require "GlassGreenhouse"

local vanillaIsValid = ISBuildIsoEntity.isValid
function ISBuildIsoEntity:isValid(square, ...)
    if isServer() and square and GlassGreenhouse.isRoofCursor(self) then
        self:ensureSquaresExist(square:getX(), square:getY(), square:getZ())
    end
    return vanillaIsValid(self, square, ...)
end

local vanillaWalkTo = ISBuildIsoEntity.walkTo
function ISBuildIsoEntity:walkTo(x, y, z)
    if GlassGreenhouse.isRoofCursor(self) then
        local ground = getCell():getGridSquare(x, y, z)
        if ground then return luautils.walkAdj(self.character, ground, true) end
    end
    return vanillaWalkTo(self, x, y, z)
end

-- 0.7.3 (42.22): after a roof part goes up, tell the game the squares below have a roof. 42.22 recomputes "has a
-- roof" (rain, exterior, the farming season curse) only when a chunk loads, a floor is built or a tile is removed,
-- not when an entity is built, so under a fresh roof it kept raining and crops counted as outdoors until a reload.
-- The client gets the same from the object's add packet.
local vanillaCreate = ISBuildIsoEntity.create
function ISBuildIsoEntity:create(x, y, z, north, sprite, ...)
    local result = vanillaCreate(self, x, y, z, north, sprite, ...)
    if GlassGreenhouse.isOurCursor(self) then
        GlassGreenhouse.refreshRoofed(x, y)
    end
    return result
end
