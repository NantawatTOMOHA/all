require "ProjectALife/Driving/ALifeCarCombatHealth"

ProjectALife = ProjectALife or {}
local H = { key = "ProjectALifeCarHealth", version = 1, base = 1000, minimum = 800, maximum = 1500 }
ProjectALife.CarHullHealth = H

local function invoke(object, name, ...)
    if not object or type(object[name]) ~= "function" then return nil end
    return object[name](object, ...)
end

local function call(object, name, ...)
    local ok, value = pcall(invoke, object, name, ...)
    if ok then return value end
end

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function authority()
    return type(isClient) == "function" and not isClient()
end

local function loaded(car)
    local id = call(car, "getId")
    return id ~= nil and type(getVehicleById) == "function" and getVehicleById(id) == car
end

local function valid(value)
    return type(value) == "table" and value.version == H.version and finite(value.current) and finite(value.max)
        and value.max >= H.minimum and value.max <= H.maximum and value.max == math.floor(value.max)
        and value.current >= 0 and value.current <= value.max
end

local function copy(value)
    if valid(value) then return { version = H.version, current = value.current, max = value.max } end
end

local function storage(car)
    local part = call(car, "getPartById", "Engine")
    local data = call(part, "getModData")
    if part and type(data) == "table" then return part, data end
end

local function write(car, part, data, value)
    local previous = data[H.key]
    data[H.key] = copy(value)
    local ok = pcall(function() car:transmitPartModData(part) end)
    if not ok then data[H.key] = previous return nil end
    return copy(value)
end

local function notify(name, car)
    local health = ProjectALife.CarHealth
    if health and type(health[name]) == "function" then pcall(health[name], car) end
end

function H.read(car)
    local _, data = storage(car)
    return data and copy(data[H.key]) or nil
end

function H.managed(car)
    return H.read(car) ~= nil
end

function H.disabled(car)
    local state = H.read(car)
    return state ~= nil and state.current <= 0
end

function H.percentage(car)
    local state = H.read(car)
    return state and state.current / state.max * 100 or nil
end

function H.eligible(car)
    if not loaded(car) then return false end
    local cover = ProjectALife.CarCombatHealth
    if not cover or type(cover.npcDriven) ~= "function" then return false end
    local ok, result = pcall(cover.npcDriven, car)
    return ok and result == true
end

function H.protected(car)
    if not H.eligible(car) then return false end
    local state = H.read(car)
    return state ~= nil and state.current > 0
end

function H.ensure(car)
    if not authority() or not H.eligible(car) then return nil end
    local part, data = storage(car)
    if not data then return nil end
    if data[H.key] ~= nil then return copy(data[H.key]) end
    local condition = call(part, "getCondition")
    if not finite(condition) then return nil end
    local mass = call(call(car, "getScript"), "getMass")
    local maximum = H.base
    if finite(mass) and mass > 0 then maximum = math.floor(H.base * mass / 800 / 10 + 0.5) * 10 end
    maximum = math.max(H.minimum, math.min(H.maximum, maximum))
    local broken = condition <= 0 or data.ProjectALifeEngineBroken == true
    return write(car, part, data, { version = H.version, current = broken and 0 or maximum, max = maximum })
end

function H.apply(car, amount)
    if not authority() or not H.eligible(car) or not finite(amount) or amount <= 0 then return 0, H.read(car) end
    local state = H.ensure(car)
    if not state or state.current <= 0 then return 0, state end
    local part, data = storage(car)
    if not data then return 0, state end
    local applied = math.min(state.current, amount)
    local changed = { version = H.version, current = state.current - applied, max = state.max }
    if changed.current == state.current then return 0, state end
    local saved = write(car, part, data, changed)
    if not saved then return 0, state end
    if saved.current == 0 then notify("exhaust", car) end
    return applied, saved
end

function H.repair(car)
    if not authority() or not loaded(car) then return false, H.read(car) end
    local state = H.read(car)
    if not state then return false, nil end
    if state.current < state.max then
        local part, data = storage(car)
        state.current = state.max
        state = write(car, part, data, state)
        if not state then return false, H.read(car) end
    end
    notify("repaired", car)
    return true, state
end

function H.snapshot(car)
    return H.read(car)
end

function H.restore(car, value)
    if not authority() or not loaded(car) or not valid(value) then return false, H.read(car) end
    local part, data = storage(car)
    if not data then return false, nil end
    if data[H.key] ~= nil then
        local state = copy(data[H.key])
        return state ~= nil and state.current == value.current and state.max == value.max, state
    end
    local state = write(car, part, data, value)
    return state ~= nil, state
end

return H
