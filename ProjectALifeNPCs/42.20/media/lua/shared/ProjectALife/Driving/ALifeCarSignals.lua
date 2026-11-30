require "ProjectALife/Core/ALifeSafeCall"
ProjectALife = ProjectALife or {}
if ProjectALife.CarSignals then return ProjectALife.CarSignals end

local S = {
    settings = {
        horn = { days = 1, emergency = false, blockedMs = 2000, blockTiles = 8, blockKmh = 5, warnTiles = 16, warnMinKmh = 8,
            panic = true, panicZombies = 3, panicTiles = 12, panicMinKmh = 6, cooldownMs = 8000, panicCooldownMs = 15000,
            holdMs = 450, blockedHoldMs = 900 },
        siren = { patrolLights = 0, patrolFlashShare = 0.15, patrolWindowMs = 90000, respondLights = 2, yelp = 1, wail = 2,
            yelpBelowKmh = 25, parkedKmh = 1, respondMs = 75000, tickMs = 500, relayTiles = 150, staleHours = 1 },
    },
    persons = { player = true, ["A-Life NPC"] = true },
    respondUntil = {},
    metrics = { horns = 0, hornBlocked = 0, hornWarn = 0, hornPanic = 0, hornDay = 0, hornCooldown = 0, sirenSets = 0, sirenRelays = 0,
        sirenRefused = 0, sirenRespond = 0, sirenPatrol = 0, sirenIdle = 0 },
}
ProjectALife.CarSignals = S

function S.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function S.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function S.hornRulesOn()
    return S.on("cars2_horn_rules")
end

function S.hornDayOpen(hours)
    return S.num(hours, 0) < S.settings.horn.days * 24
end

function S.hornReason(f)
    local h = S.settings.horn
    local dayOpen = S.hornDayOpen(f.hours)
    if not dayOpen and h.emergency ~= true then return nil, "day_over" end
    local o = type(f.obstacle) == "table" and f.obstacle or nil
    local person = o ~= nil and S.persons[o.reason] == true
    local gap = o ~= nil and S.num(o.distance, 1e9) or 1e9
    local kmh = S.num(f.speedKmh, 0)
    if person and gap <= h.blockTiles and kmh < h.blockKmh and S.num(f.blockedMs, 0) >= h.blockedMs then return "blocked" end
    if not dayOpen then return nil, "day_over" end
    if person and o.reason == "player" and gap <= h.warnTiles and kmh >= h.warnMinKmh then return "warn" end
    if h.panic == true and S.num(f.zombies, 0) >= h.panicZombies and kmh >= h.panicMinKmh then return "panic" end
    return nil, "no_reason"
end

function S.hornDecision(f)
    local h = S.settings.horn
    if type(f) ~= "table" then return nil, "no_facts" end
    local now = S.num(f.now, 0)
    if f.hornOn == true then
        local hold = f.reason == "blocked" and h.blockedHoldMs or h.holdMs
        if now - S.num(f.startedAt, 0) >= hold then return "stop", "done" end
        return nil, "sounding"
    end
    local reason, why = S.hornReason(f)
    if reason == nil then
        if why == "day_over" then S.metrics.hornDay = S.metrics.hornDay + 1 end
        return nil, why
    end
    local gap = reason == "panic" and h.panicCooldownMs or h.cooldownMs
    if now - S.num(f.lastAt, -1e12) < gap then
        S.metrics.hornCooldown = S.metrics.hornCooldown + 1
        return nil, "cooldown"
    end
    return "start", reason
end

function S.hornFacts(s, v, row, hours, now, speed)
    local h = S.settings.horn
    local o = s.obstacle
    local person = type(o) == "table" and S.persons[o.reason] == true
    if person and S.num(speed, 0) * 3.6 < h.blockKmh then
        row.blockSince = row.blockSince or now
    else
        row.blockSince = nil
    end
    local zombies = 0
    if h.panic == true and S.hornDayOpen(hours) then
        local drive = ProjectALife.Cars2Drive
        if drive ~= nil and type(drive.ahead) == "function" then zombies = drive.ahead(v, v:getX(), v:getY(), h.panicTiles) end
    end
    return { hours = hours, speedKmh = S.num(speed, 0) * 3.6, obstacle = person and o or nil,
        blockedMs = row.blockSince ~= nil and now - row.blockSince or 0, zombies = zombies, now = now, lastAt = row.lastAt,
        hornOn = row.hornOn, startedAt = row.startedAt, reason = row.reason }
end

