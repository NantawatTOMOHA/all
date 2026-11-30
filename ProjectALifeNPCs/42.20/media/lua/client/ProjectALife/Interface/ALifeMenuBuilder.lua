require "ISUI/ISWorldObjectContextMenu"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Interface/ALifeMenuPrefs"
require "ProjectALife/Interface/ALifeMenuRules"
require "ProjectALife/Interface/ALifeDiagTools"
require "ProjectALife/Interface/ALifeBugReport"
require "ProjectALife/Interface/ALifeStatusWindow"
require "ProjectALife/Admin/ALifeDebugSpawner"
require "ProjectALife/Admin/ALifeAdminBoot"
require "ProjectALife/Admin/ALifeBlackBox"
require "ProjectALife/Interface/ALifeSquadMap"
require "ProjectALife/World/ALifeEncounters"
require "ProjectALife/Outposts/ALifeOutpostPresets"
require "ProjectALife/Interface/ALifeEncounterCompass"
require "ProjectALife/Interface/ALifeEncounterConsole"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Interface/ALifeSafehouseClient"
require "ProjectALife/Interface/ALifeInjuryMenu"
require "ProjectALife/Tools/ALifeToolsMenu"
require "ProjectALife/Admin/ALifeGmMenu"

ProjectALife = ProjectALife or {}

local Builder = ProjectALife.MenuBuilder or {}
ProjectALife.MenuBuilder = Builder

Builder.leashRadii = { 0, 10, 25, 50, 100 }
Builder.removeReaches = { 15, 40, 100 }

Builder.RANK = { talk = 10, companion = 20, orders = 21, drive = 30, door = 35, injured = 40, radio = 50, journal = 60 }

function Builder.clickedSquare(worldobjects)
    for _, object in ipairs(type(worldobjects) == "table" and worldobjects or {}) do
        local ok, square = pcall(function() return object:getSquare() end)
        if ok and square ~= nil then return square end
    end
    return nil
end

function Builder.ownedBody(candidate)
    if candidate == nil or type(candidate.getModData) ~= "function" then return nil end
    local ok, data = pcall(function() return candidate:getModData() end)
    return ok and type(data) == "table" and data.ProjectALifeOwned == true
        and type(data.ProjectALifeUID) == "string" and candidate or nil
end

function Builder.ownedShell(worldobjects, square)
    for _, candidate in ipairs(type(worldobjects) == "table" and worldobjects or {}) do
        local match = Builder.ownedBody(candidate)
        if match ~= nil then return match end
    end
    local moving
    pcall(function() moving = square and square:getMovingObjects() end)
    if moving == nil then return nil end
    local count = 0
    pcall(function() count = moving:size() end)
    for index = 0, count - 1 do
        local candidate
        pcall(function() candidate = moving:get(index) end)
        local match = Builder.ownedBody(candidate)
        if match ~= nil then return match end
    end
    return nil
end

function Builder.shellFlags(shell)
    local state = { persistent = false, invulnerable = false, stationary = false, leashRadius = 0 }
    if shell == nil or type(shell.getModData) ~= "function" then return state end
    pcall(function()
        local data = shell:getModData()
        state.uid = data.ProjectALifeUID
        state.persistent = data.ProjectALifeAdminPersistent == true
        state.invulnerable = data.ProjectALifeInvulnerable == true
        state.stationary = data.ProjectALifeAdminStationary == true
        state.leashRadius = math.max(0, math.min(100, tonumber(data.ProjectALifeLeashRadius) or 0))
    end)
    return state
end

function Builder.squadEncounterId()
    local encounters = ProjectALife.Encounters
    if encounters ~= nil and type(encounters.get) == "function" then
        local definition = encounters.get("raid")
        if definition ~= nil then return definition.id end
    end
    return "raid"
end

function Builder.group(menu, label)
    local option = menu:addOption(label)
    local submenu = menu:getNew(menu)
    menu:addSubMenu(option, submenu)
    return submenu, option
