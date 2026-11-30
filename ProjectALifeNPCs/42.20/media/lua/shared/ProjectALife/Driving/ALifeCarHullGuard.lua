require "ProjectALife/Driving/ALifeCarHullHealth"
local Vehicles = require "ProjectALife/Driving/ALifeVehicleList"

ProjectALife = ProjectALife or {}
local G = { records = setmetatable({}, { __mode = "k" }), durability = 1000000000, nextAt = 0, scanMs = 100, cursor = 0,
    engineKey = "ProjectALifeEngineNative",
    -- A tire loses tireScale condition points per HP of the shot that hit it; an engine hit costs
    -- the pool engineScale extra HP per HP of the shot. Starting values for live testing.
    shots = setmetatable({}, { __mode = "k" }), hitWindowMs = 400, tireScale = 1, engineScale = 1 }
ProjectALife.CarHullGuard = G

local function invoke(object, method, ...)
    if object and type(object[method]) == "function" then return object[method](object, ...) end
end

local function call(object, method, ...)
    local ok, value = pcall(invoke, object, method, ...)
    if ok then return value end
end

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function authority()
    return type(isClient) == "function" and not isClient()
end

local function loaded(car)
    local id = call(car, "getId")
    return id ~= nil and type(getVehicleById) == "function" and getVehicleById(id) == car
end

local function engineData(car)
    local part = call(car, "getPartById", "Engine")
    local data = call(part, "getModData")
    if part and type(data) == "table" then return part, data end
end

-- The engine is held at 100 only while an NPC drives a car with HP left. The condition the
-- car had before is saved on the Engine part, so the car gets it back when NPC driving ends.
function G.native(car)
    local _, data = engineData(car)
    local saved = data and data[G.engineKey]
    if finite(saved) then return saved end
end

function G.remember(car, value, part)
    if not authority() or not finite(value) or value <= 0 then return false end
    local data
    if part then data = call(part, "getModData") else part, data = engineData(car) end
    if type(data) ~= "table" or data[G.engineKey] ~= nil then return false end
    data[G.engineKey] = math.min(100, value)
    call(car, "transmitPartModData", part)
    return true
end

function G.forget(car)
    if not authority() then return false end
    local part, data = engineData(car)
    if not data or data[G.engineKey] == nil then return false end
    data[G.engineKey] = nil
    call(car, "transmitPartModData", part)
    return true
end

-- Gives the engine its own condition back. An exhausted car stays broken and keeps the saved value.
function G.settle(car)
    if not authority() or not loaded(car) then return false end
    local part, data = engineData(car)
    local saved = data and data[G.engineKey]
    if saved == nil then return false end
    local H = ProjectALife.CarHullHealth
    local pool = H and H.read(car)
    if pool and pool.current <= 0 then return false end
    data[G.engineKey] = nil
    call(car, "transmitPartModData", part)
    if finite(saved) and saved > 0 and call(part, "getCondition") ~= saved then
        call(part, "setCondition", saved)
        call(car, "transmitPartCondition", part)
    end
    return true
end

-- A validated firearm shot at this car. Only a part the game lowers within the window after it
-- counts as hit, so wear, crashes and zombies are still undone without touching HP.
function G.noteShot(car, damage, now)
    if not authority() or not car or not finite(damage) or damage <= 0 then return false end
    G.shots[car] = { at = now or getTimestampMs(), damage = damage, parts = {} }
    return true
end

function G.takeHit(car, part, now)
    local note = G.shots[car]
    if not note or now < note.at or now - note.at > G.hitWindowMs or note.parts[part] then return nil end
    note.parts[part] = true
    return note.damage
end

function G.release(car)
    local record = G.records[car]
    if not record then return end
    for part, row in pairs(record.parts) do
        if row.durability and call(part, "getDurability") == G.durability then
            call(part, "setDurability", row.durability)
        end
    end
    G.records[car] = nil
end

