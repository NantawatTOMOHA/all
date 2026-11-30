-- Admin: [A-Life Jimmy] > Debug > Spawn recruits > <how many> > <base>: survivors spawned beside you move into that base as
-- residents at once (server Residents/DebugRecruits.lua: the forced invite's path). With no base of yours: Spawn recruits
-- says a base is needed, and Spawn an allied group > <how many> leaves them beside you, allied, to invite later.
-- MP sends the admin-checked server command; single player runs the same handler.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy

local Menu = J.DebugRecruitsMenu or {}
J.DebugRecruitsMenu = Menu

function Menu.sizeLabel(n)
    if n == 1 then return J.t("ContextMenu_ALJ_Residents_SpawnOne") end
    return J.t("ContextMenu_ALJ_Residents_SpawnMany", n)
end

local function tooltip(option, text)
    if ISToolTip == nil or option == nil then return end
    local ok, tip = pcall(function() return ISToolTip:new() end)
    if not ok or tip == nil then return end
    pcall(function() tip:initialise() end)
    tip.description = text
    option.toolTip = tip
end

-- The sizes under option; pick(n) runs for one, or each size opens list(n, menu) when given.
local function sizes(parent, option, player, pick, list)
    local sub = ISContextMenu:getNew(parent)
    parent:addSubMenu(option, sub)
    for _, n in ipairs(J.Residents.debugRecruitSizes) do
        if list then
            local size = sub:addOption(Menu.sizeLabel(n))
            local bases = ISContextMenu:getNew(sub)
            sub:addSubMenu(size, bases)
            list(n, bases)
        else
            sub:addOption(Menu.sizeLabel(n), player, function(p) pick(p, n) end)
        end
    end
    return sub
end

function Menu.fill(ctx)
    if not J.enabled("residents") then return end
    local debug = ctx.debug()
    if debug == nil then return end
    local B = J.BaseAreas
    local who = B.who(ctx.player)
    local bases = B.basesFor(who.key, who.faction, false)
    local recruit = debug:addOption(J.t("ContextMenu_ALJ_Residents_SpawnRecruits"))
    if #bases == 0 then
        recruit.notAvailable = true
        tooltip(recruit, J.t("IGUI_ALJ_Residents_SpawnNeedsBase"))
        local allied = debug:addOption(J.t("ContextMenu_ALJ_Residents_SpawnAllied"))
        tooltip(allied, J.t("IGUI_ALJ_Residents_SpawnAlliedTip"))
        sizes(debug, allied, ctx.player, function(p, n) J.Menu.run(p, "debugRecruits", { count = n }) end)
        return
    end
    tooltip(recruit, J.t("IGUI_ALJ_Residents_SpawnRecruitsTip"))
    sizes(debug, recruit, ctx.player, nil, function(n, list)
        for _, base in ipairs(bases) do
            list:addOption(base.name, ctx.player, function(p) J.Menu.run(p, "debugRecruits", { count = n, baseId = base.id }) end)
        end
    end)
end

-- (41: right after Residents' own debug entries, a crew's Make allied / Invite and a base's beds)
J.Menu.provide(41, function(ctx) Menu.fill(ctx) end)

return Menu
