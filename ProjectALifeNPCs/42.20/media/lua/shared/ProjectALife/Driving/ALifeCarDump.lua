require "ProjectALife/Driving/ALifeVehicleList"
ProjectALife = ProjectALife or {}
local D = {
    file = "alife_cars_dump.txt", backup = "alife_cars_dump_0.txt", fallbackBackup = "alife_cars_dump_1.txt",
    maxBytes = 524288, flushMs = 1000, consoleMs = 10000, cooldownMs = 30000, maxSnapshot = 80,
    stallKmh = 1.0, stallMs = 8000, noProgressMs = 20000, noProgressTiles = 3, wrongWayRad = 2.1, spinRate = 1.2, spinMs = 2000,
    offRoadMs = 5000, loopMs = 24000, loopPath = 60, loopNet = 8, nearNpcTiles = 8, nearNpcKmh = 25, crewRange = 15,
    types = { "stalled", "no_progress", "off_road", "wrong_way", "spinning", "physics_asleep", "driver_missing",
        "crew_not_seated", "route_missing", "loop", "high_speed_near_npc", "npc_zombie_state", "offline_car_lost", "duplicate_car", "crew_two_cars" },
    zombieStates = { attackvehicle = true, attack = true, lunge = true, thump = true, eatbody = true, turnalerted = true },
    last = {}, lastConsole = {}, anomalyAt = {}, track = {}, signature = {},
    pending = {}, pendingBytes = 0, lastFlush = 0, bytes = nil, failed = false,
    metrics = { lines = 0, written = 0, rotations = 0, failures = 0, anomalies = 0, snapshots = 0, zombieFixes = 0, ticks = 0, byType = {} },
}
ProjectALife.CarDump = D
D.guardAt = {}

function D.option(key, fallback, min, max)
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = nil
    if type(vars) == "table" then value = vars[key] end
    local options = ProjectALife.Options
    if options ~= nil and type(options.perfValue) == "function" then value = options.perfValue(key, value) end
    if type(fallback) == "boolean" then
        if value == nil then return fallback end
        return value == true
    end
    value = tonumber(value)
    if value == nil or value ~= value then value = fallback end
    return math.max(min, math.min(max, value))
end

function D.serverQuiet()
    local sd = ProjectALife.ServerDiag
    return sd ~= nil and sd.quiet() == true
end

function D.say(tag, line)
    local sd = ProjectALife.ServerDiag
    if sd ~= nil then return sd.say(tag, line) end
    print(line)
    return true
end

function D.enabled()
    if not D.switchOn() then return false end
    local dev = D.dev()
    if dev ~= nil then return D.capture(dev) end
    return true
end

function D.switchOn()
    return D.option("Car_DumpLog", true) == true and not D.serverQuiet()
end

function D.dev()
    local dev = ProjectALife.DevMode
    if type(dev) ~= "table" or type(dev.gateOn) ~= "function" or not dev.gateOn() then return nil end
    return dev
end

function D.capture(dev)
    if not dev.on() then return false end
    local gate = ProjectALife.DiagGate
    return type(gate) == "table" and type(gate.on) == "function" and gate.on() == true
end

function D.logOn()
    return D.dev() == nil or D.enabled()
end

function D.guardOnly(s, now)
    if D.dev() == nil then return end
    now = now or D.clock()
    local car = s.vehicle
    local id = D.call(car, "getId")
    if id == nil or now - (D.guardAt[id] or -1e9) < D.intervalMs() then return end
    D.guardAt[id] = now
    local f = { id = id, x = D.call(car, "getX"), y = D.call(car, "getY"), kind = D.kind(s, id), crew = D.crew(s, car) }
    pcall(D.guardCrew, f, car, now)
end

function D.intervalMs()
    return D.option("Car_DumpLogIntervalS", 2, 1, 30) * 1000
end

function D.clock()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function D.call(object, method, ...)
    if object == nil then return nil end
    local ok, value = pcall(function(...) return object[method](object, ...) end, ...)
    if ok then return value end
    return nil
end

function D.vehicle(npc)
    if npc == nil then return nil end
    local seats = ProjectALife.DrivingSeats
    if seats ~= nil and type(seats.vehicle) == "function" then
        local ok, car = pcall(seats.vehicle, npc)
        if ok then return car end
    end
    return D.call(npc, "getVehicle")