end

function Builder.open(context, worldobjects)
    local active = Builder.active
    if active ~= nil and worldobjects ~= nil and active.context == context and active.objects == worldobjects then return active end
    Builder.active = nil
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.rightClickOn) ~= "function" or not prefs.rightClickOn() then return nil end
    if type(context) ~= "table" or type(context.addOption) ~= "function"
            or type(context.getNew) ~= "function" or type(context.addSubMenu) ~= "function" then return nil end
    if type(prefs.zombieClick) == "function" and prefs.zombieClick(worldobjects, Builder.clickedSquare(worldobjects)) then return nil end
    local root = context:addOption(ProjectALife.Text.ui("A-Life"))
    if type(getTexture) == "function" then
        pcall(function() root.iconTexture = getTexture("media/textures/ProjectALifeIcon.png") end)
    end
    local menu = context:getNew(context)
    context:addSubMenu(root, menu)
    context.alifeMenu = menu
    menu.alifeGroup = true
    Builder.active = { context = context, objects = worldobjects, menu = menu }
    return Builder.active
end

function Builder.slot(context, worldobjects)
    local active = Builder.open(context, worldobjects)
    if active ~= nil then return active.menu end
    return context
end

function Builder.rank(menu, option, rank)
    if type(menu) ~= "table" or type(option) ~= "table" or type(rank) ~= "number" then return option end
    option.alifeRank = rank
    local list = menu.options
    if menu.alifeGroup ~= true or type(list) ~= "table" then return option end
    local last = #list
    if last < 2 or list[last] ~= option then return option end
    local at = 1
    for index = 1, last - 1 do
        local other = list[index].alifeRank
        if other == nil or other > rank then break end
        at = index + 1
    end
    if at == last then return option end
    table.remove(list, last)
    table.insert(list, at, option)
    for index = 1, #list do list[index].id = index end
    return option
end

function Builder.checked(menu, label, state, playerNum, callback, ...)
    local option = menu:addOption(label, playerNum, callback, ...)
    option.checkMark = state == true
    return option
end

function Builder.editActorFlag(playerNum, uid, name, value)
    local player = getSpecificPlayer(playerNum)
    if player == nil or type(uid) ~= "string" then return end
    sendClientCommand(player, "ProjectALife", "adminActorFlags", { uid = uid, flags = { [name] = value } })
end

function Builder.actorFlag(menu, label, playerNum, uid, name, current)
    return Builder.checked(menu, label, current, playerNum, Builder.editActorFlag, uid, name, not current)
end

function Builder.playMeta(playerNum, kind)
    local Text = ProjectALife.Text
    local player = getSpecificPlayer(playerNum)
    if kind == "siren" then
        local client = ProjectALife.MetaClient
        if client ~= nil then
            client.sessionAlarmPlayed = false
            client.sessionAlarm(true)
        end
        if player ~= nil then player:Say(Text.ui("A-Life: session siren")) end
        return
    end
    if player ~= nil and type(sendClientCommand) == "function" then
        sendClientCommand(player, "ProjectALife", "debugMetaEvent", { kind = kind })
    end
    if player ~= nil then player:Say(Text.ui("A-Life: meta event {kind}", { kind = tostring(kind) })) end
end

function Builder.metaEvents()
    local Text = ProjectALife.Text
    return {
        { Text.ui("Distant gunfire"), "gunfire" },
        { Text.ui("Helicopter"), "heli" },
        { Text.ui("Car crash"), "crash" },
        { Text.ui("Ambience (siren, scream, radio)"), "ambience" },
        { Text.ui("Session siren"), "siren" },
    }
end

