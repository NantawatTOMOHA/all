require "ProjectALife/Admin/ALifeAdminClientActions"
require "ProjectALife/Experimental/ALifeTestFac"

ProjectALife = ProjectALife or {}

local Client = ProjectALife.AdminClientActions
local Fac = ProjectALife.TestFac

Client.handlers.testfacPlace = function(playerNum, window, argument)
    local place = Fac.placeOf(argument)
    if place == nil then return false end
    Fac.place = place.id
    local console = ProjectALife.AdminConsole
    local state = console.player(playerNum)
    local note = place.label
    if place.id == "cursor" and state.target == nil then
        note = note .. " (no clicked spot yet, using 15 ahead)"
    end
    console.log(playerNum, "TEST spawn " .. string.lower(note))
    return true
end

Client.handlers.testfac = function(playerNum, window, argument)
    local console = ProjectALife.AdminConsole
    local state = console.player(playerNum)
    local spec = Fac.spawnSpec(argument, Fac.place, state.target)
    if spec == nil then
        console.log(playerNum, "Unknown TEST squad " .. tostring(argument), "error")
        Fac.metrics.refused = Fac.metrics.refused + 1
        return false
    end
    local built = console.spawn(playerNum, spec)
    if type(built) == "table" and built.ok == true then
        Fac.metrics.spawned = Fac.metrics.spawned + 1
        return true
    end
    Fac.metrics.refused = Fac.metrics.refused + 1
    return false
end

return Client
