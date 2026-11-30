ProjectALife = ProjectALife or {}

local Tool = {
    types = {
        { id = "sedan", label = "Sedan", script = "Base.CarNormal" },
        { id = "wagon", label = "Station wagon", script = "Base.CarStationWagon" },
        { id = "suv", label = "SUV", script = "Base.SUV" },
        { id = "pickup", label = "Pickup truck", script = "Base.PickUpTruck" },
        { id = "offroad", label = "Off-road car", script = "Base.OffRoad" },
        { id = "van", label = "Van", script = "Base.Van" },
    },
    crews = { 1, 2, 3, 4 },
    scriptedNames = { [0] = "off", [1] = "auto", [2] = "always" },
    optionKeys = { scripted = "Car_ScriptedDrive", driveOff = "Car_DriveOff" },
    settingsFields = { Car_ScriptedDrive = "carScriptedDrive", Car_DriveOff = "carDriveOff" },
    reachTiles = 150,
    loopMinTiles = 14,
    loopMaxTiles = 40,
    loopStepTiles = 6,
    loopAngles = 8,
    maxRoute = 20,
    states = {},
    metrics = { spawned = 0, orders = 0, refused = 0, logged = 0, options = 0 },
}
ProjectALife.CarsTool = Tool

function Tool.state(playerNum)
    playerNum = playerNum or 0
    local state = Tool.states[playerNum]
    if state == nil then
        state = { type = "sedan", count = 2, pool = "any", friendly = true, selected = nil, armed = false }
        Tool.states[playerNum] = state
    end
    return state
end

function Tool.typeRow(id)
    for _, row in ipairs(Tool.types) do
        if row.id == id or row.script == id then return row end
    end
    return nil
end

function Tool.script(id)
    local row = Tool.typeRow(id)
    return row ~= nil and row.script or nil
end

function Tool.setType(playerNum, id)
    if Tool.typeRow(id) == nil then return false end
    Tool.state(playerNum).type = Tool.typeRow(id).id
    return true
end

function Tool.setCount(playerNum, count)
    count = math.floor(tonumber(count) or 0)
    if count < Tool.crews[1] or count > Tool.crews[#Tool.crews] then return false end
    Tool.state(playerNum).count = count
    return true
end

function Tool.setPool(playerNum, id)
    if ProjectALife.SpawnPlan == nil or ProjectALife.SpawnPlan.pool(id) == nil then return false end
    Tool.state(playerNum).pool = id
    return true
end

function Tool.spec(playerNum)
    local state = Tool.state(playerNum)
    local spec = ProjectALife.SpawnPlan.defaultSpec()
    spec.kind, spec.count, spec.mode = "squad", state.count, "guard"
    spec.pool = state.pool
    spec.stance = state.friendly and "friendly" or "profile"
    spec.where, spec.distance = "player", 0
    spec.adv = { arrival = "ground", carType = Tool.script(state.type), carKeep = true }
    return spec
end

function Tool.client()
    return ProjectALife.DrivingDemoClient
end

function Tool.player(playerNum)
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(playerNum or 0)
end

function Tool.say(playerNum, text, severity)
    local console = ProjectALife.AdminConsole
    if console ~= nil and type(console.log) == "function" then console.log(playerNum, text, severity) end
    return text
end

function Tool.reason(reason)
    local view = ProjectALife.DriveHereClient
    if view ~= nil and type(view.reasonText) == "function" then return view.reasonText(reason) end
    return tostring(reason)
end

function Tool.cars(player, client)
    local out = {}
    client = client or Tool.client()
    if player == nil or client == nil or type(client.bindings) ~= "table" or type(client.sessions) ~= "table" then return out end
    local Here = ProjectALife.DriveHere
    local px, py = player:getX(), player:getY()
    for id, binding in pairs(client.bindings) do
        local car = getVehicleById(id)
        local crew = type(binding.crew) == "table" and binding.crew or {}
        if car ~= nil and crew[1] ~= nil and binding.remote ~= true then
            local distance = Here.distance(px, py, car:getX(), car:getY())
            if distance <= Tool.reachTiles then
                out[#out + 1] = { id = id, car = car, binding = binding, session = client.sessions[id], distance = distance,
                    name = Here.driverName(binding, id), state = Here.state(client, id) }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.id < b.id
    end)
    return out
end

function Tool.pick(playerNum, player, client)
    local list = Tool.cars(player, client)
    local selected = Tool.state(playerNum).selected
    if selected ~= nil then
        for _, entry in ipairs(list) do
            if entry.id == selected then return entry, list end
        end
    end
    return list[1], list
end

