ProjectALife = ProjectALife or {}
local Guard = {
    hooks = {},
    adapters = {},
    logged = false,
    metrics = { audited = 0, gaps = 0, skipped = 0, wrapped = 0 },
    -- parts a stock car always carries; the aircraft script has none of the wheel, brake, suspension, muffler or lamp ones
    expected = { "Engine", "Battery", "GasTank", "Muffler",
        "TireFrontLeft", "TireFrontRight", "TireRearLeft", "TireRearRight",
        "BrakeFrontLeft", "BrakeFrontRight", "BrakeRearLeft", "BrakeRearRight",
        "SuspensionFrontLeft", "SuspensionFrontRight", "SuspensionRearLeft", "SuspensionRearRight",
        "HeadlightLeft", "HeadlightRight", "HeadlightRearLeft", "HeadlightRearRight" },
    nameHint = "roadworthy",
    maxListed = 6,
}
ProjectALife.RoadworthyGuard = Guard

function Guard.rowOn()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" then return true end
    return lab.enabled("roadworthy_safe") == true
end

function Guard.log(line)
    if type(Guard.adapters.log) == "function" then return Guard.adapters.log(line) end
    print("[ALIFE-HELI] " .. tostring(line))
end

-- true for an A-Life aircraft body: stamped by the orbit, or a script that is a known heli script
function Guard.isHeli(vehicle)
    if vehicle == nil or type(vehicle) == "number" or type(vehicle) == "string" then return false end
    if type(vehicle.hasModData) == "function" and vehicle:hasModData() then
        local data = vehicle:getModData()
        if type(data) == "table" and data.ProjectALifeAircraft ~= nil then return true end
    end
    if type(vehicle.getScript) ~= "function" then return false end
    local script = vehicle:getScript()
    if script == nil or type(script.getFullName) ~= "function" then return false end
    local models = ProjectALife.HeliModels
    return models ~= nil and type(models.isHeliScript) == "function" and models.isHeliScript(script:getFullName()) == true
end

-- true for a vehicle part that belongs to an A-Life aircraft
function Guard.isHeliPart(part)
    if part == nil or type(part) == "number" or type(part) == "string" then return false end
    if type(part.getVehicle) ~= "function" then return false end
    return Guard.isHeli(part:getVehicle())
end

function Guard.concerns(value)
    return Guard.isHeli(value) or Guard.isHeliPart(value)
end

-- walks a vehicle the way a mod that loops over every vehicle and part does; counts what such a loop would meet as nil
function Guard.audit(vehicle)
    local report = { script = true, listed = 0, nilParts = 0, missing = {} }
    if vehicle == nil then return report end
    Guard.metrics.audited = Guard.metrics.audited + 1
    if type(vehicle.getScript) ~= "function" or vehicle:getScript() == nil then report.script = false end
    if type(vehicle.getPartCount) == "function" and type(vehicle.getPartByIndex) == "function" then
        report.listed = vehicle:getPartCount()
        for index = 0, report.listed - 1 do
            if vehicle:getPartByIndex(index) == nil then report.nilParts = report.nilParts + 1 end
        end
    end
    if type(vehicle.getPartById) == "function" then
        for _, id in ipairs(Guard.expected) do
            if vehicle:getPartById(id) == nil then report.missing[#report.missing + 1] = id end
        end
    end
    if report.script == false or report.nilParts > 0 or #report.missing > 0 then
        Guard.metrics.gaps = Guard.metrics.gaps + 1
        if not Guard.logged then
            Guard.logged = true
            local shown = {}
            for index = 1, math.min(#report.missing, Guard.maxListed) do shown[index] = report.missing[index] end
            Guard.log(string.format("roadworthy_safe: a mod that loops over vehicles meets %s script, %d nil of %d parts, %d stock parts missing (%s); aircraft are skipped by its calls",
                report.script and "a" or "no", report.nilParts, report.listed, #report.missing, table.concat(shown, ",")))
        end
    end
    return report
end

-- wraps one function so a call that carries an aircraft (or one of its parts) is skipped; other calls run unchanged
function Guard.wrap(owner, key)
    local current = owner[key]
    if type(current) ~= "function" then return false end
    if Guard.hooks[owner] ~= nil and Guard.hooks[owner][key] == current then return false end
    local wrapped = function(first, second, third, ...)
        if Guard.rowOn() and (Guard.concerns(first) or Guard.concerns(second) or Guard.concerns(third)) then
            Guard.metrics.skipped = Guard.metrics.skipped + 1
            return nil
        end
        return current(first, second, third, ...)
    end
    owner[key] = wrapped
    local seen = Guard.hooks[owner]
    if seen == nil then
        seen = {}
        Guard.hooks[owner] = seen
    end
    seen[key] = wrapped
    Guard.metrics.wrapped = Guard.metrics.wrapped + 1
    return true
end

function Guard.matches(name)
    return type(name) == "string" and string.find(string.lower(name), Guard.nameHint, 1, true) ~= nil
end

-- finds the foreign mod's global tables and functions by name, never by copying its code
function Guard.install()
    local env = Guard.adapters.env or _G
    if type(env) ~= "table" then return 0 end
    local tables, functions = {}, {}
    for name, value in pairs(env) do
        if Guard.matches(name) then
            if type(value) == "table" then tables[#tables + 1] = value
            elseif type(value) == "function" then functions[#functions + 1] = name end
        end
    end
    local count = 0
    for _, name in ipairs(functions) do
        if Guard.wrap(env, name) then count = count + 1 end
    end
    for _, owner in ipairs(tables) do
        local keys = {}
        for key, value in pairs(owner) do
            if type(key) == "string" and type(value) == "function" then keys[#keys + 1] = key end
        end
        for _, key in ipairs(keys) do
            if Guard.wrap(owner, key) then count = count + 1 end
        end
    end
    return count
end

if type(Events) == "table" then
    if Events.OnGameStart then Events.OnGameStart.Add(Guard.install) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(Guard.install) end
end
return Guard
