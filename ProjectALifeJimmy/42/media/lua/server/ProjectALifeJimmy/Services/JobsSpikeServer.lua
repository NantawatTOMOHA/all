-- The jobs spikes' server side (client Services/JobsSpikeMenu.lua), each run where the farming and world changes run
-- (single player, the server), with no character: T1, a tree felled, logging what the tree was, how it went and what it
-- dropped; T4, a harvest put straight into a container; T5, a young tree planted on a cleared square.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Trees"
local J = ProjectALifeJimmy

local JSS = J.JobsSpikeServer or {}
J.JobsSpikeServer = JSS
JSS.axeHit = 700      -- Damage(f) takes f x 0.05: an axe's TreeDamage 35
JSS.maxHits = 40
-- T4: vanilla's tomato harvest (farming_vegetableconf_vegetables.lua: vegetableName Base.Tomato, minVeg 4)
JSS.harvestType = "Base.Tomato"
JSS.harvestCount = 4
-- T5: the youngest stage of a pine (WorldGen features/tree/pine_sapling.lua; erosion's NatureTrees grows
-- e_virginiapine_1_<stage>)
JSS.saplingSprite = "e_virginiapine_1_0"

local function isServerSide() return type(isServer) == "function" and isServer() == true end

local function squareAt(args)
    local okCell, cell = pcall(getCell)
    local x, y, z = math.floor(tonumber(args.x) or 0), math.floor(tonumber(args.y) or 0), math.floor(tonumber(args.z) or 0)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
    return sq, x, y, z, okCell and cell or nil
end

-- What lies on the squares around (x, y): "Base.Log x3, Base.Twigs x2, ...".
function JSS.dropsAround(cell, x, y, z)
    return J.Trees.describe(J.Trees.groundCounts(cell, x, y, z))
end

function JSS.fell(player, args)
    local okCell, cell = pcall(getCell)
    local x, y, z = math.floor(tonumber(args.x) or 0), math.floor(tonumber(args.y) or 0), math.floor(tonumber(args.z) or 0)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
    local _, tree = J.call(sq, "getTree")
    if tree == nil then
        J.log(string.format("jobs spike: fell %d,%d,%d - no tree there (square %s)", x, y, z, sq == nil and "not loaded" or "loaded"))
        return
    end
    local _, size = J.call(tree, "getSize")
    local _, hp = J.call(tree, "getHealth")
    local _, logs = J.call(tree, "getLogYield")
    local _, sprite = J.call(tree, "getSprite")
    local _, name = J.call(sprite, "getName")
    local before = JSS.dropsAround(cell, x, y, z)
    local hits = 0
    if args.how == "topple" then
        J.call(tree, "toppleTree")
    else
        while hits < JSS.maxHits do
            local _, index = J.call(tree, "getObjectIndex")
            if (tonumber(index) or -1) < 0 then break end
            J.call(tree, "Damage", JSS.axeHit)
            hits = hits + 1
        end
    end
    local _, index = J.call(tree, "getObjectIndex")
    local gone = (tonumber(index) or -1) < 0
    local server = type(isServer) == "function" and isServer() == true
    if gone and not server then J.call(sq, "playSound", "FallingTree") end   -- (single player: the topple with no one is silent)
    J.log(string.format("jobs spike: fell %d,%d,%d (%s) - %s, size %s, health %s, logs %s: %s after %d hit(s); on the ground before: %s; after: %s",
        x, y, z, server and "server" or "single player", tostring(name), tostring(size), tostring(hp), tostring(logs),
        gone and "GONE" or "still standing", hits, before, JSS.dropsAround(cell, x, y, z)))
end

-- The first container on the square, and what holds it ("crate on carpentry_01_16").
function JSS.containerOn(sq)
    local _, objects = J.call(sq, "getObjects")
    local _, n = J.call(objects, "size")
    for i = 0, (tonumber(n) or 0) - 1 do
        local _, object = J.call(objects, "get", i)
        local _, container = J.call(object, "getContainer")
        if container ~= nil then
            local _, kind = J.call(container, "getType")
            local _, sprite = J.call(object, "getSprite")
            local _, name = J.call(sprite, "getName")
            return container, tostring(kind) .. " on " .. tostring(name)
        end
    end
    return nil