function G.prepare(car, session)
    local H = ProjectALife.CarHullHealth
    if not H or not H.eligible(car) then G.release(car) G.settle(car) return false end
    local pool = authority() and H.ensure(car) or H.read(car)
    if not pool or pool.current <= 0 then G.release(car) return false end
    local record = G.records[car]
    if not record then record = { parts = {}, running = car:isEngineRunning() } G.records[car] = record end
    if session and session.vehicle == car then record.session = session end
    local changed, partsChanged, engineDropped, engineHit = false, false, false, 0
    local now = getTimestampMs()
    for index = 0, (call(car, "getPartCount") or 0) - 1 do
        local part = call(car, "getPartByIndex", index)
        if part then
            local condition, durability = call(part, "getCondition"), call(part, "getDurability")
            local id = call(part, "getId")
            local engine = id == "Engine"
            local tire = type(id) == "string" and id:sub(1, 4) == "Tire"
            local row = record.parts[part]
            local known = row ~= nil
            if not row then row = { condition = condition } record.parts[part] = row end
            if engine and finite(condition) and condition < 50 then
                record.engineLowAt = now
            end
            -- Tires are not shielded: the game has to be able to lower one for a hit on it to show.
            if not tire and finite(durability) and durability > 0 and durability ~= G.durability then
                row.durability = durability
                call(part, "setDurability", G.durability)
            end
            if authority() and finite(condition) then
                if engine then G.remember(car, condition, part) end
                local kept = finite(row.condition) and row.condition or condition
                local target = engine and 100 or math.max(condition, kept)
                -- The game decides what a shot hit: a tire or engine it lowered right after a shot
                -- at this car. The shot's HP damage decides how much that hit counts.
                local hit = known and (tire or engine) and condition < (engine and 100 or kept) and G.takeHit(car, part, now)
                if hit and tire then target = math.max(0, kept - hit * G.tireScale) end
                if hit and engine then engineHit = engineHit + hit * G.engineScale end
                if engine and condition < 50 then engineDropped = true end
                row.condition = target
                if condition < target or hit and tire and condition ~= target then
                    call(part, "setCondition", target)
                    call(car, "transmitPartCondition", part)
                    changed = true
                    if not engine then partsChanged = true end
                end
            end
        end
    end
    if engineHit > 0 then
        local _, left = H.apply(car, engineHit)
        if left and left.current <= 0 then G.release(car) return false end
    end
    if partsChanged then
        call(car, "updatePartStats")
        for part, row in pairs(record.parts) do
            if row.durability then call(part, "setDurability", G.durability) end
        end
    end
    if changed then call(car, "updateBulletStats") end
    local s = record.session
    if authority() and engineDropped and record.running and call(car, "isEngineRunning") == false
            and s and s.vehicle == car and s.phase == "driving" and not s.stopRequested and not s.braking and not s.exitRequested
            and s.resumeIntent ~= false and (call(car, "getRemainingFuelPercentage") or 0) > 0
            and (call(car, "getBatteryCharge") or 0) > 0.1 and call(car, "isEngineWorking") == true
            and tostring(call(car, "getEngineState")) == "ShuttingDown" then
        call(car, "engineDoRunning")
    end
    record.running = call(car, "isEngineRunning") == true
    return true
end

function G.observe(car, session)
    local H = ProjectALife.CarHullHealth
    local pool = H and H.read(car)
    if pool and pool.current <= 0 then
        G.release(car)
        if authority() and ProjectALife.CarHealth then ProjectALife.CarHealth.exhaust(car) end
        return
    end
    G.prepare(car, session)
end

function G.waitForEngine(s, now)
    local car = s and s.vehicle
    if not car then return false end
    G.observe(car, s)
    if call(car, "isEngineRunning") == true then s.hullEngineWait = nil return false end
    local H = ProjectALife.CarHullHealth
    local pool = H and H.read(car)
    if not isClient() or not pool or pool.current <= 0 or not H.eligible(car)
            or s.phase ~= "driving" or s.stopRequested or s.braking or s.exitRequested or s.resumeIntent == false
            or (call(car, "getRemainingFuelPercentage") or 0) <= 0 then return false end
    local record = G.records[car]
    if not s.hullEngineWait and record and record.engineLowAt and now - record.engineLowAt <= 500
            and tostring(call(car, "getEngineState")) == "ShuttingDown" then
        s.hullEngineWait = now + 1500
    end
    return s.hullEngineWait ~= nil and now < s.hullEngineWait
end

function G.tick()
    if type(getTimestampMs) ~= "function" or type(getCell) ~= "function" then return end
    local now = getTimestampMs()
    if now < G.nextAt then return end
    G.nextAt = now + G.scanMs
    local H = ProjectALife.CarHullHealth
    for car in pairs(G.records) do
        if H and H.eligible(car) then pcall(G.observe, car) else G.release(car) pcall(G.settle, car) end
    end
    local index, inspected = 0, 0
    local ok, cell = pcall(getCell)
    if ok and cell then Vehicles.each(cell, function(car)
        if index >= G.cursor and inspected < 64 then
            inspected = inspected + 1
            if not G.records[car] then pcall(G.observe, car) end
        end
        index = index + 1
    end) end
    G.cursor = G.cursor + inspected
    if G.cursor >= index then G.cursor = 0 end
end

function G.clear()
    for car in pairs(G.records) do G.release(car) end
    G.nextAt, G.cursor = 0, 0
end

if Events then
    for event, fn in pairs({ OnTick = G.tick, OnDisconnect = G.clear, OnMainMenuEnter = G.clear }) do
        if Events[event] then
            if ProjectALife.Handlers and type(ProjectALife.Handlers.add) == "function" then
                ProjectALife.Handlers.add(event, "ALifeCarHullGuard", fn)
            elseif type(Events[event].Add) == "function" then Events[event].Add(fn) end
        end
    end
end

return G
