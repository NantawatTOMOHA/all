require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.SirenSequence then return ProjectALife.SirenSequence end

local Q = {
    settings = {
        tickMs = 250, intentTtlMs = 6000, refreshMs = 2000, relayGapMs = 400, relayTiles = 150,
        lights = { respond = 2, scene = 2, patrol = 1 },
        modes = { yelp = 1, wail = 2, hilo = 3 },
        chirp = { count = 3, onMs = 300, offMs = 250 },
        cycle = { "wail", "yelp", "wail", "hilo" },
        wail = { minMs = 6000, maxMs = 10000 },
        yelp = { minMs = 2000, maxMs = 4000 },
        hilo = { minMs = 3000, maxMs = 5000 },
        near = { tiles = 30, yelpMs = 1500, hiloMs = 700 },
        turn = { yaw = 0.35, yelpMs = 1800 },
        slowKmh = 15,
        patrol = { windowMs = 120000, share = 0.2, chirps = 2, yelpMs = 2500, lightsMs = 12000 },
        battery = { floor = 0.1, fill = 0.5 },
    },
    intents = { idle = true, patrol = true, respond = true, scene = true },
    rows = {},
    sent = {},
    world = {},
    nextTickMs = 0,
    metrics = { steps = 0, sets = 0, relays = 0, accepted = 0, refused = 0, chirps = 0, wails = 0, yelps = 0, hilos = 0, nearBursts = 0,
        turnBursts = 0, patrolBursts = 0, cues = 0, expired = 0, battery = 0 },
}
ProjectALife.SirenSequence = Q

function Q.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Q.realOn()
    return Q.on("cars2_siren") and Q.on("cars3_siren_real")
end

function Q.sequenceOn()
    return Q.on("cars3_siren_sequence")
end

function Q.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function Q.frac(seed, k)
    local h = (math.floor(math.abs(Q.num(seed, 0))) * 7919 + math.floor(math.abs(Q.num(k, 0))) * 104729 + 13) % 1000003
    h = (h * 37 + 11) % 1000003
    return (h % 1000) / 1000
end

function Q.span(band, seed, k)
    return band.minMs + (band.maxMs - band.minMs) * Q.frac(seed, k)
end

function Q.count(name)
    Q.metrics[name] = (Q.metrics[name] or 0) + 1
end

function Q.reset(row)
    row.phase, row.untilMs, row.chirpsLeft, row.chirpOn, row.cycle = nil, nil, nil, nil, nil
    row.burst, row.burstUntil, row.turnSeen, row.nearFlip, row.nearUntil = nil, nil, nil, nil, nil
end

function Q.enter(row, name, now, seed)
    local s = Q.settings
    row.phase = name
    row.untilMs = now + Q.span(s[name], seed, row.cycle or 0)
    Q.count(name == "wail" and "wails" or name == "yelp" and "yelps" or "hilos")
end

function Q.respondStep(row, f, now)
    local s = Q.settings
    local seed = Q.num(f.seed, 0)
    if row.phase == "chirp" then
        if now >= Q.num(row.untilMs, 0) then
            if row.chirpOn then
                row.chirpOn, row.untilMs = false, now + s.chirp.offMs
                row.chirpsLeft = Q.num(row.chirpsLeft, 1) - 1
            elseif Q.num(row.chirpsLeft, 0) > 0 then
                row.chirpOn, row.untilMs = true, now + s.chirp.onMs
            else
                row.cycle = 1
                Q.enter(row, s.cycle[1], now, seed)
            end
        end
        if row.phase == "chirp" then return row.chirpOn and s.modes.yelp or 0, "chirp" end
    end
    if f.near == true then
        if row.nearUntil == nil then Q.count("nearBursts") end
        if row.nearUntil == nil or now >= row.nearUntil then
            row.nearFlip = not row.nearFlip
            row.nearUntil = now + (row.nearFlip and s.near.yelpMs or s.near.hiloMs)
        end
        return row.nearFlip and s.modes.yelp or s.modes.hilo, "near"
    end
    row.nearUntil, row.nearFlip = nil, nil
    if f.turning == true and not row.turnSeen then
        row.turnSeen = true
        if row.phase ~= "yelp" then
            row.burstUntil = now + s.turn.yelpMs
            Q.count("turnBursts")
        end
    elseif f.turning ~= true then
        row.turnSeen = nil
    end
    if row.burstUntil ~= nil then
        if now < row.burstUntil then return s.modes.yelp, "turn" end
        row.burstUntil = nil
    end
    if row.phase == nil or now >= Q.num(row.untilMs, 0) then
        row.cycle = Q.num(row.cycle, 0) % #s.cycle + 1
        Q.enter(row, s.cycle[row.cycle], now, seed)
    end
    local name = row.phase
    if name == "wail" and Q.num(f.kmh, 0) < s.slowKmh then return s.modes.yelp, "slow" end
    return s.modes[name] or s.modes.wail, name
