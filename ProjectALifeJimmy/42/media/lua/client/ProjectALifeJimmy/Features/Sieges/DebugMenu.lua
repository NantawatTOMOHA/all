-- Admin: [A-Life Jimmy] > Debug > Sieges: the nearest off-screen group that is
-- hostile enough attacks the nearest outpost now (defenders must be off-screen).
-- MP sends admin-checked server commands; single player runs the same handler.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
local J = ProjectALifeJimmy

J.Menu.provide(95, function(ctx)
    local debug = ctx.debug()
    if debug == nil then return end
    local option = debug:addOption(J.t("ContextMenu_ALJ_Sieges_Menu"))
    local sub = ISContextMenu:getNew(debug)
    debug:addSubMenu(option, sub)
    sub:addOption(J.t("ContextMenu_ALJ_Sieges_Now"), ctx.player, function(p) J.Menu.run(p, "sieges_now") end)
    sub:addOption(J.t("ContextMenu_ALJ_Sieges_Base"), ctx.player, function(p) J.Menu.run(p, "sieges_base") end)
end)
