require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.ForeignAllies ~= nil then return ProjectALife.ForeignAllies end

local Allies = {
    variables = { "NotAloneBody", "SurvivorNPC" },
    dataKeys = { "notAloneBody" },
    maskUids = { ["SWM:companion"] = true },
    names = { rin = true },
    followTiles = 14,
    cacheMs = 1500,
    cacheCap = 1024,
    cache = {},
    cached = 0,
    metrics = { asked = 0, marked = 0, generic = 0 },
}
ProjectALife.ForeignAllies = Allies

function Allies.on()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("foreign_allies_safe") == true
end

function Allies.dataOf(body)
    if type(body.getModData) ~= "function" then return nil end
    if type(body.hasModData) == "function" then
        local ok, has = pcall(body.hasModData, body)
        if not ok or has ~= true then return nil end
    end
    local ok, data = pcall(body.getModData, body)
    if ok and type(data) == "table" then return data end
    return nil
end

function Allies.isAlife(body, data)
    if data ~= nil then
        local uid = data.ProjectALifeUID
        if data.ProjectALifeOwned ~= nil or data.ProjectALifeActor == true then return true end
        if type(uid) == "string" and uid ~= "" and Allies.maskUids[uid] ~= true then return true end
    end
    if type(body.getVariableString) == "function" then
        local ok, uid = pcall(body.getVariableString, body, "ALifeUID")
        if ok and uid ~= nil and uid ~= "" then return true end
    end
    return false
end

function Allies.marker(body, data)
    if type(body.getVariableBoolean) == "function" then
        for index = 1, #Allies.variables do
            local ok, value = pcall(body.getVariableBoolean, body, Allies.variables[index])
            if ok and value == true then return true end
        end
    end
    if data ~= nil then
        for index = 1, #Allies.dataKeys do
            if data[Allies.dataKeys[index]] == true then return true end
        end
        if type(data.ProjectALifeUID) == "string" and Allies.maskUids[data.ProjectALifeUID] == true then return true end
    end
    return false
end

function Allies.nameMatch(body)
    if type(body.getDescriptor) ~= "function" then return false end
    local ok, desc = pcall(body.getDescriptor, body)
    if not ok or desc == nil or type(desc.getForename) ~= "function" then return false end
    local okName, name = pcall(desc.getForename, desc)
    return okName and type(name) == "string" and Allies.names[string.lower(name)] == true
end

function Allies.targetsPlayer(body)
    if type(body.getTarget) ~= "function" then return false end
    local ok, target = pcall(body.getTarget, body)
    if not ok or target == nil then return false end
    if type(instanceof) == "function" then
        local isPlayer, yes = pcall(instanceof, target, "IsoPlayer")
        return isPlayer and yes == true
    end
    return type(target.getPlayerNum) == "function"
end

function Allies.playerList()
    local out = {}
    if type(getNumActivePlayers) == "function" and type(getSpecificPlayer) == "function" then
        for index = 0, (tonumber(getNumActivePlayers()) or 0) - 1 do
            local player = getSpecificPlayer(index)
            if player ~= nil then out[#out + 1] = player end
        end
    end
    if #out == 0 and type(getOnlinePlayers) == "function" then
        local list = getOnlinePlayers()
        if list ~= nil and type(list.size) == "function" then
            for index = 0, list:size() - 1 do out[#out + 1] = list:get(index) end
        end
    end
    return out
end

function Allies.nearPlayer(body)
    local list = Allies.playerList()
    local bx, by = body:getX(), body:getY()
    local reach = Allies.followTiles * Allies.followTiles
    for index = 1, #list do
        local player = list[index]
        local dx, dy = player:getX() - bx, player:getY() - by
        if dx * dx + dy * dy <= reach then return true end
    end
    return false
end

-- Generic rule: foreign mod data, disabled body, staying near a player, not hunting one.
function Allies.generic(body, data)
    if data == nil then return false end
    local any = false
    for _ in pairs(data) do any = true break end
    if not any then return false end
    local useless = false
    if type(body.isUseless) == "function" then
        local ok, value = pcall(body.isUseless, body)
        useless = ok and value == true
    end
    if not useless and not Allies.nameMatch(body) then return false end
    if Allies.targetsPlayer(body) then return false end
    return Allies.nearPlayer(body)
end

function Allies.evaluate(body)
    local data = Allies.dataOf(body)
    if Allies.marker(body, data) then
        Allies.metrics.marked = Allies.metrics.marked + 1
        return true
    end
    if Allies.isAlife(body, data) then return false end
    if Allies.generic(body, data) then
        Allies.metrics.generic = Allies.metrics.generic + 1
        return true
    end
    return false
end

function Allies.is(body)
    if body == nil or not Allies.on() then return false end
    local kind = type(body)
    if kind ~= "table" and kind ~= "userdata" then return false end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local hit = Allies.cache[body]
    if hit ~= nil and now >= hit.at and now - hit.at < Allies.cacheMs then return hit.yes end
    Allies.metrics.asked = Allies.metrics.asked + 1
    local ok, yes = pcall(Allies.evaluate, body)
    yes = ok and yes == true
    if hit == nil then
        if Allies.cached >= Allies.cacheCap then Allies.cache, Allies.cached = {}, 0 end
        Allies.cached = Allies.cached + 1
    end
    Allies.cache[body] = { at = now, yes = yes }
    return yes
end

function Allies.reset()
    Allies.cache, Allies.cached = {}, 0
end

return Allies