end

function Q.patrolStep(row, f, now)
    local p = Q.settings.patrol
    local window = math.floor(now / p.windowMs)
    if row.window ~= window then
        row.window = window
        if Q.num(f.patrolUnit, 1) < p.share then
            row.burst = { at = now, chirps = p.chirps, lightsUntil = now + p.lightsMs }
            Q.count("patrolBursts")
        else
            row.burst = nil
        end
    end
    local b = row.burst
    if b == nil then return 0, 0, "patrol" end
    local lights = now < b.lightsUntil and Q.settings.lights.patrol or 0
    local c = Q.settings.chirp
    local t = now - b.at
    local chirpMs = b.chirps * (c.onMs + c.offMs)
    if t < chirpMs then
        local inside = t % (c.onMs + c.offMs)
        return lights, inside < c.onMs and Q.settings.modes.yelp or 0, "patrol_chirp"
    end
    if t < chirpMs + p.yelpMs then return lights, Q.settings.modes.yelp, "patrol_yelp" end
    if lights == 0 then row.burst = nil end
    return lights, 0, "patrol_lights"
end

function Q.step(row, f, now)
    if type(row) ~= "table" or type(f) ~= "table" then return 0, 0, "no_facts" end
    Q.metrics.steps = Q.metrics.steps + 1
    local intent = Q.intents[f.intent] == true and f.intent or "idle"
    local s = Q.settings
    if intent ~= row.intent then
        local was = row.intent
        row.intent = intent
        Q.reset(row)
        if intent == "respond" and was ~= "scene" then
            row.phase, row.chirpsLeft, row.chirpOn, row.untilMs = "chirp", s.chirp.count, true, now + s.chirp.onMs
            Q.count("chirps")
        end
    end
    if intent == "respond" then
        local siren, why = Q.respondStep(row, f, now)
        return s.lights.respond, siren, why
    end
    if intent == "scene" then return s.lights.scene, 0, "scene" end
    if intent == "patrol" then return Q.patrolStep(row, f, now) end
    return 0, 0, "idle"
end

function Q.legacy(id, f, now)
    local signals = ProjectALife.CarSignals
    if signals == nil then return 0, 0, "no_signals" end
    local c = signals.settings.siren
    local lights, siren, why = signals.sirenMode({ lightbar = true, driving = f.intent ~= "idle" and f.intent ~= "scene",
        speedKmh = f.kmh, responding = f.intent == "respond", patrolUnit = signals.unit(id, math.floor(now / c.patrolWindowMs)) })
    if f.intent == "scene" then return c.respondLights, 0, "scene" end
    return lights or 0, siren or 0, why
end

function Q.nowMs()
    if type(Q.world.nowMs) == "function" then return Q.world.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Q.isClient()
    if type(Q.world.isClient) == "function" then return Q.world.isClient() end
    return type(isClient) == "function" and isClient() == true
end

function Q.car(id)
    if type(Q.world.car) == "function" then return Q.world.car(id) end
    if id == nil or type(getVehicleById) ~= "function" then return nil end
    return getVehicleById(id)
end

