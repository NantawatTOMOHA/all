Vehicles = Vehicles or {}
Vehicles.Init = Vehicles.Init or {}
Vehicles.Update = Vehicles.Update or {}

Vehicles.Init.ALifeHeliSolid = function(vehicle, part)
    if part == nil or type(part.setModelVisible) ~= "function" then return end
    part:setModelVisible("Default", true)
end

Vehicles.Init.ALifeHeliBlur = function(vehicle, part)
    if part == nil or type(part.setModelVisible) ~= "function" then return end
    part:setModelVisible("Default", false)
end

Vehicles.Init.ALifeHeliLadder = function(vehicle, part)
    if part == nil or type(part.setModelVisible) ~= "function" then return end
    for _, name in ipairs({ "Length1", "Length2", "Length3", "Length4" }) do
        part:setModelVisible(name, false)
    end
end

Vehicles.Init.ALifeHeliRope = function(vehicle, part)
    if part == nil or type(part.setModelVisible) ~= "function" then return end
    for _, letter in ipairs({ "S", "L", "R" }) do
        for level = 1, 18 do part:setModelVisible(string.format("%s%02d", letter, level), false) end
    end
end

Vehicles.Init.ALifeHeliDoor = function(vehicle, part)
    if vehicle == nil or part == nil or type(part.setModelVisible) ~= "function" then return end
    part:setModelVisible("Default", part:getInventoryItem() ~= nil)
    local door = part:getDoor()
    local lab = ProjectALife and ProjectALife.Experiments
    if type(isServer) == "function" and isServer() == true and (lab == nil or lab.enabled("ghsync2_heli_headless") == true) then return end
    vehicle:playPartAnim(part, door ~= nil and door:isOpen() and "Opened" or "Closed")
end

Vehicles.Init.ALifeHeliMarkings = function(vehicle, part)
    if part == nil or type(part.setModelVisible) ~= "function" then return end
    local combat = ProjectALife and ProjectALife.HeliCombat
    part:setModelVisible("Defund", combat ~= nil and combat.markingsShown(vehicle) == true)
end

return Vehicles
