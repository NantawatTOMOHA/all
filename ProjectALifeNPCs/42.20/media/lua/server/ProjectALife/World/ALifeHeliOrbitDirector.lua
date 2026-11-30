require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/World/ALifeHeliCalm"
require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliBody"
require "ProjectALife/World/ALifeHeliRotors"
require "ProjectALife/World/ALifeHeliSoundMix"
require "ProjectALife/World/ALifeHeliSpot"
require "ProjectALife/World/ALifeHeliRide"

ProjectALife = ProjectALife or {}

local Orbit = ProjectALife.HeliOrbit

local Director = {
    adapters = {},
    flights = {},
    sendRange = 220,
    beatMs = 200,
    maxStepS = 0.1,
    vanishTiles = 130,
    fadeTiles = 20,
    traceMs = 2000,
    probeMs = 5000,
    followMs = 5000,
    sideMs = 2000,
    lostMs = 3000,
    maxScale = 8,
    sequence = 0,
    nextBeatMs = 0,
    lastMs = 0,
    rawMs = 0,
    metrics = { started = 0, stopped = 0, beats = 0, sends = 0, vanished = 0, lost = 0, hitches = 0 },
}
ProjectALife.HeliOrbitDirector = Director

function Director.reset()
    Director.flights = {}
    Director.sequence = 0
    Director.nextBeatMs = 0
    Director.lastMs = 0
    Director.rawMs = 0
    Director.metrics = { started = 0, stopped = 0, beats = 0, sends = 0, vanished = 0, lost = 0, hitches = 0 }
end

function Director.nowMs()
    if type(Director.adapters.now) == "function" then return Director.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Director.send(command, payload)
    Director.metrics.sends = Director.metrics.sends + 1
    if type(Director.adapters.send) == "function" then return Director.adapters.send(command, payload) end
    pcall(function()
        if type(isServer) ~= "function" or not isServer() then return end
        local players = getOnlinePlayers and getOnlinePlayers() or nil
        if players == nil then return end
        local limit = Director.sendRange * Director.sendRange
        for index = 0, players:size() - 1 do
            local player = players:get(index)
            if player ~= nil then
                local dx = player:getX() - (tonumber(payload.x) or 0)
                local dy = player:getY() - (tonumber(payload.y) or 0)
                if dx * dx + dy * dy <= limit or command == "alifeHeliOrbitEnd" then
                    sendServerCommand(player, "ProjectALife", command, payload)
                end
            end
        end
    end)
    pcall(function()
        local client = ProjectALife.HeliOrbitClient
        if client ~= nil and type(client.onCommand) == "function" then client.onCommand(command, payload) end
    end)
end

function Director.playerOf(flight)
    if type(Director.adapters.playerOf) == "function" then return Director.adapters.playerOf(flight) end
    local found
    pcall(function()
        if flight.targetKey == nil then
            if type(getPlayer) == "function" then found = getPlayer() end
            return
        end
        local players = getOnlinePlayers and getOnlinePlayers() or nil
        if players ~= nil then
            for index = 0, players:size() - 1 do
                local player = players:get(index)
                if player ~= nil and tostring(player:getUsername()) == tostring(flight.targetKey) then
                    found = player
                    return
                end
            end
        end
        if type(getPlayer) == "function" then
            local own = getPlayer()
            if own ~= nil and tostring(own:getUsername()) == tostring(flight.targetKey) then found = own end
        end
    end)
    return found
end

function Director.loaded(x, y)
    if type(Director.adapters.loaded) == "function" then return Director.adapters.loaded(x, y) end
    if type(getCell) ~= "function" then return true end
    local cell = getCell()
    if cell == nil then return false end
    return cell:getGridSquare(math.floor(x), math.floor(y), 0) ~= nil
end

