require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Ending/ALifeEndingDirector"
require "ProjectALife/Ending/ALifeEndingWorld"

ProjectALife = ProjectALife or {}

local Boot = { faults = 0 }
ProjectALife.EndingBoot = Boot

function Boot.tick()
    local director = ProjectALife.EndingDirector
    local ok, err = pcall(director.tick)
    if not ok then
        Boot.faults = Boot.faults + 1
        if Boot.faults <= 3 then print("[ALIFE-ENDING] tick failed: " .. string.sub(tostring(err), 1, 160)) end
    end
end

function Boot.restart()
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Endings")) then return end
    local director = ProjectALife.EndingDirector
    director.reset()
    local ok, err = pcall(director.recover)
    if not ok then print("[ALIFE-ENDING] recover failed: " .. string.sub(tostring(err), 1, 160)) end
end

function Boot.onDeath(player)
    local world = ProjectALife.EndingWorld
    if world == nil or type(world.forgetFlags) ~= "function" then return false end
    return world.forgetFlags(player)
end

function Boot.onCommand(module, command, player, args)
    if module ~= "ProjectALife" or player == nil or type(args) ~= "table" then return end
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Endings")) then return end
    if command == "endingChoice" then
        ProjectALife.EndingDirector.onChoice(player, args.choice)
    elseif command == "endingAnswer" then
        local ok, err = pcall(ProjectALife.EndingDirector.answerCall, player)
        if not ok then print("[ALIFE-ENDING] answer failed: " .. string.sub(tostring(err), 1, 200)) end
    elseif command == "endingEnter" then
        pcall(ProjectALife.EndingDirector.enterRequest, player)
    end
end

if type(Events) == "table" then
    if ProjectALife.Handlers ~= nil then
        ProjectALife.Handlers.add("OnTick", "ALifeEndingDirector", Boot.tick, { every = 30 })
    elseif Events.OnTick ~= nil then
        Events.OnTick.Add(Boot.tick)
    end
    if Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Boot.onCommand", Boot.onCommand) or Boot.onCommand) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Boot.restart) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(Boot.restart) end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(Boot.onDeath, true)) end
end

return Boot
