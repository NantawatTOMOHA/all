require "ProjectALife/Driving/ALifePursuit"

ProjectALife = ProjectALife or {}
local P = {
    settings = { chance = 0.05, cooldownHours = 72, retryHours = 2, minDay = 7, maxMs = 180000,
        pendingMs = 120000, minKmh = 80, maxKmh = 100, catchupKmh = 12, accuracy = 0.25 },
    adapters = {},
}
ProjectALife.PursuitServer = P

function P.store()
    if P.adapters.store then return P.adapters.store() end
    if ModData == nil then return nil end
    return ModData.getOrCreate("ProjectALife.Pursuit.v1")
end

function P.hours()
    if P.adapters.hours then return P.adapters.hours() end
    return getGameTime():getWorldAgeHours()
end

function P.enabled()
    local options, settings = ProjectALife.Options, ProjectALife.Settings
    return (options == nil or options.carsEnabled()) and not (settings and settings.current and settings.current.carPursuit == false)
end

function P.available(hours, now)
    local state = P.store()
    if state == nil or not P.enabled() then return false, "disabled" end
    if hours < P.settings.minDay * 24 then return false, "early" end
    if state.active ~= nil and now < (tonumber(state.active.untilMs) or math.huge) then return false, "active" end
    if hours < (tonumber(state.nextHours) or 0) then return false, "cooldown" end
    return true
end

function P.reserve(request, player, hours, now, roll, capacity)
    if not P.available(hours, now) or roll >= P.settings.chance or capacity < 2 then return nil end
    local state = P.store()
    local cars = capacity >= 4 and roll < P.settings.chance * 0.5 and 2 or 1
    local key = player ~= nil and player:getUsername() or nil
    if key == nil then return nil end
    state.active = { request = request, target = key, cars = cars, untilMs = now + P.settings.pendingMs + P.settings.maxMs }
    state.nextHours = hours + P.settings.cooldownHours
    state.last = "reserved:" .. request
    return cars
end

function P.cancel(request, reason)
    local state = P.store()
    if state == nil or state.active == nil or state.active.request ~= request then return false end
    state.active = nil
    state.nextHours = math.max(P.hours() + P.settings.retryHours, tonumber(state.nextHours) or 0)
    state.last = "cancelled:" .. tostring(reason)
    return true
end

function P.connected(player)
    if P.adapters.connected then return P.adapters.connected(player) end
    if player == nil or player:isDead() then return false end
    local locator = ProjectALife.PlayerLocator
    if locator == nil then return false end
    for _, current in ipairs(locator.list()) do if current == player then return true end end
    return false
end

function P.speed(target)
    local vehicle = target ~= nil and target:getVehicle() or nil
    local kmh = vehicle ~= nil and math.abs(vehicle:getCurrentSpeedKmHour()) or 0
    return math.max(P.settings.minKmh, math.min(P.settings.maxKmh, kmh + P.settings.catchupKmh))
end

function P.attach(record, request)
    if request == nil then return end
    record.pursuitEncounter = request
    record.penalty = P.settings.accuracy
    record.pursuitDeadline = getTimestampMs() + P.settings.maxMs
end

function P.reserved(request)
    local state = P.store()
    return state ~= nil and state.active ~= nil and state.active.request == request
end

function P.update(record, now)
    local S = ProjectALife.CarActionServer
    if S.attackOwns(record) then return "attack_takeover" end
    local owner = S.owner()
    local sleeping = owner and owner.sleeping and owner.sleeping[record.vehicleId]
    local session = S.session(record)
    local player = record.target and record.target.player
    if not P.connected(player) then return "target_gone" end
    if now >= (record.pursuitDeadline or now) then return "timeout" end
    if sleeping ~= nil then return false end
    if session == nil then return "crew_released" end
    if S.vehicle(record.vehicleId) ~= session.vehicle then return "vehicle_gone" end
    if session.bail then return "bail" end
    if session.braking or session.stopRequested or session.resumeIntent == false or session.exitRequested then return "stopped" end
    if session.phase ~= "driving" then return false end
    if record.pursuitSession ~= session.token then
        record.pursuitSession, record.chasing = session.token, nil
        if not S.beginChase(record) then return "controller" end
    end
    if not session.vehicle:isEngineWorking() or session.vehicle:getRemainingFuelPercentage() <= 0 then return "disabled" end
    S.setSpeed(record, P.speed(player))
    local pursuit = session.pursuit
    if isServer() then ProjectALife.DrivingPursuit.tick(session, now) end
    if pursuit and pursuit.over then return pursuit.why end
    if isServer() and session.player ~= nil then
        record.pursuitSerial = (record.pursuitSerial or 0) + 1
        S.owner().send(session.player, "pursuitUpdate", { token = session.token, trip = session.trip or 0,
            serial = record.pursuitSerial, route = session.route, tuning = session.tuning, vehicleId = record.vehicleId })
    end
    return false
end

function P.finish(record, reason)
    local S = ProjectALife.CarActionServer
    if S.attackOwns(record) then S.retire(record, "attack_takeover") return end
    local owner = S.owner()
    local session = S.session(record)
    local sleeping = owner and owner.sleeping and owner.sleeping[record.vehicleId]
    if session ~= nil then
        session.braking, session.stopRequested, session.resumeIntent = true, true, false
        session.stopReason = "Pursuit ended: " .. tostring(reason)
        if session.pursuit then session.pursuit.over, session.pursuit.why = true, reason end
        if isServer() and session.player ~= nil then owner.send(session.player, "brake", {
            token = session.token, trip = session.trip or 0, reason = session.stopReason, vehicleId = record.vehicleId }) end
    end
    if sleeping ~= nil then sleeping.resume = false end
    local arrivals = ProjectALife.VehicleArrivals
    local journey = arrivals and arrivals.journeys[record.vehicleId]
    if journey then journey.pursuitEnded, journey.deadline, journey.followPlayer = true, reason == "stopped" and math.huge or 0, false end
    if record.fireRows and ProjectALife.CarFireServer then ProjectALife.CarFireServer.settleRows(record.fireRows, getTimestampMs(), true) end
    local state = P.store()
    if state ~= nil then state.last = "ended:" .. tostring(reason) end
    record.chasing = false
    S.finish(record, reason)
end

return P
