require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeOptions"

ProjectALife = ProjectALife or {}
if ProjectALife.CarSpawnLog then return ProjectALife.CarSpawnLog end

local Log = {
    keep = 8,
    rows = {},
    counts = {},
    total = 0,
    hooks = 0,
    wrapped = {},
    trafficPending = false,
    presetNames = { "Low", "Normal", "High", "Off" },
}
ProjectALife.CarSpawnLog = Log

function Log.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("carfreq_log") == true
end

function Log.hours()
    if type(getGameTime) ~= "function" then return 0 end
    local time = getGameTime()
    if time == nil then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function Log.carId(car)
    if car == nil or type(car.getId) ~= "function" then return "?" end
    return tostring(car:getId())
end

function Log.note(source, car)
    if not Log.on() then return end
    source = tostring(source or "other")
    Log.total = Log.total + 1
    Log.counts[source] = (Log.counts[source] or 0) + 1
    local rows = Log.rows
    rows[#rows + 1] = source .. "#" .. Log.carId(car) .. "@" .. string.format("%.1f", Log.hours())
    while #rows > Log.keep do table.remove(rows, 1) end
end

function Log.fromRequest(requestId)
    local text = tostring(requestId or "")
    if string.sub(text, 1, 12) == "trafficseed:" then return "seed" end
    if string.sub(text, 1, 19) == "encounter:traveler:" then
        if Log.trafficPending == true then return "traffic" end
        return "encounter:traveler"
    end
    if string.sub(text, 1, 10) == "encounter:" then return "encounter:" .. tostring(string.match(text, "^encounter:([^:]+)") or "?") end
    if string.sub(text, 1, 8) == "outpost:" then return "outpost" end
    local head = string.match(text, "^([%a][%a_%-]*)") or "other"
    return "event:" .. (string.gsub(head, "_$", ""))
end

function Log.fromSquad(squad)
    if squad == nil then return "parked" end
    local ledger = ProjectALife.SquadLedger
    local q = nil
    if ledger ~= nil and type(ledger.peek) == "function" then q = ledger.peek(squad) end
    local cs = type(q) == "table" and q.cs or nil
    if type(cs) ~= "table" then return "rehydrate" end
    if cs.tag == "vtraffic" then return "vtraffic" end
    return "rehydrate:" .. tostring(cs.tag or "start")
end

function Log.wrap(holder, name, key, make)
    if type(holder) ~= "table" or type(holder[name]) ~= "function" then return false end
    if Log.wrapped[key] == holder[name] then return false end
    local wrapped = make(holder[name])
    holder[name] = wrapped
    Log.wrapped[key] = wrapped
    Log.hooks = Log.hooks + 1
    return true
end

function Log.wrapArrival(original)
    return function(site, requestId, script, color)
        local car, seats = original(site, requestId, script, color)
        if car ~= nil then Log.note(Log.fromRequest(requestId), car) end
        return car, seats
    end
end

function Log.wrapOffline(original)
    return function(rec, x, y, heading, squad, gen)
        local car, why = original(rec, x, y, heading, squad, gen)
        if car ~= nil then Log.note(Log.fromSquad(squad), car) end
        return car, why
    end
end

function Log.wrapOutpost(original)
    return function(x, y, z, script, facing, fuel, siteId)
        local car = original(x, y, z, script, facing, fuel, siteId)
        if car ~= nil then
            local source = "support"
            if siteId ~= nil then source = "outpost" end
            Log.note(source, car)
        end
        return car
    end
end

function Log.wrapRoll(original)
    return function(role, hours, nowMs)
        Log.trafficPending = true
        local handle, why = original(role, hours, nowMs)
        if handle == nil then Log.trafficPending = false end
        return handle, why
    end
end

function Log.wrapOutcome(original)
    return function(handle)
        local outcome, pending = original(handle)
        if pending ~= true then Log.trafficPending = false end
        return outcome, pending
    end
end

function Log.install()
    if not Log.on() then return 0 end
    local before = Log.hooks
    Log.wrap(ProjectALife.VehicleArrivalVehicle, "create", "arrival", Log.wrapArrival)
    local offline = ProjectALife.CarOffline
    if offline ~= nil then Log.wrap(offline.world, "createCar", "offline", Log.wrapOffline) end
    Log.wrap(ProjectALife.OutpostBuilder, "placeVehicle", "outpost", Log.wrapOutpost)
    local server = ProjectALife.Cars6Server
    if server ~= nil then
        Log.wrap(server.world, "rollTraffic", "rollTraffic", Log.wrapRoll)
        Log.wrap(server.world, "rollOutcome", "rollOutcome", Log.wrapOutcome)
    end
    return Log.hooks - before
end

function Log.settingText()
    local O = ProjectALife.Options
    if O == nil or type(O.carTrafficScale) ~= "function" then return "" end
    local percent = 100
    if type(O.carSpawnPercent) == "function" then percent = O.carSpawnPercent() end
    return "freq=" .. tostring(Log.presetNames[O.choice("Cars_TrafficFrequency", nil, 4)] or "?") .. " pct=" .. tostring(percent)
        .. " scale=" .. string.format("%.2f", O.carTrafficScale())
end

function Log.capText()
    local parts = {}
    local C6 = ProjectALife.Cars6
    if C6 ~= nil and type(C6.trafficCaps) == "function" then
        local t = C6.trafficCaps()
        if type(t) == "table" then
            parts[#parts + 1] = "perDay=" .. tostring(t.perDay) .. " active=" .. tostring(t.maxActive) .. " near=" .. tostring(t.maxNear)
                .. " every=" .. string.format("%.2f", tonumber(t.intervalHours) or 0) .. "h"
        end
    end
    local VT = ProjectALife.VirtualTraffic
    if VT ~= nil and type(VT.ceiling) == "function" and type(VT.scaled) == "function" then
        local s = VT.settings
        parts[#parts + 1] = "virtualCap=" .. tostring(VT.ceiling("virtual", VT.scaled(s.cap))) .. " realCap="
            .. tostring(VT.ceiling("real", VT.scaled(s.maxPromoted))) .. " lure=" .. tostring(math.floor(VT.stretch(s.lureMs) / 1000)) .. "s"
    end
    return table.concat(parts, " ")
end

function Log.countText()
    local names = {}
    for name in pairs(Log.counts) do names[#names + 1] = name end
    table.sort(names)
    local parts = {}
    for _, name in ipairs(names) do parts[#parts + 1] = name .. "=" .. tostring(Log.counts[name]) end
    return table.concat(parts, " ")
end

function Log.qaLine()
    Log.install()
    local parts = { "[ALIFE-QA] CarSpawns: row=" .. tostring(Log.on()), Log.settingText(), Log.capText(),
        "hooks=" .. tostring(Log.hooks) .. " cars=" .. tostring(Log.total), Log.countText(), "last=" .. table.concat(Log.rows, ",") }
    return table.concat(parts, " ")
end

function Log.start()
    Log.install()
end

if Events ~= nil then
    local hook = ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("start:CarSpawnLog", Log.start) or Log.start
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(hook) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(hook) end
end

return Log
