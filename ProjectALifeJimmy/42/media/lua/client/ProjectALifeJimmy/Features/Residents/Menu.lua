-- Right-click near an A-Life NPC: [A-Life Jimmy] > Invite <name>'s crew to live at > <base>.
-- Right-click inside a base with residents: send the crew away.
-- Right-click someone escorting you (My people's Escort me): [A-Life Jimmy] > <name> > Call back.
-- The server checks everything (allied, room, not fighting); in single player it runs here.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/TalkOrders"
local J = ProjectALifeJimmy

local Menu = { radius = 2 }
J.ResidentsMenu = Menu

local function send(player, command, args)
    if J.isMultiplayerClient() then
        sendClientCommand(player, J.MODULE, command, args)
    elseif J.commands[command] then
        J.commands[command](player, args)
    end
end

local function squareOf(player, worldObjects)
    local object = type(worldObjects) == "table" and worldObjects[1] or nil
    local ok, square = J.call(object, "getSquare")
    if ok and square ~= nil then return square end
    local _, own = J.call(player, "getSquare")
    return own
end

-- A-Life NPCs on the clicked square and its neighbours: { uid, record, shell } (with player, while Viewpoint builds its
-- menu: nobody there falls back to the people around them, J.Menu.shellsNear).
function Menu.npcsNear(square, player)
    local found = {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    for _, near in ipairs(J.Menu.shellsNear(square, Menu.radius, player)) do
        local record = actors and type(actors.read) == "function" and actors.read(near.uid) or nil
        found[#found + 1] = { uid = near.uid, record = record, shell = near.shell }
    end
    return found
end

-- Those near the click on an escort mission with this player (TalkOrders' RO.escortOf): the npcs, each with .mission.
function Menu.escortsNear(square, player, key)
    local out = {}
    for _, npc in ipairs(Menu.npcsNear(square, player)) do
        local mission = J.ResidentOrders.escortOf(npc.record, key)
        if mission ~= nil and mission.id ~= nil then
            npc.mission = mission
            out[#out + 1] = npc
        end
    end
    return out
end

-- Whom Invite is for, of those near the click (nearest first): the nearest who is neither a resident nor someone's A-Life
-- 1.5 companion, else the nearest companion (yours may move in). A companion walks at your side, so one is near most
-- clicks: the stranger clicked beside them comes first.
function Menu.inviteTarget(npcs)
    local R, companion = J.Residents, nil
    for _, npc in ipairs(npcs or {}) do
        if not R.residentOf(npc.record) then
            local memory = type(npc.record) == "table" and npc.record.memory or nil
            if not J.alifeCompanion(memory) then return npc end
            companion = companion or npc
        end
    end
    return companion
end

local function nameOf(npc, player)
    if player ~= nil then return (J.shownName(npc.record, player, J.t("IGUI_ALJ_Residents_Them"))) end
    return J.nameOf(npc.record, J.t("IGUI_ALJ_Residents_Them"))
end

function Menu.fill(playerNum, context, worldObjects, debugMenu)
    if not J.enabled("residents") then return end
    local player = getSpecificPlayer(playerNum)
    if player == nil then return end
    local B, R = J.BaseAreas, J.Residents
    local who = B.who(player)
    local bases = B.basesFor(who.key, who.faction, false)
    local square = squareOf(player, worldObjects)

    if #bases > 0 then
        local npc = Menu.inviteTarget(Menu.npcsNear(square, player))
        if npc ~= nil then
            do
                local option = context:addOption(J.t("ContextMenu_ALJ_Residents_InviteCrew", nameOf(npc, player)))
                local sub = ISContextMenu:getNew(context)
                context:addSubMenu(option, sub)
                for _, base in ipairs(bases) do
                    sub:addOption(base.name, player, function(p) send(p, "recruit", { uid = npc.uid, baseId = base.id }) end)
                end
                J.Menu.tieAll(sub, npc.shell)
                if debugMenu then
                    local dbg = debugMenu:addOption(J.t("ContextMenu_ALJ_Residents_Crew", nameOf(npc)))
                    local dsub = ISContextMenu:getNew(debugMenu)
                    debugMenu:addSubMenu(dbg, dsub)
                    dsub:addOption(J.t("ContextMenu_ALJ_Residents_MakeAllied"), player, function(p) send(p, "befriendCrew", { uid = npc.uid }) end)
                    for _, base in ipairs(bases) do
                        dsub:addOption(J.t("ContextMenu_ALJ_Residents_ForceInvite", base.name), player, function(p)
                            send(p, "recruit", { uid = npc.uid, baseId = base.id, force = true }) end)
                    end
                    J.Menu.tieAll(dsub, npc.shell)
                end
            end
        end
    end

    -- On an escort with you: their own entry with Call back, the escort's end as My people's (the server checks it's yours).
    local key = J.playerKey(player)
    for _, npc in ipairs(Menu.escortsNear(square, player, key)) do
        local option = context:addOption(nameOf(npc, player))
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(option, sub)
        sub:addOption(J.t("ContextMenu_ALJ_Residents_CallBack"), player, function(p)
            send(p, "missionRecall", { id = npc.mission.id, uid = npc.record and npc.record.uid or nil, notice = true }) end)
        J.Menu.tieAll(sub, npc.shell)
    end

    local okX, x = J.call(square, "getX")
    local okY, y = J.call(square, "getY")
    local base = okX and okY and B.baseAt(x, y, 0) or nil
    -- Admin: beds by hand, for when counting them fails (any base, lived in or not).
    if base and debugMenu then
        local now = base.bedsOverride and J.t("ContextMenu_ALJ_Residents_BedsNowSet", base.bedsOverride)
            or J.t("ContextMenu_ALJ_Residents_BedsNowCounted", tostring(base.beds or "?"))
        local option = debugMenu:addOption(J.t("ContextMenu_ALJ_Residents_BedsMenu", base.name, now))
        local sub = ISContextMenu:getNew(debugMenu)
        debugMenu:addSubMenu(option, sub)
        for _, n in ipairs({ 2, 4, 6, 8, 10, 12, 16, 20, 30 }) do
            sub:addOption(J.t("ContextMenu_ALJ_Residents_BedsSetTo", n), player, function(p) send(p, "baseBeds", { baseId = base.id, beds = n }) end)
        end
        sub:addOption(J.t("ContextMenu_ALJ_Residents_BedsCount"), player, function(p) send(p, "baseBeds", { baseId = base.id }) end)
    end
    if base and base.siteId and B.canManage(base, who.key, who.faction, who.admin) then
        context:addOption(J.t("ContextMenu_ALJ_Residents_Dismiss", base.name), player, function(p)
            send(p, "dismissResidents", { baseId = base.id })
        end)
        if debugMenu then
            debugMenu:addOption(J.t("ContextMenu_ALJ_Residents_FinishTraining", base.name), player, function(p)
                send(p, "finishTraining", { baseId = base.id }) end)
            -- (the base's Auto-schedule switch was a Debug entry here until S15c: it is the Schedule tab's button now)
        end
    end
end

J.Menu.provide(40, function(ctx)
    local parent = ctx.menu
    if parent then Menu.fill(ctx.playerNum, parent, ctx.worldObjects, ctx.debug()) end
end)

return Menu
