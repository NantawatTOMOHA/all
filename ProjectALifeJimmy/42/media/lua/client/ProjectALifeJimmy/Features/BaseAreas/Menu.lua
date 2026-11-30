-- Right-click menu for bases (anyone): [A-Life Jimmy] Bases > Base manager (the window,
-- Manager.lua, has everything: bases, land, buildings, posts, stores), plus quick actions
-- on what you clicked: mark this building Main or Quarters (its footprint comes from the
-- game), just this room as Quarters, guard post / body dump on this tile, this container as a store (Store > a kind). Anything in the
-- grounds that isn't a marked building is the yard.
-- Edits go to the server (checked there); in single player they run here.

require "ISUI/ISModalDialog"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/BaseAreas/SelectTool"
local J = ProjectALifeJimmy

local Menu = {}
J.BaseAreaMenu = Menu

local buildingRoles = { "main", "quarters" }
local roleHelp = {
    main = "IGUI_ALJ_BaseMenu_RoleMain",
    quarters = "IGUI_ALJ_BaseMenu_RoleQuarters",
}

-- The footprint of the building on this square (from the game's BuildingDef), or nil.
local function buildingRect(square)
    local _, building = J.call(square, "getBuilding")
    local _, def = J.call(building, "getDef")
    local okX, x1 = J.call(def, "getX")
    local okY, y1 = J.call(def, "getY")
    local okX2, x2 = J.call(def, "getX2")
    local okY2, y2 = J.call(def, "getY2")
    if not (okX and okY and okX2 and okY2 and tonumber(x1) and tonumber(x2)) then return nil end
    return { x1 = math.floor(x1), y1 = math.floor(y1), x2 = math.floor(x2), y2 = math.floor(y2) }
end
Menu.buildingRect = buildingRect

local function clickedSquare(worldObjects)
    local object = type(worldObjects) == "table" and worldObjects[1] or nil
    local _, square = J.call(object, "getSquare")
    return square
end

-- The first container among the right-clicked objects: its square, or nil.
local function clickedContainer(worldObjects)
    for _, object in ipairs(type(worldObjects) == "table" and worldObjects or {}) do
        local _, count = J.call(object, "getContainerCount")
        if (tonumber(count) or 0) > 0 then
            local _, square = J.call(object, "getSquare")
            local okX, x = J.call(square, "getX")
            local okY, y = J.call(square, "getY")
            local _, z = J.call(square, "getZ")
            if okX and okY then return math.floor(x), math.floor(y), math.floor(tonumber(z) or 0) end
        end
    end
    return nil
end
Menu.clickedContainer = clickedContainer

-- ", 8 beds in quarters" / ", 12 beds (max)" at the resident limit.
function Menu.bedsLine(beds)
    local cap = tonumber(J.opt("Base_MaxResidents", 12)) or 12
    if beds >= cap then return J.t("IGUI_ALJ_BaseMenu_BedsMax", cap) end
    return J.t("IGUI_ALJ_BaseMenu_Beds", beds)
end

-- Every base edit goes through here (the right-click menus, the Bases section's menus and its placing tools); the
-- "basesEdited" event then tells My people its report is out of date (it asks for a fresh one once the frame's edits
-- are sent, after this command).
function Menu.send(player, args)
    if J.isMultiplayerClient() then
        sendClientCommand(player, J.MODULE, "base", args)
    else
        J.BaseAreas.handle(player, args)
    end
    J.emit("basesEdited", args)
end

-- The tile that was right-clicked, else the player's own.
local function clickedTile(player, worldObjects)
    local object = type(worldObjects) == "table" and worldObjects[1] or nil
    local _, square = J.call(object, "getSquare")
    local okX, x = J.call(square, "getX")
    local okY, y = J.call(square, "getY")
    local _, z = J.call(square, "getZ")
    if okX and okY then return math.floor(x), math.floor(y), math.floor(tonumber(z) or 0) end
    return math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
end

local function prompt(title, default, onText)
    local modal = ISTextBox:new(0, 0, 300, 150, title, default, nil, function(_, button)
        if button.internal ~= "OK" then return end
        local text = button.parent.entry:getText()
        onText((text ~= nil and text ~= "") and text or default)
    end)
    modal:initialise()
    modal:addToUIManager()
end
Menu.prompt = prompt

-- Store >: one line per kind ("Food store (on)") that turns it on or off for this container, and
-- "Not a store" when it is one.
function Menu.storeMenu(sub, player, base, cx, cy, cz)
    local K = J.StoreKinds
    local st = J.BaseAreas.storeAt(base, cx, cy, cz)
    local kinds = st and type(st.kinds) == "table" and st.kinds or {}
    local option = sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_Store"))
    local menu = ISContextMenu:getNew(sub)
    sub:addSubMenu(option, menu)
    for _, k in ipairs(K.order) do
        local on = kinds[k] == true
        if on or K.offered(k) then menu:addOption(J.t("ContextMenu_ALJ_BaseMenu_StoreKind", J.t(K.nameKeys[k])) .. (on and J.t("ContextMenu_ALJ_BaseMenu_StoreOnSuffix") or ""),
            player, function(p) Menu.send(p, { op = "store", baseId = base.id, x = cx, y = cy, z = cz, kind = k, on = not on }) end) end
    end
    if st then
        menu:addOption(J.t("ContextMenu_ALJ_BaseMenu_StoreNone"), player, function(p)
            Menu.send(p, { op = "store", baseId = base.id, x = cx, y = cy, z = cz, kind = "all", on = false }) end)
    end
    return menu
end

-- Just the room you clicked as quarters (the crew lives and sleeps in it; its beds decide how many), or unmark it.
-- A room on another floor: go up to that floor and right-click there. Returns the option added, or nil.
function Menu.roomOptions(sub, player, base, x, y, z)
    local roomAt = J.BaseManager and J.BaseManager.roomAt
    local room = type(roomAt) == "function" and roomAt(x, y, z) or nil
    if room == nil or base == nil then return nil end
    local shown = J.t("IGUI_ALJ_BaseManager_RoomOnFloor", room.name or J.t("IGUI_ALJ_BaseManager_ThisRoom"), room.z + 1)
    local a = J.BaseAreas.roomArea(base.id, room)
    if a then
        return sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_UnmarkRoom", shown), player, function(p) Menu.send(p, { op = "remove", id = a.id }) end)
    end
    return sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_RoomQuarters", shown), player, function(p)
        Menu.send(p, { op = "addArea", baseId = base.id, role = "quarters", x1 = room.x1, y1 = room.y1, x2 = room.x2, y2 = room.y2,
            roomId = room.id, roomName = room.name, z = room.z })
    end)
end

function Menu.fill(playerNum, context, worldObjects)
    local player = getSpecificPlayer(playerNum)
    if player == nil or not J.BaseAreas.inUse() then return end
    local B = J.BaseAreas
    local who = B.who(player)
    local x, y, z = clickedTile(player, worldObjects)

    local root = context:addOption(J.t("ContextMenu_ALJ_BaseMenu_Bases"))
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(root, sub)

    local base, area = B.baseAt(x, y, 0)
    local mine = base and B.canManage(base, who.key, who.faction, who.admin)
    -- (My people opens on its Bases section: the Residents feature's window listens)
    sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_Manager"), nil, function() J.emit("openBasesManager") end)
    local info = sub:addOption(base and J.t("ContextMenu_ALJ_BaseMenu_Here", base.name, B.roleNames[B.roleAt(x, y)] or area.role,
        B.ownerLabel(base)) or J.t("ContextMenu_ALJ_BaseMenu_HereNone", x, y))
    info.notAvailable = true

    -- The building here: the clicked tile's, else the one you're standing in (walls,
    -- doorways and roofs have no building of their own).
    local footprint = buildingRect(clickedSquare(worldObjects))
    if footprint == nil then
        local _, own = J.call(player, "getSquare")
        footprint = buildingRect(own)
    end
    if footprint == nil then
        local hint = sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_BuildingHint"))
        hint.notAvailable = true
    end
    if footprint then
        local marked = B.areaMatching(footprint.x1, footprint.y1, footprint.x2, footprint.y2)
        if marked and marked.role == "grounds" then marked = nil end   -- land drawn round it isn't a marked building
        local markedBase = marked and B.base(marked.baseId)
        local buildingMenu
        local function menuFor(label)
            local option = sub:addOption(label)
            buildingMenu = ISContextMenu:getNew(sub)
            sub:addSubMenu(option, buildingMenu)
            return buildingMenu
        end
        if marked and markedBase and B.canManage(markedBase, who.key, who.faction, who.admin) then
            local m = menuFor(J.t("ContextMenu_ALJ_BaseMenu_ThisBuilding", B.roleNames[marked.role] or marked.role, markedBase.name))
            for _, role in ipairs(buildingRoles) do
                if role ~= marked.role then
                    m:addOption(J.t("ContextMenu_ALJ_BaseMenu_MakeIt", J.t(roleHelp[role])), player, function(p) Menu.send(p, { op = "role", id = marked.id, role = role }) end)
                end
            end
            m:addOption(J.t("ContextMenu_ALJ_BaseMenu_Unmark"), player, function(p) Menu.send(p, { op = "remove", id = marked.id }) end)
        elseif marked == nil then
            local target = mine and base or nil
            if target then
                local m = menuFor(J.t("ContextMenu_ALJ_BaseMenu_MarkIn", target.name))
                for _, role in ipairs(buildingRoles) do
                    m:addOption(J.t(roleHelp[role]), player, function(p)
                        Menu.send(p, { op = "addArea", baseId = target.id, role = role,
                            x1 = footprint.x1, y1 = footprint.y1, x2 = footprint.x2, y2 = footprint.y2 })
                    end)
                end
            elseif base == nil then
                local m = menuFor(J.t("ContextMenu_ALJ_BaseMenu_NewFromBuilding"))
                for _, role in ipairs(buildingRoles) do
                    m:addOption(J.t(roleHelp[role]), player, function(p)
                        prompt(who.faction and J.t("IGUI_ALJ_BaseMenu_NameOwned", who.faction) or J.t("IGUI_ALJ_BaseMenu_Name"), J.t("IGUI_ALJ_BaseMenu_DefaultName"),
                            function(name)
                                Menu.send(p, { op = "create", name = name, role = role,
                                    x1 = footprint.x1, y1 = footprint.y1, x2 = footprint.x2, y2 = footprint.y2 })
                            end)
                    end)
                end
            end
        end
    end

    if mine then Menu.roomOptions(sub, player, base, x, y, z) end

    -- Grounds: drag on the ground (SelectTool), and the overlay.
    local function named(p, r)
        prompt(who.faction and J.t("IGUI_ALJ_BaseMenu_NameOwned", who.faction) or J.t("IGUI_ALJ_BaseMenu_Name"), J.t("IGUI_ALJ_BaseMenu_DefaultName"),
            function(name)
                Menu.send(p, { op = "create", name = name, role = "grounds", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 })
            end)
    end
    sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_NewGrounds"), player, function(p) J.BaseSelectTool.open(p, "create", nil, named) end)
    sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_FromHouse"), player, Menu.fromHouse)
    sub:addOption(J.BaseOverlay.on and J.t("ContextMenu_ALJ_BaseMenu_HideOverlay") or J.t("ContextMenu_ALJ_BaseMenu_ShowOverlay"), player, function() J.BaseOverlay.toggle() end)

    -- This tile / area.
    if mine then
        local postIndex
        for i, post in ipairs(base.posts or {}) do
            if post.x == x and post.y == y and (post.z or 0) == z then postIndex = i end
        end
        if postIndex then
            local post = base.posts[postIndex]
            sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_NamePost", B.postLabel(post, postIndex)), player, function(p)
                prompt(J.t("IGUI_ALJ_BaseMenu_PostNamePrompt"), post.name or "", function(name)
                    Menu.send(p, { op = "postname", baseId = base.id, x = x, y = y, z = z, name = name }) end)
            end)
            sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_RemovePost", B.postLabel(post, postIndex)), player, function(p)
                Menu.send(p, { op = "unpost", baseId = base.id, x = x, y = y, z = z }) end)
        else
            sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_PostHere", #(base.posts or {}), tonumber(J.opt("Base_MaxPosts", 8)) or 8),
                player, function(p) Menu.send(p, { op = "post", baseId = base.id, x = x, y = y, z = z }) end)
        end
        local cx, cy, cz = clickedContainer(worldObjects)
        if cx then Menu.storeMenu(sub, player, base, cx, cy, cz) end
        local dump = type(base.dump) == "table" and base.dump or nil
        if dump and dump.x == x and dump.y == y then
            sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_DumpOff"), player, function(p) Menu.send(p, { op = "dump", baseId = base.id, clear = true }) end)
        else
            sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_DumpOn"), player, function(p)
                Menu.send(p, { op = "dump", baseId = base.id, x = x, y = y, z = z }) end)
        end
        if area.role == "grounds" then
            sub:addOption(J.t("ContextMenu_ALJ_BaseMenu_RemoveGrounds", area.x2 - area.x1 + 1, area.y2 - area.y1 + 1),
                player, function(p) Menu.send(p, { op = "remove", id = area.id }) end)
        end
    end
