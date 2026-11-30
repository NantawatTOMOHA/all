require "ProjectALife/Driving/ALifeCarBreakdown"
require "ProjectALife/Combat/ALifeTracer"
local Vehicles = require "ProjectALife/Driving/ALifeVehicleList"

ProjectALife = ProjectALife or {}
local S = { settings = { scanMs = 1000, scanBudget = 64, updateMs = 100, emitMs = 300,
    lifeMs = 2200, perCar = 12, capacity = 128, cars = 16, range = 65, height = 0.35,
    rise = 0.8, drift = 0.15, alpha = 0.44 }, states = {}, puffs = {}, count = 0,
    cursor = 0, nextScan = 0, nextUpdate = 0 }
ProjectALife.CarBreakdownSmoke = S

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

function S.stop()
    S.states, S.puffs, S.count = {}, {}, 0
    S.cursor, S.nextScan, S.nextUpdate = 0, 0, 0
end

function S.valid(car)
    local breakdown = ProjectALife.CarBreakdown
    return car ~= nil and getVehicleById(car:getId()) == car
        and breakdown ~= nil and breakdown.active(car) == true
end

function S.near(car)
    local count = type(getNumActivePlayers) == "function" and getNumActivePlayers() or 1
    for index = 0, math.max(1, count or 1) - 1 do
        local player = getSpecificPlayer(index)
        if player and math.floor(player:getZ()) == math.floor(car:getZ())
                and (player:getX() - car:getX()) ^ 2 + (player:getY() - car:getY()) ^ 2 <= S.settings.range ^ 2 then
            return true
        end
    end
    return false
end

function S.position(car)
    for _, id in ipairs({ "Engine", "EngineDoor" }) do
        local part = car:getPartById(id)
        local area = part and part:getArea()
        local point = area and car:getAreaCenter(area)
        local x, y = point and point:getX(), point and point:getY()
        if finite(x) and finite(y) then return x, y, car:getZ() + S.settings.height end
    end
    return car:getX(), car:getY(), car:getZ() + S.settings.height
end

function S.scan(cell, now)
    local index, inspected = 0, 0
    Vehicles.each(cell, function(car)
        if index >= S.cursor and inspected < S.settings.scanBudget then
            inspected = inspected + 1
            if S.count < S.settings.cars and not S.states[car] and S.valid(car) and S.near(car) then
                S.states[car] = { car = car, nextPuff = now, count = 0, serial = 0 }
                S.count = S.count + 1
            end
        end
        index = index + 1
    end)
    S.cursor = S.cursor + inspected
    if S.cursor >= index then S.cursor = 0 end
end

function S.emit(state, now)
    if state.count >= S.settings.perCar or #S.puffs >= S.settings.capacity then return false end
    local x, y, z = S.position(state.car)
    state.serial = state.serial + 1
    local angle = (state.serial + state.car:getId()) * 2.399963
    local dx, dy = math.cos(angle), math.sin(angle)
    S.puffs[#S.puffs + 1] = { state = state, born = now, x = x + dx * 0.04, y = y + dy * 0.04,
        z = z, floor = math.floor(state.car:getZ()), dx = dx, dy = dy, spin = angle,
        scale = 0.85 + math.abs(dx) * 0.2, region = state.serial % 2 == 0 and "smokeA" or "smokeB" }
    state.count = state.count + 1
    return true
end

function S.tick()
    if isServer() or type(isIngameState) == "function" and not isIngameState() then S.stop() return end
    local now, cell = getTimestampMs(), getCell()
    if not cell then S.stop() return end
    if now < S.nextUpdate then return end
    S.nextUpdate = now + S.settings.updateMs
    for car in pairs(S.states) do
        if not S.valid(car) or not S.near(car) then S.states[car], S.count = nil, S.count - 1 end
    end
    for index = #S.puffs, 1, -1 do
        local puff = S.puffs[index]
        if S.states[puff.state.car] ~= puff.state or now - puff.born >= S.settings.lifeMs then
            puff.state.count = puff.state.count - 1
            table.remove(S.puffs, index)
        end
    end
    if now >= S.nextScan then
        S.nextScan = now + S.settings.scanMs
        S.scan(cell, now)
    end
    for _, state in pairs(S.states) do
        if now >= state.nextPuff then
            state.nextPuff = now + S.settings.emitMs
            S.emit(state, now)
        end
    end
end

function S.visible(puff, index, cell)
    local player = getSpecificPlayer(index)
    if not player or math.floor(player:getZ()) ~= puff.floor then return false end
    local square = cell:getGridSquare(math.floor(puff.x), math.floor(puff.y), puff.floor)
    return square ~= nil and square:isCanSee(index) == true
end

function S.draw(tracer, renderer, cell, index, zoom, now)
    for _, puff in ipairs(S.puffs) do
        local t = (now - puff.born) / S.settings.lifeMs
        if t >= 0 and t < 1 and S.valid(puff.state.car) and S.visible(puff, index, cell) then
            local tex, u0, v0, u1, v1 = tracer.regionUV(puff.region, "vanilla")
            if tex then
                local x, y = tracer.screenPoint(puff.x + puff.dx * S.settings.drift * t,
                    puff.y + puff.dy * S.settings.drift * t, puff.z + S.settings.rise * t, zoom)
                if x and y and tracer.onScreen(x, y) then
                    local alpha = S.settings.alpha * math.min(1, t / 0.12) * (1 - t) ^ 1.3
                    local half = (0.4 + 0.8 * t) * puff.scale * tracer.px * 0.5
                    tracer.sprite(renderer, tex, x, y, half, puff.spin + t * 0.35, 1,
                        0.43, 0.45, 0.47, alpha, u0, v0, u1, v1)
                end
            end
        end
    end
end

function S.render()
    local tracer, now = ProjectALife.Tracer, getTimestampMs()
    if #S.puffs == 0 or not tracer or tracer.suppress2D == true or isServer()
            or type(isIngameState) == "function" and not isIngameState()
            or tracer.projector == nil and tracer.inThreeD(now) then return end
    local cell = getCell()
    if not cell then return end
    local index = tracer.viewIndex()
    local zoom = getCore():getZoom(index)
    local x, y, px, view = tracer.originX, tracer.originY, tracer.px, tracer.viewRect
    local left, top, right, bottom = view[1], view[2], view[3], view[4]
    local ok = pcall(function()
        tracer.frameView(index, zoom)
        S.draw(tracer, getRenderer(), cell, index, zoom, now)
    end)
    tracer.originX, tracer.originY, tracer.px = x, y, px
    view[1], view[2], view[3], view[4] = left, top, right, bottom
    return ok
end

if type(Events) == "table" then
    local handlers = ProjectALife.Handlers
    for event, fn in pairs({ OnTick = S.tick, OnPreUIDraw = S.render,
            OnMainMenuEnter = S.stop, OnDisconnect = S.stop }) do
        if Events[event] then
            if handlers then handlers.add(event, "ALifeCarBreakdownSmoke", fn, { safe = true })
            else Events[event].Add(fn) end
        end
    end
end

return S