function Builder.nowEvents()
    local Text = ProjectALife.Text
    return {
        { Text.ui("Drive-by"), "debugEncounterNow", { encounterId = "drive_by" } },
        { Text.ui("Car pull-up"), "debugEncounterNow", { encounterId = "pull_up" } },
        { Text.ui("Helicopter drop-off"), "debugEncounterNow", { encounterId = "heli_drop" } },
        { Text.ui("Black Hawk drop-off"), "debugEncounterNow", { encounterId = "heli2_drop" } },
        { Text.ui("Helicopter flyby"), "debugMetaEvent", { kind = "heli_pass" } },
        { Text.ui("Sound: distant shots"), "debugMetaEvent", { kind = "wire_shots" } },
        { Text.ui("Sound: distant scream"), "debugMetaEvent", { kind = "wire_screams" } },
        { Text.ui("Sound: church bells"), "debugMetaEvent", { kind = "wire_church" } },
        { Text.ui("Sound: ringing phone"), "debugMetaEvent", { kind = "wire_phone" } },
        { Text.ui("Backup call: car"), "debugForceSupport", { delivery = "ground" } },
        { Text.ui("Backup call: helicopter"), "debugForceSupport", { delivery = "heli" } },
    }
end

function Builder.requestNow(playerNum, command, args, label)
    local Text = ProjectALife.Text
    local player = getSpecificPlayer(playerNum)
    if player == nil or type(sendClientCommand) ~= "function" then return end
    sendClientCommand(player, "ProjectALife", command, args)
    player:Say(Text.ui("A-Life: {what} requested", { what = tostring(label) }))
end

function Builder.openSquad(playerNum, square)
    local quick = ProjectALife.UI2QuickSpawn
    if quick ~= nil then
        local ok, window = pcall(quick.open, playerNum, square)
        if ok and window ~= nil then return window end
        print("[ALIFE-UI2] quick spawn did not open: " .. tostring(window))
    end
    return ALifeDebugSpawnerWindow.openClassic(playerNum, square, Builder.squadEncounterId())
end

function Builder.openClassic(playerNum, square)
    return ALifeDebugSpawnerWindow.openClassic(playerNum, square, nil)
end

function Builder.openRaid(playerNum, square)
    return ALifeDebugSpawnerWindow.openClassic(playerNum, square, "fullscale_raid")
end

function Builder.buildOutpost(playerNum, square, presetId, factionId)
    return ALifeDebugSpawnerWindow.openClassic(playerNum, square,
        ALifeDebugSpawnerWindow.outpostEncounterId(presetId), factionId)
end

function Builder.toggleArrows(playerNum)
    local compass = ProjectALife.EncounterCompass
    if compass ~= nil then compass.toggle(playerNum) end
end

function Builder.toggleSquadMap(playerNum)
    local squadMap = ProjectALife.SquadMap
    if squadMap ~= nil then squadMap.toggle(playerNum) end
end

function Builder.refreshTools(playerNum)
    local rules = ProjectALife.MenuRules
    local player = getSpecificPlayer(playerNum)
    if player ~= nil then rules.apply(player) end
end

function Builder.toggleDiagnostics(playerNum)
    local Text = ProjectALife.Text
    local on = ProjectALife.MenuPrefs.setDiagnostics(not ProjectALife.MenuPrefs.diagnostics())
    Builder.refreshTools(playerNum)
    ProjectALife.DiagTools.say(playerNum, on and Text.ui("Diagnostics turned on. It slows the game; turn it off when you are done.")
        or Text.ui("Diagnostics turned off."))
    return on
end

function Builder.toggleRecorder(playerNum)
    local Text = ProjectALife.Text
    local on = ProjectALife.MenuPrefs.toggleRecorder()
    Builder.refreshTools(playerNum)
    ProjectALife.DiagTools.say(playerNum, on and Text.ui("Flight recorder turned on.") or Text.ui("Flight recorder turned off."))
    return on
end

