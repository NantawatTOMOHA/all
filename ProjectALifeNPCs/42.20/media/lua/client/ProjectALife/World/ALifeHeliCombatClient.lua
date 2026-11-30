require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Combat/ALifeTracer"
require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliBody"
require "ProjectALife/World/ALifeHeliCombat"
require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Audio/ALifeWhiz"

ProjectALife = ProjectALife or {}

local Cl = {
    adapters = {},
    settings = {
        burstCap = 6,
        roundCap = 64,
        roundCapV2 = 160,
        lifeMs = 3000,
        streakV2 = 0.6,
        coreColor = { 1.0, 0.97, 0.80 },
        warm = { 1.0, 0.55, 0.20 },
        hot = { 1.0, 0.90, 0.40 },
        graceMs = 1200,
        whizSlots = 8,
        whizPerSecond = 4,
        whizHearTiles = 8,
        whizNearMin = 1.2,
        whizNearMax = 3.2,
        whizVolume = 0.9,
        whizFallback = "PALWorldRoundWhizz",
        speedTiles = 110,
        floorTiles = 2.45,
        minMs = 110,
        maxMs = 650,
        streak = 0.35,
        fadeShare = 0.25,
        alpha = 0.95,
        glowAlpha = 0.12,
        color = { 1.0, 0.82, 0.35 },
        glow = { 1.0, 0.6, 0.25 },
        doorTiles = 1.35,
        doorForward = 0.5,
        doorLift = 0.25,
        flashScale = 1.2,
        puffScale = 1.4,
        steamPuffs = 3,
        steamGapMs = 150,
        steamScale = 1.8,
        hissVolume = 1.0,
        lampRadius = 3,
        markScanMs = 1000,
        markScript = "Base.ALifeBlackHawk",
        tintScript = "Base.ALifeHeli",
        liveryCap = 32,
        dropScanMs = 1000,
        dropMemoryMs = 180000,
        dropNearTiles = 90,
        dropCap = 16,
    },
    drops = {},
    dropCount = 0,
    liveries = {},
    liveryCount = 0,
    dropScanAt = 0,
    bursts = {},
    rounds = {},
    head = 0,
    live = 0,
    whizStamps = {},
    whizHead = 0,
    markAt = 0,
    metrics = { cues = 0, bursts = 0, rounds = 0, flashes = 0, puffs = 0, lamps = 0, whiz = 0, whizCapped = 0, heats = 0, marked = 0, liveries = 0 },
}
ProjectALife.HeliCombatClient = Cl

function Cl.reset()
    Cl.bursts, Cl.rounds, Cl.head, Cl.live, Cl.whizStamps, Cl.whizHead, Cl.markAt = {}, {}, 0, 0, {}, 0, 0
    Cl.drops, Cl.dropCount, Cl.dropScanAt = {}, 0, 0
    Cl.liveries, Cl.liveryCount = {}, 0
    for key in pairs(Cl.metrics) do Cl.metrics[key] = 0 end
end

function Cl.nowMs()
    if type(Cl.adapters.now) == "function" then return Cl.adapters.now() end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Cl.unit()
    if type(Cl.adapters.unit) == "function" then return Cl.adapters.unit() end
    if type(ZombRand) == "function" then return ZombRand(10001) / 10000 end
    return 0.5
end

function Cl.player()
    if type(Cl.adapters.player) == "function" then return Cl.adapters.player() end
    if type(getPlayer) == "function" then return getPlayer() end
    return nil
end

function Cl.nameOf(player)
    if player == nil or type(player.getUsername) ~= "function" then return nil end
    local ok, name = pcall(player.getUsername, player)
    if ok and name ~= nil then return tostring(name) end
    return nil
end

function Cl.onCue(payload)
    if type(payload) ~= "table" then return false end
    if type(isServer) == "function" and isServer() then return false end
    if payload.what == "livery" then return Cl.liveryCue(payload) end
    if not ProjectALife.HeliCombat.fxOn() then return false end
    Cl.metrics.cues = Cl.metrics.cues + 1
    if payload.what == "heat" then return Cl.heat(payload) end
    if payload.what == "burst" then return Cl.burst(payload) end
    return false
