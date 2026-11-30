require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/TowerWar/ALifeTowerWar"

ProjectALife = ProjectALife or {}

local Boot = { faults = 0 }
ProjectALife.TowerWarBoot = Boot

function Boot.tick()
    local ok, err = pcall(ProjectALife.TowerWar.tick)
    if not ok then
        Boot.faults = Boot.faults + 1
        if Boot.faults <= 3 then print("[ALIFE-TOWERWAR] tick failed: " .. string.sub(tostring(err), 1, 160)) end
    end
end

function Boot.restart()
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Endings")) then return end
    ProjectALife.TowerWar.reset()
end

if type(Events) == "table" then
    if ProjectALife.Handlers ~= nil then
        ProjectALife.Handlers.add("OnTick", "ALifeTowerWar", Boot.tick, { every = 30 })
    elseif Events.OnTick ~= nil then
        Events.OnTick.Add(Boot.tick)
    end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Boot.restart) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(Boot.restart) end
end

return Boot
