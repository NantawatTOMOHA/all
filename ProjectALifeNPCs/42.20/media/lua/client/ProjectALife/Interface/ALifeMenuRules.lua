require "ProjectALife/Core/ALifeText"
require "ProjectALife/Interface/ALifeMenuPrefs"

ProjectALife = ProjectALife or {}

local Rules = ProjectALife.MenuRules or {}
ProjectALife.MenuRules = Rules

function Rules.catalogReasonText(reason, playerNum)
    local Text = ProjectALife.Text
    if reason == "admin_required" then return Text.ui("the server does not list you as an admin") end
    if reason == "diagnostics_disabled" then
        return ProjectALife.MenuPrefs.refusedText(getSpecificPlayer(playerNum or 0))
    end
    if reason == "catalog_unavailable" then return Text.ui("the server could not load its catalog") end
    if reason == "faction_not_found" then return Text.ui("that faction is no longer in the catalog") end
    if reason == "timed_out" then return Text.ui("no answer from the server") end
    return tostring(reason or "unknown")
end

function Rules.catalogWaitText(playerNum)
    local Text = ProjectALife.Text
    local spawner = ALifeDebugSpawnerWindow
    local status = type(spawner) == "table" and type(spawner.catalogStatus) == "function"
        and spawner.catalogStatus() or {}
    local reason = status.reason
    if reason == nil or reason == "rate_limited" then
        return Text.ui("Loading factions ({n}s) - reopen this menu", { n = status.seconds or 0 })
    end
    if reason == "diagnostics_disabled" then
        return Rules.catalogReasonText(reason, playerNum)
    end
    if reason == "timed_out" and status.pending then
        return Text.ui("No answer from the server - asking again (try {n})", { n = status.attempts or 1 })
    end
    if reason == "timed_out" then
        return Text.ui("No answer from the server after {n} tries - reopen to retry", { n = status.attempts or 1 })
    end
    return Text.ui("Factions refused: {reason}", { reason = Rules.catalogReasonText(reason, playerNum) })
end

function Rules.hint(option, text)
    option.notAvailable = true
    return Rules.tip(option, text)
end

function Rules.tip(option, text)
    if text == nil or ISToolTip == nil or type(ISToolTip.new) ~= "function" then return option end
    local tooltip = ISToolTip:new()
    if type(tooltip.initialise) == "function" then tooltip:initialise() end
    if type(tooltip.setVisible) == "function" then tooltip:setVisible(false) end
    tooltip.description = text
    option.toolTip = tooltip
    return option
end

function Rules.confirmThen(playerNum, text, callback, square)
    local console = ProjectALife.AdminConsole
    if console == nil or type(console.confirm) ~= "function" then return false end
    return console.confirm(playerNum, text, function() callback(playerNum, square) end)
end

function Rules.openConsole(playerNum, square)
    local console = ProjectALife.AdminConsole
    if console == nil then return ALifeDebugSpawnerWindow.openClassic(playerNum, square, nil) end
    local window = console.open(playerNum, { square = square })
    if window == nil then return ALifeDebugSpawnerWindow.openClassic(playerNum, square, nil) end
    return window
end

function Rules.openCars(playerNum)
    local console = ProjectALife.AdminConsole
    if console == nil then return nil end
    return console.open(playerNum, { tab = "cars" })
end

function Rules.setSpawnTarget(playerNum, square)
    local console = ProjectALife.AdminConsole
    if console == nil then return false end
    return console.setSpot(playerNum, square)
end

function Rules.purgeRadius(playerNum, reach, square)
    local subject = getSpecificPlayer(playerNum)
    if subject == nil or type(sendClientCommand) ~= "function" then return end
    local ox, oy = subject:getX(), subject:getY()
    if square ~= nil then
        pcall(function() ox, oy = square:getX(), square:getY() end)
    end
    sendClientCommand(subject, "ProjectALife", "debugPurgeActors", { radius = reach, x = ox, y = oy })
    subject:Say(ProjectALife.Text.ui("A-Life: removing actors within {n} tiles", { n = reach }))
end

function Rules.purgeEverything(playerNum)
    local subject = getSpecificPlayer(playerNum)
    if subject == nil or type(sendClientCommand) ~= "function" then return end
    sendClientCommand(subject, "ProjectALife", "debugPurgeActors", {})
    subject:Say(ProjectALife.Text.ui("A-Life: removing every actor"))
end

function Rules.purgeSquads(playerNum)
    local subject = getSpecificPlayer(playerNum)
    if subject == nil or type(sendClientCommand) ~= "function" then return end
    sendClientCommand(subject, "ProjectALife", "debugSquadDelete", { all = true })
    subject:Say(ProjectALife.Text.ui("A-Life: removing every squad"))
end