end

-- New base from my house (the house A-Life knows you live in, else the building you stand in). It asks first (what will be filled in), then for the name; No or Cancel makes nothing. The
-- server builds it (BaseAreas.fromHouse) and answers with "baseMade".
function Menu.fromHouse(player)
    local who = J.BaseAreas.who(player)
    local text = J.t("IGUI_ALJ_BaseMenu_FromHouseConfirm")
    local function named()
        prompt(who.faction and J.t("IGUI_ALJ_BaseMenu_NameOwned", who.faction) or J.t("IGUI_ALJ_BaseMenu_Name"), J.t("IGUI_ALJ_BaseMenu_DefaultName"),
            function(name) Menu.send(player, { op = "fromHouse", name = name }) end)
    end
    local dialog = ISModalDialog:new(getCore():getScreenWidth() / 2 - 175, getCore():getScreenHeight() / 2 - 60, 350, 120, text, true, nil,
        function(_, button) if button.internal == "YES" then named() end end)
    dialog:initialise()
    dialog:addToUIManager()
    return dialog
end

-- A base the server made for us: open it on My people's Bases section.
function Menu.onBaseMade(args)
    local id = type(args) == "table" and args.baseId or nil
    if id == nil then return false end
    local M = J.BaseManager
    if type(M) == "table" then M.baseId, M.picked, M.floor, M.sig = id, nil, nil, nil end
    J.emit("openBasesManager")
    return true
end
J.on("baseMade", Menu.onBaseMade)

if Events ~= nil then
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module == J.MODULE and command == "baseMade" then J.emit("baseMade", args) end
        end)
    end
    -- Fallback request for the base list on join.
    if Events.OnGameStart then
        Events.OnGameStart.Add(function()
            if J.isMultiplayerClient() and ModData ~= nil then ModData.request(J.BaseAreas.KEY) end
        end)
    end
end


J.Menu.provide(30, function(ctx)
    local parent = ctx.menu
    if parent then Menu.fill(ctx.playerNum, parent, ctx.worldObjects) end
end)

return Menu
