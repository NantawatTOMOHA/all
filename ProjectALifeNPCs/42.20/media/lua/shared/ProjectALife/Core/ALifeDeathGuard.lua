require "ProjectALife/Core/ALifeSafeCall"
ProjectALife = ProjectALife or {}

local DeathGuard = ProjectALife.DeathGuard or {}
ProjectALife.DeathGuard = DeathGuard

function DeathGuard.active()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" then return true end
    return lab.enabled("animal_death_guard") ~= false
end

function DeathGuard.human(player)
    if player == nil or type(player) == "string" then return false end
    if type(instanceof) == "function" then
        local ok, isPlayer = pcall(instanceof, player, "IsoPlayer")
        if not ok or isPlayer ~= true then return false end
        local okAnimal, isAnimal = pcall(instanceof, player, "IsoAnimal")
        if okAnimal and isAnimal == true then return false end
    end
    if type(player.isAnimal) == "function" and player:isAnimal() == true then return false end
    if type(player.isNpc) == "function" and player:isNpc() == true then return false end
    return true
end

function DeathGuard.realPlayerDeath(player, serverSide)
    if not DeathGuard.active() then return true end
    if not DeathGuard.human(player) then return false end
    if serverSide == true then return true end
    if type(player.isLocalPlayer) == "function" then return player:isLocalPlayer() == true end
    return true
end

function DeathGuard.wrap(handler, serverSide)
    return function(player, ...)
        if not DeathGuard.realPlayerDeath(player, serverSide) then return end
        local safe = ProjectALife.SafeCall
        if safe ~= nil and safe.on() then
            local ok, result = pcall(handler, player, ...)
            if not ok then safe.report("OnPlayerDeath", result) return end
            return result
        end
        return handler(player, ...)
    end
end

return DeathGuard