end

function Cl.slot()
    local s = Cl.settings
    local oldest, oldestAt = 1, math.huge
    for index = 1, s.burstCap do
        local b = Cl.bursts[index]
        if b == nil then
            b = { whizAt = {} }
            Cl.bursts[index] = b
            return b
        end
        if not b.alive then return b end
        if b.start < oldestAt then oldest, oldestAt = index, b.start end
    end
    return Cl.bursts[oldest]
end

function Cl.burst(p)
    local s = Cl.settings
    local n, ms = tonumber(p.n) or 0, tonumber(p.ms) or 100
    if n <= 0 then return false end
    local b = Cl.slot()
    local now = Cl.nowMs()
    b.alive, b.id, b.gun, b.start, b.launched = true, tostring(p.id), tostring(p.gun), now, 0
    b.n, b.ms, b.spread = n, math.max(20, ms), tonumber(p.spread) or 2
    b.x, b.y, b.h, b.hd = tonumber(p.x) or 0, tonumber(p.y) or 0, tonumber(p.h) or 0, tonumber(p.hd) or 0
    b.tx, b.ty, b.tz, b.key = tonumber(p.tx) or b.x, tonumber(p.ty) or b.y, tonumber(p.tz) or 0, p.key
    local gun = ProjectALife.HeliCombat.data.guns[b.gun] or ProjectALife.HeliCombat.data.guns.uh1
    b.flashEvery, b.puffEvery, b.lampEvery = gun.flashEvery or 2, gun.puffEvery or 2, gun.lampEvery or 3
    local whiz = math.min(s.whizSlots, math.max(0, math.floor(tonumber(p.whiz) or 0)))
    if whiz > 0 and not Cl.hears(b) then whiz = 0 end
    b.whiz, b.whizDone = whiz, 0
    local span = n * b.ms
    for index = 1, whiz do b.whizAt[index] = now + Cl.unit() * span end
    Cl.metrics.bursts = Cl.metrics.bursts + 1
    return true
end

function Cl.hears(b)
    local player = Cl.player()
    if player == nil then return false end
    if b.key ~= nil and Cl.nameOf(player) == tostring(b.key) then return true end
    local px, py = tonumber(player:getX()), tonumber(player:getY())
    if px == nil then return false end
    return ProjectALife.HeliOrbit.dist(px, py, b.tx, b.ty) <= Cl.settings.whizHearTiles
end

function Cl.pose(b)
    local flight = ProjectALife.HeliOrbit.flights ~= nil and ProjectALife.HeliOrbit.flights[b.id] or nil
    if flight ~= nil and tonumber(flight.x) ~= nil and tonumber(flight.y) ~= nil then
        return flight.x, flight.y, tonumber(flight.heightM) or b.h, tonumber(flight.heading) or b.hd
    end
    return b.x, b.y, b.h, b.hd
end

function Cl.target(b)
    local player = Cl.player()
    if b.key ~= nil and player ~= nil and Cl.nameOf(player) == tostring(b.key) then
        local x, y = tonumber(player:getX()), tonumber(player:getY())
        if x ~= nil and y ~= nil then return x, y, tonumber(player:getZ()) or 0 end
    end
    return b.tx, b.ty, b.tz
end

function Cl.door(b, x, y, h, hd, tx, ty)
    local s = Cl.settings
    local nx, ny = -math.sin(hd), math.cos(hd)
    local sign = 1
    if (tx - x) * nx + (ty - y) * ny < 0 then sign = -1 end
    local ox = x + nx * sign * s.doorTiles + math.cos(hd) * s.doorForward
    local oy = y + ny * sign * s.doorTiles + math.sin(hd) * s.doorForward
    return ox, oy, h / ProjectALife.HeliBody.metresPerFloor + s.doorLift
end