function Builder.addPublic(ctx)
    local Text, menu, playerNum = ProjectALife.Text, ctx.menu, ctx.playerNum
    menu:addOption(Text.ui("World Status"), playerNum, ProjectALife.MenuRules.openStatus)
    local more = Builder.group(menu, Text.ui("More"))
    more:addOption(Text.ui("Report a bug"), playerNum, ProjectALife.MenuRules.openReport)
    more:addOption(Text.ui("Join the Discord"), playerNum, ProjectALife.MenuRules.openDiscord)
    return more
end

function Builder.addDiagnostics(ctx)
    local Text, Tools, Rules = ProjectALife.Text, ProjectALife.DiagTools, ProjectALife.MenuRules
    local prefs, playerNum = ProjectALife.MenuPrefs, ctx.playerNum
    local on = ctx.diagnostics == true
    local menu = Builder.group(ctx.menu, Text.ui("Diagnostics"))
    local state = menu:addOption(on and Text.ui("Diagnostics: ON") or Text.ui("Diagnostics: OFF"),
        playerNum, Builder.toggleDiagnostics)
    state.checkMark = on
    local block = type(prefs.devBlock) == "function" and prefs.devBlock(ctx.player) or nil
    if block ~= nil then
        Rules.hint(state, Text.ui(block))
        return menu
    end
    if not on then
        Rules.tip(state, Text.ui("Turn it on here or in Options > Project A-Life. It slows the game, so leave it off unless you are testing."))
        return menu
    end
    menu:addOption(Tools.label("blackbox"), playerNum, Tools.request, "blackbox", nil)
    local recorder = menu:addOption(Text.ui("Flight recorder"), playerNum, Builder.toggleRecorder)
    recorder.checkMark = prefs.recorder() == true
    local spot = ProjectALife.SafehouseClient ~= nil and ProjectALife.SafehouseClient.spot(ctx.square) or nil
    local dumps = Builder.group(menu, Text.ui("More dumps"))
    for _, id in ipairs({ "qa", "census", "safehouse", "director" }) do
        dumps:addOption(Tools.label(id), playerNum, Tools.request, id, id == "safehouse" and spot or nil)
    end
    menu:addOption(Text.ui("Open the Zomboid folder"), playerNum, Tools.openZomboid)
    menu:addOption(Text.ui("Copy folder path"), playerNum, Tools.copyFolder)
    return menu
end

function Builder.addSpawn(ctx)
    local Text = ProjectALife.Text
    local menu, playerNum, square = Builder.group(ctx.menu, Text.ui("Special spawns")), ctx.playerNum, ctx.square
    local outposts = Builder.group(menu, Text.ui("Build staffed outpost here..."))
    for _, preset in ipairs(ProjectALife.OutpostPresets.list or {}) do
        outposts:addOption(Text.ui(preset.label), playerNum, Builder.buildOutpost, square, preset.id, nil)
    end
    menu:addOption(Text.ui("Configure full-scale raid..."), playerNum, Builder.openRaid, square)
    local meta = Builder.group(menu, Text.ui("Play a meta event..."))
    for _, entry in ipairs(Builder.metaEvents()) do
        meta:addOption(entry[1], playerNum, Builder.playMeta, entry[2])
    end
    local now = Builder.group(menu, Text.ui("Cars and aircraft..."))
    for _, entry in ipairs(Builder.nowEvents()) do
        now:addOption(entry[1], playerNum, Builder.requestNow, entry[2], entry[3], entry[1])
    end
    return menu
end