end

local function countIn(container)
    local _, items = J.call(container, "getItems")
    local _, n = J.call(items, "size")
    return tonumber(n) or 0
end

-- T4: the harvest's items made one by one into the container, each sent to clients the way the stores' moves are
-- (Manage.lua add: AddItem, then sendAddItemToContainer on a server).
function JSS.harvest(player, args)
    local sq, x, y, z = squareAt(args)
    local container, what = JSS.containerOn(sq)
    if container == nil then
        J.log(string.format("jobs spike: harvest %d,%d,%d - no container there (square %s)", x, y, z, sq == nil and "not loaded" or "loaded"))
        return
    end
    local server = isServerSide()
    local before, made, sent = countIn(container), 0, 0
    for _ = 1, JSS.harvestCount do
        local ok, item = J.call(container, "AddItem", JSS.harvestType)
        if ok and item ~= nil and item ~= false then
            made = made + 1
            if server and type(sendAddItemToContainer) == "function" and pcall(sendAddItemToContainer, container, item) then sent = sent + 1 end
        end
    end
    J.log(string.format("jobs spike: harvest %d,%d,%d (%s) - into %s: %s x%d made, %d sent to clients; it held %d item(s), now %d",
        x, y, z, server and "server" or "single player", what, JSS.harvestType, made, sent, before, countIn(container)))
end

-- Why a young tree can't go on this square, or nil: it must be loaded, outdoors, dry, with no tree and nothing that
-- stops a person standing there.
function JSS.blocker(sq) return J.Trees.blocker(sq) end   -- (Trees.lua)

-- T5: a young tree made the way vanilla places a tree object (ISMoveableSpriteProps placing a tree-type tile: IsoTree.new,
-- AddTileObject, transmitCompleteItemToClients on a server, OnObjectAdded). Whether erosion then grows it is the question.
function JSS.plant(player, args)
    local sq, x, y, z = squareAt(args)
    local why = JSS.blocker(sq)
    if why ~= nil then
        J.log(string.format("jobs spike: plant %d,%d,%d - not planted: %s", x, y, z, why))
        return
    end
    local server = isServerSide()
    local tree, added, sent = J.Trees.plant(sq, JSS.saplingSprite)
    if tree == nil then
        J.log(string.format("jobs spike: plant %d,%d,%d - no tree made from %s: %s", x, y, z, JSS.saplingSprite, tostring(added)))
        return
    end
    local name = J.Trees.spriteName(tree)
    local _, size = J.call(tree, "getSize")
    local _, hp = J.call(tree, "getHealth")
    local _, logs = J.call(tree, "getLogYield")
    local _, index = J.call(tree, "getObjectIndex")
    J.log(string.format("jobs spike: plant %d,%d,%d (%s) - IsoTree %s, size %s, health %s, logs %s: %s (object index %s), %s",
        x, y, z, server and "server" or "single player", tostring(name or JSS.saplingSprite), tostring(size), tostring(hp), tostring(logs),
        added and "added" or "NOT added", tostring(index), server and (sent and "sent to clients" or "NOT sent to clients") or "no clients to send to"))
end

J.command("jobspike_fell", function(player, args)
    if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
    local ok, err = pcall(JSS.fell, player, type(args) == "table" and args or {})
    if not ok then J.log("jobs spike: fell failed: " .. tostring(err)) end
end)

J.command("jobspike_harvest", function(player, args)
    if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
    local ok, err = pcall(JSS.harvest, player, type(args) == "table" and args or {})
    if not ok then J.log("jobs spike: harvest failed: " .. tostring(err)) end
end)

J.command("jobspike_plant", function(player, args)
    if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
    local ok, err = pcall(JSS.plant, player, type(args) == "table" and args or {})
    if not ok then J.log("jobs spike: plant failed: " .. tostring(err)) end
end)

return JSS
