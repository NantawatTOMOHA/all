ProjectALife = ProjectALife or {}

local C = {}
ProjectALife.CarSpawnCondition = C

function C.prepare(car)
    if car == nil then return false, "Spawned car is missing." end
    local parts = {}
    for _, id in ipairs({ "Engine", "Battery", "GasTank" }) do
        local part = car:getPartById(id)
        if part == nil then return false, "Spawned car has no " .. id .. "." end
        parts[#parts + 1] = part
    end
    for _, part in ipairs(parts) do part:repair() end
    for _, part in ipairs(parts) do
        if part:getCondition() < 100 then return false, "Spawned car could not repair " .. part:getId() .. "." end
    end
    local tank = parts[3]
    if tank:getContainerCapacity() <= 0 then return false, "Spawned car has no usable fuel tank." end
    tank:setContainerContentAmount(tank:getContainerCapacity())
    car:transmitPartModData(tank)
    if car:getEngineQuality() < 100 or not car:isEngineWorking() or car:getBatteryCharge() < 0.99 then
        return false, "Spawned car failed its engine or battery check."
    end
    return true
end

return C
