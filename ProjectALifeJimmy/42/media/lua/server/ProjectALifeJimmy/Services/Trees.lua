-- Trees on the server (the jobs spikes T1 and T5, and the woodcutter's felling, Residents/Felling.lua): what lies on the
-- ground round a tree, taking some of it off the ground, whether a tree is gone, and planting a young tree. Every game
-- call goes through J.call; nothing here needs a character.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local T = J.Trees or {}
J.Trees = T

local function server() return type(isServer) == "function" and isServer() == true end

-- The world items on the 3 x 3 squares round (x, y), each as fn(square, worldObject, fullType). fn returning true stops.
local function eachAround(cell, x, y, z, fn)
    for dx = -1, 1 do
        for dy = -1, 1 do
            local _, sq = J.call(cell, "getGridSquare", x + dx, y + dy, z)
            local _, list = J.call(sq, "getWorldObjects")
            local _, n = J.call(list, "size")
            for i = (tonumber((n)) or 0) - 1, 0, -1 do   -- (from the end: a removal doesn't skip the next one)
                local _, wo = J.call(list, "get", i)
                local _, item = J.call(wo, "getItem")
                local _, t = J.call(item, "getFullType")
                if type(t) == "string" and fn(sq, wo, t, item) == true then return end
            end
        end
    end
end

-- What a felled tree drops (IsoTree's wood: logs, branches, twigs, splinters, a sapling item; vanilla's item scripts).
-- Plain things with nothing of their own to keep, so taking them and making them again by type loses nothing.
T.dropTypes = { ["Base.Log"] = true, ["Base.LargeBranch"] = true, ["Base.TreeBranch2"] = true, ["Base.Twigs"] = true,
    ["Base.Splinters"] = true, ["Base.Sapling"] = true }

-- What lies on the squares round (x, y): fullType -> count. only: a set of types to count (nil: everything).
function T.groundCounts(cell, x, y, z, only)
    local counts = {}
    eachAround(cell, x, y, z, function(_, _, t)
        if only == nil or only[t] then counts[t] = (counts[t] or 0) + 1 end
    end)
    return counts
end

-- What `after` has more of than `before` (fullType -> count): what a fall dropped, leaving what lay there already.
function T.diff(after, before)
    local out = {}
    for t, n in pairs(after or {}) do
        local more = n - ((before or {})[t] or 0)
        if more > 0 then out[t] = more end
    end
    return out
end

-- Counts as text, by type name: "Base.Log x3, Base.Twigs x2", or "nothing".
function T.describe(counts)
    local names = {}
    for t, n in pairs(counts or {}) do if n > 0 then names[#names + 1] = t end end
    table.sort(names)
    local parts = {}
    for _, t in ipairs(names) do parts[#parts + 1] = t .. " x" .. counts[t] end
    return #parts > 0 and table.concat(parts, ", ") or "nothing"
end

-- Off the ground round (x, y): up to want[fullType] of each type (never a type outside T.dropTypes), as vanilla's item removal tool does it (the square's
-- transmitRemoveItemFromSquare tells the clients, removeWorldObject drops it here). Returns what was taken.
function T.takeGround(cell, x, y, z, want)
    local left, taken = {}, {}
    for t, n in pairs(want or {}) do if T.dropTypes[t] then left[t] = n end end
    eachAround(cell, x, y, z, function(sq, wo, t, item)
        if (left[t] or 0) > 0 then
            if server() then J.call(sq, "transmitRemoveItemFromSquare", wo) end
            J.call(sq, "removeWorldObject", wo)
            J.call(item, "setWorldItem", nil)
            left[t] = left[t] - 1
            taken[t] = (taken[t] or 0) + 1
        end
        return false
    end)
    return taken
end

-- A tree that fell (or was removed) is off its square: its object index is below 0.
function T.gone(tree)
    local _, index = J.call(tree, "getObjectIndex")
    return (tonumber((index)) or -1) < 0
end

function T.spriteName(tree)
    local _, sprite = J.call(tree, "getSprite")
    local _, name = J.call(sprite, "getName")
    return type(name) == "string" and name or nil
end

-- Why a young tree can't go on this square, or nil: it must be loaded, outdoors, dry, with no tree and nothing that
-- stops a person standing there.
function T.blocker(sq)
    if sq == nil then return "square not loaded" end
    local _, tree = J.call(sq, "getTree")
    if tree ~= nil then return "a tree is there" end
    if J.isWater(sq) then return "water" end
    local _, outside = J.call(sq, "isOutside")
    if outside ~= true then return "not outdoors" end
    local _, free = J.call(sq, "isFree", false)
    if free ~= true then return "something blocks it" end
    return nil
end

-- Does a sprite of this name exist?
function T.spriteExists(name)
    if type(getSprite) ~= "function" or type(name) ~= "string" then return false end
    local ok, sprite = pcall(getSprite, name)
    return ok and sprite ~= nil
end

-- A young tree made the way vanilla places a tree object (ISMoveableSpriteProps placing a tree-type tile: IsoTree.new,
-- AddTileObject, transmitCompleteItemToClients on a server, OnObjectAdded). Returns the tree, added, sent; or nil and why.
function T.plant(sq, spriteName)
    local okSprite, sprite = false, nil
    if type(getSprite) == "function" then okSprite, sprite = pcall(getSprite, spriteName) end
    local okTree, tree = false, nil
    if okSprite and sprite ~= nil and IsoTree ~= nil then okTree, tree = pcall(IsoTree.new, sq, sprite) end
    if not okTree or tree == nil then
        return nil, (not okSprite or sprite == nil) and "no such sprite" or IsoTree == nil and "no IsoTree class" or tostring(tree)
    end
    local added = J.call(sq, "AddTileObject", tree)
    local sent = server() and J.call(tree, "transmitCompleteItemToClients") or false
    if type(triggerEvent) == "function" then pcall(triggerEvent, "OnObjectAdded", tree) end
    return tree, added, sent
end

return T
