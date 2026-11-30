ProjectALife = ProjectALife or {}
local Guard = { hooks = setmetatable({}, { __mode = "k" }), heliRadius = 8, heliFreshMs = 4000 }
ProjectALife.CropGuard = Guard

function Guard.rowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("crop_protect") == true
end

-- NPC_TrampleCrops: on lets A-Life bodies trample like vanilla zombies. Missing option reads off.
function Guard.npcMayTrample()
    if not Guard.rowOn() then return false end
    local options = ProjectALife.Options
    return options ~= nil and type(options.flag) == "function" and options.flag("Feature_NpcTrampleCrops") == true
end

function Guard.onlyNpcs(square)
    if square == nil or type(instanceof) ~= "function" then return false end
    local bodies = square:getMovingObjects()
    if bodies == nil or bodies:size() == 0 then return false end
    for index = 0, bodies:size() - 1 do
        local body = bodies:get(index)
        if not instanceof(body, "IsoZombie") or body:isDead() or not body:hasModData() then return false end
        local data = body:getModData()
        if type(data) ~= "table" or type(data.ProjectALifeUID) ~= "string" then return false end
    end
    return true
end

-- An A-Life aircraft placed within heliRadius tiles of the square in the last heliFreshMs.
function Guard.heliNear(square)
    if square == nil or type(square.getX) ~= "function" then return false end
    local body = ProjectALife.HeliBody
    if body == nil or type(body.last) ~= "table" or type(getTimestampMs) ~= "function" then return false end
    local now = getTimestampMs()
    local sx, sy = square:getX(), square:getY()
    for _, seen in pairs(body.last) do
        if type(seen) == "table" and type(seen.at) == "number" and now - seen.at <= Guard.heliFreshMs
                and math.abs(seen.x - sx) <= Guard.heliRadius and math.abs(seen.y - sy) <= Guard.heliRadius then
            return true
        end
    end
    return false
end

function Guard.skip(square)
    if not Guard.rowOn() then return Guard.onlyNpcs(square) end
    if Guard.heliNear(square) then return true end
    return not Guard.npcMayTrample() and Guard.onlyNpcs(square)
end

function Guard.hook(system)
    if type(system) ~= "table" or type(system.destroyPlant) ~= "function" then return false end
    local current = system.destroyPlant
    if Guard.hooks[system] == current then return true end
    local wrapped = function(square)
        if Guard.skip(square) then return end
        return current(square)
    end
    Guard.hooks[system] = wrapped
    system.destroyPlant = wrapped
    return true
end

function Guard.install()
    Guard.hook(CFarmingSystem)
    Guard.hook(SFarmingSystem)
end

Guard.install()
if Events and Events.OnGameStart then Events.OnGameStart.Add(Guard.install) end
if Events and Events.OnServerStarted then Events.OnServerStarted.Add(Guard.install) end
return Guard
