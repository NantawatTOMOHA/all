require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Companions/ALifeCompanionClient"

ProjectALife = ProjectALife or {}

local Rows = { wrapped = false, row = "comp4_pack" }
ProjectALife.TestCompanionsClient = Rows

function Rows.enabled()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Rows.row) == true
end

function Rows.spawnAll()
    return ProjectALife.CompanionClient.send("companionPackSpawn", {})
end

function Rows.recruitAll()
    return ProjectALife.CompanionClient.send("companionPackRecruit", {})
end

function Rows.addRows(menu, player)
    local client = ProjectALife.CompanionClient
    -- menu group: dev, Diagnostics only
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.menuDevRows) == "function" and not prefs.menuDevRows(player) then return false end
    if menu == nil or player == nil or not Rows.enabled() or not client.canSpawn(player) then return false end
    if type(client.rowsAllowed) == "function" and not client.rowsAllowed(player) then return false end
    menu:addOption(ProjectALife.Text.ui("Spawn test companions (4)"), nil, Rows.spawnAll)
    menu:addOption(ProjectALife.Text.ui("Recruit all test companions"), nil, Rows.recruitAll)
    return true
end

function Rows.install()
    local client = ProjectALife.CompanionClient
    if Rows.wrapped or client == nil or type(client.addSpawnRow) ~= "function" then return false end
    local original = client.addSpawnRow
    client.addSpawnRow = function(menu, player)
        local option = original(menu, player)
        Rows.addRows(menu, player)
        return option
    end
    for _, command in ipairs({ "companionPackSpawn", "companionPackRecruit" }) do
        if not client.known(command) then client.COMMANDS[#client.COMMANDS + 1] = { command = command } end
    end
    Rows.wrapped = true
    return true
end

Rows.install()

return Rows