function Director.carry(flight, now)
    if flight.vehicleId == nil then return true end
    local Body = ProjectALife.HeliBody
    local car = Body.vehicle(flight.vehicleId)
    local ride = ProjectALife.HeliRide
    if car == nil and ride ~= nil then car = ride.recover(flight) end
    if car == nil then
        flight.lostAt = flight.lostAt or now
        if flight.lostGraceMs ~= nil then flight.nearBoost = true end
        return now - flight.lostAt < (flight.lostGraceMs or Director.lostMs)
    end
    flight.lostAt = nil
    flight.nearBoost = nil
    Body.place(car, flight, now)
    flight.fade = Director.fadeFor(flight)
    Body.show(car, flight.fade)
    if flight.exiting == true then
        flight.shownZero = flight.fade == 0 or nil
        local client = ProjectALife.HeliOrbitClient
        if client ~= nil and type(client.wind) == "function" then pcall(client.wind, flight, now) end
    end
    Body.rope(car, flight.rope == true, flight)
    Body.crashStall(car, flight, now)
    if ProjectALife.HeliRotors ~= nil then ProjectALife.HeliRotors.keep(car, flight, now) end
    if Body.drifting(car) then
        if ride ~= nil and ride.adopt(flight, car) then return true end
        Body.log("giving up on a body the engine keeps moving: flight=" .. tostring(flight.id))
        return false
    end
    return true
end

function Director.receding(flight)
    if flight.phase == "leaving" then return true end
    if flight.kind ~= "passby" and flight.kind ~= "drop"
            and (flight.phase == "arriving" or flight.phase == "orbiting") then return false end
    return flight.nearest ~= nil and flight.away ~= nil and flight.away > flight.nearest + 8
end

function Director.vanish()
    if type(Orbit.geo) == "function" then
        local lab = ProjectALife.Experiments
        if lab ~= nil and lab.enabled("heli151_geometry") == true then return Orbit.geoOld.vanishTiles end
    end
    return Director.vanishTiles
end

function Director.fadeFor(flight)
    if flight.exiting == true and flight.exitFade ~= nil and Orbit.exitOn() then return flight.exitFade end
    local away = flight.away
    if away == nil or not Director.receding(flight) then return 1 end
    local from = Director.vanish() - Director.fadeTiles
    if away <= from then return 1 end
    local share = (Director.vanish() - away) / Director.fadeTiles
    if share < 0 then share = 0 end
    return share
end

function Director.outOfReach(flight, world)
    if flight.vehicleId == nil or flight.kind == "ending" then return nil end
    if not Director.loaded(flight.x, flight.y) then return "unloaded" end
    if world.targetX == nil or world.targetY == nil then return nil end
    local away = Orbit.dist(flight.x, flight.y, world.targetX, world.targetY)
    flight.away = away
    if flight.nearest == nil or away < flight.nearest then flight.nearest = away end
    if Orbit.exitOn() then
        local share = Orbit.exitStep(flight, world.dt, Director.receding(flight))
        if share ~= nil and share <= 0 and flight.shownZero == true then return "out_of_reach" end
        if away > Director.vanish() + Orbit.settings.exitFade.hardExtra and Director.receding(flight) then return "out_of_reach" end
        if flight.exiting == true then return nil end
    end
    if away > Director.vanish() and Director.receding(flight) then
        return "out_of_reach"
    end
    return nil
end

function Director.release(flight, reason)
    if ProjectALife.HeliRide ~= nil and ProjectALife.HeliRide.keepRelease(flight, reason, Director) then return false end
    if type(Director.adapters.release) == "function" then return Director.adapters.release(flight, reason) end
    if flight.vehicleId == nil then return false end
    local arrival = ProjectALife.HeliArrival
    if arrival == nil or type(arrival.finish) ~= "function" then return false end
    return arrival.finish(flight, reason)
end

function Director.permitted(flight)
    local Options = ProjectALife.Options
    if flight.id == "ending_heli" or flight.kind == "ending" then return Options.heliAllowed("ending") end
    return Options.heliAllowed()
end

function Director.forbidden(flight)
    return not Director.permitted(flight)
end