function Builder.addActorEditor(menu, ctx)
    local Text = ProjectALife.Text
    local flags = Builder.shellFlags(ctx.shell)
    if type(flags.uid) ~= "string" then return nil end
    local playerNum = ctx.playerNum
    local edit = Builder.group(menu, Text.ui("Edit this NPC"))
    Builder.actorFlag(edit, Text.ui("Persistent"), playerNum, flags.uid, "persistent", flags.persistent)
    Builder.actorFlag(edit, Text.ui("Invulnerable"), playerNum, flags.uid, "invulnerable", flags.invulnerable)
    Builder.actorFlag(edit, Text.ui("Stationary"), playerNum, flags.uid, "stationary", flags.stationary)
    local leash = Builder.group(edit, Text.ui("Leash radius..."))
    for _, radius in ipairs(Builder.leashRadii) do
        local label = Text.ui("Off")
        if radius ~= 0 then label = Text.ui("{n} tiles", { n = radius }) end
        local option = leash:addOption(label, playerNum, Builder.editActorFlag, flags.uid, "leashRadius", radius)
        option.checkMark = math.floor(flags.leashRadius + 0.5) == radius
    end
    if ProjectALife.InjuryMenu ~= nil then ProjectALife.InjuryMenu.addDebug(edit, playerNum, ctx.shell) end
    return edit
end

function Builder.addRemoval(menu, ctx)
    local Text, Rules = ProjectALife.Text, ProjectALife.MenuRules
    local playerNum, square = ctx.playerNum, ctx.square
    local remove = Builder.group(menu, Text.ui("Remove NPCs"))
    remove:addOption(Text.ui("Delete nearest outpost"), playerNum, Rules.confirmThen,
        Text.ui("Delete the nearest outpost and everyone staffing it?"), Rules.deleteOutpost, square)
    for _, reach in ipairs(Builder.removeReaches) do
        remove:addOption(Text.ui("Within {n} tiles of here", { n = reach }), playerNum, Rules.confirmThen,
            Text.ui("Remove every A-Life NPC within {n} tiles of here?", { n = reach }),
            function(playerIndex, clicked) Rules.purgeRadius(playerIndex, reach, clicked) end, square)
    end
    remove:addOption(Text.ui("Every A-Life NPC on the map"), playerNum, Rules.confirmThen,
        Text.ui("Remove EVERY A-Life NPC in the world? Saved squads are lost too."), Rules.purgeEverything)
    remove:addOption(Text.ui("Every squad on the map"), playerNum, Rules.confirmThen,
        Text.ui("Delete EVERY squad on the map?"), Rules.purgeSquads)
    return remove
end

function Builder.addDisplay(ctx)
    local Text = ProjectALife.Text
    local compass, squadMap = ProjectALife.EncounterCompass, ProjectALife.SquadMap
    local menu = Builder.group(ctx.menu, Text.ui("Display"))
    Builder.checked(menu, Text.ui("Encounter arrows"),
        compass ~= nil and compass.state ~= nil and compass.state.visible == true, ctx.playerNum, Builder.toggleArrows)
    Builder.checked(menu, Text.ui("Squads on the map"),
        squadMap ~= nil and squadMap.enabled == true, ctx.playerNum, Builder.toggleSquadMap)
    return menu
end

function Builder.addReset(ctx)
    local Text, Rules = ProjectALife.Text, ProjectALife.MenuRules
    return ctx.menu:addOption(Text.ui("Reset creator overrides"), ctx.playerNum, Rules.confirmThen,
        Text.ui("Reset the Creator? This deletes every custom profile and faction on this world."),
        Rules.resetCreator)
end

function Builder.devOn(ctx)
    if type(ctx) ~= "table" then return false end
    if ctx.dev ~= nil then return ctx.dev == true end
    return ctx.diagnostics == true
end

function Builder.spawnCountOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("diag2_spawn_count") == true
end

function Builder.setSpawnCount(playerNum, count)
    local prefs = ProjectALife.MenuPrefs
    local kept = prefs.setSpawnCount(count)
    local window = ALifeDebugSpawnerWindow
    if window ~= nil and type(window.syncCount) == "function" then window.syncCount() end
    local player = getSpecificPlayer(playerNum)
    if player ~= nil and type(player.Say) == "function" then
        local Text = ProjectALife.Text
        local what = kept == 0 and Text.ui("A-Life: spawn count is the default") or Text.ui("A-Life: spawn count {n}", { n = kept })
        pcall(player.Say, player, what)
    end
    return kept