function Cl.v2()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("heligun_tracers_v2") == true
end

function Cl.cap()
    return Cl.v2() and Cl.settings.roundCapV2 or Cl.settings.roundCap
end

function Cl.round(b, index, now, extra)
    local s = Cl.settings
    local x, y, h, hd = Cl.pose(b)
    local tx, ty, tz = Cl.target(b)
    local ex = tx + (Cl.unit() * 2 - 1) * b.spread
    local ey = ty + (Cl.unit() * 2 - 1) * b.spread
    local ox, oy, oz = Cl.door(b, x, y, h, hd, tx, ty)
    local flat = ProjectALife.HeliOrbit.dist(ox, oy, ex, ey)
    local rise = (oz - tz) * s.floorTiles
    local reach = math.sqrt(flat * flat + rise * rise)
    local dur = math.max(s.minMs, math.min(s.maxMs, reach / s.speedTiles * 1000))
    Cl.head = Cl.head % Cl.cap() + 1
    local r = Cl.rounds[Cl.head]
    if r == nil then
        r = {}
        Cl.rounds[Cl.head] = r
    end
    r.alive, r.born, r.dur = true, now, dur
    r.v, r.life = Cl.unit(), Cl.v2() and s.lifeMs or nil
    r.ox, r.oy, r.oz, r.ex, r.ey, r.ez = ox, oy, oz, ex, ey, tz
    Cl.live = Cl.live + 1
    Cl.metrics.rounds = Cl.metrics.rounds + 1
    if extra ~= true then Cl.effects(b, index, r, now) end
    return r
end

function Cl.effects(b, index, r, now)
    local Tracer = ProjectALife.Tracer
    if Tracer == nil then return end
    local s = Cl.settings
    if Tracer.inThreeD(now) and Tracer.projector == nil then
        if index % b.lampEvery == 1 or b.lampEvery <= 1 then
            if pcall(Tracer.light, r.ex, r.ey, r.ez, 0, s.lampRadius, 0) then Cl.metrics.lamps = Cl.metrics.lamps + 1 end
        end
        return
    end
    if not Tracer.flashConfigured then Tracer.syncFromSandbox() end
    if Tracer.flashEnabled and (index % b.flashEvery == 1 or b.flashEvery <= 1) then
        local bearing = Tracer.bearingTo(r.ox, r.oy, r.ex, r.ey)
        if bearing ~= nil and pcall(Tracer.flash, r.ox, r.oy, r.oz - Tracer.settings.height, bearing, s.flashScale, 0.3) then
            Cl.metrics.flashes = Cl.metrics.flashes + 1
        end
    end
    if index % b.puffEvery == 1 or b.puffEvery <= 1 then
        local angle = Cl.unit() * 6.2832
        if pcall(Tracer.puff, r.ex, r.ey, r.ez, math.cos(angle), math.sin(angle), s.puffScale, Tracer.dayLight(), now + r.dur) then
            Cl.metrics.puffs = Cl.metrics.puffs + 1
        end
    end
end

function Cl.whizAllowed(now)
    local s = Cl.settings
    local live = 0
    for index = 1, s.whizPerSecond do
        local at = Cl.whizStamps[index]
        if at ~= nil and now >= at and now - at < 1000 then live = live + 1 end
    end
    if live >= s.whizPerSecond then return false end
    Cl.whizHead = Cl.whizHead % s.whizPerSecond + 1
    Cl.whizStamps[Cl.whizHead] = now
    return true
end

function Cl.whizName()
    local whiz = ProjectALife.Whiz
    if whiz ~= nil and type(whiz.manifest) == "function" then
        local files = whiz.manifest()
        if files ~= nil and files.whiz ~= nil and #files.whiz > 0 then
            local name = whiz.pick("whiz")
            if name ~= nil then return name end
        end
    end
    return Cl.settings.whizFallback
end

