-- Animal pens: B42's animal zones (DesignationZoneAnimal, the areas a player marks for livestock), so residents keep out of
-- them. Animals take fright at anyone walking among them, and residents on free time took any open yard tile, a pen
-- included, and hopped its fence to get there. Residents' day-plan spots and job stations skip a pen tile (and the tile
-- round it: a fence sits on the zone's edge), and their own routes never hop a fence into one and go round one when they
-- can. Read from the game's zone list (every zone this machine has streamed in), kept for refreshMs.
-- A pen with no animal zone marked isn't known here.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local P = J.AnimalPens or { refreshMs = 60000 }
J.AnimalPens = P
P.cache, P.nextMs = P.cache, P.nextMs or 0

-- The animal zones as boxes { x1, y1, x2, y2, z } (tiles, inclusive), read again after refreshMs.
function P.zones(now)
    now = now or J.nowMs()
    if P.cache ~= nil and now < P.nextMs then return P.cache end
    local list = {}
    local cls = DesignationZoneAnimal
    if cls ~= nil then
        local ok, all = pcall(function() return cls.getAllZones() end)
        local _, size = J.call(ok and all or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local okZone, zone = pcall(function() return all:get(i) end)
            local _, x = J.call(okZone and zone or nil, "getX")
            local _, y = J.call(okZone and zone or nil, "getY")
            local _, w = J.call(okZone and zone or nil, "getW")
            local _, h = J.call(okZone and zone or nil, "getH")
            local _, z = J.call(okZone and zone or nil, "getZ")
            x, y, w, h = tonumber(x), tonumber(y), tonumber(w), tonumber(h)
            if x ~= nil and y ~= nil and w ~= nil and h ~= nil and w > 0 and h > 0 then
                list[#list + 1] = { x1 = math.floor(x), y1 = math.floor(y), x2 = math.floor(x + w) - 1, y2 = math.floor(y + h) - 1,
                    z = math.floor(tonumber(z) or 0) }
            end
        end
    end
    P.cache, P.nextMs = list, now + P.refreshMs
    return list
end

-- Any animal zone at all (a cheap test before a scan).
function P.any(now) return #P.zones(now) > 0 end

-- Is tile (x, y, z) in an animal zone, or within pad tiles of one (same floor)?
function P.at(x, y, z, pad, now)
    x, y, z, pad = tonumber(x), tonumber(y), math.floor(tonumber(z) or 0), math.floor(tonumber(pad) or 0)
    if x == nil or y == nil then return false end
    x, y = math.floor(x), math.floor(y)
    for _, a in ipairs(P.zones(now)) do
        if a.z == z and x >= a.x1 - pad and x <= a.x2 + pad and y >= a.y1 - pad and y <= a.y2 + pad then return true end
    end
    return false
end

-- A spot to send a resident to (day plan, job station): not in a pen, nor on the tile round it.
P.spotPad = 1
function P.offLimits(x, y, z, now) return P.at(x, y, z, P.spotPad, now) end

return P
