require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.CarsFx then return ProjectALife.CarsFx end

local Fx = {
    data = {
        speed = {
            cruise = 1.25,
            pull_up = 1.3,
            drive_by = 1.3,
            phase = { approach = 1.3, run = 1.3, break_off = 1.3, chase = 1.3, done = 1.3 },
            cruiseCapKmh = 90,
            capKmh = 100,
        },
        range = { driveBy = 1.5, driveByWide = 2.0, capTiles = 64 },
    },
    metrics = {
        cruiseScaled = 0, phaseScaled = 0, reachScaled = 0, ceilingAsked = 0,
        arrivalMuted = 0, quietStarts = 0, quietFallback = 0, quietSkipped = 0,
    },
}
ProjectALife.CarsFx = Fx

function Fx.reset()
    for key in pairs(Fx.metrics) do Fx.metrics[key] = 0 end
end

function Fx.on(row)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(row) == true
end

function Fx.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function Fx.scaleKmh(kmh, mult, cap)
    kmh = Fx.num(kmh, nil)
    mult = Fx.num(mult, 1)
    if kmh == nil or mult <= 1 then return kmh end
    local scaled = kmh * mult
    if scaled > cap then scaled = math.max(cap, kmh) end
    return scaled
end

function Fx.cruise(tuning, kind)
    if type(tuning) ~= "table" or not Fx.on("carsfx_speed") then return tuning end
    local s = Fx.data.speed
    local mult = s.cruise
    if kind == "pull_up" then mult = s.pull_up elseif kind == "drive_by" then mult = s.drive_by end
    local before = Fx.num(tuning.speedKmh, nil)
    local after = Fx.scaleKmh(before, mult, s.cruiseCapKmh)
    if after ~= nil and after ~= before then
        tuning.speedKmh = after
        Fx.metrics.cruiseScaled = Fx.metrics.cruiseScaled + 1
    end
    return tuning
end

function Fx.phaseMult(phase)
    if not Fx.on("carsfx_speed") then return 1 end
    return Fx.num(Fx.data.speed.phase[phase], 1)
end

function Fx.phaseKmh(kmh, phase)
    if type(kmh) ~= "number" then return kmh end
    local mult = Fx.phaseMult(phase)
    if mult <= 1 then return kmh end
    local after = Fx.scaleKmh(kmh, mult, Fx.data.speed.capKmh)
    if after ~= kmh then Fx.metrics.phaseScaled = Fx.metrics.phaseScaled + 1 end
    return after
end

function Fx.runKmh(kmh)
    if type(kmh) ~= "number" then return kmh end
    local mult = Fx.phaseMult("run")
    if mult <= 1 then return kmh end
    return Fx.scaleKmh(kmh, mult, Fx.data.speed.capKmh)
end

function Fx.ceiling(base)
    if not Fx.on("carsfx_speed") then return base end
    Fx.metrics.ceilingAsked = Fx.metrics.ceilingAsked + 1
    return math.max(base, Fx.data.speed.capKmh)
end

function Fx.reach(tiles)
    tiles = Fx.num(tiles, nil)
    if tiles == nil or not Fx.on("carsfx_driveby_range") then return tiles end
    local r = Fx.data.range
    local scaled = tiles * (Fx.on("driveby3_reach") and r.driveByWide or r.driveBy)
    if scaled > r.capTiles then scaled = math.max(r.capTiles, tiles) end
    if scaled ~= tiles then Fx.metrics.reachScaled = Fx.metrics.reachScaled + 1 end
    return scaled
end

function Fx.muteArrival()
    if not Fx.on("carsfx_nospawnsound") then return false end
    Fx.metrics.arrivalMuted = Fx.metrics.arrivalMuted + 1
    return true
end

function Fx.arrivalCar(s)
    if type(s) ~= "table" then return false end
    if s.systemArrival == true then return true end
    local v = s.vehicle
    if v == nil or type(v.getModData) ~= "function" then return false end
    local ok, data = pcall(v.getModData, v)
    return ok and type(data) == "table" and data.ProjectALifeVehicleArrival ~= nil
end

function Fx.quietStart(s)
    if not Fx.on("carsfx_nospawnsound") then return false end
    if type(isClient) == "function" and isClient() == true then return false end
    local v = type(s) == "table" and s.vehicle or nil
    if v == nil or type(v.engineDoRunning) ~= "function" or type(v.isEngineRunning) ~= "function" then return false end
    if not Fx.arrivalCar(s) then
        Fx.metrics.quietSkipped = Fx.metrics.quietSkipped + 1
        return false
    end
    if v:isEngineRunning() == true then return true end
    v:engineDoRunning()
    if v:isEngineRunning() == true then
        Fx.metrics.quietStarts = Fx.metrics.quietStarts + 1
        return true
    end
    Fx.metrics.quietFallback = Fx.metrics.quietFallback + 1
    return false
end

function Fx.qaLine()
    local m = Fx.metrics
    return "carsfx qa: cruise=" .. m.cruiseScaled .. " phase=" .. m.phaseScaled .. " reach=" .. m.reachScaled
        .. " muted=" .. m.arrivalMuted .. " quiet=" .. m.quietStarts .. " fallback=" .. m.quietFallback .. " skipped=" .. m.quietSkipped
end

return Fx
