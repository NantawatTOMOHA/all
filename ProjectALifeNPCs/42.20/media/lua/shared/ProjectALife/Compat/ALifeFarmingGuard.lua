ProjectALife = ProjectALife or {}
local Guard = {}
ProjectALife.FarmingGuard = Guard

local function isNpc(body)
    local interop = ProjectALife.Interop
    return interop ~= nil and interop.isNpc(body) == true
end

function Guard.onlyNpcs(square)
    local crop = ProjectALife.CropGuard
    if crop ~= nil and type(crop.npcMayTrample) == "function" and crop.npcMayTrample() then return false end
    if square == nil or type(square.getMovingObjects) ~= "function" then return false end
    local list = square:getMovingObjects()
    if list == nil then return false end
    local npcs = 0
    for index = 0, list:size() - 1 do
        local body = list:get(index)
        if isNpc(body) then
            npcs = npcs + 1
        elseif instanceof(body, "IsoZombie") or instanceof(body, "IsoPlayer")
                or instanceof(body, "BaseVehicle") then
            return false
        end
    end
    return npcs > 0
end

local function wrap(system)
    if type(system) ~= "table" or type(system.destroyPlant) ~= "function"
            or rawget(system, "alifeDestroyWrapped") == true then return false end
    local original = system.destroyPlant
    system.destroyPlant = function(square, ...)
        if Guard.onlyNpcs(square) then return end
        return original(square, ...)
    end
    rawset(system, "alifeDestroyWrapped", true)
    return true
end

function Guard.install()
    local server = type(SFarmingSystem) == "table" and wrap(SFarmingSystem)
    local client = type(CFarmingSystem) == "table" and wrap(CFarmingSystem)
    return server or client
end

if type(Events) == "table" then
    if Events.OnGameStart then Events.OnGameStart.Add(Guard.install) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(Guard.install) end
end
return Guard