function Q.hours()
    if type(Q.world.hours) == "function" then return Q.world.hours() end
    if type(getGameTime) ~= "function" then return 0 end
    return Q.num(getGameTime():getWorldAgeHours(), 0)
end

function Q.intentOf(driving, responding, kmh)
    if responding == true then return driving == true and "respond" or "scene" end
    if driving == true and Q.num(kmh, 0) >= 1 then return "patrol" end
    return "idle"
end

function Q.facts(s, v, intent, kmh)
    local near = false
    local p = s ~= nil and s.pursuit or nil
    if intent == "respond" and type(p) == "table" and not p.over and type(p.target) == "function" then
        local ok, t = pcall(p.target)
        if ok and type(t) == "table" and tonumber(t.x) ~= nil and tonumber(t.y) ~= nil then
            near = (v:getX() - t.x) ^ 2 + (v:getY() - t.y) ^ 2 <= Q.settings.near.tiles ^ 2
        end
    end
    local turning = s ~= nil and math.abs(Q.num(s.measuredYaw, 0)) >= Q.settings.turn.yaw
    return { intent = intent, kmh = Q.num(kmh, 0), near = near, turning = turning == true }
end

function Q.report(v, f, now)
    if v == nil or type(v.getId) ~= "function" or type(f) ~= "table" then return false end
    local id = v:getId()
    if not Q.isClient() then
        Q.accept(id, f, now)
        return true
    end
    local last = Q.sent[id]
    local changed = last == nil or last.intent ~= f.intent or last.near ~= f.near or last.turning ~= f.turning
    if last ~= nil then
        if changed and now - last.at < Q.settings.relayGapMs then return false end
        if not changed and (f.intent == "idle" or now - last.at < Q.settings.refreshMs) then return false end
    end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(sendClientCommand) ~= "function" then return false end
    sendClientCommand(player, "ProjectALife", "cars3Siren", { vehicleId = id, intent = f.intent, near = f.near == true,
        turning = f.turning == true, kmh = math.floor(Q.num(f.kmh, 0)) })
    Q.sent[id] = { intent = f.intent, near = f.near, turning = f.turning, at = now }
    Q.metrics.relays = Q.metrics.relays + 1
    return true
end

function Q.accept(id, f, now)
    if id == nil or type(f) ~= "table" or Q.intents[f.intent] ~= true then return false end
    local row = Q.rows[id]
    if row == nil then
        if f.intent == "idle" then return false end
        row = { lights = 0, siren = 0 }
        Q.rows[id] = row
    end
    row.facts = { intent = f.intent, kmh = Q.num(f.kmh, 0), near = f.near == true, turning = f.turning == true }
    row.at = now
    Q.metrics.accepted = Q.metrics.accepted + 1
    return true
end

function Q.battery(car)
    if type(car.getBatteryCharge) ~= "function" or type(car.getBattery) ~= "function" then return end
    if Q.num(car:getBatteryCharge(), 1) >= Q.settings.battery.floor then return end
    local part = car:getBattery()
    local item = part ~= nil and part:getInventoryItem() or nil
    if item == nil or type(item.setUsedDelta) ~= "function" then return end
    item:setUsedDelta(Q.settings.battery.fill)
    if type(car.transmitPartUsedDelta) == "function" then car:transmitPartUsedDelta(part) end
    Q.metrics.battery = Q.metrics.battery + 1
end

function Q.apply(car, row, lights, siren)
    if row.lights == lights and row.siren == siren then return false end
    if type(car.setLightbarLightsMode) ~= "function" or type(car.setLightbarSirenMode) ~= "function" then return false end
    if siren > 0 then Q.battery(car) end
    if row.lights ~= lights then car:setLightbarLightsMode(lights) end
    if row.siren ~= siren then
        car:setLightbarSirenMode(siren)
        if siren > 0 and type(car.setSirenStartTime) == "function" then car:setSirenStartTime(Q.hours()) end
    end
    row.lights, row.siren = lights, siren
    Q.metrics.sets = Q.metrics.sets + 1
    return true
end

