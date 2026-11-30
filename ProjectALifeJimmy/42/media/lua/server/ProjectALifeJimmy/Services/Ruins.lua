-- Ruins service: where outposts fell and what they left standing.
-- Written by the Ruins feature, read by Homes (founding and annexing prefer ruins).
--   ruins[siteId] = { x, y, bounds, presetId, class, factionId, stage, fellHours,
--                     props, claimedBy }
--   stashed[siteId] = props moved off a dying outpost (so A-Life leaves them standing)
--   stage[siteId] = growth stage reached (from the "outpostGrew" event)

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Ruins = { KEY = "ProjectALifeJimmy.Ruins" }
J.RuinsService = Ruins

function Ruins.data()
    local data = ModData.getOrCreate(Ruins.KEY)
    for _, key in ipairs({ "ruins", "stashed", "stage" }) do
        data[key] = type(data[key]) == "table" and data[key] or {}
    end
    return data
end

-- Unclaimed ruins within radius of (x, y), nearest first. filter(ruin) may reject.
function Ruins.near(x, y, radius, filter)
    local result = {}
    for id, ruin in pairs(Ruins.data().ruins) do
        if type(ruin) == "table" and ruin.claimedBy == nil then
            local dx, dy = (tonumber(ruin.x) or 0) - x, (tonumber(ruin.y) or 0) - y
            local d2 = dx * dx + dy * dy
            if d2 <= radius * radius and (filter == nil or filter(ruin)) then
                result[#result + 1] = { id = id, ruin = ruin, d2 = d2 }
            end
        end
    end
    table.sort(result, function(a, b) return a.d2 < b.d2 end)
    return result
end

function Ruins.claim(ruinId, siteId)
    local ruin = Ruins.data().ruins[ruinId]
    if type(ruin) == "table" then ruin.claimedBy = siteId end
end

-- The site that claimed a ruin is gone without leaving ruins of its own: the ruin is on offer again. True if it was
-- that site's to give back.
function Ruins.release(ruinId, siteId)
    local ruin = Ruins.data().ruins[ruinId]
    if type(ruin) ~= "table" or ruin.claimedBy == nil or ruin.claimedBy ~= siteId then return false end
    ruin.claimedBy = nil
    return true
end

J.on("outpostGrew", function(event)
    if type(event) == "table" and event.siteId ~= nil then
        Ruins.data().stage[event.siteId] = tonumber(event.stage) or 0
    end
end)

return Ruins