end

-- Count: N submenu under the classic spawn row; the choice is kept in the menu prefs and used by the classic spawn window.
function Builder.spawnCountInWindow()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("ui3_spawn_count_window") == true
end

function Builder.addSpawnCount(ctx)
    if not Builder.spawnCountOn() or Builder.spawnCountInWindow() then return nil end
    local Text, prefs = ProjectALife.Text, ProjectALife.MenuPrefs
    local current = prefs.spawnCount()
    local label = current == 0 and Text.ui("Spawn count: default") or Text.ui("Spawn count: {n}", { n = current })
    local group = Builder.group(ctx.menu, label)
    local playerNum = ctx.playerNum
    local row = group:addOption(Text.ui("Default"), playerNum, Builder.setSpawnCount, 0)
    row.checkMark = current == 0
    for _, count in ipairs(prefs.spawnCounts) do
        local option = group:addOption(tostring(count), playerNum, Builder.setSpawnCount, count)
        option.checkMark = current == count
    end
    return group
end

function Builder.addPrimary(ctx)
    local Text, Rules = ProjectALife.Text, ProjectALife.MenuRules
    local menu, playerNum, square = ctx.menu, ctx.playerNum, ctx.square
    if Builder.devOn(ctx) then
        menu:addOption(Text.ui("Spawn (classic)"), playerNum, Builder.openClassic, square)
        Builder.addSpawnCount(ctx)
        menu:addOption(Text.ui("Spawn squad here"), playerNum, Builder.openSquad, square)
    end
    menu:addOption(Text.ui("World Status"), playerNum, Rules.openStatus)
    if not Builder.flagOn("diag_menu_min", false) then Builder.addDiagnostics(ctx) end
end

function Builder.addMore(ctx)
    local Text, Rules = ProjectALife.Text, ProjectALife.MenuRules
    local more = Builder.group(ctx.menu, Text.ui("More"))
    local inner = { menu = more, playerNum = ctx.playerNum, player = ctx.player, square = ctx.square,
        diagnostics = ctx.diagnostics, dev = ctx.dev, shell = ctx.shell, tools = ctx.tools }
    if Builder.devOn(ctx) then
        more:addOption(Text.ui("Admin Console"), ctx.playerNum, Rules.openConsole, ctx.square)
        more:addOption(Text.ui("Cars"), ctx.playerNum, Rules.openCars)
    end
    Rules.addCreator(more, ctx.playerNum)
    if Builder.devOn(ctx) then Builder.addSpawn(inner) end
    local companion = ProjectALife.CompanionClient
    if Builder.devOn(ctx) and companion ~= nil and type(companion.addSpawnRow) == "function" then
        companion.addSpawnRow(more, ctx.player)
    end
    if Builder.devOn(ctx) then
        Builder.addActorEditor(more, inner)
        Builder.addRemoval(more, inner)
        Builder.addDisplay(inner)
    end
    if ctx.tools and ProjectALife.SafehouseClient ~= nil and not Builder.flagOn("diag_menu_min", false) then
        ProjectALife.SafehouseClient.addMenu(more, ctx.playerNum, ctx.square)
    end
    more:addOption(Text.ui("Report a bug"), ctx.playerNum, Rules.openReport)
    more:addOption(Text.ui("Join the Discord"), ctx.playerNum, Rules.openDiscord)
    if Builder.devOn(ctx) then Builder.addReset(inner) end
    return more
end

Builder.debugNames = { "Tile Report", "Coordinates Report", "Seed" }
Builder.debugIcon = "Item_Plumpabug_Left"