function Q.serverStep(id, row, now)
    local car = Q.car(id)
    if car == nil then
        Q.rows[id] = nil
        return false
    end
    local f = row.facts or { intent = "idle" }
    if now - Q.num(row.at, 0) > Q.settings.intentTtlMs and f.intent ~= "idle" then
        f = { intent = "idle", kmh = 0 }
        row.facts = f
        Q.metrics.expired = Q.metrics.expired + 1
    end
    local signals = ProjectALife.CarSignals
    if f.intent ~= "idle" and signals ~= nil and Q.num(signals.respondUntil[id], 0) > now and f.intent ~= "respond" then
        f = { intent = f.intent == "scene" and "scene" or "respond", kmh = f.kmh, near = f.near, turning = f.turning }
        Q.metrics.cues = Q.metrics.cues + 1
    end
    local lights, siren
    if Q.sequenceOn() then
        local seed = row.seed
        if seed == nil then
            seed = Q.num(id, 0)
            row.seed = seed
        end
        f.seed = seed
        lights, siren = Q.step(row, f, now)
    else
        lights, siren = Q.legacy(id, f, now)
    end
    Q.apply(car, row, lights, siren)
    if f.intent == "idle" and row.lights == 0 and row.siren == 0 then Q.rows[id] = nil end
    return true
end

function Q.serverTick(now)
    if Q.isClient() or not Q.realOn() then return 0 end
    now = now or Q.nowMs()
    if now < Q.nextTickMs then return 0 end
    Q.nextTickMs = now + Q.settings.tickMs
    local ids = {}
    for id in pairs(Q.rows) do ids[#ids + 1] = id end
    local work = 0
    for _, id in ipairs(ids) do
        local row = Q.rows[id]
        if row ~= nil and Q.serverStep(id, row, now) then work = work + 1 end
    end
    return work
end

function Q.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "cars3Siren" then return end
    if not Q.realOn() or type(args) ~= "table" or player == nil then return end
    local signals = ProjectALife.CarSignals
    local id = tonumber(args.vehicleId)
    local car = id ~= nil and Q.car(id) or nil
    if car == nil or signals == nil or Q.intents[args.intent] ~= true or not signals.hasLightbar(car) or not signals.npcDriven(car) then
        Q.metrics.refused = Q.metrics.refused + 1
        return
    end
    local reach = Q.settings.relayTiles
    if (car:getX() - player:getX()) ^ 2 + (car:getY() - player:getY()) ^ 2 > reach * reach then
        Q.metrics.refused = Q.metrics.refused + 1
        return
    end
    Q.accept(id, { intent = args.intent, kmh = args.kmh, near = args.near == true, turning = args.turning == true }, Q.nowMs())
end

function Q.onTick()
    local ok, err = pcall(Q.serverTick)
    if not ok and Q.lastError ~= tostring(err) then
        Q.lastError = tostring(err)
        print("[ALIFE-CARS] siren tick error " .. Q.lastError)
    end
end

if type(Events) == "table" then
    if Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Q.onClientCommand", Q.onClientCommand) or Q.onClientCommand) end
    if Events.OnTick ~= nil then Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:Q.onTick", Q.onTick) or Q.onTick) end
end

function Q.qaLine()
    local m = Q.metrics
    local live = 0
    for _ in pairs(Q.rows) do live = live + 1 end
    return "[ALIFE-QA] SirenSequence: real=" .. tostring(Q.realOn()) .. " seq=" .. tostring(Q.sequenceOn()) .. " cars=" .. live
        .. " sets=" .. m.sets .. " relays=" .. m.relays .. " accepted=" .. m.accepted .. " refused=" .. m.refused .. " chirps=" .. m.chirps
        .. " wail=" .. m.wails .. " yelp=" .. m.yelps .. " hilo=" .. m.hilos .. " near=" .. m.nearBursts .. " turn=" .. m.turnBursts
        .. " patrol=" .. m.patrolBursts .. " cues=" .. m.cues .. " expired=" .. m.expired .. " battery=" .. m.battery
end

return Q
