-- Player factions: vanilla multiplayer factions (the Factions tab), for standing.
-- Faction.getPlayerFaction(player) -> faction with getName / getTag / getOwner /
-- getPlayers (usernames). Single player has none.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local P = {}
J.PlayerFactions = P

local function playerObject(key)
    if type(getPlayerFromUsername) ~= "function" then return nil end
    local ok, player = pcall(getPlayerFromUsername, key)
    return ok and player or nil
end

-- The vanilla faction this player (key = username) belongs to: name, faction object.
function P.of(key)
    if key == nil or Faction == nil or type(Faction.getPlayerFaction) ~= "function" then return nil end
    local player = playerObject(key)
    local ok, faction = pcall(Faction.getPlayerFaction, player or key)
    if not ok or faction == nil then return nil end
    local _, name = J.call(faction, "getName")
    if type(name) ~= "string" or name == "" then return nil end
    return name, faction
end

-- Every member's username (owner included).
function P.members(faction)
    local out, seen = {}, {}
    local _, owner = J.call(faction, "getOwner")
    if type(owner) == "string" and owner ~= "" then out[#out + 1] = owner seen[owner] = true end
    local okList, list = J.call(faction, "getPlayers")
    local _, size = J.call(okList and list or nil, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local name = list:get(i)
        if type(name) == "string" and not seen[name] then out[#out + 1] = name seen[name] = true end
    end
    return out
end

function P.tag(faction)
    local _, tag = J.call(faction, "getTag")
    return type(tag) == "string" and tag ~= "" and tag or nil
end

return P
