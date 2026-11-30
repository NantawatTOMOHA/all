require "ProjectALife/Combat/ALifeMeleeShoveShared"

ProjectALife = ProjectALife or {}

local function onServerCommand(module, command, message)
    if module ~= "ProjectALife" or command ~= "meleeStagger" then return end
    local shove = ProjectALife.MeleeShove
    if shove ~= nil and type(shove.applyRemote) == "function" then shove.applyRemote(message) end
end

if type(Events) == "table" and Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then
    Events.OnServerCommand.Add(onServerCommand)
end
