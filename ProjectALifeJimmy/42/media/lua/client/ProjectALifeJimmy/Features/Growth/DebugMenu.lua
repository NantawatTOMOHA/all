-- Admin: [A-Life Jimmy] > Debug > Outpost growth: grow the nearest outpost one stage now
-- (ignores supplies and players; tile checks still apply), or give it supplies.
-- MP sends admin-checked server commands; single player runs the same handler.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
local J = ProjectALifeJimmy

J.Menu.provide(94, function(ctx)
    local debug = ctx.debug()
    if debug == nil then return end
    local option = debug:addOption(J.t("ContextMenu_ALJ_Growth_Menu"))
    local sub = ISContextMenu:getNew(debug)
    debug:addSubMenu(option, sub)
    sub:addOption(J.t("ContextMenu_ALJ_Growth_Grow"), ctx.player, function(p) J.Menu.run(p, "growth_grow") end)
    sub:addOption(J.t("ContextMenu_ALJ_Growth_Supplies"), ctx.player, function(p) J.Menu.run(p, "growth_supplies") end)
end)