function Cl.play(name, x, y, z, volume)
    if type(Cl.adapters.play) == "function" then return Cl.adapters.play(name, x, y, z, volume) end
    if type(getWorld) ~= "function" then return false end
    return pcall(function()
        local emitter = getWorld():getFreeEmitter(x, y, z)
        ProjectALife.SoundVolume.playEmitter(ProjectALife.SoundVolume.categoryOf(name, nil, "combat"), emitter, name,
            (volume ~= nil and volume ~= 1) and volume or nil)
    end) == true
end

function Cl.whiz(b, now)
    local s = Cl.settings
    local player = Cl.player()
    if player == nil then return false end
    local whiz = ProjectALife.Whiz
    if whiz ~= nil and type(whiz.on) == "function" and whiz.on("zt_whiz_outdoor") and whiz.indoors(player) then return false end
    if not Cl.whizAllowed(now) then
        Cl.metrics.whizCapped = Cl.metrics.whizCapped + 1
        return false
    end
    local angle = Cl.unit() * 6.2832
    local gap = s.whizNearMin + (s.whizNearMax - s.whizNearMin) * Cl.unit()
    local px, py, pz = tonumber(player:getX()) or 0, tonumber(player:getY()) or 0, tonumber(player:getZ()) or 0
    if Cl.play(Cl.whizName(), px + math.cos(angle) * gap, py + math.sin(angle) * gap, pz, s.whizVolume) then
        Cl.metrics.whiz = Cl.metrics.whiz + 1
        if whiz ~= nil and type(whiz.noteExternal) == "function" then whiz.noteExternal(now) end
        return true
    end
    return false
end

function Cl.step(b, now)
    local due = math.min(b.n, math.floor((now - b.start) / b.ms) + 1)
    while b.launched < due do
        b.launched = b.launched + 1
        Cl.round(b, b.launched, now)
        if b.gun == "gatling" and Cl.v2() then Cl.round(b, b.launched, now, true) end
    end
    for index = 1, b.whiz do
        local at = b.whizAt[index]
        if at ~= nil and now >= at then
            b.whizAt[index] = nil
            b.whizDone = b.whizDone + 1
            Cl.whiz(b, now)
        end
    end
    if b.launched >= b.n and b.whizDone >= b.whiz then b.alive, b.endedAt = false, now end
end

function Cl.heat(p)
    local s = Cl.settings
    local now = Cl.nowMs()
    Cl.metrics.heats = Cl.metrics.heats + 1
    for index = 1, s.burstCap do
        local b = Cl.bursts[index]
        if b ~= nil and b.alive and b.id == tostring(p.id) then b.n = b.launched end
    end
    local x, y, h, hd = tonumber(p.x) or 0, tonumber(p.y) or 0, tonumber(p.h) or 0, tonumber(p.hd) or 0
    local flight = ProjectALife.HeliOrbit.flights ~= nil and ProjectALife.HeliOrbit.flights[tostring(p.id)] or nil
    if flight ~= nil and tonumber(flight.x) ~= nil then x, y, h, hd = flight.x, flight.y, tonumber(flight.heightM) or h, tonumber(flight.heading) or hd end
    local z = h / ProjectALife.HeliBody.metresPerFloor
    Cl.play(ProjectALife.HeliCombat.data.hissCue, x, y, z, s.hissVolume)
    local Tracer = ProjectALife.Tracer
    if Tracer ~= nil then
        local side = p.side == "left" and -1 or 1
        local nx, ny = -math.sin(hd) * side * s.doorTiles, math.cos(hd) * side * s.doorTiles
        for index = 1, s.steamPuffs do
            pcall(Tracer.puff, x + nx, y + ny, z, nx * 0.3, ny * 0.3, s.steamScale, 1, now + (index - 1) * s.steamGapMs)
        end
    end
    Cl.note("Door gun overheated")
    return true
end

function Cl.note(text)
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.diagnostics) ~= "function" or prefs.diagnostics() ~= true then return false end
    local player = Cl.player()
    if player == nil then return false end
    if type(HaloTextHelper) == "table" and type(HaloTextHelper.addText) == "function" then
        return pcall(HaloTextHelper.addText, player, text)
    end
    return false
