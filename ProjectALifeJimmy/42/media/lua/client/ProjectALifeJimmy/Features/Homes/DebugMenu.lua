-- Admin right-click > [A-Life Jimmy] Outposts & homes (debug): inspect the nearest
-- outpost, send a squad of its faction there, let incoming squads arrive now, or
-- have a nearby squad found a home.
-- MP sends admin-checked server commands; single player calls the feature.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
local J = ProjectALifeJimmy

local Menu = {}
J.HomesMenu = Menu

local function run(player, name, args)
    if J.isMultiplayerClient() then
        sendClientCommand(player, J.MODULE, "homes_" .. name, args or {})
        return
    end
    local feature = J.Homes
    if feature == nil or feature.debug[name] == nil then
        J.log("homes debug unavailable (server feature not loaded)")
        return
    end
    feature.debug[name](player, args)
end

local function clicked(worldObjects, player)
    local object = type(worldObjects) == "table" and worldObjects[1] or nil
    local _, square = J.call(object, "getSquare")
    local okX, x = J.call(square, "getX")
    local okY, y = J.call(square, "getY")
    if okX and okY then return x, y end
    return player:getX(), player:getY()
end

function Menu.fill(playerNum, context, worldObjects)
    local player = getSpecificPlayer(playerNum)
    if player == nil or not J.debugMenuAllowed(player) then return end
    local label = J.t("ContextMenu_ALJ_Homes_Menu")
    if not J.enabled("homes") then label = J.t("ContextMenu_ALJ_FeatureOff", label) end
    local root = context:addOption(label)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(root, sub)
    sub:addOption(J.t("ContextMenu_ALJ_Homes_Info"), player, run, "info")
    sub:addOption(J.t("ContextMenu_ALJ_Homes_Send"), player, run, "send")
    sub:addOption(J.t("ContextMenu_ALJ_Homes_Arrive"), player, run, "arrive")
    sub:addOption(J.t("ContextMenu_ALJ_Homes_Found"), player, run, "found")
    local cx, cy = clicked(worldObjects, player)
    sub:addOption(J.t("ContextMenu_ALJ_Homes_FoundThis"), player, run, "foundThis", { x = math.floor(cx), y = math.floor(cy) })
    sub:addOption(J.t("ContextMenu_ALJ_Homes_Man"), player, run, "man")
end

J.Menu.provide(92, function(ctx)
    local parent = ctx.debug()
    if parent then Menu.fill(ctx.playerNum, parent, ctx.worldObjects) end
end)

return Menu