function Builder.isVanillaDebug(option)
    if type(option) ~= "table" or option.alifeRank ~= nil then return false end
    local name = tostring(option.name or "")
    for _, key in ipairs(Builder.debugNames) do
        if name == key or string.sub(name, 1, #key + 2) == key .. ": " or string.sub(name, 1, #key + 1) == key .. " " then return true end
    end
    local icon = option.iconTexture
    if icon ~= nil and type(icon.getName) == "function" then
        local ok, texName = pcall(icon.getName, icon)
        if ok and type(texName) == "string" and string.find(texName, Builder.debugIcon, 1, true) ~= nil then return true end
    end
    return false
end

function Builder.stripVanillaDebug(menu)
    if type(menu) ~= "table" or type(menu.options) ~= "table" then return 0 end
    local list, removed = menu.options, 0
    for index = #list, 1, -1 do
        if Builder.isVanillaDebug(list[index]) then
            table.remove(list, index)
            removed = removed + 1
        end
    end
    if removed > 0 then
        for index = 1, #list do list[index].id = index end
        if type(menu.numOptions) == "number" then menu.numOptions = #list + 1 end
        if type(menu.calcHeight) == "function" then pcall(menu.calcHeight, menu) end
    end
    return removed
end

function Builder.flagOn(name, fallback)
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return fallback end
    return experiments.enabled(name)
end

function Builder.devTools(ctx)
    if type(ctx) ~= "table" or ctx.tools ~= true then return false end
    if not Builder.flagOn("menu_dev_gate2", true) then return true end
    local prefs = ProjectALife.MenuPrefs
    if not Builder.devOn(ctx) then return false end
    return ctx.diagnostics == true and prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
end

function Builder.build(playerNum, context, worldobjects, player)
    local prefs, Rules = ProjectALife.MenuPrefs, ProjectALife.MenuRules
    local creator = Rules.creatorAllowed(playerNum)
    local diagnostics = creator and prefs.allowed(player) == true
    local dev = diagnostics
    if dev and type(prefs.devRowsAllowed) == "function" then dev = prefs.devRowsAllowed(player) == true end
    if diagnostics then
        prefs.reannounce(player, type(getTimestampMs) == "function" and getTimestampMs() or 0)
    end
    local active = Builder.open(context, worldobjects)
    if active == nil or active.built == true then return nil end
    active.built = true
    local square = Builder.clickedSquare(worldobjects)
    local menu = active.menu
    local ctx = { menu = menu, context = context, playerNum = playerNum, player = player, square = square,
        creator = creator, diagnostics = diagnostics, dev = dev, shell = Builder.ownedShell(worldobjects, square),
        tools = creator and diagnostics }
    if creator then
        Builder.addPrimary(ctx)
        Builder.addMore(ctx)
        if Builder.devTools(ctx) and ProjectALife.ToolsMenu ~= nil then ProjectALife.ToolsMenu.add(ctx) end
        if Builder.devTools(ctx) and ProjectALife.GmMenu ~= nil then ProjectALife.GmMenu.add(ctx) end
        if Builder.devTools(ctx) and ProjectALife.PhonesClient ~= nil and not Builder.flagOn("diag_menu_min", false) then ProjectALife.PhonesClient.addDevMenu(ctx) end
    else
        Builder.addPublic(ctx)
    end
    if Builder.flagOn("menufix_nodebug", false) then Builder.stripVanillaDebug(menu) end
    if Builder.flagOn("menufix_toplevel", false) then Builder.stripVanillaDebug(context) end
    return ctx
end

function Builder.fill(playerNum, context, worldobjects, test)
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.rightClickOn) ~= "function" or not prefs.rightClickOn() then
        if not test then Builder.active = nil end
        return
    end
    local player = getSpecificPlayer(playerNum)
    if player == nil then return end
    if test then
        if ISWorldObjectContextMenu and type(ISWorldObjectContextMenu.setTest) == "function" then
            return ISWorldObjectContextMenu.setTest()
        end
        return true
    end
    if type(context) ~= "table" or type(context.addOption) ~= "function"
            or type(context.getNew) ~= "function" or type(context.addSubMenu) ~= "function" then return end
    Builder.build(playerNum, context, worldobjects, player)
end

return Builder