end

function Cl.liveryCue(p)
    local C = ProjectALife.HeliCombat
    if not C.on() or not C.row("livery") or p.vid == nil or p.name == nil then return false end
    local key = tostring(p.vid)
    if Cl.liveries[key] == nil then
        Cl.liveryCount = Cl.liveryCount + 1
        if Cl.liveryCount > Cl.settings.liveryCap then Cl.liveries, Cl.liveryCount = {}, 1 end
    end
    Cl.liveries[key] = { model = tostring(p.model), name = tostring(p.name) }
    Cl.markAt = 0
    return true
end

function Cl.wantedLivery(car, model)
    local key = type(car.getId) == "function" and tostring(car:getId()) or nil
    local row = key ~= nil and Cl.liveries[key] or nil
    if row ~= nil and row.model == model then return row.name end
    local data = type(car.getModData) == "function" and car:getModData() or nil
    if type(data) == "table" and type(data.ProjectALifeHeliLivery) == "string" then return data.ProjectALifeHeliLivery end
    return nil
end

function Cl.sameColor(car, value)
    if type(car.getColorHue) ~= "function" or type(car.getColorSaturation) ~= "function" or type(car.getColorValue) ~= "function" then return false end
    return math.abs((tonumber(car:getColorHue()) or -1) - value.h) < 0.01 and math.abs((tonumber(car:getColorSaturation()) or -1) - value.s) < 0.01
        and math.abs((tonumber(car:getColorValue()) or -1) - value.v) < 0.01
end

function Cl.applyLivery(car, model)
    local C = ProjectALife.HeliCombat
    local value = C.liveryValue(model, Cl.wantedLivery(car, model))
    if value == nil then return false end
    if model == "blackhawk" then
        if type(car.getSkinIndex) ~= "function" or type(car.setSkinIndex) ~= "function" or car:getSkinIndex() == value then return false end
        car:setSkinIndex(value)
        if type(car.updateSkin) == "function" then car:updateSkin() end
    elseif type(value) == "table" and type(car.setColorHSV) == "function" then
        if Cl.sameColor(car, value) then return false end
        car:setColorHSV(value.h, value.s, value.v)
    else
        return false
    end
    Cl.metrics.liveries = Cl.metrics.liveries + 1
    return true
end

function Cl.markOne(car)
    if car == nil or type(car.getScript) ~= "function" then return end
    local script = car:getScript()
    if script == nil or type(script.getFullName) ~= "function" then return end
    local full = script:getFullName()
    if full == Cl.settings.tintScript then
        pcall(Cl.applyLivery, car, "uh1")
        return
    end
    if full ~= Cl.settings.markScript then return end
    pcall(Cl.applyLivery, car, "blackhawk")
    local C = ProjectALife.HeliCombat
    local part = type(car.getPartById) == "function" and car:getPartById(C.data.markingsPart) or nil
    if part ~= nil and type(part.setModelVisible) == "function" then
        part:setModelVisible(C.data.markingsModel, C.markingsShown(car))
        Cl.metrics.marked = Cl.metrics.marked + 1
    end
end

function Cl.marks(now)
    if now >= Cl.markAt and now - Cl.markAt < Cl.settings.markScanMs then return end
    Cl.markAt = now
    if type(getCell) ~= "function" or getCell() == nil then return end
    ProjectALife.VehicleList.each(getCell(), Cl.markOne)
end

function Cl.noteDrops(now)
    local s = Cl.settings
    if now >= Cl.dropScanAt and now - Cl.dropScanAt < s.dropScanMs then return end
    Cl.dropScanAt = now
    local flights = ProjectALife.HeliOrbit.flights
    if type(flights) ~= "table" then return end
    for id, flight in pairs(flights) do
        if type(flight) == "table" and flight.kind == "drop" and flight.vehicleId ~= nil and tonumber(flight.x) ~= nil then
            local seen = Cl.drops[id]
            if seen == nil then
                Cl.dropCount = Cl.dropCount + 1
                if Cl.dropCount > s.dropCap then Cl.drops, Cl.dropCount = {}, 1 end
                seen = {}
                Cl.drops[id] = seen
            end
            seen.x, seen.y, seen.at = flight.x, flight.y, now
        end
    end
