require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
local G = { baseKey = "ProjectALifeEngineBase", ratio = 2, scanTicks = 30, tickCount = 0, seen = {}, logged = {} }
ProjectALife.CarPowerGuard = G

function G.on()
    local x = ProjectALife.Experiments
    return x ~= nil and x.enabled("car_power_guard") == true
end

function G.say(key, text)
    if G.logged[key] then return end
    G.logged[key] = true
    print("[ALifeCarPower] " .. text)
end

function G.key(car)
    if type(car.getId) == "function" then return tostring(car:getId()) end
    return tostring(car)
end

function G.data(car)
    if type(car.getModData) ~= "function" then return nil end
    return car:getModData()
end

function G.owned(car)
    local data = G.data(car)
    if type(data) ~= "table" then return false end
    return data.ProjectALifeCarLife ~= nil or data.ProjectALifeCarOffline ~= nil or data[G.baseKey] ~= nil
end

function G.playerDriven(car)
    if type(car.getDriver) ~= "function" then return false end
    local driver = car:getDriver()
    if driver == nil then return false end
    if type(instanceof) == "function" then return instanceof(driver, "IsoPlayer") == true end
    return type(driver.getPlayerNum) == "function"
end

function G.scriptForce(car)
    if type(car.getScript) ~= "function" then return nil end
    local script = car:getScript()
    if script == nil or type(script.getEngineForce) ~= "function" then return nil end
    return tonumber(script:getEngineForce())
end

function G.base(car)
    local data = G.data(car)
    if type(data) == "table" and tonumber(data[G.baseKey]) ~= nil then return tonumber(data[G.baseKey]) end
    return G.scriptForce(car)
end

function G.store(car, base)
    local data = G.data(car)
    if type(data) == "table" and base ~= nil and data[G.baseKey] == nil then data[G.baseKey] = base end
end

function G.apply(car, quality, power)
    car:setEngineFeature(quality, car:getEngineLoudness(), power)
    if type(car.transmitEngine) == "function" then pcall(car.transmitEngine, car) end
end

function G.write(car, quality, ctx)
    ctx = ctx or {}
    if not G.on() then
        car:setEngineFeature(quality, car:getEngineLoudness(), ctx.power or G.scriptForce(car) or 0)
        return true
    end
    if G.playerDriven(car) then
        G.say("drv" .. G.key(car), "refused engine write on player-driven car " .. G.key(car))
        return false
    end
    if ctx.owned == true or G.owned(car) then
        local base = G.base(car) or ctx.power
        if base == nil then return false end
        G.store(car, base)
        G.apply(car, quality, base)
        return true
    end
    if ctx.admin == true and ctx.power ~= nil then
        G.apply(car, quality, ctx.power)
        return true
    end
    G.say("skip" .. G.key(car), "refused engine write on car " .. G.key(car) .. " that A-Life does not own")
    return false
end

function G.restore(car, why)
    if not G.owned(car) then return false end
    local data = G.data(car)
    local base = type(data) == "table" and tonumber(data[G.baseKey]) or nil
    if base == nil then return false end
    local power = type(car.getEnginePower) == "function" and tonumber(car:getEnginePower()) or nil
    if power == nil or power == base then return false end
    local quality = type(car.getEngineQuality) == "function" and car:getEngineQuality() or 100
    G.apply(car, quality, base)
    G.say("fix" .. G.key(car), "restored engine power " .. tostring(power) .. " -> " .. tostring(base) .. " on car " .. G.key(car) .. " (" .. tostring(why) .. ")")
    return true
end

function G.check(car)
    if car == nil or not G.on() or type(car.getEnginePower) ~= "function" then return false end
    local power = tonumber(car:getEnginePower())
    if power == nil then return false end
    if G.owned(car) then
        local data = G.data(car)
        local base = type(data) == "table" and tonumber(data[G.baseKey]) or nil
        if base ~= nil and power > base * G.ratio then return G.restore(car, "over " .. G.ratio .. "x base") end
        return false
    end
    local key = G.key(car)
    local first = G.seen[key]
    if first == nil then G.seen[key] = power return false end
    if power > first * G.ratio then
        G.say("watch" .. key, "engine power rose " .. tostring(first) .. " -> " .. tostring(power) .. " on car " .. key
            .. " A-Life does not own; the writer is another mod")
    end
    return false
end

function G.onEnter(character)
    if not G.on() or character == nil or type(instanceof) ~= "function" or not instanceof(character, "IsoPlayer") then return end
    local car = character:getVehicle()
    if car ~= nil then G.restore(car, "player took the seat") end
end

function G.players()
    local list = {}
    if type(getNumActivePlayers) == "function" and type(getSpecificPlayer) == "function" then
        for index = 0, getNumActivePlayers() - 1 do
            local player = getSpecificPlayer(index)
            if player ~= nil then list[#list + 1] = player end
        end
    end
    if #list == 0 and type(getOnlinePlayers) == "function" then
        local online = getOnlinePlayers()
        if online ~= nil then
            for index = 0, online:size() - 1 do list[#list + 1] = online:get(index) end
        end
    end
    return list
end

function G.tick()
    G.tickCount = G.tickCount + 1
    if G.tickCount < G.scanTicks then return end
    G.tickCount = 0
    if not G.on() then return end
    local players = G.players()
    for index = 1, #players do
        local car = type(players[index].getVehicle) == "function" and players[index]:getVehicle() or nil
        if car ~= nil then pcall(G.check, car) end
    end
end

if Events ~= nil and Events.OnTick ~= nil then Events.OnTick.Add(G.tick) end
if Events ~= nil and Events.OnEnterVehicle ~= nil then Events.OnEnterVehicle.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnEnterVehicle:G.onEnter", G.onEnter) or G.onEnter) end

return G