function Rules.deleteOutpost(playerNum, square)
    if square == nil or type(sendClientCommand) ~= "function" then return end
    local player = getSpecificPlayer(playerNum)
    if player == nil then return end
    sendClientCommand(player, "ProjectALife", "debugOutpostDelete",
        { x = square:getX(), y = square:getY(), reach = 60 })
end

function Rules.resetCreator(playerNum)
    local subject = getSpecificPlayer(playerNum)
    if subject == nil or type(sendClientCommand) ~= "function" then return end
    sendClientCommand(subject, "ProjectALife", "debugResetCreator", {})
    subject:Say(ProjectALife.Text.ui("A-Life: custom profiles and factions cleared"))
end

function Rules.creatorAllowed(playerNum)
    if type(isClient) ~= "function" then return false end
    local okClient, client = pcall(isClient)
    if not okClient then return false end
    if client ~= true then return true end
    if type(isAdmin) == "function" then
        local okAdmin, admin = pcall(isAdmin)
        if okAdmin and admin == true then return true end
    end
    if type(getSpecificPlayer) ~= "function" then return false end
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil or type(player.getAccessLevel) ~= "function" then return false end
    local okLevel, level = pcall(player.getAccessLevel, player)
    return okLevel and string.lower(tostring(level or "")) == "admin"
end

function Rules.openCreator()
    if ProjectALife.CreatorScreen == nil then
        pcall(require, "ProjectALife/Interface/Creator/ALifeCreatorScreen")
    end
    local creator = ProjectALife.CreatorScreen
    if creator ~= nil and type(creator.open) == "function" then creator.open() end
end

function Rules.addCreator(menu, playerNum)
    local Text = ProjectALife.Text
    local option = menu:addOption(Text.ui("A-Life Creator"), playerNum, Rules.openCreator)
    if not Rules.creatorAllowed(playerNum) then
        Rules.hint(option, Text.ui("Only a server admin can change factions and NPCs here."))
    end
    return option
end

function Rules.openStatus(playerNum)
    if type(ALifeStatusWindow) ~= "table" or type(ALifeStatusWindow.toggle) ~= "function" then return false end
    if type(getSpecificPlayer) ~= "function" or getSpecificPlayer(playerNum or 0) == nil then return false end
    ALifeStatusWindow.toggle(playerNum or 0)
    return true
end

function Rules.openReport(playerNum)
    local report = ProjectALife.BugReport
    if report == nil or type(report.open) ~= "function" then return false end
    if type(getSpecificPlayer) ~= "function" or getSpecificPlayer(playerNum or 0) == nil then return false end
    return report.open(playerNum or 0)
end

function Rules.openDiscord()
    local link = ProjectALife.DiscordLink
    if link == nil or type(link.open) ~= "function" then return false end
    return link.open()
end

function Rules.dropTools(player)
    local prefs = ProjectALife.MenuPrefs
    if player ~= nil and prefs ~= nil and prefs.allowed(player) then return false end
    local compass = ProjectALife.EncounterCompass
    if compass ~= nil and type(compass.hide) == "function" then compass.hide() end
    local squadMap = ProjectALife.SquadMap
    if squadMap ~= nil and type(squadMap.hide) == "function" then squadMap.hide() end
    local spawner = ALifeDebugSpawnerWindow
    if type(spawner) == "table" and spawner.instance ~= nil and type(spawner.instance.close) == "function" then
        spawner.instance:close()
    end
    local adminConsole = ProjectALife.AdminConsole
    if adminConsole ~= nil and type(adminConsole.closeAll) == "function" then adminConsole.closeAll() end
    local console = ProjectALife.EncounterConsole
    if console ~= nil and type(console.closeInstance) == "function" then console.closeInstance() end
    return true
end

function Rules.apply(player, quiet)
    local prefs = ProjectALife.MenuPrefs
    local permitted = player ~= nil and prefs.permitted(player)
    local recorder = permitted and prefs.recorder()
    local box = ProjectALife.BlackBox
    if box ~= nil then
        if type(box.setEnabled) == "function" then box.setEnabled(recorder)
        else box.enabled = recorder end
    end
    Rules.dropTools(player)
    if player == nil or quiet == true then return false end
    local payload = { enabled = permitted and prefs.diagnostics() == true, recorder = recorder }
    if type(isClient) == "function" and isClient()
            and type(sendClientCommand) == "function" then
        sendClientCommand(player, "ProjectALife", "alifeDiagnostics", payload)
        return true
    end
    local service = ProjectALife.DebugService
    if service ~= nil and type(service.handle) == "function" then
        service.handle("ProjectALife", "alifeDiagnostics", player, payload)
        return true
    end
    return false
end

function Rules.separator(menu)
    local option = menu:addOption("--------------------")
    option.notAvailable, option.isDisabled = true, true
    return option
end

return Rules