end

function Cl.realDropNear(x, y)
    local s = Cl.settings
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil or not ProjectALife.HeliCombat.row("insertion") then return false end
    local now = Cl.nowMs()
    Cl.noteDrops(now)
    for _, seen in pairs(Cl.drops) do
        if now - seen.at <= s.dropMemoryMs and ProjectALife.HeliOrbit.dist(seen.x, seen.y, x, y) <= s.dropNearTiles then return true end
    end
    return false
end

function Cl.tick()
    if type(isServer) == "function" and isServer() then return end
    local now = Cl.nowMs()
    if ProjectALife.HeliCombat.row("livery") then Cl.marks(now) end
    if ProjectALife.HeliCombat.row("insertion") then Cl.noteDrops(now) end
    for index = 1, Cl.settings.burstCap do
        local b = Cl.bursts[index]
        if b ~= nil and b.alive then Cl.step(b, now) end
    end
end

function Cl.firing(id, now, grace)
    id = tostring(id)
    grace = tonumber(grace) or Cl.settings.graceMs
    for index = 1, Cl.settings.burstCap do
        local b = Cl.bursts[index]
        if b ~= nil and b.id == id then
            if b.alive then return true end
            if b.endedAt ~= nil and now - b.endedAt <= grace then return true end
        end
    end
    return false
end

function Cl.mix(a, b, t)
    return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
end

function Cl.drawTracer2(renderer, tile, zoom, now, r, day)
    local s = Cl.settings
    local Tracer = ProjectALife.Tracer
    local age = now - r.born
    local life = r.life or s.lifeMs
    if age >= life then
        r.alive = false
        return false
    end
    local head, tail, fade
    if age <= r.dur then
        head = age / r.dur
        tail = math.max(0, head - s.streakV2)
        fade = 1
    else
        local k = (age - r.dur) / math.max(1, life - r.dur)
        head = 1
        tail = (1 - s.streakV2) + s.streakV2 * k * k
        fade = (1 - k) ^ 1.3
    end
    local function at(t)
        return Tracer.screenPoint(r.ox + (r.ex - r.ox) * t, r.oy + (r.ey - r.oy) * t, r.oz + (r.ez - r.oz) * t, zoom)
    end
    local hx, hy = at(head)
    local sx, sy = at(tail)
    if not (Tracer.onScreen(hx, hy) or Tracer.onScreen(sx, sy)) then return true end
    local mr, mg, mb = Cl.mix(s.warm, s.hot, r.v or 0.5)
    local width = (r.v or 0.5) > 0.5 and 2 or 1
    local alpha = s.alpha * fade
    if day > 0.4 then renderer:renderline(tile, sx + 1, sy + 1, hx + 1, hy + 1, 0, 0, 0, 0.28 * day * fade) end
    renderer:renderline(tile, sx - width, sy, hx - width, hy, mr, mg, mb, alpha * 0.10)
    renderer:renderline(tile, sx + width + 1, sy, hx + width + 1, hy, mr, mg, mb, alpha * 0.10)
    renderer:renderline(tile, sx + 1, sy, hx + 1, hy, mr, mg, mb, alpha * 0.45)
    renderer:renderline(tile, sx, sy + 1, hx, hy + 1, mr, mg, mb, alpha * 0.45)
    renderer:renderline(tile, sx, sy, hx, hy, mr, mg, mb, alpha)
    local cx, cy = at(math.max(tail, head - s.streakV2 * 0.4))
    local c = s.coreColor
    renderer:renderline(tile, cx, cy, hx, hy, c[1], c[2], c[3], alpha)
    if age <= r.dur then renderer:renderline(tile, hx - 1, hy - 1, hx + 1, hy + 1, 1, 1, 1, 1) end
    return true
