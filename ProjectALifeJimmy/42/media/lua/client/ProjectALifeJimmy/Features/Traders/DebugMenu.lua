-- Admin: [A-Life Jimmy] > Debug > Traders: send a party to your nearest base now (any stock type), send refugees now (the
-- beds still count), send them off, remove them at once (even in view), restock them, dump the state to the console.
-- MP sends admin-checked server commands (server/.../Traders/Visits.lua, Refugees.lua); single player runs the same handler.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/TraderGoods"
local J = ProjectALifeJimmy

J.Menu.provide(96, function(ctx)
    local debug = ctx.debug()
    if debug == nil then return end
    local option = debug:addOption(J.t("ContextMenu_ALJ_Traders_Menu"))
    local sub = ISContextMenu:getNew(debug)
    debug:addSubMenu(option, sub)
    local send = sub:addOption(J.t("ContextMenu_ALJ_Traders_Now"), ctx.player, function(p) J.Menu.run(p, "traders_now") end)
    local kinds = ISContextMenu:getNew(sub)
    sub:addSubMenu(send, kinds)
    kinds:addOption(J.t("ContextMenu_ALJ_Traders_AnyKind"), ctx.player, function(p) J.Menu.run(p, "traders_now") end)
    for _, archetype in ipairs(J.TraderGoods.order) do
        kinds:addOption(J.t("IGUI_ALJ_Traders_Archetype_" .. archetype), ctx.player, function(p) J.Menu.run(p, "traders_now", { archetype = archetype }) end)
    end
    kinds:addOption(J.t("ContextMenu_ALJ_Traders_Alone"), ctx.player, function(p) J.Menu.run(p, "traders_now", { party = 1 }) end)
    sub:addOption(J.t("ContextMenu_ALJ_Traders_Refugees"), ctx.player, function(p) J.Menu.run(p, "traders_refugees") end)
    sub:addOption(J.t("ContextMenu_ALJ_Traders_Leave"), ctx.player, function(p) J.Menu.run(p, "traders_leave") end)
    sub:addOption(J.t("ContextMenu_ALJ_Traders_Purge"), ctx.player, function(p) J.Menu.run(p, "traders_purge") end)
    sub:addOption(J.t("ContextMenu_ALJ_Traders_Restock"), ctx.player, function(p) J.Menu.run(p, "traders_restock") end)
    sub:addOption(J.t("ContextMenu_ALJ_Traders_Dump"), ctx.player, function(p) J.Menu.run(p, "traders_dump") end)
end)