function Director.start(player, options)
    options = type(options) == "table" and options or {}
    if not Director.permitted({ id = options.id, kind = options.kind }) then
        Director.metrics.refused = (Director.metrics.refused or 0) + 1
        return nil, "helicopters_off"
    end
    local x, y, key = tonumber(options.x), tonumber(options.y), options.targetKey
    if player ~= nil then
        pcall(function()
            x, y = player:getX(), player:getY()
            key = player:getUsername()
        end)
    end
    if x == nil or y == nil then return nil, "no_target" end
    local now = Director.nowMs()
    Director.sequence = Director.sequence + 1
    local id = tostring(options.id or ("orbit:" .. tostring(math.floor(now)) .. ":" .. tostring(Director.sequence)))
    if Director.flights[id] ~= nil then return nil, "duplicate_id" end
    local flight, why = Orbit.start({
        id = id, centreX = x, centreY = y, targetKey = key,
        radius = options.radius, heightM = options.heightM, speedMs = options.speedMs,
        durationS = options.durationS, clockwise = options.clockwise,
        fromBearing = options.fromBearing, arriveFrom = options.arriveFrom,
        model = options.model or "Base.ALifeHeli",
        kind = options.kind, offset = options.offset,
        vehicleId = options.vehicleId, hold = options.hold, startSpeed = options.startSpeed,
        dropStandoff = options.dropStandoff, dropHeightM = options.dropHeightM,
    })
    if flight == nil then return nil, why end
    flight.profileId = options.profile
    flight.gunner = options.gunner == true or nil
    flight.objectiveX, flight.objectiveY = options.objectiveX, options.objectiveY
    flight.crew = options.crew
    flight.held = options.held
    if ProjectALife.HeliSpot ~= nil then flight.spot = ProjectALife.HeliSpot.decide(flight, options, Director.flights) end
    if ProjectALife.HeliSoundMix ~= nil then ProjectALife.HeliSoundMix.assign(flight, options.soundGroup) end
    Director.flights[id] = flight
    Director.metrics.started = Director.metrics.started + 1
    if flight.vehicleId ~= nil and ProjectALife.HeliDamage ~= nil then ProjectALife.HeliDamage.arm(flight) end
    Director.carry(flight, now)
    print("[ALIFE-HELI-ORBIT] start id=" .. id .. " centre=" .. math.floor(x) .. "," .. math.floor(y)
        .. " radius=" .. tostring(flight.radius) .. " height=" .. tostring(flight.heightM)
        .. " vehicle=" .. tostring(flight.vehicleId))
    Director.send("alifeHeliOrbitSync", Orbit.snapshot(flight))
    return flight
end

function Director.drop(id)
    local flight = Director.flights[tostring(id or "")]
    if flight == nil then return nil end
    Director.flights[flight.id] = nil
    Orbit.stop(flight)
    Director.send("alifeHeliOrbitEnd", { id = flight.id, reason = "dropped" })
    return flight
end

function Director.stop(id, reason)
    local flight = Director.flights[tostring(id or "")]
    if flight == nil then return false, "no_flight" end
    Orbit.stop(flight)
    Director.flights[flight.id] = nil
    Director.metrics.stopped = Director.metrics.stopped + 1
    Director.release(flight, reason or "stopped")
    Director.send("alifeHeliOrbitEnd", { id = flight.id, reason = reason or "stopped" })
    return true
end