end

function Cl.draw(renderer, tile, zoom, now)
    local s = Cl.settings
    if Cl.v2() then
        local Tracer = ProjectALife.Tracer
        local day = type(Tracer.dayLight) == "function" and tonumber(Tracer.dayLight()) or 0
        local live2 = 0
        for slot = 1, s.roundCapV2 do
            local r = Cl.rounds[slot]
            if r ~= nil and r.alive and Cl.drawTracer2(renderer, tile, zoom, now, r, day) then live2 = live2 + 1 end
        end
        Cl.live = live2
        return
    end
    local Tracer = ProjectALife.Tracer
    local c, g = s.color, s.glow
    local live = 0
    for slot = 1, s.roundCap do
        local r = Cl.rounds[slot]
        if r ~= nil and r.alive then
            local t = (now - r.born) / r.dur
            if t >= 1 + s.fadeShare then
                r.alive = false
            else
                live = live + 1
                local head = math.min(1, t)
                local tail = math.max(0, t - s.streak)
                local hx, hy = Tracer.screenPoint(r.ox + (r.ex - r.ox) * head, r.oy + (r.ey - r.oy) * head, r.oz + (r.ez - r.oz) * head, zoom)
                local sx, sy = Tracer.screenPoint(r.ox + (r.ex - r.ox) * tail, r.oy + (r.ey - r.oy) * tail, r.oz + (r.ez - r.oz) * tail, zoom)
                if Tracer.onScreen(hx, hy) or Tracer.onScreen(sx, sy) then
                    local alpha = s.alpha
                    if t > 1 then alpha = alpha * (1 - (t - 1) / s.fadeShare) end
                    renderer:renderline(tile, sx, sy, hx, hy, c[1], c[2], c[3], alpha)
                    renderer:renderline(tile, sx + 1, sy, hx + 1, hy, c[1], c[2], c[3], alpha * 0.6)
                    renderer:renderline(tile, sx, sy + 1, hx, hy + 1, c[1], c[2], c[3], alpha * 0.6)
                    local ox, oy = Tracer.screenPoint(r.ox, r.oy, r.oz, zoom)
                    renderer:renderline(tile, ox, oy, hx, hy, g[1], g[2], g[3], alpha * s.glowAlpha)
                end
            end
        end
    end
    Cl.live = live
end

function Cl.render()
    if Cl.live <= 0 then return end
    local Tracer = ProjectALife.Tracer
    if Tracer == nil or Tracer.suppress2D == true then return end
    if type(isServer) == "function" and isServer() then return end
    if type(isIngameState) == "function" and not isIngameState() then return end
    local now = Cl.nowMs()
    if Tracer.projector == nil and Tracer.inThreeD(now) then
        Cl.live = 0
        for slot = 1, Cl.settings.roundCapV2 do
            local r = Cl.rounds[slot]
            if r ~= nil then r.alive = false end
        end
        return
    end
    local tile = Tracer.whiteTile()
    if tile == nil then return end
    local index = Tracer.viewIndex()
    local zoom = getCore():getZoom(index)
    Tracer.frameView(index, zoom)
    Cl.draw(getRenderer(), tile, zoom, now)
    Tracer.originX, Tracer.originY = 0, 0
end

function Cl.safeRender()
    pcall(Cl.render)
end

function Cl.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or command ~= "alifeHeliCombat" then return end
    Cl.onCue(args)
end

if type(Events) == "table" then
    if Events.OnPreUIDraw ~= nil then
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnPreUIDraw", "ALifeHeliCombatClient", Cl.safeRender, { safe = true }) else Events.OnPreUIDraw.Add(Cl.safeRender) end
    end
    if Events.OnTick ~= nil then
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliCombatClient", Cl.tick) else Events.OnTick.Add(Cl.tick) end
    end
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Cl.onServerCommand) end
end

return Cl
