require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliSpot"
require "ProjectALife/Shells/ALifeNightKit"

ProjectALife = ProjectALife or {}

local Orbit = ProjectALife.HeliOrbit
local Spot = ProjectALife.HeliSpot

local Client = {
    spots = {},
    settings = {
        updateMs = 100,
        relocateMs = 150,
        replaceMs = 500,
        lightLife = 45,
        lampRange = 70,
        viewRange = 260,
        outerStep = 2.5,
        shimmer = 0.06,
        haloAlpha = 0.5,
        haloLayers = 6,
        haloTiles = 2.2,
        coneAlpha = 0.05,
        metresPerFloor = 2.44949,
    },
    metrics = { updates = 0, placed = 0, released = 0, roofed = 0, culled = 0, drawn = 0, faults = 0 },
    nextAtMs = 0,
}
ProjectALife.HeliSpotClient = Client

function Client.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Client.localPlayers()
    local out = {}
    local count = type(getNumActivePlayers) == "function" and getNumActivePlayers() or 1
    for index = 0, math.max(1, tonumber(count) or 1) - 1 do
        local subject = getSpecificPlayer(index)
        if subject ~= nil then out[#out + 1] = subject end
    end
    return out
end

function Client.nearest(x, y)
    local best
    for _, subject in ipairs(Client.localPlayers()) do
        local dx, dy = subject:getX() - x, subject:getY() - y
        local d = math.sqrt(dx * dx + dy * dy)
        if best == nil or d < best then best = d end
    end
    return best
end

function Client.release(light)
    if light == nil then return end
    local kit = ProjectALife.NightKit
    if kit ~= nil and type(kit.releaseLight) == "function" then kit.releaseLight(light) end
    Client.metrics.released = Client.metrics.released + 1
end

function Client.dropLights(state)
    if state.core ~= nil then Client.release(state.core) end
    if state.outer ~= nil then Client.release(state.outer) end
    state.core, state.outer = nil, nil
end

function Client.drop(id)
    local state = Client.spots[id]
    if state == nil then return false end
    Client.dropLights(state)
    Client.spots[id] = nil
    return true
end

function Client.stop()
    for id in pairs(Client.spots) do Client.drop(id) end
    Client.nextAtMs = 0
end

function Client.eligible(flight)
    if not Spot.on("helispot_light") or not Spot.live(flight) then return false end
    if flight.sx == nil then return false end
    return Spot.profile(flight.model) ~= nil
end

function Client.localTarget(flight)
    if flight.targetKey == nil or not Spot.on("helispot_tracking") then return nil end
    for _, subject in ipairs(Client.localPlayers()) do
        if tostring(subject:getUsername()) == tostring(flight.targetKey) and not subject:isDead() then return subject end
    end
    return nil
end

function Client.stateFor(flight, now)
    local state = Client.spots[flight.id]
    if state == nil then
        state = { id = flight.id, ax = flight.sx, ay = flight.sy, at = now, coreAt = 0, outerAt = 0, level = 1 }
        Client.spots[flight.id] = state
    end
    return state
end

function Client.roofed(tx, ty, tz)
    local square = getCell():getGridSquare(tx, ty, tz)
    return square == nil or not square:isOutside()
end

function Client.addLight(state, which, x, y, z, color, scale, radius)
    local light = IsoLightSource.new(x, y, z, color[1] * scale, color[2] * scale, color[3] * scale, radius, Client.settings.lightLife)
    local kit = ProjectALife.NightKit
    if kit ~= nil and type(kit.queueLight) == "function" then kit.queueLight(getCell(), light) else getCell():addLamppost(light) end
    state[which] = light
    Client.metrics.placed = Client.metrics.placed + 1
end

function Client.place(state, flight, profile, dark, now)
    local s = Client.settings
    local tx, ty = math.floor(state.ax), math.floor(state.ay)
    local tz = state.az or 0
    local roofed = true
    local read, value = pcall(Client.roofed, tx, ty, tz)
    if read then roofed = value end
    state.roofed = roofed
    if roofed then
        if state.core ~= nil or state.outer ~= nil then Client.dropLights(state) end
        Client.metrics.roofed = Client.metrics.roofed + 1
        return
    end
    local scale = (0.35 + 0.65 * dark) * (state.flick or 1)
    local moved = state.lx ~= tx or state.ly ~= ty
    local due = state.core == nil or (moved and now - state.coreAt >= s.relocateMs) or now - state.coreAt >= s.replaceMs
    if due then
        if state.core ~= nil then Client.release(state.core) end
        pcall(Client.addLight, state, "core", tx, ty, tz, profile.color, math.min(1, profile.coreLevel * scale), profile.coreRadius)
        state.coreAt, state.lx, state.ly = now, tx, ty
    end
    local ox, oy = state.ox or -1e9, state.oy or -1e9
    local far = (tx - ox) * (tx - ox) + (ty - oy) * (ty - oy) >= s.outerStep * s.outerStep
    if state.outer == nil or (far and now - state.outerAt >= s.relocateMs * 2) or now - state.outerAt >= s.replaceMs then
        if state.outer ~= nil then Client.release(state.outer) end
        pcall(Client.addLight, state, "outer", tx, ty, tz, profile.color, math.min(1, profile.outerLevel * scale), profile.outerRadius)
        state.outerAt, state.ox, state.oy = now, tx, ty
    end
end

function Client.update(flight, now, dark)
    local s = Client.settings
    local profile = Spot.profile(flight.model)
    local state = Client.stateFor(flight, now)
    local dt = Spot.clamp((now - state.at) / 1000, 0, 0.5)
    state.at = now
    local tx, ty, tz = flight.sx, flight.sy, 0
    local own = Client.localTarget(flight)
    if own ~= nil then
        tx, ty, tz = own:getX(), own:getY(), math.floor(own:getZ())
    end
    state.ax, state.ay = Spot.follow(state.ax, state.ay, tx, ty, dt, Spot.settings.tauS, Spot.settings.speedTiles)
    state.az = tz
    local turb = Spot.clamp(math.abs(tonumber(flight.yawRate) or 0) + math.abs(tonumber(flight.tilt) or 0) * 2
        + (flight.damage or 0) * 0.3, 0.15, 1)
    local t = now / 1000
    state.flick = 1 + s.shimmer * turb * (math.sin(t * 23) * 0.5 + math.sin(t * 37 + 1.3) * 0.5)
    state.turb = turb
    state.dark = dark
    local near = Client.nearest(state.ax, state.ay)
    if near == nil or near > s.lampRange then
        if state.core ~= nil or state.outer ~= nil then Client.dropLights(state) end
        state.roofed = true
        Client.metrics.culled = Client.metrics.culled + 1
        return
    end
    local search = ProjectALife.HeliLight
    if search ~= nil and search.state ~= nil then
        if state.core ~= nil or state.outer ~= nil then Client.dropLights(state) end
        state.roofed = true
        return
    end
    Client.place(state, flight, profile, dark, now)
end

function Client.tick()
    local now = Client.nowMs()
    if now < Client.nextAtMs then return end
    Client.nextAtMs = now + Client.settings.updateMs
    local dark = 0
    local seen = nil
    for id, flight in pairs(Orbit.flights) do
        if flight.spot == true and Client.eligible(flight) then
            dark = dark > 0 and dark or Spot.darkness()
            if dark > 0.05 then
                seen = seen or {}
                seen[id] = true
                Client.update(flight, now, dark)
                Client.metrics.updates = Client.metrics.updates + 1
            end
        end
    end
    for id in pairs(Client.spots) do
        if seen == nil or seen[id] ~= true then Client.drop(id) end
    end
end

function Client.diamond(renderer, tex, u, v, cx, cy, half, r, g, b, a)
    local Tracer = ProjectALife.Tracer
    Tracer.poly(renderer, tex, cx - half, cy, cx, cy - half, cx + half, cy, cx, cy + half, r, g, b, a, u, v, u, v)
    Tracer.poly(renderer, tex, cx - half * 0.72, cy - half * 0.72, cx + half * 0.72, cy - half * 0.72,
        cx + half * 0.72, cy + half * 0.72, cx - half * 0.72, cy + half * 0.72, r, g, b, a, u, v, u, v)
end

function Client.draw(tracer, state, flight, profile, tex, u, v)
    local s = Client.settings
    local zoom = tracer.viewZoom()
    local renderer = getRenderer()
    local heading = tonumber(flight.heading) or 0
    local hx = flight.x + math.cos(heading) * profile.belly
    local hy = flight.y + math.sin(heading) * profile.belly
    local hz = (tonumber(flight.heightM) or 30) / s.metresPerFloor
    local sx, sy = tracer.screenPoint(hx, hy, hz, zoom)
    local ux, uy = tracer.screenPoint(hx + 1, hy, hz, zoom)
    local unit = math.sqrt((ux - sx) * (ux - sx) + (uy - sy) * (uy - sy))
    local viewer = Client.nearest(flight.x, flight.y) or 0
    local reach = Spot.clamp(1 - (viewer - 40) / (s.viewRange - 40), 0, 1)
    local alpha = s.haloAlpha * state.dark * reach * (state.flick or 1)
    local c = profile.color
    if alpha <= 0.01 then return end
    local layers = s.haloLayers
    for index = 1, layers do
        local share = index / layers
        local half = unit * s.haloTiles * profile.glow * (1.05 - share * 0.9) * (1 + 0.03 * math.sin((state.at or 0) / 400 + index))
        Client.diamond(renderer, tex, u, v, sx, sy, half, c[1], c[2], c[3], alpha * share * 0.28)
    end
    if Spot.on("helispot_halo") and state.roofed == false then
        local gx, gy = tracer.screenPoint(state.ax, state.ay, state.az or 0, zoom)
        local reachTiles = profile.coreRadius
        local dx, dy = state.ax - hx, state.ay - hy
        local length = math.sqrt(dx * dx + dy * dy)
        if length < 0.5 then dx, dy, length = 1, 0, 1 end
        local px, py = -dy / length, dx / length
        for index = 1, 3 do
            local width = reachTiles * (1.15 - index * 0.3)
            local lx, ly = tracer.screenPoint(state.ax + px * width, state.ay + py * width, state.az or 0, zoom)
            local rx, ry = tracer.screenPoint(state.ax - px * width, state.ay - py * width, state.az or 0, zoom)
            tracer.poly(renderer, tex, sx, sy, lx, ly, rx, ry, sx, sy, c[1], c[2], c[3],
                s.coneAlpha * state.dark * reach * (0.6 + index * 0.4), u, v, u, v)
        end
        local halfG = unit * profile.coreRadius * 0.5
        Client.diamond(renderer, tex, u, v, gx, gy, halfG, c[1], c[2], c[3], 0.06 * state.dark * reach)
    end
    Client.metrics.drawn = Client.metrics.drawn + 1
end

function Client.render()
    if not Spot.on("helispot_halo") then return end
    local any = false
    for _ in pairs(Client.spots) do any = true break end
    if not any then return end
    local tracer = ProjectALife.Tracer
    if tracer == nil then return end
    local tex = tracer.whiteTile()
    if tex == nil then return end
    local u = tex:getXStart() + (tex:getXEnd() - tex:getXStart()) * 0.5
    local v = tex:getYStart() + (tex:getYEnd() - tex:getYStart()) * 0.5
    for id, state in pairs(Client.spots) do
        local flight = Orbit.flights[id]
        if flight ~= nil and state.dark ~= nil then
            local ok = pcall(Client.draw, tracer, state, flight, Spot.profile(flight.model), tex, u, v)
            if not ok then Client.metrics.faults = Client.metrics.faults + 1 end
        end
    end
end

if type(Events) == "table" then
    if Events.OnTick ~= nil then
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliSpotClient", Client.tick) else Events.OnTick.Add(Client.tick) end
    end
    if Events.OnPreUIDraw ~= nil then
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnPreUIDraw", "ALifeHeliSpotClient", Client.render) else Events.OnPreUIDraw.Add(Client.render) end
    end
    if Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(Client.stop) end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(Client.stop)) end
    if Events.OnDisconnect ~= nil then Events.OnDisconnect.Add(Client.stop) end
end

return Client