end

function D.num(value, places)
    value = tonumber(value)
    if value == nil or value ~= value then return "?" end
    return string.format("%." .. tostring(places or 1) .. "f", value)
end

function D.flag(value)
    if value == nil then return "?" end
    return value == true and "1" or "0"
end

function D.sessions()
    local client = ProjectALife.DrivingDemoClient
    local out = {}
    if client == nil then return out end
    if type(client.sessions) == "table" then
        for _, s in pairs(client.sessions) do out[#out + 1] = s end
    end
    if client.active ~= nil then
        local present = false
        for _, s in ipairs(out) do if s == client.active then present = true end end
        if not present then out[#out + 1] = client.active end
    end
    return out
end

function D.kind(s, id)
    local server = ProjectALife.CarActionServer
    local record = server ~= nil and type(server.records) == "table" and server.records[id] or nil
    if record ~= nil then return tostring(record.kind) .. "/" .. tostring(record.phase) end
    if s == nil then return "idle" end
    if s.scripted then return "scripted" end
    if s.driveHere then return "here" end
    if s.systemArrival then return "arrival" end
    if s.manual then return "manual" end
    return "demo"
end

function D.crew(s, car)
    local list = {}
    if s ~= nil then
        if not s.emptyCrew and s.npc ~= nil then list[#list + 1] = { npc = s.npc, seat = 0, driver = true } end
        for _, member in ipairs(s.riders or {}) do
            if member.npc ~= nil then list[#list + 1] = { npc = member.npc, seat = member.seat } end
        end
        return list
    end
    local seats = tonumber(D.call(car, "getMaxPassengers")) or 0
    for seat = 0, math.min(seats, 8) - 1 do
        local who = D.call(car, "getCharacter", seat)
        if who ~= nil then list[#list + 1] = { npc = who, seat = seat, driver = seat == 0 } end
    end
    return list
end

function D.who(npc)
    local data = D.call(npc, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if uid ~= nil then return string.sub(tostring(uid), -6) end
    return "npc"
end

function D.state(npc)
    if npc == nil then return "none" end
    if D.call(npc, "isDead") == true then return "dead" end
    local state = D.call(npc, "getActionStateName")
    return state ~= nil and tostring(state) or "alive"
end

function D.crewText(list, car)
    local parts = {}
    for _, member in ipairs(list) do
        local seated = D.vehicle(member.npc) == car
        parts[#parts + 1] = D.who(member.npc) .. ":" .. (D.call(member.npc, "isDead") == true and "dead" or "alive") .. ":"
            .. D.state(member.npc) .. ":" .. (seated and ("s" .. tostring(member.seat)) or "out")
    end
    if #parts == 0 then return "none" end
    return table.concat(parts, ",")
end

function D.routeFacts(s, car)
    if s == nil or type(s.route) ~= "table" then return nil, nil, 0, nil, nil end
    local done = tonumber(s.completed) or 0
    local count = #s.route
    local x, y = car:getX(), car:getY()
    local left, first = 0, s.route[1]
    for _, point in ipairs(s.route) do
        left = left + math.sqrt((point.x - x) ^ 2 + (point.y - y) ^ 2)
        x, y = point.x, point.y
    end
    return done + 1, done + count, left, first and first.x, first and first.y
end

function D.chassis(car)
    local script = D.call(car, "getScript")
    local wheels = {}
    local count = math.max(0, math.min(8, tonumber(D.call(script, "getWheelCount")) or 0))
    for index = 0, count - 1 do
        local wheel = D.call(script, "getWheel", index)
        local id = D.call(wheel, "getId")
        if id ~= nil then
            id = tostring(id)
            local tire = D.call(car, "getPartById", "Tire" .. id)
            local suspension = D.call(car, "getPartById", "Suspension" .. id)
            wheels[#wheels + 1] = D.clean(id) .. ":tire=" .. D.flag(D.call(tire, "getInventoryItem") ~= nil)
                .. "/" .. D.num(D.call(tire, "getCondition"), 0)
                .. ":air=" .. D.num(D.call(tire, "getContainerContentAmount"), 1)
                .. "/" .. D.num(D.call(tire, "getContainerCapacity"), 1)
                .. ":susp=" .. D.flag(D.call(suspension, "getInventoryItem") ~= nil)
                .. "/" .. D.num(D.call(suspension, "getCondition"), 0)
                .. ":damping=" .. D.num(D.call(suspension, "getSuspensionDamping"), 3)
                .. ":compression=" .. D.num(D.call(suspension, "getSuspensionCompression"), 3)
        end
    end
    return "chassis={floorZ=" .. D.num(D.call(car, "getZ"), 3)
        .. " physicsZ=" .. D.num(D.call(car, "getDebugZ"), 3)
        .. " upright=" .. D.num(D.call(car, "getUpVectorDot"), 3)
        .. " restLength=" .. D.num(D.call(script, "getSuspensionRestLength"), 3)
        .. " wheels=[" .. table.concat(wheels, ";") .. "]}"
end

function D.fields(s, car, now)
    local f = { id = D.call(car, "getId"), ms = now }
    f.x, f.y, f.z = D.call(car, "getX"), D.call(car, "getY"), D.call(car, "getZ")
    local forward = D.call(car, "getForwardVector", D.scratch())
    f.heading = forward ~= nil and math.atan2(forward:z(), forward:x()) * 180 / math.pi or nil
    local native = D.call(car, "getCurrentSpeedKmHour")
    f.kmh = native ~= nil and math.abs(native) or nil
    f.engine = D.call(car, "isEngineRunning")
    f.brakeForce = D.call(car, "getBrakingForce")
    f.braking = D.call(car, "isBraking")
    f.physics = D.call(car, "isPhysicsActive")
    f.localSim = D.call(car, "isLocalPhysicSim")
    f.chassis = D.chassis(car)
    f.driver = D.call(car, "getDriver")
    f.kind = D.kind(s, f.id)
    f.session = s
    f.crew = D.crew(s, car)
    if s ~= nil then
        f.t = s.started and (now - s.started) / 1000 or 0
        f.target = (s.targetSpeed or 0) * 3.6
        f.node, f.nodes, f.left, f.nextX, f.nextY = D.routeFacts(s, car)
        f.phase = s.phase
        f.scripted = s.scripted == true
        f.decision = s.navigationStatus or s.speedReason
        f.reason = s.speedReason
        f.mode = s.driveMode
        f.obstacle = s.obstacle
        f.obstacleSince = s.obstacleSince
        f.blocked = s.stopReason or (s.terrainWaiting and "terrain") or (s.obstacle and s.obstacle.reason) or nil
        f.braking = s.braking or f.braking
        if ProjectALife.Cars6 ~= nil then f.c6 = ProjectALife.Cars6.dumpFacts(s, car) end
    end
    return f
end

function D.scratch()
    if Vector3f == nil then return nil end
    if D.vector == nil then D.vector = Vector3f.new() end
    return D.vector
end

function D.clean(text)
    text = tostring(text)
    text = string.gsub(text, "[\r\n\t]", " ")
    if #text > 90 then text = string.sub(text, 1, 90) end
    return text
end

function D.format(f)
    local obstacle = "no"
    if f.obstacle ~= nil then obstacle = "yes:" .. tostring(f.obstacle.reason) .. "@" .. D.num(f.obstacle.distance, 1)
    elseif f.obstacleSince ~= nil then obstacle = "yes:waiting" end
    local parts = {
        "car=" .. tostring(f.id), "ms=" .. tostring(f.ms), "t=" .. D.num(f.t, 1),
        "pos=" .. D.num(f.x, 1) .. "," .. D.num(f.y, 1) .. "," .. D.num(f.z, 1), "h=" .. D.num(f.heading, 0),
        "kmh=" .. D.num(f.kmh, 1), "tgt=" .. D.num(f.target, 1),
        "node=" .. tostring(f.node or "-") .. "/" .. tostring(f.nodes or "-"), "left=" .. D.num(f.left, 1),
        "state=" .. tostring(f.kind), "phase=" .. tostring(f.phase or "-"),
        "decision=\"" .. D.clean(f.decision or "-") .. "\"", "why=\"" .. D.clean(f.reason or "-") .. "\"",
        "next=" .. D.num(f.nextX, 0) .. "," .. D.num(f.nextY, 0), "obstacle=" .. obstacle,
        "blocked=\"" .. D.clean(f.blocked or "-") .. "\"",
        "driver=" .. (f.driver ~= nil and (D.who(f.driver) .. ":" .. D.state(f.driver)) or "none"),
        "crew=" .. D.crewText(f.crew, f.carObject), "engine=" .. D.flag(f.engine),
        "brake=" .. D.flag(f.braking) .. "/" .. D.num(f.brakeForce, 0), "physics=" .. D.flag(f.physics),
        "local=" .. D.flag(f.localSim), "scripted=" .. D.flag(f.scripted),
    }
    if f.chassis ~= nil then parts[#parts + 1] = f.chassis end
    if f.c6 ~= nil then
        parts[#parts + 1] = "dest=" .. f.c6.dest
        parts[#parts + 1] = "stage=" .. f.c6.stage
        parts[#parts + 1] = "task=" .. f.c6.task
        parts[#parts + 1] = "hold=" .. f.c6.hold
    end
    return table.concat(parts, " ")
end

function D.rawWrite(name, text, append)
    if type(getFileWriter) ~= "function" then return false, "no getFileWriter" end
    local opened, writer = pcall(getFileWriter, name, true, append == true)
    if not opened or writer == nil then return false, "no file writer" end
    local ok, err = pcall(writer.write, writer, text)
    pcall(writer.close, writer)
    if not ok then return false, tostring(err) end
    return true
end

function D.readAll(name)
    if type(getFileReader) ~= "function" then return nil end
    local ok, reader = pcall(getFileReader, name, false)
    if not ok or reader == nil then return nil end
    local lines, size = {}, 0
    while true do
        local good, line = pcall(reader.readLine, reader)
        if not good or line == nil then break end
        lines[#lines + 1] = line
        size = size + #line + 1
    end
    pcall(reader.close, reader)
    return lines, size
end

function D.rotate()
    local lines = D.readAll(D.file)
    if lines ~= nil and #lines > 0 then
        local text = table.concat(lines, "\n") .. "\n"
        local ok, wrote = pcall(D.rawWrite, D.backup, text, false)
        if not ok or wrote ~= true then pcall(D.rawWrite, D.fallbackBackup, text, false) end
    end
    local called, cleared = pcall(D.rawWrite, D.file, "", false)
    local ok = called and cleared == true
    D.bytes = 0
    D.metrics.rotations = D.metrics.rotations + 1
    return ok
end

function D.flush(now, force)
    if #D.pending == 0 then return true end
    if not force and now - D.lastFlush < D.flushMs then return false end
    if type(getFileWriter) ~= "function" then
        D.pending, D.pendingBytes = {}, 0
        return false
    end
    D.lastFlush = now
    local text = table.concat(D.pending, "\n") .. "\n"
    D.pending, D.pendingBytes = {}, 0
    if D.bytes == nil then
        local _, size = D.readAll(D.file)
        D.bytes = size or 0
    end
    if D.bytes + #text > D.maxBytes then D.rotate() end
    local called, wrote = pcall(D.rawWrite, D.file, text, true)
    if called and wrote == true then
        D.bytes = D.bytes + #text
        D.metrics.written = D.metrics.written + #text
        return true
    end
    D.metrics.failures = D.metrics.failures + 1
    return false
end

function D.write(text, now)
    if D.serverQuiet() then return end
    if not D.logOn() then return end
    D.metrics.lines = D.metrics.lines + 1
    D.pending[#D.pending + 1] = text
    D.pendingBytes = D.pendingBytes + #text + 1
    if D.pendingBytes > 65536 then D.flush(now, true) else D.flush(now, false) end
end

function D.console(id, text, now)
    if now - (D.lastConsole[id] or -D.consoleMs) < D.consoleMs then return end
    D.lastConsole[id] = now
    D.say("CARS", "[ALIFE-CARS] " .. text)
end

function D.anomaly(kind, f, extra, now)
    local key = tostring(f.id) .. ":" .. kind
    if now - (D.anomalyAt[key] or -D.cooldownMs) < D.cooldownMs then return false end
    D.anomalyAt[key] = now
    D.metrics.anomalies = D.metrics.anomalies + 1
    D.metrics.byType[kind] = (D.metrics.byType[kind] or 0) + 1
    if not D.logOn() then return true end
    local text = "ANOMALY " .. kind .. " car=" .. tostring(f.id) .. " pos=" .. D.num(f.x, 1) .. "," .. D.num(f.y, 1)
        .. " kmh=" .. D.num(f.kmh, 1) .. " state=" .. tostring(f.kind) .. " " .. tostring(extra or "")
    D.say("CARS", "[ALIFE-CARS] " .. text)
    D.write("[" .. tostring(now) .. "] " .. text, now)
    return true
end

function D.zombieReason(npc)
    if npc == nil or D.call(npc, "isDead") == true then return nil end
    if D.call(npc, "isUseless") == false then return "not_useless" end
    local state = D.call(npc, "getActionStateName")
    if state ~= nil and D.zombieStates[tostring(state)] then return "state_" .. tostring(state) end
    return nil
end

function D.recoverNpc(npc, reason)
    local fixed = false
    pcall(function()
        npc:setUseless(true)
        npc:setTarget(nil)
        local fence = ProjectALife.AIFence
        if fence ~= nil then
            local state = D.call(npc, "getActionStateName")
            if state ~= nil and type(fence.leaveNativeState) == "function" then fence.leaveNativeState(npc, tostring(state)) end
            if type(fence.fenced) == "table" and fence.fenced[npc] == nil and type(fence.track) == "function" then fence.track(npc) end
        end
        fixed = true
    end)
    if fixed then D.metrics.zombieFixes = D.metrics.zombieFixes + 1 end
    return fixed
end

function D.guardCrew(f, car, now)
    for _, member in ipairs(f.crew) do
        local npc = member.npc
        local seated = D.vehicle(npc) == car
        if not seated then
            local dx, dy = (D.call(npc, "getX") or 1e9) - (f.x or 0), (D.call(npc, "getY") or 1e9) - (f.y or 0)
            if dx * dx + dy * dy <= D.crewRange * D.crewRange then
                local reason = D.zombieReason(npc)
                if reason ~= nil then
                    local fixed = D.recoverNpc(npc, reason)
                    D.anomaly("npc_zombie_state", f, "npc=" .. D.who(npc) .. " reason=" .. reason .. " recovered=" .. D.flag(fixed), now)
                end
            end
        end
    end
end

function D.state_of(id)
    local t = D.track[id]
    if t == nil then
        t = { history = {}, count = 0 }
        D.track[id] = t
    end
    return t
end

function D.since(t, key, condition, now)
    if condition then
        t[key] = t[key] or now
        return now - t[key]
    end
    t[key] = nil
    return 0
end

function D.detect(f, car, now)
    local s = f.session
    if s == nil then return end
    local t = D.state_of(f.id)
    local active = s.started ~= nil and not s.braking and s.phase ~= "seated"
    local waiting = s.obstacleSince ~= nil or s.terrainWaiting
    local driverOk = f.driver ~= nil and f.driver == s.npc
    local kmh = f.kmh or 0
    if D.since(t, "slowAt", active and driverOk and not waiting and f.engine == true and kmh < D.stallKmh, now) >= D.stallMs then
        D.anomaly("stalled", f, "slowFor=" .. D.num((now - t.slowAt) / 1000, 0) .. "s physics=" .. D.flag(f.physics)
            .. " scripted=" .. D.flag(f.scripted), now)
    end
    if D.since(t, "asleepAt", active and driverOk and f.physics == false, now) >= 2000 then
        D.anomaly("physics_asleep", f, "for=" .. D.num((now - t.asleepAt) / 1000, 1) .. "s local=" .. D.flag(f.localSim)
            .. " chunks=" .. (s.chunksMissing and "missing" or "loaded") .. " scripted=" .. D.flag(f.scripted), now)
    end
    local moving = active and not waiting and s.route ~= nil
    if moving then
        if t.refAt == nil or now - t.refAt >= D.noProgressMs then
            if t.refAt ~= nil and (f.x - t.refX) ^ 2 + (f.y - t.refY) ^ 2 < D.noProgressTiles ^ 2 then
                D.anomaly("no_progress", f, "moved<" .. tostring(D.noProgressTiles) .. " tiles in " .. D.num((now - t.refAt) / 1000, 0) .. "s", now)
            end
            t.refAt, t.refX, t.refY = now, f.x, f.y
        end
    else
        t.refAt = nil
    end
    local n = s.navigation
    if D.since(t, "offAt", active and n ~= nil and n.offPath == true, now) >= D.offRoadMs then
        D.anomaly("off_road", f, "offPath for " .. D.num((now - t.offAt) / 1000, 0) .. "s", now)
    end
    if active and kmh > 8 and not s.reversing and s.headingError ~= nil and math.abs(s.headingError) > D.wrongWayRad then
        D.anomaly("wrong_way", f, "headingError=" .. D.num(s.headingError * 180 / math.pi, 0) .. "deg", now)
    end
    if D.since(t, "spinAt", active and kmh < 15 and math.abs(s.measuredYaw or 0) > D.spinRate, now) >= D.spinMs then
        D.anomaly("spinning", f, "yaw=" .. D.num(s.measuredYaw, 2) .. "rad/s", now)
    end
    if s.started ~= nil and not s.emptyCrew and not s.parkedAt and not s.exitAt and not s.braking and s.phase ~= "approach"
            and not driverOk then
        D.anomaly("driver_missing", f, "driver=" .. tostring(f.driver ~= nil and D.who(f.driver) or "none"), now)
    end
    if active and s.phase ~= "seated" and s.seated then
        for _, member in ipairs(f.crew) do
            if not member.driver and D.vehicle(member.npc) ~= car and D.call(member.npc, "isDead") ~= true then
                D.anomaly("crew_not_seated", f, "npc=" .. D.who(member.npc) .. " seat=" .. tostring(member.seat), now)
                break
            end
        end
    end
    if active and s.seated and not s.straightGoal and (s.route == nil or #s.route == 0) and not s.appendPending then
        D.anomaly("route_missing", f, "driving with no route", now)
    end
    local history = t.history
    if t.sampleAt == nil or now - t.sampleAt >= 2000 then
        t.sampleAt = now
        history[#history + 1] = { x = f.x, y = f.y, at = now }
        while #history > 0 and now - history[1].at > D.loopMs do table.remove(history, 1) end
        if active and not waiting and #history >= 10 then
            local path = 0
            for index = 2, #history do
                path = path + math.sqrt((history[index].x - history[index - 1].x) ^ 2 + (history[index].y - history[index - 1].y) ^ 2)
            end
            local first, last = history[1], history[#history]
            if path > D.loopPath and (last.x - first.x) ^ 2 + (last.y - first.y) ^ 2 < D.loopNet ^ 2 then
                D.anomaly("loop", f, "path=" .. D.num(path, 0) .. " net<" .. tostring(D.loopNet) .. " in " .. D.num((now - first.at) / 1000, 0) .. "s", now)
            end
        end
    end
    local o = f.obstacle
    if o ~= nil and o.distance ~= nil and o.distance <= D.nearNpcTiles and kmh > D.nearNpcKmh
            and (o.reason == "A-Life NPC" or o.reason == "player" or o.reason == "zombie") then
        D.anomaly("high_speed_near_npc", f, "obstacle=" .. tostring(o.reason) .. "@" .. D.num(o.distance, 1), now)
    end
end

function D.tick(s, now)
    if s == nil or s.vehicle == nil or not D.switchOn() then return end
    if not D.enabled() then return D.guardOnly(s, now) end
    now = now or D.clock()
    local car = s.vehicle
    local id = D.call(car, "getId")
    if id == nil then return end
    local sig = D.signature[id]
    if sig == nil then
        sig = {}
        D.signature[id] = sig
    end
    local parked = s.parkedAt ~= nil
    local changed = sig.phase ~= s.phase or sig.scripted ~= s.scripted or sig.braking ~= s.braking or sig.seated ~= s.seated
        or sig.parked ~= parked
    if not changed and now - (D.last[id] or -1e9) < D.intervalMs() then return end
    D.last[id] = now
    sig.phase, sig.scripted, sig.braking, sig.seated, sig.parked = s.phase, s.scripted, s.braking, s.seated, parked
    D.metrics.ticks = D.metrics.ticks + 1
    local ok, f = pcall(D.fields, s, car, now)
    if not ok or f == nil then
        D.metrics.failures = D.metrics.failures + 1
        return
    end
    f.carObject = car
    local line = D.format(f)
    D.write("[" .. tostring(now) .. "] " .. (changed and "CHANGE " or "") .. line, now)
    D.console(id, line, now)
    pcall(D.detect, f, car, now)
    pcall(D.guardCrew, f, car, now)
end

function D.forget(id)
    D.last[id], D.lastConsole[id], D.signature[id], D.track[id], D.guardAt[id] = nil, nil, nil, nil, nil
end

function D.snapshot(reason)
    local now = D.clock()
    local cell = type(getCell) == "function" and getCell() or nil
    local cars = cell ~= nil and D.call(cell, "getVehicles") or nil
    if cars == nil then return 0, D.path() end
    local sessions = {}
    for _, s in ipairs(D.sessions()) do
        local id = s.vehicle ~= nil and D.call(s.vehicle, "getId") or nil
        if id ~= nil then sessions[id] = s end
    end
    D.pending[#D.pending + 1] = "[" .. tostring(now) .. "] SNAPSHOT " .. tostring(reason or "manual") .. " cars=" .. tostring(D.call(cars, "size"))
    local count = 0
    local visited = 0
    ProjectALife.VehicleList.eachIn(cars, function(car)
        visited = visited + 1
        if visited > D.maxSnapshot then return end
        local id = car ~= nil and D.call(car, "getId") or nil
        if id ~= nil then
            local ok, f = pcall(D.fields, sessions[id], car, now)
            if ok and f ~= nil then
                f.carObject = car
                D.pending[#D.pending + 1] = "[" .. tostring(now) .. "] SNAP " .. D.format(f)
                count = count + 1
            end
        end
    end)
    D.flush(now, true)
    D.metrics.snapshots = D.metrics.snapshots + 1
    print("[ALIFE-CARS] snapshot of " .. tostring(count) .. " cars written to Zomboid/Lua/" .. D.file)
    return count, D.path()
end

function D.path()
    return "Zomboid/Lua/" .. D.file
end

function D.qaLine()
    local m = D.metrics
    local kinds = {}
    for _, kind in ipairs(D.types) do
        if (m.byType[kind] or 0) > 0 then kinds[#kinds + 1] = kind .. "=" .. tostring(m.byType[kind]) end
    end
    return "[ALIFE-QA] Cars: dumpLines=" .. tostring(m.lines) .. " bytes=" .. tostring(m.written) .. " rotations=" .. tostring(m.rotations)
        .. " failures=" .. tostring(m.failures) .. " snapshots=" .. tostring(m.snapshots) .. " anomalies=" .. tostring(m.anomalies)
        .. " zombieFixes=" .. tostring(m.zombieFixes) .. " by={" .. table.concat(kinds, ",") .. "}"
        .. " scriptedEngaged=" .. tostring(ProjectALife.DrivingScripted and ProjectALife.DrivingScripted.metrics.engaged or 0)
        .. " stalls=" .. tostring(ProjectALife.DrivingScripted and ProjectALife.DrivingScripted.metrics.stalls or 0)
        .. " asleep=" .. tostring(ProjectALife.DrivingScripted and ProjectALife.DrivingScripted.metrics.asleep or 0)
        .. " gaveUp=" .. tostring(ProjectALife.DrivingScripted and ProjectALife.DrivingScripted.metrics.gaveUp or 0)
        .. (ProjectALife.Driveby2 ~= nil and (" | " .. ProjectALife.Driveby2.qaLine()) or "")
        .. (ProjectALife.Cars6 ~= nil and (" | " .. ProjectALife.Cars6.qaLine()) or "")
        .. (ProjectALife.CarsFx ~= nil and (" | " .. ProjectALife.CarsFx.qaLine()) or "")
end

function D.reset()
    D.last, D.lastConsole, D.anomalyAt, D.track, D.signature, D.guardAt = {}, {}, {}, {}, {}, {}
    D.pending, D.pendingBytes, D.lastFlush, D.bytes = {}, 0, 0, nil
    D.metrics = { lines = 0, written = 0, rotations = 0, failures = 0, anomalies = 0, snapshots = 0, zombieFixes = 0, ticks = 0, byType = {} }
end

return D
