-- Admin: right-click an NPC > [A-Life Jimmy] > Debug > "Why isn't <name> moving?" (shared Services/NpcReport.lua).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/NpcReport"
local J = ProjectALifeJimmy

local function npcsNear(square, radius, player)
    local found = {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return found end
    for _, near in ipairs(J.Menu.shellsNear(square, radius, player)) do
        local record = actors.read(near.uid)
        if record then found[#found + 1] = { uid = near.uid, name = J.nameOf(record, near.uid), shell = near.shell } end
    end
    return found
end

J.Menu.provide(91, function(ctx)
    local debug = ctx.debug()
    if debug == nil then return end
    for _, npc in ipairs(npcsNear(ctx.square, 2, ctx.player)) do
        J.Menu.tie(debug:addOption(J.t("ContextMenu_ALJ_NpcReport_Why", npc.name), ctx.player, function(p) J.NpcReport.run(p, npc.uid) end), npc.shell)
    end
end)
