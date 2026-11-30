require "ProjectALife/Admin/ALifeAdminClientActions"
require "ProjectALife/Experimental/ALifeAnimTest"

ProjectALife = ProjectALife or {}

local Client = ProjectALife.AdminClientActions
local T = ProjectALife.AnimTest

T.REFUSED_TEXT = "Anim Test Squad needs the row anim4_testfaction on"

function T.parseArgument(argument)
    local key, mode = string.match(tostring(argument or ""), "^([%w_]+):([%w_]+)$")
    if key == nil then key, mode = T.data.specs[1].key, tostring(argument or "") end
    if mode ~= "patrol" then mode = "guard" end
    return key, mode
end

function T.spawnOne(console, playerNum, spec)
    if spec == nil then return false end
    local built = console.spawn(playerNum, spec)
    if type(built) == "table" and built.ok == true then
        T.metrics.spawned = T.metrics.spawned + 1
        return true
    end
    T.metrics.refused = T.metrics.refused + 1
    return false
end

Client.handlers.animtest = function(playerNum, window, argument)
    local console = ProjectALife.AdminConsole
    if console == nil or type(console.spawn) ~= "function" then return false end
    if not T.active() then
        console.log(playerNum, T.REFUSED_TEXT, "error")
        T.metrics.refused = T.metrics.refused + 1
        return false
    end
    local key, mode = T.parseArgument(argument)
    if key == "arena" then
        local list = T.arenaSpecs(mode)
        local made = 0
        for _, spec in ipairs(list) do
            if T.spawnOne(console, playerNum, spec) then made = made + 1 end
        end
        if made < 4 then console.log(playerNum, "Anim test arena: " .. made .. " of 4 squads sent", "error") end
        return made > 0
    end
    local squad = T.specByKey(key)
    local spec = squad ~= nil and T.spawnSpec(mode, nil, squad) or nil
    if spec == nil then
        console.log(playerNum, "Anim Test squad " .. tostring(key) .. " could not be built", "error")
        T.metrics.refused = T.metrics.refused + 1
        return false
    end
    return T.spawnOne(console, playerNum, spec)
end

Client.handlers.animtestwar = function(playerNum, window, argument)
    local console = ProjectALife.AdminConsole
    if console == nil then return false end
    if not T.active() then
        console.log(playerNum, T.REFUSED_TEXT, "error")
        return false
    end
    local versus = argument == "versus" or argument == "all"
    local player = argument == "all"
    local count = T.setHostile(versus, player)
    if type(isClient) == "function" and isClient() and type(sendClientCommand) == "function" then
        local who = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum) or nil
        if who ~= nil then sendClientCommand(who, "ProjectALifeAnimTest", "relations", { versus = versus, player = player }) end
    end
    local text = "Anim Test factions are neutral again"
    if versus then text = "Anim Test factions are hostile to each other" end
    if player then text = "Anim Test factions are hostile to each other and to you" end
    console.log(playerNum, text .. " (" .. tostring(count) .. " factions in the catalog)")
    return true
end

return Client
