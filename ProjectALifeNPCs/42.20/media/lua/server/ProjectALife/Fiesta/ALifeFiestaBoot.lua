require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Fiesta/ALifeFiesta"
require "ProjectALife/Fiesta/ALifeFiestaSpeed"

ProjectALife = ProjectALife or {}

local Boot = { faults = 0 }
ProjectALife.FiestaBoot = Boot

function Boot.tick()
    local director = ProjectALife.Fiesta
    local ok, err = pcall(director.tick)
    if ok then ok, err = pcall(ProjectALife.FiestaSpeed.tick, director.api().nowMs()) end
    if not ok then
        Boot.faults = Boot.faults + 1
        if Boot.faults <= 3 then print("[ALIFE-FIESTA] tick failed: " .. string.sub(tostring(err), 1, 160)) end
    end
end

function Boot.restart()
    local director = ProjectALife.Fiesta
    director.reset()
    ProjectALife.FiestaSpeed.reset()
    local ok, err = pcall(director.recover)
    if not ok then print("[ALIFE-FIESTA] recover failed: " .. string.sub(tostring(err), 1, 160)) end
    pcall(ProjectALife.FiestaSpeed.refresh)
end

if type(Events) == "table" then
    if ProjectALife.Handlers ~= nil then
        ProjectALife.Handlers.add("OnTick", "ALifeFiesta", Boot.tick, { every = 8 })
    elseif Events.OnTick ~= nil then
        Events.OnTick.Add(Boot.tick)
    end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Boot.restart) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(Boot.restart) end
end

return Boot
