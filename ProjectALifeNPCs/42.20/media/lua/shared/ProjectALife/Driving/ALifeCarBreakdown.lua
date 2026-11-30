local Vehicles = require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Driving/ALifeCarHullHealth"

ProjectALife = ProjectALife or {}
local B = { key = "ProjectALifeEngineBroken", scanMs = 1000, nextAt = 0 }
ProjectALife.CarBreakdown = B

local function invoke(object, name, ...)
    if not object or type(object[name]) ~= "function" then return nil end
    return object[name](object, ...)
end

local function call(object, name, ...)
    local ok, value = pcall(invoke, object, name, ...)
    if ok then return value end
end

local function authority()
    return type(isClient) == "function" and not isClient()
end

local function engine(car)
    if not car or type(getVehicleById) ~= "function" then return nil end
    local id = call(car, "getId")
    if id == nil or getVehicleById(id) ~= car then return nil end
    return call(car, "getPartById", "Engine")
end

local function condition(car)
    local hull = ProjectALife.CarHullHealth
    local pool = hull and hull.read(car)
    if pool then return pool.current, pool.current <= 0 end
end

local function dataOf(part, create)
    if not part or not create and call(part, "hasModData") == false then return nil end
    local data = call(part, "getModData")
    if type(data) == "table" then return data end
end

local function change(car, part, data, value)
    local previous = data[B.key]
    if previous == value then return true end
    data[B.key] = value
    local ok = pcall(function() car:transmitPartModData(part) end)
    if not ok then data[B.key] = previous end
    return ok
end

function B.mark(car)
    if not authority() then return false end
    local part = engine(car)
    if not part then return false end
    local _, critical = condition(car)
    if critical ~= true then return false end
    local data = dataOf(part, true)
    return data ~= nil and change(car, part, data, true)
end

function B.active(car)
    local part = engine(car)
    local data = dataOf(part, false)
    if not data or data[B.key] ~= true then return false end
    local _, critical = condition(car)
    return critical == true
end

function B.clear(car)
    if not authority() then return false end
    local part = engine(car)
    local data = dataOf(part, false)
    if not data or data[B.key] ~= true then return false end
    local value, critical = condition(car)
    if value ~= nil and critical == false then return change(car, part, data, nil) end
    return false
end

function B.tick()
    if not authority() or type(getTimestampMs) ~= "function" or type(getCell) ~= "function" then return end
    local now = getTimestampMs()
    if now < B.nextAt then return end
    B.nextAt = now + B.scanMs
    local ok, cell = pcall(getCell)
    if ok and cell then Vehicles.each(cell, function(car) pcall(B.clear, car) end) end
end

if Events and Events.OnTick then
    if ProjectALife.Handlers and type(ProjectALife.Handlers.add) == "function" then
        ProjectALife.Handlers.add("OnTick", "ALifeCarBreakdown", B.tick)
    elseif type(Events.OnTick.Add) == "function" then Events.OnTick.Add(B.tick) end
end

return B