function Tool.next(playerNum, player, client)
    local entry, list = Tool.pick(playerNum, player, client)
    if entry == nil then return nil end
    local state = Tool.state(playerNum)
    for index, row in ipairs(list) do
        if row.id == entry.id then
            local following = list[index % #list + 1]
            state.selected = following.id
            return following
        end
    end
    return entry
end

function Tool.number(car, method)
    local ok, value = pcall(function() return car[method](car) end)
    if ok and type(value) == "number" then return value end
    return nil
end

function Tool.flag(car, method)
    local ok, value = pcall(function() return car[method](car) end)
    if ok and type(value) == "boolean" then return value end
    return nil
end

function Tool.scriptedMode()
    local scripted = ProjectALife.DrivingScripted
    if scripted ~= nil and type(scripted.mode) == "function" then return scripted.mode() end
    return 1
end

function Tool.driveOffOn()
    local settings = ProjectALife.Settings
    if type(settings) == "table" and type(settings.current) == "table" and settings.current.carDriveOff ~= nil then
        return settings.current.carDriveOff ~= false
    end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" and vars.Car_DriveOff ~= nil then return vars.Car_DriveOff ~= false end
    return true
end

function Tool.status(entry)
    local car, s, binding = entry.car, entry.session, entry.binding
    local client = Tool.client()
    local st = { id = entry.id, driver = entry.name, state = entry.state, distance = math.floor(entry.distance + 0.5),
        crew = type(binding.crew) == "table" and #binding.crew or 0 }
    st.kmh = Tool.number(car, "getCurrentSpeedKmHour")
    st.engine = Tool.flag(car, "isEngineRunning")
    st.brake = Tool.number(car, "getBrakingForce")
    st.braking = Tool.flag(car, "isBraking")
    st.phase = s ~= nil and tostring(s.phase) or "no session"
    st.drive = s ~= nil and (s.scripted == true and "scripted drive" or "real drive") or "no drive"
    st.option = Tool.scriptedNames[Tool.scriptedMode()]
    st.driveOff = Tool.driveOffOn()
    if s ~= nil and type(s.route) == "table" then
        local done = tonumber(s.completed) or 0
        st.progress = tostring(done) .. "/" .. tostring(done + #s.route)
        local nav = s.navigation
        if type(nav) == "table" and type(nav.path) == "table" and #nav.path > 0 then
            st.path = tostring(nav.index or 0) .. "/" .. tostring(#nav.path)
        end
    end
    local order = client ~= nil and type(client.driveHere) == "table" and client.driveHere[entry.id] or nil
    if order ~= nil then st.order = string.format("%.0f,%.0f", order.x, order.y) end
    local log = ProjectALife.DrivingLog
    st.reason = (s ~= nil and (s.stopReason or s.status)) or binding.status
        or (client ~= nil and client.status) or (log ~= nil and log.lines[#log.lines]) or "-"
    st.reason = string.sub(tostring(st.reason), 1, 160)
    return st
end

function Tool.fmt(value, digits)
    if type(value) ~= "number" then return "?" end
    return string.format("%." .. tostring(digits or 0) .. "f", value)
end

function Tool.onOff(value)
    if value == nil then return "?" end
    return value and "on" or "off"
end

function Tool.lines(playerNum, player, client)
    local entry = Tool.pick(playerNum, player, client)
    local lines = {}
    if entry == nil then
        lines[#lines + 1] = { text = "No NPC car with a crew within " .. tostring(Tool.reachTiles) .. " tiles.", tone = "warn" }
        lines[#lines + 1] = { text = "Press Spawn car with crew, then wait for it to arrive.", tone = "muted" }
        lines[#lines + 1] = { text = "Scripted drive: " .. Tool.scriptedNames[Tool.scriptedMode()]
            .. "   NPC drive-off: " .. Tool.onOff(Tool.driveOffOn()), tone = "muted" }
        return lines, nil
    end
    local st = Tool.status(entry)
    lines[#lines + 1] = { text = "Car " .. tostring(st.id) .. "  driver " .. tostring(st.driver) .. "  crew " .. tostring(st.crew)
        .. "  " .. tostring(st.distance) .. " tiles away", tone = "text" }
    lines[#lines + 1] = { text = "Speed " .. Tool.fmt(st.kmh, 1) .. " km/h   engine " .. Tool.onOff(st.engine)
        .. "   braking " .. Tool.onOff(st.braking) .. "   brake field " .. Tool.fmt(st.brake, 2), tone = "text" }
    lines[#lines + 1] = { text = "State " .. tostring(st.state) .. "   session phase " .. tostring(st.phase), tone = "text" }
    lines[#lines + 1] = { text = "Route progress " .. tostring(st.progress or "-") .. " waypoints   path " .. tostring(st.path or "-")
        .. (st.order ~= nil and ("   order to " .. st.order) or ""), tone = "text" }
    lines[#lines + 1] = { text = "Drive: " .. tostring(st.drive) .. "   scripted option " .. tostring(st.option)
        .. "   NPC drive-off " .. Tool.onOff(st.driveOff), tone = st.drive == "scripted drive" and "warn" or "text" }
    lines[#lines + 1] = { text = "Last reason: " .. tostring(st.reason), tone = "muted" }
    return lines, st
end

function Tool.logLine(st)
    return "cars page: car=" .. tostring(st.id) .. " driver=" .. tostring(st.driver) .. " kmh=" .. Tool.fmt(st.kmh, 1)
        .. " engine=" .. Tool.onOff(st.engine) .. " braking=" .. Tool.onOff(st.braking) .. " brakeField=" .. Tool.fmt(st.brake, 2)
        .. " state=" .. tostring(st.state) .. " phase=" .. tostring(st.phase) .. " progress=" .. tostring(st.progress or "-")
        .. " path=" .. tostring(st.path or "-") .. " drive=" .. tostring(st.drive) .. " scriptedOption=" .. tostring(st.option)
        .. " driveOff=" .. Tool.onOff(st.driveOff) .. " reason=" .. tostring(st.reason)
end

function Tool.writeLog(playerNum, player, client)
    local entry = Tool.pick(playerNum, player, client)
    if entry == nil then return false, "no_car" end
    local st = Tool.status(entry)
    local log = ProjectALife.DrivingLog
    log.asked = true
    log.add(Tool.logLine(st))
    if entry.session ~= nil then log.add("cars page snapshot: " .. log.safeSnapshot(entry.session)) end
    log.asked = false
    Tool.metrics.logged = Tool.metrics.logged + 1
    return true, st
end

function Tool.refuse(reason)
    Tool.metrics.refused = Tool.metrics.refused + 1
    return false, reason
end

function Tool.usable(playerNum, player, client)
    local Here = ProjectALife.DriveHere
    if player == nil or client == nil then return nil, "not_loaded" end
    local gate = Here.gate(player)
    if gate ~= nil then return nil, gate end
    local entry = Tool.pick(playerNum, player, client)
    if entry == nil then return nil, "no_car" end
    return entry, nil
end

function Tool.view(client)
    local view = ProjectALife.DriveHereClient
    if view ~= nil and type(view.view) == "function" and type(getTimestampMs) == "function" then
        pcall(view.view, client, getTimestampMs())
    end
end

function Tool.sendTo(playerNum, x, y, player, client)
    player, client = player or Tool.player(playerNum), client or Tool.client()
    local entry, why = Tool.usable(playerNum, player, client)
    if entry == nil then return Tool.refuse(why) end
    local ok, result, detail = pcall(ProjectALife.DriveHere.order, player, client, entry.id, { x = x, y = y })
    if not ok then return Tool.refuse(tostring(result)) end
    if result ~= true then return Tool.refuse(detail) end
    Tool.metrics.orders = Tool.metrics.orders + 1
    Tool.view(client)
    return true, entry
end

function Tool.toMe(playerNum, player, client)
    player = player or Tool.player(playerNum)
    if player == nil then return Tool.refuse("not_loaded") end
    return Tool.sendTo(playerNum, player:getX(), player:getY(), player, client)
end

function Tool.arm(playerNum)
    local state = Tool.state(playerNum)
    state.armed = not state.armed
    return state.armed
end

function Tool.armed(playerNum)
    return Tool.state(playerNum).armed == true
end

function Tool.pickSquare(playerNum, square, player, client)
    local state = Tool.state(playerNum)
    if state.armed ~= true or square == nil then return Tool.refuse("not_armed") end
    state.armed = false
    return Tool.sendTo(playerNum, square:getX() + 0.5, square:getY() + 0.5, player, client)
end

function Tool.stop(playerNum, player, client)
    player, client = player or Tool.player(playerNum), client or Tool.client()
    local entry, why = Tool.usable(playerNum, player, client)
    if entry == nil then return Tool.refuse(why) end
    ProjectALife.DriveHere.stop(client, entry.id)
    Tool.metrics.orders = Tool.metrics.orders + 1
    return true, entry
end

function Tool.park(playerNum, player, client)
    player, client = player or Tool.player(playerNum), client or Tool.client()
    local entry, why = Tool.usable(playerNum, player, client)
    if entry == nil then return Tool.refuse(why) end
    if entry.session == nil then return Tool.refuse("crew_out") end
    if type(client.driveHere) == "table" then client.driveHere[entry.id] = nil end
    client.getOut(entry.id)
    Tool.metrics.orders = Tool.metrics.orders + 1
    return true, entry
end

function Tool.loopPoints(car)
    local Here = ProjectALife.DriveHere
    local x0, y0 = car:getX(), car:getY()
    local scene = Here.scene(car)
    local found = {}
    for index = 0, Tool.loopAngles - 1 do
        local angle = index * 2 * math.pi / Tool.loopAngles
        local dist = Tool.loopMinTiles
        while dist <= Tool.loopMaxTiles do
            local x, y = x0 + math.cos(angle) * dist, y0 + math.sin(angle) * dist
            if Here.kind(scene, x, y) == "road" then
                local fresh = Here.target(car, x, y)
                if fresh ~= nil then
                    found[#found + 1] = { x = fresh.x, y = fresh.y }
                    break
                end
            end
            dist = dist + Tool.loopStepTiles
        end
    end
    return found
end

function Tool.loopRoute(car)
    local found = Tool.loopPoints(car)
    if #found == 0 then return nil, "no_road" end
    local route = {}
    local step = #found > 4 and 2 or 1
    local index = 1
    while index <= #found and #route < Tool.maxRoute - 1 do
        route[#route + 1] = found[index]
        index = index + step
    end
    route[#route + 1] = { x = math.floor(car:getX()) + 0.5, y = math.floor(car:getY()) + 0.5 }
    return route, nil
end

function Tool.loop(playerNum, player, client)
    player, client = player or Tool.player(playerNum), client or Tool.client()
    local entry, why = Tool.usable(playerNum, player, client)
    if entry == nil then return Tool.refuse(why) end
    if entry.state ~= "ready" and entry.state ~= "outside" then return Tool.refuse("busy") end
    local route, reason = Tool.loopRoute(entry.car)
    if route == nil then return Tool.refuse(reason) end
    client.startDrive(entry.id, route, ProjectALife.DriveHere.speedKmh())
    local after = ProjectALife.DriveHere.state(client, entry.id)
    if after == "ready" or after == "outside" then
        return Tool.refuse((entry.binding ~= nil and entry.binding.status) or client.status or "refused")
    end
    Tool.metrics.orders = Tool.metrics.orders + 1
    return true, entry, #route
end

function Tool.awayRequest(playerNum, player, client)
    player, client = player or Tool.player(playerNum), client or Tool.client()
    local entry, why = Tool.usable(playerNum, player, client)
    if entry == nil then return Tool.refuse(why) end
    if entry.state ~= "ready" and entry.state ~= "outside" then return Tool.refuse("busy") end
    return true, entry, { action = "driveAway", vehicleId = entry.id }
end

function Tool.awayResult(arguments, client)
    client = client or Tool.client()
    if type(arguments) ~= "table" or arguments.action ~= "driveAway" then return false, "other" end
    if arguments.ok ~= true then return false, arguments.reason end
    if client == nil or type(arguments.route) ~= "table" or #arguments.route == 0 then return false, "no_route" end
    local id = tonumber(arguments.vehicleId)
    local route = {}
    for index = 1, math.min(#arguments.route, Tool.maxRoute) do
        local point = arguments.route[index]
        route[#route + 1] = { x = point.x, y = point.y }
    end
    client.startDrive(id, route, ProjectALife.DriveHere.speedKmh())
    local after = ProjectALife.DriveHere.state(client, id)
    if after == "ready" or after == "outside" then return false, "refused" end
    Tool.metrics.orders = Tool.metrics.orders + 1
    return true, id
end

function Tool.optionRow(key, value)
    if key == "Car_ScriptedDrive" then
        value = math.floor(tonumber(value) or -1)
        if value < 0 or value > 2 then return nil end
        return value
    end
    if key == "Car_DriveOff" then
        if value == true or value == false then return value end
    end
    return nil
end

function Tool.applyOption(key, value)
    value = Tool.optionRow(key, value)
    if value == nil then return false, "bad_option" end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then return false, "no_sandbox" end
    vars[key] = value
    local settings = ProjectALife.Settings
    local field = Tool.settingsFields[key]
    if type(settings) == "table" and type(settings.current) == "table" and field ~= nil then settings.current[field] = value end
    Tool.metrics.options = Tool.metrics.options + 1
    return true, value
end

function Tool.setOption(playerNum, key, value)
    local ok, result = Tool.applyOption(key, value)
    if not ok then return false, result end
    local console = ProjectALife.AdminConsole
    if type(isClient) == "function" and isClient() and console ~= nil then
        console.send(playerNum, "adminCars", { action = "option", key = key, value = result })
    end
    return true, result
end

return Tool
