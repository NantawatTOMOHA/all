-- One right-click entry, [A-Life Jimmy], that every feature adds to:
--   J.Menu.provide(order, function(ctx) ... end)
--   ctx.menu        the [A-Life Jimmy] submenu
--   ctx.debug()     the "Debug (admin)" submenu under it (nil unless J.debugMenuAllowed: admins in MP; -debug,
--                   sandbox Debug_Menu or a test world in single player). Debug entries go only in there.
--   ctx.player, ctx.playerNum, ctx.worldObjects, ctx.square
-- Providers run in order (low first); debug providers use 90+ so Debug comes last.
-- Who gets the submenu at all: the host's sandbox switch ContextMenu_Show and each player's own Mod Options switch
-- (Options > Mods). Either one off hides it, admins and -debug included, Debug tools with it. A player's second switch
-- hides only Debug (admin). Entries outside the submenu (Trade, Medical Check via addPersonOption) always stay.
-- J.Menu.run(player, command, args): a server command (MP) or the same handler here (SP).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Menu = J.Menu or { providers = {} }
J.Menu = Menu

function Menu.provide(order, fn)
    Menu.providers[#Menu.providers + 1] = { order = order, fn = fn }
    table.sort(Menu.providers, function(a, b) return a.order < b.order end)
end

function Menu.run(player, command, args)
    if J.isMultiplayerClient() then
        sendClientCommand(player, J.MODULE, command, args or {})
    elseif J.commands[command] then
        J.commands[command](player, args or {})
    else
        J.log("menu: " .. tostring(command) .. " isn't available (feature not loaded)")
    end
end

-- A right-click entry about a person near the click (Trade, Medical Check): right after Project A-Life's own
-- entries at the top ("[A-LIFE] Talk to someone nearby") instead of at the bottom with everything else. Several of
-- ours keep the order they were added in. Anything not about a person stays where it is.
-- A-Life 1.5 builds its entries with its MenuBuilder: in its "A-Life" submenu (context.alifeMenu, alifeGroup) while its
-- right-click menu is on, ordered by rank (Talk to <name> is RANK.talk); with it off, at the top of the menu, still
-- carrying their rank (alifeRank). Ours go in that submenu ranked just after Talk (Menu.personRank), else after the last
-- ranked entry at the top. Menu.lastPlaced says where the last one went ("alife_menu", "after_alife", "bottom").
function Menu.personRank()
    local builder = ProjectALife and ProjectALife.MenuBuilder
    local talk = type(builder) == "table" and type(builder.RANK) == "table" and tonumber(builder.RANK.talk) or nil
    return (talk or 10) + 1
end

-- The game reuses context menus and their submenus (ISContextMenu.get clears the options, not our fields or A-Life's), and
-- A-Life never clears context.alifeMenu: a submenu is trusted only while it is the one its builder opened for this menu
-- (Builder.active: context and menu; it's cleared when its right-click menu is off).
function Menu.alifeSubmenu(context)
    local builder = ProjectALife and ProjectALife.MenuBuilder
    local sub = context.alifeMenu
    if type(builder) ~= "table" or type(builder.rank) ~= "function" or type(sub) ~= "table" or sub.alifeGroup ~= true
            or type(sub.addOption) ~= "function" then return nil end
    local active = builder.active
    if type(active) ~= "table" or active.context ~= context or active.menu ~= sub then return nil end
    return sub, builder
end

local function alifeEntry(option)
    if type(option) ~= "table" then return false end
    if option.alifeRank ~= nil then return true end
    return type(option.name) == "string" and string.sub(option.name, 1, 8) == "[A-LIFE]"
end

function Menu.addPersonOption(context, name, target, onSelect, ...)
    local sub, builder = Menu.alifeSubmenu(context)
    if sub ~= nil then
        local option = sub:addOption(name, target, onSelect, ...)
        pcall(builder.rank, sub, option, Menu.personRank())
        Menu.lastPlaced = "alife_menu"
        return option
    end
    local after = context.aljLastPerson
    if after == nil or type(context.getOptionFromName) ~= "function" or context:getOptionFromName(after) == nil then
        after = nil
        for _, option in ipairs(type(context.options) == "table" and context.options or {}) do
            if alifeEntry(option) and type(option.name) == "string" then after = option.name end
        end
    end
    local option
    if after ~= nil and type(context.insertOptionAfter) == "function" then
        option = context:insertOptionAfter(after, name, target, onSelect, ...)
        Menu.lastPlaced = "after_alife"
    else
        option = context:addOption(name, target, onSelect, ...)
        Menu.lastPlaced = "bottom"
    end
    context.aljLastPerson = name
    return option
end

-- First-person mods like Viewpoint build the right-click menu for the one object looked at and keep only the entries
-- whose target or params hold that object (a submenu only while an entry inside does). Ours pass the player and a
-- closure, so an entry about a person also carries the NPC's shell, in param10 (the last slot, which none of ours
-- uses); the handlers never read it. A person found around the player instead of the click (Menu.shellsNear while
-- Viewpoint builds its menu) is not what is looked at, so their entries also carry the looked-at object, in param9.
-- Returns the option.
function Menu.tie(option, object)
    if type(option) ~= "table" or object == nil then return option end
    if option.param10 == nil then option.param10 = object end
    if Menu.lookedAt ~= nil and Menu.aroundPlayer[object] and option.param9 == nil then option.param9 = Menu.lookedAt end
    return option
end

-- Every entry of a menu and its submenus not tied yet gets object (the [A-Life Jimmy] submenu: the clicked object).
function Menu.tieAll(menu, object, depth)
    depth = depth or 0
    if type(menu) ~= "table" or object == nil or depth > 6 then return end
    for _, option in ipairs(type(menu.options) == "table" and menu.options or {}) do
        if type(option) == "table" then
            if option.subOption ~= nil then
                local ok, sub = J.call(menu, "getSubMenu", option.subOption)
                if ok and sub ~= menu then Menu.tieAll(sub, object, depth + 1) end
            else
                Menu.tie(option, object)
            end
        end
    end
end

-- A-Life NPCs around a click: { uid, shell, d2 } for each shell within radius of the square. While Viewpoint builds
-- its menu (Menu.lookedAt set) and nobody is there (what is looked at can be well past the person in front of you),
-- the ones within Menu.fallbackRadius of the player instead, nearest first, at most Menu.fallbackMax (one, close by: at
-- a base your people are always about, and Viewpoint asks every few seconds), the way A-Life's
-- "Talk to someone nearby" looks around the player. A mouse click never falls back: its menu is about the click.
Menu.fallbackRadius, Menu.fallbackMax = 2, 1
Menu.aroundPlayer = Menu.aroundPlayer or {}

local function shellsAround(square, radius)
    local found, seen = {}, {}
    local okX, x = J.call(square, "getX")
    local okY, y = J.call(square, "getY")
    local _, z = J.call(square, "getZ")
    local okCell, cell = pcall(getCell)
    if not (okX and okY and okCell) or tonumber(x) == nil or tonumber(y) == nil then return found end
    for dx = -radius, radius do
        for dy = -radius, radius do
            local _, sq = J.call(cell, "getGridSquare", x + dx, y + dy, z or 0)
            local _, moving = J.call(sq, "getMovingObjects")
            local _, size = J.call(moving, "size")
            for i = 0, (tonumber(size) or 0) - 1 do
                local shell = moving:get(i)
                local uid = J.shellUid(shell)
                if uid ~= nil and not seen[uid] then
                    seen[uid] = true
                    found[#found + 1] = { uid = uid, shell = shell, d2 = dx * dx + dy * dy }
                end
            end
        end
    end
    return found
end

-- Nearest the click first (by distance, then uid: Kahlua's sort doesn't keep equal items in order). The scan goes from
-- the box's corner, so an entry built for the first found named whoever stood there: a companion at your side over the
-- stranger you clicked.
local function nearestFirst(found)
    table.sort(found, function(a, b) if a.d2 ~= b.d2 then return a.d2 < b.d2 end return a.uid < b.uid end)
    return found
end
Menu.nearestFirst = nearestFirst

function Menu.shellsNear(square, radius, player)
    local found = nearestFirst(shellsAround(square, radius))
    if #found > 0 or player == nil or Menu.lookedAt == nil then return found end
    local _, own = J.call(player, "getSquare")
    if own == nil then return found end
    found = nearestFirst(shellsAround(own, Menu.fallbackRadius))
    while #found > Menu.fallbackMax do table.remove(found) end
    for _, f in ipairs(found) do Menu.aroundPlayer[f.shell] = true end
    return found
end

-- Viewpoint (workshop 3809306528) builds its menu inside ViewpointInteract.harvest(player, object); while that runs
-- Menu.lookedAt is the object. Hooked when this file loads and again at game start (whichever mod loads first).
function Menu.hookFirstPerson()
    local V = ViewpointInteract
    if type(V) ~= "table" or type(V.harvest) ~= "function" or V.aljHooked then return false end
    local harvest = V.harvest
    V.aljHooked = true
    V.harvest = function(player, object, ...)
        Menu.lookedAt, Menu.aroundPlayer = object, {}
        local ok, result = pcall(harvest, player, object, ...)
        Menu.lookedAt, Menu.aroundPlayer = nil, {}
        if ok then return result end
        -- (Viewpoint's own way of saying it has nothing; the flag is never left set for the next mouse click)
        J.log("viewpoint menu failed: " .. tostring(result))
        return { why = tostring(result) }
    end
    return true
end

-- The per-player switches, saved by the game in Zomboid/Lua/ModOptions.ini. Labels are keys: the options screen
-- translates them itself. Without PZAPI.ModOptions (older builds) both read as on.
Menu.modOptionsId = "ProjectALifeJimmy"
function Menu.createModOptions()
Menu.hookFirstPerson()
if Events ~= nil and Events.OnGameStart and not Menu.firstPersonHooked then
    Menu.firstPersonHooked = true
    Events.OnGameStart.Add(function() pcall(Menu.hookFirstPerson) end)
end
    local api = PZAPI and PZAPI.ModOptions
    if type(api) ~= "table" or type(api.create) ~= "function" then return nil end
    local existing = type(api.getOptions) == "function" and api:getOptions(Menu.modOptionsId) or nil
    if existing ~= nil then Menu.modOptions = existing return existing end
    local ok, options = pcall(api.create, api, Menu.modOptionsId, "IGUI_ALJ_ModOptions_Title")
    if not ok or type(options) ~= "table" then J.log("mod options failed: " .. tostring(options)) return nil end
    options:addTickBox("ShowMenu", "IGUI_ALJ_ModOptions_ShowMenu", true, "IGUI_ALJ_ModOptions_ShowMenu_tooltip")
    options:addTickBox("ShowDebug", "IGUI_ALJ_ModOptions_ShowDebug", true, "IGUI_ALJ_ModOptions_ShowDebug_tooltip")
    Menu.modOptions = options
    return options
end

-- The game reads ModOptions.ini only when its options screen is built; read it once ourselves so a saved "off" holds
-- from the first right-click.
function Menu.pref(id)
    local options = Menu.modOptions
    if options == nil then return true end
    if not Menu.prefsLoaded then
        Menu.prefsLoaded = true
        local api = PZAPI and PZAPI.ModOptions
        if type(api) == "table" and type(api.load) == "function" then
            local ok, err = pcall(api.load, api)
            if not ok then J.log("mod options load failed: " .. tostring(err)) end
        end
    end
    local option = type(options.getOption) == "function" and options:getOption(id) or nil
    if type(option) ~= "table" then return true end
    return option.value ~= false
end

function Menu.shown()
    return J.opt("ContextMenu_Show", true) ~= false and Menu.pref("ShowMenu")
end

function Menu.debugShown(player)
    return Menu.pref("ShowDebug") and J.debugMenuAllowed(player)
end

local function clickedSquare(player, worldObjects)
    local object = type(worldObjects) == "table" and worldObjects[1] or nil
    local ok, square = J.call(object, "getSquare")
    if ok and square ~= nil then return square end
    local _, own = J.call(player, "getSquare")
    return own
end

function Menu.fill(playerNum, context, worldObjects)
    local player = getSpecificPlayer(playerNum)
    if player == nil or #Menu.providers == 0 or not Menu.shown() then return end
    local root = context:addOption(J.t("ContextMenu_ALJ_Menu_Root"))
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(root, sub)
    local ctx = { menu = sub, player = player, playerNum = playerNum, worldObjects = worldObjects,
        square = clickedSquare(player, worldObjects) }
    function ctx.debug()
        if ctx.debugMenu == nil then
            if not Menu.debugShown(player) then return nil end
            local option = sub:addOption(J.t("ContextMenu_ALJ_Menu_Debug"))
            ctx.debugMenu = ISContextMenu:getNew(sub)
            sub:addSubMenu(option, ctx.debugMenu)
        end
        return ctx.debugMenu
    end
    for _, provider in ipairs(Menu.providers) do
        local ok, err = pcall(provider.fn, ctx)
        if not ok then J.log("menu provider failed: " .. tostring(err)) end
    end
    -- (entries about a person are tied to their shell already; the rest to what was clicked, so the submenu stays too.
    -- Not while Viewpoint builds its menu: it does that for whatever you look at, every few seconds, so the rest -
    -- Status, My people, Bases, NPC safety, door marks, stores - would come up everywhere. There only the entries about
    -- a person stay; the others are a mouse right-click away.)
    if Menu.lookedAt == nil then Menu.tieAll(sub, type(worldObjects) == "table" and worldObjects[1] or nil) end
end

Menu.createModOptions()
Menu.hookFirstPerson()
if Events ~= nil and Events.OnGameStart and not Menu.firstPersonHooked then
    Menu.firstPersonHooked = true
    Events.OnGameStart.Add(function() pcall(Menu.hookFirstPerson) end)
end

if Events ~= nil and Events.OnFillWorldObjectContextMenu and not Menu.hooked then
    Menu.hooked = true
    Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
        if test then return end
        local ok, err = pcall(Menu.fill, playerNum, context, worldObjects)
        if not ok then J.log("menu failed: " .. tostring(err)) end
    end)
end

return Menu
