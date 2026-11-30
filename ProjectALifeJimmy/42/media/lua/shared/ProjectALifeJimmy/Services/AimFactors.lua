-- Aim factors: several features weaken an NPC's aim (Injuries: hurt arms; Needs: hunger,
-- tiredness, stress). Each sets its own factor on the shell's mod data; the product scales
-- A-Life's per-NPC aim percents (ProjectALifeAimPlayerPercent / ...ZombiePercent). The NPC's
-- own values are kept and put back once every factor is gone.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local A = { floor = 0.3 }
J.AimFactors = A

-- data: the shell's mod data; source: a feature id; factor: 0-1 (1 or more clears it).
function A.set(data, source, factor)
    if type(data) ~= "table" then return end
    factor = tonumber(factor) or 1
    local factors = type(data.jimmyAimFactors) == "table" and data.jimmyAimFactors or {}
    factors[source] = factor < 1 and factor or nil
    local product = 1
    for _, f in pairs(factors) do product = product * f end
    if product >= 1 then
        data.jimmyAimFactors = nil
        if data.jimmyAimSaved then
            data.ProjectALifeAimPlayerPercent, data.ProjectALifeAimZombiePercent = data.jimmyAimPlayer, data.jimmyAimZombie
            data.jimmyAimSaved, data.jimmyAimPlayer, data.jimmyAimZombie = nil, nil, nil
        end
        return 1
    end
    data.jimmyAimFactors = factors
    if not data.jimmyAimSaved then
        data.jimmyAimSaved, data.jimmyAimPlayer, data.jimmyAimZombie = true, data.ProjectALifeAimPlayerPercent, data.ProjectALifeAimZombiePercent
    end
    product = math.max(A.floor, product)
    local settings = ProjectALife and ProjectALife.Settings
    local world = settings and type(settings.current) == "table" and settings.current or {}
    local zombieBase = tonumber(data.jimmyAimZombie) or tonumber(world.aimZombiePercent) or 100
    data.ProjectALifeAimPlayerPercent = math.floor((tonumber(data.jimmyAimPlayer) or 100) * product)
    data.ProjectALifeAimZombiePercent = math.floor(zombieBase * product)
    return product
end

return A
