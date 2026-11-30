require "ProjectALife/Driving/ALifeVehicleProfiles"

local P = ProjectALife.VehicleProfiles

function P.warm()
    if type(isClient) == "function" and isClient() then return end
    pcall(P.scan, false)
end

if Events ~= nil then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(P.warm) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(P.warm) end
end