function S.noteHorn(row, reason)
    row.reason = reason
    S.metrics.horns = S.metrics.horns + 1
    if reason == "blocked" then S.metrics.hornBlocked = S.metrics.hornBlocked + 1
    elseif reason == "warn" then S.metrics.hornWarn = S.metrics.hornWarn + 1
    elseif reason == "panic" then S.metrics.hornPanic = S.metrics.hornPanic + 1 end
end

function S.sirenOn()
    return S.on("cars2_siren")
end

function S.unit(id, window)
    local h = (math.floor(math.abs(S.num(id, 0))) * 7919 + math.floor(math.abs(S.num(window, 0))) * 104729) % 1000003
    h = (h * 31 + 17) % 1000003
    return (h % 1000) / 1000
end

function S.sirenMode(f)
    local c = S.settings.siren
    if type(f) ~= "table" or f.lightbar ~= true then return nil, nil, "no_lightbar" end
    if f.driving ~= true then return 0, 0, "idle" end
    local kmh = S.num(f.speedKmh, 0)
    if f.responding == true then
        return c.respondLights, kmh < c.yelpBelowKmh and c.yelp or c.wail, "respond"
    end
    if kmh < c.parkedKmh then return 0, 0, "parked" end
    if S.num(f.patrolUnit, 1) < c.patrolFlashShare then return 1, 0, "patrol_lights" end
    return c.patrolLights, 0, "patrol"
end

function S.respond(vehicleId, ms, why)
    if vehicleId == nil then return false end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    S.respondUntil[vehicleId] = now + S.num(ms, S.settings.siren.respondMs)
    S.metrics.respondCalls = S.num(S.metrics.respondCalls, 0) + 1
    return true
end

function S.worldHours()
    if type(getGameTime) ~= "function" then return 0 end
    return S.num(getGameTime():getWorldAgeHours(), 0)
end

function S.respondCar(car, ms, why)
    if car == nil or type(car.getId) ~= "function" then return false end
    S.respond(car:getId(), ms, why)
    if type(car.getModData) ~= "function" then return true end
    local data = car:getModData()
    data.ProjectALifeRespondSeq = S.num(data.ProjectALifeRespondSeq, 0) + 1
    data.ProjectALifeRespondMs = S.num(ms, S.settings.siren.respondMs)
    data.ProjectALifeRespondHours = S.worldHours()
    if type(isServer) == "function" and isServer() and type(car.transmitModData) == "function" then car:transmitModData() end
    return true
end

function S.syncedRespond(s, v, now)
    if type(v.getModData) ~= "function" or (type(v.hasModData) == "function" and v:hasModData() ~= true) then return false end
    local data = v:getModData()
    local seq = type(data) == "table" and tonumber(data.ProjectALifeRespondSeq) or nil
    if seq == nil then return false end
    if seq ~= s.respondSeq then
        s.respondSeq = seq
        local fresh = S.worldHours() - S.num(data.ProjectALifeRespondHours, 0) <= S.settings.siren.staleHours
        s.respondUntilMs = fresh and now + S.num(data.ProjectALifeRespondMs, S.settings.siren.respondMs) or 0
    end
    return S.num(s.respondUntilMs, 0) > now
end

function S.responding(s, id, now)
    if s.pursuit ~= nil and not s.pursuit.over then return true end
    if s.urgent == true then return true end
    if S.num(S.respondUntil[id], 0) > now then return true end
    if s.vehicle ~= nil and S.syncedRespond(s, s.vehicle, now) then return true end
    local arrivals = ProjectALife.VehicleArrivals
    local journey = arrivals ~= nil and type(arrivals.journeys) == "table" and arrivals.journeys[id] or nil
    return type(journey) == "table" and journey.backup ~= nil and journey.backup ~= false
end

function S.hasLightbar(v)
    if type(v.hasLightbar) ~= "function" then return false end
    return v:hasLightbar() == true
end

function S.apply(v, lights, siren)
    if type(v.setLightbarLightsMode) ~= "function" or type(v.setLightbarSirenMode) ~= "function" then return false end
    if type(isClient) == "function" and isClient() then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if player == nil or type(sendClientCommand) ~= "function" then return false end
        sendClientCommand(player, "ProjectALife", "cars2Siren", { vehicleId = v:getId(), lights = lights, siren = siren })
        S.metrics.sirenRelays = S.metrics.sirenRelays + 1
        return true
    end
    v:setLightbarLightsMode(lights)
    v:setLightbarSirenMode(siren)
    if siren > 0 and type(v.setSirenStartTime) == "function" and type(getGameTime) == "function" then
        v:setSirenStartTime(getGameTime():getWorldAgeHours())
    end
    S.metrics.sirenSets = S.metrics.sirenSets + 1
    return true
end

