-- Admin: [A-Life Jimmy] > Debug > Expeditions: send an expedition from the
-- nearest outpost, or bring its expeditions home now.
-- MP sends admin-checked server commands; single player runs the same handler.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
local J = ProjectALifeJimmy

J.Menu.provide(93, function(ctx)
    local debug = ctx.debug()
    if debug == nil then return end
    local option = debug:addOption(J.t("ContextMenu_ALJ_Expeditions_Menu"))
    local sub = ISContextMenu:getNew(debug)
    debug:addSubMenu(option, sub)
    sub:addOption(J.t("ContextMenu_ALJ_Expeditions_Send"), ctx.player, function(p) J.Menu.run(p, "expeditions_send") end)
    sub:addOption(J.t("ContextMenu_ALJ_Expeditions_Recall"), ctx.player, function(p) J.Menu.run(p, "expeditions_recall") end)
end)