function Director.stopAll(reason, filter)
    local stopped = 0
    local ids = {}
    for id, flight in pairs(Director.flights) do
        if filter == nil or filter(flight) == true then ids[#ids + 1] = id end
    end
    for _, id in ipairs(ids) do
        if Director.stop(id, reason) then stopped = stopped + 1 end
    end
    local lab = ProjectALife.Experiments
    if reason == "admin" and lab ~= nil and lab.enabled("heli151_remove") == true then
        Director.send("alifeHeliOrbitEnd", { id = "all", reason = "admin_all" })
    end
    return stopped
end

function Director.live()
    local count = 0
    for _ in pairs(Director.flights) do count = count + 1 end
    return count
end

function Director.read(player)
    local gone = type(player.isDead) == "function" and player:isDead() == true
    local car = nil
    if type(player.getVehicle) == "function" then car = player:getVehicle() end
    return player:getX(), player:getY(), gone, car ~= nil
end

function Director.target(flight, fresh)
    local player = flight.playerRef
    if player == nil or fresh == true then
        player = Director.playerOf(flight)
        flight.playerRef = player
    end
    if player == nil then
        flight.targetSeen = nil
        return
    end
    local ok, x, y, dead, driving = pcall(Director.read, player)
    if ok then
        local seen = Director.reuseOn() and flight.targetSeen or nil
        if seen ~= nil then
            seen.x, seen.y, seen.dead, seen.driving = x, y, dead == true, driving == true
            return
        end
        flight.targetSeen = { x = x, y = y, dead = dead == true, driving = driving == true }
    else
        flight.targetSeen = nil
        flight.playerRef = nil
    end
end

function Director.openness(x, y)
    if type(Director.adapters.openness) == "function" then return Director.adapters.openness(x, y) end
    if type(getCell) ~= "function" then return 0 end
    local cell = getCell()
    if cell == nil then return 0 end
    local score = 0
    for ix = -2, 2 do
        for iy = -2, 2 do
            local square = cell:getGridSquare(math.floor(x + ix * 4), math.floor(y + iy * 4), 0)
            if square ~= nil then
                score = score + 1
                if type(square.isOutside) == "function" and square:isOutside() then score = score + 1 end
            end
        end
    end
    return score
end

function Director.sample(flight, now)
    flight.openAt = now
    local seen = flight.tgt
    if seen == nil then return end
    local head = flight.escHead or 0
    local lateral = Orbit.number(flight.escLat, Orbit.settings.escortLateral, 4, 80)
    local fx, fy = math.cos(head), math.sin(head)
    local ax, ay = seen.x - fx * Orbit.settings.escortBack, seen.y - fy * Orbit.settings.escortBack
    flight.openR = Director.openness(ax - fy * lateral, ay + fx * lateral)
    flight.openL = Director.openness(ax + fy * lateral, ay - fx * lateral)
end

function Director.say(line, printed)
    if type(Director.adapters.log) == "function" then return Director.adapters.log(line) end
    local sd = ProjectALife.ServerDiag
    if sd ~= nil and type(sd.route) == "function" then return sd.route("HELI", printed) end
    print(printed)
end

function Director.follow(flight, now)
    local seen = flight.tgt
    if seen == nil then return false end
    if now - (flight.followAt or -1e9) < Director.followMs then return false end
    flight.followAt = now
    local mode = "orbit"
    if flight.escort == true then mode = "escort" elseif flight.carry == true then mode = "rejoin" end
    local line = string.format("follow %s mode=%s side=%s slotErr=%.1f speed=%.1f targetSpeed=%.1f dist=%.1f height=%.1f",
        tostring(flight.id), mode, (flight.escSide or 1) < 0 and "left" or "right", tonumber(flight.slotErr) or 0,
        tonumber(flight.speed) or 0, seen.speed or 0, Orbit.dist(flight.x, flight.y, seen.x, seen.y), tonumber(flight.heightM) or 0)
    Director.say(line, "[ALIFE-HELI] " .. line)
    return true
end

function Director.readScale()
    if type(UIManager) == "table" and type(UIManager.getSpeedControls) == "function" then
        local controls = UIManager.getSpeedControls()
        if controls ~= nil and type(controls.getCurrentGameSpeed) == "function"
                and controls:getCurrentGameSpeed() == 0 then
            return 0
        end
    end
    if type(getGameTime) == "function" then
        local clock = getGameTime()
        if clock ~= nil and type(clock.getTrueMultiplier) == "function" then
            return tonumber(clock:getTrueMultiplier()) or 1
        end
    end
    return 1
end

function Director.gameScale()
    if type(Director.adapters.gameScale) == "function" then return Director.adapters.gameScale() end
    local scale = 1
    local read, value = pcall(Director.readScale)
    if read then scale = value end
    if not Orbit.finite(scale) then scale = 1 end
    if scale < 0 then scale = 0 end
    if scale > Director.maxScale then scale = Director.maxScale end
    return scale
end

function Director.trace(flight, dt, now, fromX, fromY)
    local stat = flight.stat
    if stat == nil then
        stat = { since = now, ticks = 0, dtMax = 0, stepMax = 0, rawMax = 0, hitches = Director.metrics.hitches }
        flight.stat = stat
    end
    stat.ticks = stat.ticks + 1
    if dt > stat.dtMax then stat.dtMax = dt end
    if Director.rawMs > stat.rawMax then stat.rawMax = Director.rawMs end
    local step = Orbit.dist(fromX, fromY, flight.x, flight.y)
    if step > stat.stepMax then stat.stepMax = step end
    if now - stat.since < Director.traceMs then return false end
    local Body = ProjectALife.HeliBody
    local slip = Body.takeSlip(flight.vehicleId)
    local line = string.format("flight %s %s ticks=%d dtMax=%.0fms stepMax=%.2f speed=%.1f away=%s fade=%.2f drift=%d raw=%.0fms hitches=%d slip=%.2f zslip=%.2f height=%.1f climb=%.2f cap=%s",
        tostring(flight.id), tostring(flight.phase), stat.ticks, stat.dtMax * 1000, stat.stepMax,
        tonumber(flight.speed) or 0, flight.away ~= nil and string.format("%.0f", flight.away) or "?",
        tonumber(flight.fade) or 1, Body.drift[flight.vehicleId] or 0, stat.rawMax, Director.metrics.hitches - stat.hitches,
        slip.xy, slip.z, tonumber(flight.heightM) or 0, tonumber(flight.climb) or 0,
        tostring(Orbit.screenCap(flight.mode, flight.kind)))
    flight.stat = nil
    Director.say(line, "[ALIFE-HELI] trace " .. line)
    if flight.vehicleId ~= nil and now - (flight.probeAt or 0) >= Director.probeMs then
        flight.probeAt = now
        local car = Body.vehicle(flight.vehicleId)
        local text = car ~= nil and Body.probe(car, flight) or "body missing"
        local row = "view " .. tostring(flight.id) .. " " .. text
        Director.say(row, "[ALIFE-HELI] " .. row)
    end
    return true
end

function Director.crashed(id, flight, now)
    Director.flights[id] = nil
    Director.metrics.crashed = (Director.metrics.crashed or 0) + 1
    local damage = ProjectALife.HeliDamage
    if damage ~= nil then
        local ok, err = pcall(damage.impact, flight, now)
        if not ok then print("[ALIFE-HELI] crash handling failed: " .. tostring(err)) end
    end
    flight.finished = true
    Director.send("alifeHeliOrbitEnd", { id = id, reason = "crashed", wreck = Orbit.snapshot(flight) })
end

function Director.campCap(flight, dt)
    local kind = flight.kind
    if kind == "passby" or kind == "drop" or kind == "ending" then return false end
    if flight.hold == true or flight.rideLand ~= nil or flight.scenery == true then return false end
    if flight.phase ~= "arriving" and flight.phase ~= "orbiting" then return false end
    local options = ProjectALife.Options
    local cap = options ~= nil and type(options.heliOrbitCapS) == "function" and options.heliOrbitCapS() or 0
    if cap <= 0 then return false end
    flight.campS = (tonumber(flight.campS) or 0) + (tonumber(dt) or 0)
    if flight.campS < cap then return false end
    Orbit.leave(flight, "orbit_cap")
    Director.metrics.campCapped = (Director.metrics.campCapped or 0) + 1
    local calm = ProjectALife.HeliCalm
    if calm ~= nil then calm.campMark(flight.centreX, flight.centreY) end
    print("[ALIFE-HELI-ORBIT] orbit cap reached id=" .. tostring(flight.id) .. " after " .. math.floor(flight.campS) .. "s")
    return true
end

Director.worlds, Director.worldCount = {}, 0

function Director.reuseOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("heli_orbit_reuse") == true
end

function Director.worldFor(id)
    if not Director.reuseOn() then return {} end
    local world = Director.worlds[id]
    if world == nil then
        if Director.worldCount >= 32 then Director.worlds, Director.worldCount = {}, 0 end
        world = {}
        Director.worlds[id] = world
        Director.worldCount = Director.worldCount + 1
        return world
    end
    for key in pairs(world) do world[key] = nil end
    return world
end

function Director.step(id, flight, dt, now, beat)
    local world = Director.worldFor(id)
    Director.target(flight, beat)
    local seen = flight.targetSeen
    if seen ~= nil then
        world.targetX, world.targetY, world.targetDead = seen.x, seen.y, seen.dead
        world.targetDriving = seen.driving
    end
    if flight.escort == true and now - (flight.openAt or -1e9) >= Director.sideMs
            and Orbit.sandboxNumber("Helicopter_EscortSide", 1, 1, 3) == 3 then
        Director.sample(flight, now)
    end
    Director.campCap(flight, dt)
    local fromX, fromY = flight.x, flight.y
    local ride = ProjectALife.HeliRide
    local phase
    if flight.rideLand ~= nil and ride ~= nil then phase = ride.landStep(flight, dt, now) else phase = Orbit.advance(flight, dt, world) end
    if ride ~= nil then ride.heightStep(flight, dt, now) end
    if flight.kind == "ending" and (flight.rideLand == nil or phase == "done") and ProjectALife.EndingDirector ~= nil then ProjectALife.EndingDirector.onStep(flight, now, phase) end
    if flight.kind == "drop" and ProjectALife.HeliDrop ~= nil then ProjectALife.HeliDrop.step(flight, now, dt) end
    if flight.hp ~= nil and ProjectALife.HeliDamage ~= nil then
        ProjectALife.HeliDamage.step(flight, now, dt)
        ProjectALife.HeliDamage.trail(flight, now)
    end
    if flight.gunner == true and ProjectALife.HeliGunner ~= nil then
        ProjectALife.HeliGunner.step(flight, now, dt)
    end
    if flight.spot == true and ProjectALife.HeliSpot ~= nil then ProjectALife.HeliSpot.step(flight, dt, now) end
    if ProjectALife.HeliRole ~= nil then ProjectALife.HeliRole.noise(flight, now) end
    if phase == "crashed" then
        Director.crashed(id, flight, now)
        return
    end
    local reason = flight.leaveReason or "left"
    if phase ~= "done" and flight.vehicleId ~= nil then Director.trace(flight, dt, now, fromX, fromY) end
    if phase ~= "done" and flight.vehicleId ~= nil then Director.follow(flight, now) end
    if phase ~= "done" then
        local gone = flight.phase ~= "crashing" and Director.outOfReach(flight, world) or nil
        local lost = false
        if gone == nil and not Director.carry(flight, now) and flight.phase ~= "crashing" then
            gone = "vehicle_lost"
            lost = true
        end
        if gone ~= nil and ride ~= nil and ride.holdGone(flight, gone, now) then gone, lost = nil, false
        elseif gone == nil then flight.rideHeld = nil end
        if gone ~= nil and ProjectALife.HeliSafe ~= nil and ProjectALife.HeliSafe.deferGone(flight, gone, now) then
            gone, lost = nil, false
        end
        if gone ~= nil and ProjectALife.HeliArrival ~= nil and ProjectALife.HeliArrival.boardingHolds(flight, gone, now) then
            gone, lost = nil, false
        end
        if lost then Director.metrics.lost = Director.metrics.lost + 1 end
        if gone ~= nil then
            phase = Orbit.stop(flight)
            reason = gone
            Director.metrics.vanished = Director.metrics.vanished + 1
        end
    end
    if phase == "done" then
        Director.flights[id] = nil
        Director.release(flight, reason)
        Director.send("alifeHeliOrbitEnd", { id = id, reason = reason })
        return
    end
    local fallNow = flight.phase == "crashing" and flight.fallSent ~= true and ProjectALife.Experiments ~= nil
        and ProjectALife.Experiments.enabled("heli_fall_sound") == true
    if fallNow then flight.fallSent = true end
    if beat or fallNow then Director.send("alifeHeliOrbitSync", Orbit.snapshot(flight)) end
end

function Director.tick()
    local probe = ProjectALife.Profiler
    local mark = probe ~= nil and probe.on and probe.nowMs() or nil
    local result = Director.tickBody()
    if mark ~= nil then probe.tickSpan("heli", "orbit_director", mark) end
    return result
end

function Director.tickBody()
    if type(isClient) == "function" and isClient()
            and not ProjectALife.MpGate.hostRuns() then return end
    local now = Director.nowMs()
    local first = Director.lastMs <= 0
    local wall = first and Director.maxStepS or (now - Director.lastMs) / 1000
    if wall < 0 then wall = 0 end
    Director.rawMs = wall * 1000
    if wall > Director.maxStepS then
        Director.metrics.hitches = Director.metrics.hitches + 1
        wall = Director.maxStepS
    end
    Director.lastMs = now
    if Director.live() == 0 then return end
    local dt = wall * Director.gameScale()
    local beat = now >= Director.nextBeatMs
    if beat then
        Director.nextBeatMs = now + Director.beatMs
        Director.metrics.beats = Director.metrics.beats + 1
        if not ProjectALife.Options.heliAllowed() then Director.stopAll("helicopters_off", Director.forbidden) end
    end
    for id, flight in pairs(Director.flights) do
        Director.step(id, flight, dt, now, beat)
    end
end

if Events ~= nil and Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliOrbitDirector", Director.tick) else Events.OnTick.Add(Director.tick) end end

return Director
