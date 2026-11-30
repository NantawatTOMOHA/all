-- Standing debug (admins): right-click near an A-Life NPC > [A-Life Jimmy] > Debug (admin) >
-- <faction>: set my standing > Allied / Friendly / Neutral / Wary / Hostile.
-- The server sets the points for that level (Standing.lua, F.debugSet).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
local J = ProjectALifeJimmy

local D = { radius = 3, levels = { { "allied", "IGUI_ALJ_Standing_Level_Allied" }, { "friendly", "IGUI_ALJ_Standing_Level_Friendly" },
    { "neutral", "IGUI_ALJ_Standing_Level_Neutral" }, { "careful", "IGUI_ALJ_Standing_Level_Wary" }, { "hostile", "IGUI_ALJ_Standing_Level_Hostile" } } }
J.StandingDebugMenu = D

local function send(player, command, args)
    if J.isMultiplayerClient() then sendClientCommand(player, J.MODULE, command, args)
    elseif J.commands[command] then J.commands[command](player, args) end
end

local function factionName(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    return ok and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or tostring(factionId)
end

-- Factions of the A-Life NPCs near the clicked square: { { id, name } }, one each.
function D.factionsNear(square)
    local out, seen = {}, {}
    local okX, x = J.call(square, "getX")
    local okY, y = J.call(square, "getY")
    local _, z = J.call(square, "getZ")
    local okCell, cell = pcall(getCell)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if not (okX and okY and okCell) or actors == nil then return out end
    for dx = -D.radius, D.radius do
        for dy = -D.radius, D.radius do
            local _, sq = J.call(cell, "getGridSquare", x + dx, y + dy, z or 0)
            local _, moving = J.call(sq, "getMovingObjects")
            local _, size = J.call(moving, "size")
            for i = 0, (tonumber(size) or 0) - 1 do
                local _, data = J.call(moving:get(i), "getModData")
                local uid = type(data) == "table" and data.ProjectALifeUID or nil
                local record = type(uid) == "string" and actors.read(uid) or nil
                local factionId = record and record.factionId
                if factionId and not seen[factionId] then
                    seen[factionId] = true
                    out[#out + 1] = { id = factionId, name = factionName(factionId) }
                end
            end
        end
    end
    return out
end

J.Menu.provide(92, function(ctx)
    local debug = ctx.debug and ctx.debug()
    if debug == nil then return end
    local player = getSpecificPlayer(ctx.playerNum)
    local object = type(ctx.worldObjects) == "table" and ctx.worldObjects[1] or nil
    local _, square = J.call(object, "getSquare")
    if square == nil then _, square = J.call(player, "getSquare") end
    for _, faction in ipairs(D.factionsNear(square)) do
        local option = debug:addOption(J.t("ContextMenu_ALJ_Standing_SetMine", faction.name))
        local sub = ISContextMenu:getNew(debug)
        debug:addSubMenu(option, sub)
        for _, level in ipairs(D.levels) do
            sub:addOption(J.t(level[2]), player, function(p) send(p, "standingSet", { factionId = faction.id, label = level[1] }) end)
        end
    end
end)

return D
