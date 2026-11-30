-- Coming back from far away, Viewpoint can leave a roof part undrawn until something on its level changes. Its mesher
-- listens to the game's render invalidation, so once a loaded area has settled, send what a newly built object sends.
-- Twice: the first pass can still be ahead of a slow chunk.

require "GlassGreenhouse"

local PASSES_MS = { 3000, 10000 }

local pending = {}
local loadedAt = nil
local nextPass = 1

Events.LoadGridsquare.Add(function(square)
    if square:getZ() < 1 then return end
    local objs = square:getObjects()
    for i = 0, objs:size() - 1 do
        if GlassGreenhouse.refundOf(objs:get(i):getSpriteName()) then
            table.insert(pending, square)
            loadedAt = getTimestampMs()
            nextPass = 1
            return
        end
    end
end)

Events.OnTick.Add(function()
    if not loadedAt or getTimestampMs() - loadedAt < PASSES_MS[nextPass] then return end
    for _, square in ipairs(pending) do
        local objs = square:getObjects()
        for i = 0, objs:size() - 1 do
            local object = objs:get(i)
            if GlassGreenhouse.refundOf(object:getSpriteName()) then
                object:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_OBJECT_ADD)
            end
        end
    end
    nextPass = nextPass + 1
    if not PASSES_MS[nextPass] then
        pending = {}
        loadedAt = nil
    end
end)
