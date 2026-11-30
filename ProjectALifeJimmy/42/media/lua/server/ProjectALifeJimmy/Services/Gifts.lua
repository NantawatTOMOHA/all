-- Gifts service: what an item is worth as a gift, and the daily goodwill cap.
-- Shared by outpost donations (items left in crates) and hand gifts (talk).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/GiftWorth"
local J = ProjectALifeJimmy

local G = { KEY = "ProjectALifeJimmy.Gifts", dailyCap = 40 }
J.GiftsService = G

local W = J.GiftWorth
G.value, G.ammoPerBox, G.kind, G.worth = W.value, W.ammoPerBox, W.kind, W.worth   -- (the old names, still used)

function G.data()
    local data = ModData.getOrCreate(G.KEY)
    data.given = type(data.given) == "table" and data.given or {}   -- key:faction:day -> points
    return data
end

local function capKey(key, factionId) return tostring(key) .. ":" .. tostring(factionId) .. ":" .. math.floor(J.worldHours() / 24) end

-- Points this player can still earn from gifts to this faction today.
function G.left(key, factionId)
    return math.max(0, G.dailyCap - (tonumber(G.data().given[capKey(key, factionId)]) or 0))
end

-- How much of `points` this player may still earn from gifts to this faction today (and count it).
function G.allow(key, factionId, points)
    local data = G.data()
    local slot = capKey(key, factionId)
    local give = math.min(math.max(0, G.dailyCap - (tonumber(data.given[slot]) or 0)), tonumber(points) or 0)
    if give > 0 then data.given[slot] = (tonumber(data.given[slot]) or 0) + give end
    return give
end

return G
