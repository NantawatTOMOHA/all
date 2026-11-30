require "ProjectALife/Driving/ALifeCars2"
require "ProjectALife/Driving/ALifeDrivingStyle"

ProjectALife = ProjectALife or {}

local C2 = ProjectALife.Cars2

local D = { rows = {}, remote = {}, metrics = { bound = 0, scans = 0, horns = 0, styled = 0 } }
ProjectALife.Cars2Drive = D

function D.hours()
    local hours = 0
    if type(getGameTime) == "function" then hours = getGameTime():getWorldAgeHours() end
    return hours
end

function D.bind(s)
    local journey = ProjectALife.Cars2Server
    local row = false
    if s.vehicle ~= nil then
        local flags = journey ~= nil and type(journey.flags) == "table" and journey.flags or D.remote
        local flag = flags[s.vehicle:getId()]
        if flag ~= nil then
            row = { nextAt = 0, hornOn = false, startedAt = 0, lastAt = -1e9, style = nil }
            D.metrics.bound = D.metrics.bound + 1
        end
    end
    s.cars2 = row
    return row
end

function D.runOver(s, now)
    if not C2.on("followa_cars_runover") or not s.obstacleSince or not s.obstacle or s.obstacle.reason ~= "zombie" then return false end
    if now - s.obstacleSince < C2.data.runOver.holdMs then return false end
    local Route = ProjectALife.DrivingRoute
    if Route == nil or type(Route.carPass) ~= "table" then return false end
    Route.carPass[s.vehicle:getId()] = now + C2.data.runOver.passMs
    D.metrics.runOver = (D.metrics.runOver or 0) + 1
    return true
end

function D.owned(actor)
    if type(actor.hasModData) == "function" and actor:hasModData() ~= true then return false end
    local data = actor:getModData()
    return data ~= nil and (data.ProjectALifeOwned or data.ProjectALifeActor or data.ProjectALifeUID) and true or false
end

function D.ahead(v, x, y, range)
    local forward = v:getForwardVector(Vector3f.new())
    local list = getCell():getZombieList()
    local rows, count = D.rows, 0
    local reach = range * range
    for index = 0, list:size() - 1 do
        local actor = list:get(index)
        local dx, dy = actor:getX() - x, actor:getY() - y
        if dx * dx + dy * dy <= reach and actor:isDead() ~= true and not D.owned(actor) then
            count = count + 1
            local row = rows[count]
            if row == nil then row = {} rows[count] = row end
            row.x, row.y = actor:getX(), actor:getY()
        end
    end
    for index = #rows, count + 1, -1 do rows[index] = nil end
    return C2.ahead(x, y, forward:x(), forward:z(), rows, range)
end

function D.relay(v, state)
    if not C2.on("followa_cars_horn_relay") or type(isClient) ~= "function" or isClient() ~= true then return false end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(sendClientCommand) ~= "function" then return false end
    sendClientCommand(player, "ProjectALife", "cars2Horn", { vehicleId = v:getId(), state = state })
    D.metrics.relayed = (D.metrics.relayed or 0) + 1
    return true
end

function D.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or command ~= "cars2Flag" or type(args) ~= "table" or tonumber(args.vehicleId) == nil then return end
    if args.drop == true then D.remote[tonumber(args.vehicleId)] = nil
    else D.remote[tonumber(args.vehicleId)] = { day1 = args.day1 == true,
        dest = tonumber(args.destX) ~= nil and tonumber(args.destY) ~= nil and { x = tonumber(args.destX), y = tonumber(args.destY) } or nil } end
    D.metrics.flags = (D.metrics.flags or 0) + 1
end

if type(Events) == "table" and Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(D.onServerCommand) end

function D.horn(v, row, hours, now, speed, s)
    local rules = ProjectALife.CarSignals
    local action, reason
    if rules ~= nil and rules.hornRulesOn() then
        action, reason = rules.hornDecision(rules.hornFacts(s, v, row, hours, now, speed))
    else
        local zombies = 0
        if C2.dayOne(hours) or C2.data.day.hornLater == true then
            zombies = D.ahead(v, v:getX(), v:getY(), C2.data.horn.range)
            if ProjectALife.Cars6 ~= nil then zombies = zombies + ProjectALife.Cars6.honkPeople(s) end
        end
        action = C2.hornDecision({ hours = hours, speedKmh = speed * 3.6, zombies = zombies, now = now, lastAt = row.lastAt,
            hornOn = row.hornOn, startedAt = row.startedAt })
    end
    if action == "start" and type(v.onHornStart) == "function" and v:getBatteryCharge() > 0 then
        v:onHornStart()
        D.relay(v, "start")
        row.hornOn, row.startedAt, row.lastAt = true, now, now
        if rules ~= nil and reason ~= nil then rules.noteHorn(row, reason) end
        D.metrics.horns = D.metrics.horns + 1
        C2.metrics.horns = C2.metrics.horns + 1
    elseif action == "stop" then
        if type(v.onHornStop) == "function" then v:onHornStop() end
        D.relay(v, "stop")
        row.hornOn = false
    end
end

function D.tick(s, now, speed)
    local row = s.cars2
    if row == false then return end
    if row == nil then
        row = D.bind(s)
        if row == false then return end
    end
    if now < row.nextAt then return end
    row.nextAt = now + C2.data.horn.scanMs
    if not C2.on("cars2_horn") then return end
    D.metrics.scans = D.metrics.scans + 1
    local hours = D.hours()
    local id = C2.styleFor(hours)
    if row.style ~= id then
        if ProjectALife.DrivingStyle.assign(s, id) then
            row.style = id
            D.metrics.styled = D.metrics.styled + 1
        end
    end
    D.horn(s.vehicle, row, hours, now, speed, s)
end

return D
