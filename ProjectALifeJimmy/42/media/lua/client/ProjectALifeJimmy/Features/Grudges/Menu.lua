-- Admin right-click > [A-Life Jimmy] Grudges: clear your own grudges, or
-- everyone's (including outposts stock A-Life turned hostile over a theft).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/Grudges/Grudges"
local J = ProjectALifeJimmy

local Menu = {}
J.GrudgesMenu = Menu

local function clear(player, all)
    if J.isMultiplayerClient() then
        sendClientCommand(player, J.MODULE, "clearGrudges", { all = all })
        return
    end
    local keys = all and J.Grudges.allGrudgeKeys() or { J.playerKey(player) or "?" }
    local counts = J.Grudges.clear(keys, "local", all)
    pcall(function() player:setHaloNote(J.t("IGUI_ALJ_Grudges_Cleared", counts.factions, counts.npcs, counts.outposts),
        200, 220, 120, 300) end)
end

function Menu.fill(playerNum, context)
    local player = getSpecificPlayer(playerNum)
    if player == nil or not J.debugMenuAllowed(player) then return end
    local root = context:addOption(J.t("ContextMenu_ALJ_Grudges"))
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(root, sub)
    sub:addOption(J.t("ContextMenu_ALJ_Grudges_ClearMine"), player, clear, false)
    sub:addOption(J.t("ContextMenu_ALJ_Grudges_ClearAll"), player, clear, true)
end

J.Menu.provide(96, function(ctx)
    local parent = ctx.debug()
    if parent then Menu.fill(ctx.playerNum, parent) end
end)

return Menu
