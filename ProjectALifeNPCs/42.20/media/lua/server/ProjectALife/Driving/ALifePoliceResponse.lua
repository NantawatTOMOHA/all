require "ProjectALife/Combat/ALifeSniperAwareness"
require "ProjectALife/Decisions/ALifeHostileAct"
require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Driving/ALifeCarSignals"
require "ProjectALife/Driving/ALifeCarCrewMatch"

ProjectALife = ProjectALife or {}
if ProjectALife.PoliceResponse then return ProjectALife.PoliceResponse end

local R = {
    settings = { tiles = 60, respondMs = 75000, cueGapMs = 1000, backupMs = 180000 },
    lastCue = {},
    installed = false,
    adapters = nil,
    metrics = { cues = 0, gunfire = 0, crime = 0, backup = 0, cars = 0, skipped = 0 },
}
ProjectALife.PoliceResponse = R

function R.on()
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("PoliceResponse")) then return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars2_police_respond") == true
end

function R.server()
    return not (type(isClient) == "function" and isClient() == true)
end

function R.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function R.xy(body)
    if body == nil or type(body.getX) ~= "function" or type(body.getY) ~= "function" then return nil end
    return body:getX(), body:getY()
end

function R.factionOf(driver)
    if driver == nil or type(driver.getModData) ~= "function" then return nil end
    if type(driver.hasModData) == "function" and driver:hasModData() ~= true then return nil end
    local data = driver:getModData()
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if uid == nil then return nil, false end
    local registry = ProjectALife.ActorRegistry
    local read = registry ~= nil and (registry.peek or registry.read) or nil
    local actor = read ~= nil and read(uid) or nil
    return type(actor) == "table" and actor.factionId or nil, true
end

function R.policeCar(car, crewless)
    if car == nil or type(car.hasLightbar) ~= "function" or car:hasLightbar() ~= true then return false end
    local driver = type(car.getDriver) == "function" and car:getDriver() or nil
    local faction, npc = R.factionOf(driver)
    if npc ~= true and not (crewless == true and driver == nil) then return false end
    local match = ProjectALife.CarCrewMatch
    if faction ~= nil and match ~= nil and match.blocOfFaction(faction) == "law" then return true end
    local profiles = ProjectALife.VehicleProfiles
    if profiles == nil or type(profiles.lightbarPolice) ~= "function" then return false end
    local script = type(car.getScriptName) == "function" and car:getScriptName() or nil
    return profiles.lightbarPolice(script)
end

function R.eachCar(fn)
    if R.adapters ~= nil and type(R.adapters.eachCar) == "function" then return R.adapters.eachCar(fn) end
    if type(getCell) ~= "function" then return 0 end
    return ProjectALife.VehicleList.each(getCell(), fn)
end

function R.cue(x, y, kind, now)
    if not R.on() or not R.server() or tonumber(x) == nil or tonumber(y) == nil then return 0 end
    now = tonumber(now) or R.nowMs()
    local c = R.settings
    local key = tostring(kind) .. ":" .. math.floor(x / 20) .. ":" .. math.floor(y / 20)
    local last = R.lastCue[key]
    if last ~= nil and now >= last and now - last < c.cueGapMs then
        R.metrics.skipped = R.metrics.skipped + 1
        return 0
    end
    R.lastCue[key] = now
    R.metrics.cues = R.metrics.cues + 1
    if kind == "gunfire" then R.metrics.gunfire = R.metrics.gunfire + 1 elseif kind == "crime" then R.metrics.crime = R.metrics.crime + 1 end
    local reach, count = c.tiles * c.tiles, 0
    local signals = ProjectALife.CarSignals
    R.eachCar(function(car)
        if car == nil or type(car.getX) ~= "function" then return end
        if (car:getX() - x) ^ 2 + (car:getY() - y) ^ 2 > reach or not R.policeCar(car) then return end
        if signals.respondCar(car, c.respondMs, kind) then count = count + 1 end
    end)
    R.metrics.cars = R.metrics.cars + count
    return count
end

function R.backup(car)
    if not R.on() or car == nil or not R.policeCar(car, true) then return false end
    R.metrics.backup = R.metrics.backup + 1
    return ProjectALife.CarSignals.respondCar(car, R.settings.backupMs, "backup")
end

function R.onShot(cue)
    if type(cue) ~= "table" or cue.kind ~= "shot" then return end
    local x, y = R.xy(cue.source)
    if x ~= nil then R.cue(x, y, "gunfire") end
end

function R.onTurn(record, shell, player, kind)
    local x, y = R.xy(shell)
    if x == nil then x, y = R.xy(player) end
    if x ~= nil then R.cue(x, y, "crime") end
end

function R.install()
    if R.installed then return true end
    local sniper, act = ProjectALife.SniperAwareness, ProjectALife.HostileAct
    if sniper == nil or type(sniper.noteShot) ~= "function" or act == nil or type(act.turn) ~= "function" then return false end
    local shot, turn, witness = sniper.noteShot, act.turn, act.witness
    sniper.noteShot = function(cue, now)
        local result = shot(cue, now)
        if R.on() then pcall(R.onShot, cue) end
        return result
    end
    act.turn = function(record, shell, player, kind, now)
        local result = turn(record, shell, player, kind, now)
        if result == true and R.on() then pcall(R.onTurn, record, shell, player, kind) end
        return result
    end
    if type(witness) == "function" then
        act.witness = function(player, victim, now, kind)
            local result = witness(player, victim, now, kind)
            if R.on() then
                local x, y = R.xy(player)
                if x ~= nil then pcall(R.cue, x, y, "crime") end
            end
            return result
        end
    end
    R.installed = true
    return true
end
R.install()

function R.qaLine()
    local m = R.metrics
    return "[ALIFE-QA] PoliceResponse: row=" .. tostring(R.on()) .. " installed=" .. tostring(R.installed) .. " cues=" .. m.cues
        .. " gunfire=" .. m.gunfire .. " crime=" .. m.crime .. " backup=" .. m.backup .. " cars=" .. m.cars .. " skipped=" .. m.skipped
end

return R