function S.set(s, v, lights, siren, why)
    if s.signalLights == lights and s.signalSiren == siren then return false end
    if not S.apply(v, lights, siren) then return false end
    s.signalLights, s.signalSiren, s.signalWhy = lights, siren, why
    if why == "respond" then S.metrics.sirenRespond = S.metrics.sirenRespond + 1
    elseif why == "patrol" or why == "patrol_lights" then S.metrics.sirenPatrol = S.metrics.sirenPatrol + 1
    else S.metrics.sirenIdle = S.metrics.sirenIdle + 1 end
    return true
end

function S.tick(s, now, speed)
    if not S.sirenOn() or s == nil or s.vehicle == nil then return end
    if now < S.num(s.signalAt, 0) then return end
    s.signalAt = now + S.settings.siren.tickMs
    local v = s.vehicle
    if s.signalBar == nil then s.signalBar = S.hasLightbar(v) end
    if s.signalBar ~= true then return end
    local id = v:getId()
    local window = math.floor(now / S.settings.siren.patrolWindowMs)
    local driving, responding = s.phase == "driving" and not s.braking and not s.exitAt, S.responding(s, id, now)
    local seq = ProjectALife.SirenSequence
    if seq ~= nil and seq.realOn() then
        s.signalReal = true
        seq.report(v, seq.facts(s, v, seq.intentOf(driving, responding, S.num(speed, 0) * 3.6), S.num(speed, 0) * 3.6), now)
        return
    end
    local lights, siren, why = S.sirenMode({ lightbar = true, driving = driving,
        speedKmh = S.num(speed, 0) * 3.6, responding = responding, patrolUnit = S.unit(id, window) })
    if lights ~= nil then S.set(s, v, lights, siren, why) end
end

function S.idleOff(s)
    if not S.sirenOn() or s.signalBar ~= true then return end
    local seq = ProjectALife.SirenSequence
    if s.signalReal == true and seq ~= nil and seq.realOn() then
        seq.report(s.vehicle, { intent = "idle", kmh = 0 }, type(getTimestampMs) == "function" and getTimestampMs() or 0)
        return
    end
    if S.num(s.signalLights, 0) == 0 and S.num(s.signalSiren, 0) == 0 then return end
    S.set(s, s.vehicle, 0, 0, "idle")
end

function S.npcDriven(car)
    local driver = type(car.getDriver) == "function" and car:getDriver() or nil
    if driver == nil then return false end
    if type(driver.hasModData) == "function" and driver:hasModData() ~= true then return false end
    local data = driver:getModData()
    return data ~= nil and data.ProjectALifeUID ~= nil
end

function S.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "cars2Siren" then return end
    if not S.sirenOn() or type(args) ~= "table" or player == nil or type(getVehicleById) ~= "function" then return end
    local car = tonumber(args.vehicleId) ~= nil and getVehicleById(tonumber(args.vehicleId)) or nil
    local lights, siren = math.floor(S.num(args.lights, -1)), math.floor(S.num(args.siren, -1))
    if car == nil or lights < 0 or lights > 3 or siren < 0 or siren > 3 or not S.hasLightbar(car) or not S.npcDriven(car) then
        S.metrics.sirenRefused = S.metrics.sirenRefused + 1
        return
    end
    local reach = S.settings.siren.relayTiles
    if (car:getX() - player:getX()) ^ 2 + (car:getY() - player:getY()) ^ 2 > reach * reach then
        S.metrics.sirenRefused = S.metrics.sirenRefused + 1
        return
    end
    car:setLightbarLightsMode(lights)
    car:setLightbarSirenMode(siren)
    if siren > 0 and type(car.setSirenStartTime) == "function" and type(getGameTime) == "function" then
        car:setSirenStartTime(getGameTime():getWorldAgeHours())
    end
    S.metrics.sirenSets = S.metrics.sirenSets + 1
end

if type(Events) == "table" and Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:S.onClientCommand", S.onClientCommand) or S.onClientCommand) end

function S.qaLine()
    local m = S.metrics
    return "[ALIFE-QA] CarSignals: horn=" .. tostring(S.hornRulesOn()) .. " horns=" .. m.horns .. " blocked=" .. m.hornBlocked .. " warn=" .. m.hornWarn
        .. " panic=" .. m.hornPanic .. " dayOver=" .. m.hornDay .. " cooldown=" .. m.hornCooldown .. " siren=" .. tostring(S.sirenOn())
        .. " sets=" .. m.sirenSets .. " relays=" .. m.sirenRelays .. " refused=" .. m.sirenRefused .. " respond=" .. m.sirenRespond
        .. " patrol=" .. m.sirenPatrol .. " idle=" .. m.sirenIdle
end

return S
