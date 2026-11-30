-- 0.7.3 (42.22): squares under our roof must count as roofed (no rain, not exterior, no season curse on crops).
-- The game decides that from tiles with solidfloor or BlockRain above (IsoCell.checkHaveRoof); it does so when a chunk
-- loads, but not when an entity part is built, and a part loaded after the squares below may be missed. So a column
-- with one of our roof parts is checked again: right after a part is built (GlassGreenhouse_Build.lua) and a moment
-- after its square loads. checkHaveRoof only recalculates squares whose state really changes.

require "GlassGreenhouse"

function GlassGreenhouse.refreshRoofed(x, y)
    pcall(function() getCell():checkHaveRoof(x, y) end)
end

local queue, queued = {}, {}

Events.LoadGridsquare.Add(function(square)
    if square:getZ() < 1 then return end
    local objs = square:getObjects()
    for i = 0, objs:size() - 1 do
        local sheet = GlassGreenhouse.split(objs:get(i):getSpriteName())
        if sheet == GlassGreenhouse.ROOF_SHEET or sheet == GlassGreenhouse.VENT_SHEET or sheet == GlassGreenhouse.GABLE_SHEET
                or sheet == GlassGreenhouse.WOODGABLE_SHEET then
            local key = square:getX() .. "," .. square:getY()
            if not queued[key] then
                queued[key] = true
                table.insert(queue, { square:getX(), square:getY() })
            end
            return
        end
    end
end)

-- not inside the load event: checkHaveRoof recalculates neighbours, which may still be loading
Events.OnTick.Add(function()
    if #queue == 0 then return end
    for _ = 1, math.min(#queue, 64) do
        local xy = table.remove(queue)
        queued[xy[1] .. "," .. xy[2]] = nil
        GlassGreenhouse.refreshRoofed(xy[1], xy[2])
    end
end)
