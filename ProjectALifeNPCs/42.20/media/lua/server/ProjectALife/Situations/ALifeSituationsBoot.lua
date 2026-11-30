require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Situations/ALifeSituationsServer"
require "ProjectALife/Situations/ALifeSituationsTalkServer"

ProjectALife = ProjectALife or {}

local Boot = { faults = 0 }
ProjectALife.SituationsBoot = Boot

function Boot.tick()
    local director = ProjectALife.SituationsServer
    local ok, err = pcall(director.tick)
    if not ok then
        Boot.faults = Boot.faults + 1
        director.metrics.faults = director.metrics.faults + 1
        if Boot.faults <= 3 then print("[ALIFE-SITUATIONS] tick failed: " .. string.sub(tostring(err), 1, 160)) end
    end
end

function Boot.restart()
    local director = ProjectALife.SituationsServer
    director.reset()
    local ok, err = pcall(director.recover)
    if not ok then print("[ALIFE-SITUATIONS] recover failed: " .. string.sub(tostring(err), 1, 160)) end
end

if type(Events) == "table" then
    if ProjectALife.Handlers ~= nil then
        ProjectALife.Handlers.add("OnTick", "ALifeSituations", Boot.tick, { every = 8 })
    elseif Events.OnTick ~= nil then
        Events.OnTick.Add(Boot.tick)
    end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Boot.restart) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(Boot.restart) end
end

return Boot
