require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeTracer"
require "ProjectALife/World/ALifeHeliOrbit"

ProjectALife = ProjectALife or {}

local Mark = {
    adapters = {},
    data = {
        nearTiles = 38,
        farTiles = 220,
        fadeFromTiles = 70,
        minAlpha = 0.55,
        strobeMs = 1400,
        strobeOnMs = 170,
        bodyPx = 3,
        glintPx = 7,
        edgeInset = 30,
        edgePx = 11,
        floorM = 2.44949,
        body = { 0.12, 0.13, 0.12 },
        glint = { 0.85, 0.87, 0.85 },
        strobe = { 1.0, 0.18, 0.12 },
        light = { 1.0, 1.0, 0.92 },
        nightBodyAlpha = 0.25,
        dayAbove = 0.35,
    },
    metrics = { frames = 0, dots = 0, arrows = 0 },
}
ProjectALife.HeliFarMark = Mark

function Mark.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helifix4_farmark") == true
end

function Mark.nearOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("heli_iso_visible") == true
end

function Mark.standIn()
    local lab = ProjectALife.Experiments
    local prefs = ProjectALife.MenuPrefs
    local diag = prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
    if lab ~= nil and lab.enabled("helivis2_clean") == true then
        return lab.enabled("helivis2_debug_standin") == true and diag
    end
    if lab == nil or lab.enabled("helivisual_no_standin") ~= true then return true end
    return diag
end

function Mark.realBody(flight)
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("helivis2_clean") ~= true then return false end
    local ride = ProjectALife.HeliRideClient
    return ride ~= nil and type(ride.loaded) == "function" and ride.loaded(flight.vehicleId) == true
end

function Mark.isoView()
    if type(isServer) == "function" and isServer() then return false end
    local Tracer = ProjectALife.Tracer
    if Tracer == nil or Tracer.projector ~= nil or type(Tracer.inThreeD) ~= "function" then return false end
    return Tracer.inThreeD(Mark.nowMs()) ~= true
end

function Mark.overhead(heightFloors, playerZ)
    return (tonumber(heightFloors) or 0) - (tonumber(playerZ) or 0) >= 0.75
end

function Mark.crewShown(car)
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("heli_crew_with_model") ~= true then return false end
    if car == nil or type(car.getId) ~= "function" then return false end
    local ok, id = pcall(car.getId, car)
    if not ok or id == nil then return false end
    if Mark.realBody({ vehicleId = id }) then return true end
    return Mark.presented({ vehicleId = id })
end

function Mark.hidesCrew(car)
    if not Mark.nearOn() or car == nil or type(car.getZ) ~= "function" then return false end
    if not Mark.isoView() then return false end
    local player = ProjectALife.Tracer.viewPlayer()
    if player == nil then return false end
    local ok, carZ = pcall(car.getZ, car)
    if not ok then return false end
    if Mark.overhead(carZ, player:getZ()) then return not Mark.crewShown(car) end
    local ride = ProjectALife.HeliRideClient
    return ride ~= nil and ride.hidesRiders(car, player) == true
end

function Mark.presented(flight)
    local ride = ProjectALife.HeliRideClient
    return ride ~= nil and ride.presented(flight.vehicleId) == true
end

function Mark.nowMs()
    if type(Mark.adapters.now) == "function" then return Mark.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Mark.alphaAt(distance)
    local d = Mark.data
    if distance <= d.fadeFromTiles then return 1 end
    if distance >= d.farTiles then return d.minAlpha end
    return 1 - (1 - d.minAlpha) * (distance - d.fadeFromTiles) / (d.farTiles - d.fadeFromTiles)
end

function Mark.shows(flight)
    if type(flight) ~= "table" then return false end
    local phase = flight.phase
    if phase == "done" or phase == "crashing" or phase == "crashed" then return false end
    if flight.damage == 3 then return false end
    return tonumber(flight.x) ~= nil and tonumber(flight.y) ~= nil
end

function Mark.strobeOn(now)
    local d = Mark.data
    return now % d.strobeMs < d.strobeOnMs
end

function Mark.edge(sx, sy, cx, cy, width, height)
    local inset = Mark.data.edgeInset
    local dx, dy = sx - cx, sy - cy
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return nil end
    local halfW, halfH = width / 2 - inset, height / 2 - inset
    local scale = math.min(halfW / math.max(math.abs(dx), 0.001), halfH / math.max(math.abs(dy), 0.001))
    local mx, my = width / 2 + dx * scale, height / 2 + dy * scale
    return mx, my, dx / length, dy / length
end

function Mark.inside(sx, sy, width, height)
    return sx >= 0 and sy >= 0 and sx <= width and sy <= height
end

function Mark.drawDot(renderer, tile, x, y, alpha, now, night)
    local d = Mark.data
    local half = d.bodyPx / 2
    local body, glint, strobe, light = d.body, d.glint, d.strobe, d.light
    local bodyAlpha = night and d.nightBodyAlpha * alpha or alpha
    renderer:renderPoly(tile, x - half, y - half, x + half, y - half, x + half, y + half, x - half, y + half,
        body[1], body[2], body[3], bodyAlpha)
    renderer:renderline(tile, x - d.glintPx, y - half - 1, x + d.glintPx, y - half - 1, glint[1], glint[2], glint[3], 0.55 * alpha)
    if Mark.strobeOn(now) then
        renderer:renderPoly(tile, x - 2, y + half, x + 2, y + half, x + 2, y + half + 4, x - 2, y + half + 4,
            strobe[1], strobe[2], strobe[3], alpha)
        renderer:renderPoly(tile, x - 1, y - half - 4, x + 1, y - half - 4, x + 1, y - half - 2, x - 1, y - half - 2,
            light[1], light[2], light[3], 0.9 * alpha)
    end
end

function Mark.drawArrow(renderer, tile, x, y, ux, uy, alpha, now)
    local d = Mark.data
    local size = d.edgePx
    local nx, ny = -uy, ux
    local strobe = d.strobe
    local tipX, tipY = x + ux * size, y + uy * size
    local baseX, baseY = x - ux * size * 0.4, y - uy * size * 0.4
    local lit = Mark.strobeOn(now) and 1 or 0.6
    renderer:renderPoly(tile, tipX, tipY, baseX + nx * size * 0.7, baseY + ny * size * 0.7,
        x - ux * size * 0.1, y - uy * size * 0.1, baseX - nx * size * 0.7, baseY - ny * size * 0.7,
        strobe[1], strobe[2], strobe[3], alpha * lit)
end

function Mark.outdoors(player)
    if type(player.isOutside) ~= "function" then return true end
    local ok, outside = pcall(player.isOutside, player)
    return not ok or outside ~= false
end

function Mark.dark()
    local strength = 1
    pcall(function() strength = getClimateManager():getDayLightStrength() end)
    return (tonumber(strength) or 1) < Mark.data.dayAbove
end

function Mark.spot(flight, along, across, floors)
    local Tracer = ProjectALife.Tracer
    local c, s = math.cos(flight.heading), math.sin(flight.heading)
    return Tracer.screenPoint(flight.x + c * along - s * across, flight.y + s * along + c * across, floors, Mark.zoom)
end

function Mark.quad(renderer, tile, flight, floors, r, g, b, a, p1, p2, p3, p4)
    local x1, y1 = Mark.spot(flight, p1[1], p1[2], floors)
    local x2, y2 = Mark.spot(flight, p2[1], p2[2], floors)
    local x3, y3 = Mark.spot(flight, p3[1], p3[2], floors)
    local x4, y4 = Mark.spot(flight, p4[1], p4[2], floors)
    renderer:renderPoly(tile, x1, y1, x2, y2, x3, y3, x4, y4, r, g, b, a)
end

function Mark.drawNear(renderer, tile, flight, groundZ, now, night)
    if Mark.realBody(flight) then return false end
    local d = Mark.data
    local fade = tonumber(flight.fade)
    if fade == nil or fade ~= fade or fade > 1 then fade = 1 end
    if fade <= 0 or tonumber(flight.heading) == nil then return false end
    local up = (tonumber(flight.heightM) or 0) / d.floorM
    local dim = night and 0.6 or 1
    Mark.quad(renderer, tile, flight, groundZ, 0, 0, 0, 0.26 * fade, { -3.2, -0.8 }, { 3.2, -0.8 }, { 3.2, 0.8 }, { -3.2, 0.8 })
    Mark.quad(renderer, tile, flight, groundZ, 0, 0, 0, 0.2 * fade, { -5.4, -0.18 }, { -3.2, -0.3 }, { -3.2, 0.3 }, { -5.4, 0.18 })
    local body = d.body
    local a = 0.94 * fade * dim
    Mark.quad(renderer, tile, flight, up, body[1], body[2], body[3], a, { -5.2, -0.14 }, { -1.5, -0.32 }, { -1.5, 0.32 }, { -5.2, 0.14 })
    Mark.quad(renderer, tile, flight, up, body[1], body[2], body[3], a, { -1.6, -0.7 }, { 2.6, -0.55 }, { 2.6, 0.55 }, { -1.6, 0.7 })
    Mark.quad(renderer, tile, flight, up, body[1], body[2], body[3], a, { 2.6, -0.55 }, { 3.5, -0.18 }, { 3.5, 0.18 }, { 2.6, 0.55 })
    Mark.quad(renderer, tile, flight, up + 0.02, 0.42, 0.58, 0.68, 0.8 * fade * dim, { 1.5, -0.42 }, { 2.7, -0.36 }, { 2.7, 0.36 }, { 1.5, 0.42 })
    local hx, hy = Mark.spot(flight, 0.3, 0, up + 0.12)
    local phase = (now % 1000) / 1000 * math.pi * 2 * 5
    local radius = 4.2
    for blade = 0, 1 do
        local t = phase + blade * math.pi
        local ex, ey = Mark.spot(flight, 0.3 + math.cos(t) * radius, math.sin(t) * radius, up + 0.12)
        renderer:renderline(tile, hx, hy, ex, ey, d.glint[1], d.glint[2], d.glint[3], 0.55 * fade)
    end
    local px, py
    for step = 0, 12 do
        local t = step / 12 * math.pi * 2
        local ex, ey = Mark.spot(flight, 0.3 + math.cos(t) * radius, math.sin(t) * radius, up + 0.12)
        if px ~= nil then renderer:renderline(tile, px, py, ex, ey, d.glint[1], d.glint[2], d.glint[3], 0.22 * fade) end
        px, py = ex, ey
    end
    if Mark.strobeOn(now) then
        local sx, sy = Mark.spot(flight, -5.2, 0, up + 0.05)
        renderer:renderPoly(tile, sx - 2, sy - 2, sx + 2, sy - 2, sx + 2, sy + 2, sx - 2, sy + 2,
            d.strobe[1], d.strobe[2], d.strobe[3], fade)
    end
    Mark.metrics.near = (Mark.metrics.near or 0) + 1
    return true
end

function Mark.idle()
    local orbit = ProjectALife.HeliOrbit
    local flights = orbit ~= nil and orbit.flights or nil
    if type(flights) ~= "table" then return false end
    for _ in pairs(flights) do return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf8_idle") == true
end

function Mark.draw()
    if Mark.idle() then return 0 end
    local farOn, nearOn = Mark.on(), Mark.nearOn()
    if not farOn and not nearOn then return 0 end
    if type(isServer) == "function" and isServer() then return 0 end
    if type(isIngameState) == "function" and not isIngameState() then return 0 end
    local flights = ProjectALife.HeliOrbit ~= nil and ProjectALife.HeliOrbit.flights or nil
    if flights == nil then return 0 end
    local Tracer = ProjectALife.Tracer
    if Tracer == nil then return 0 end
    if Tracer.projector == nil and Tracer.inThreeD(Mark.nowMs()) then return 0 end
    local tile = Tracer.whiteTile()
    local player = Tracer.viewPlayer()
    if tile == nil or player == nil then return 0 end
    if not Mark.outdoors(player) then farOn = false end
    if not farOn and not nearOn then return 0 end
    local renderer, now = getRenderer(), Mark.nowMs()
    local index = Tracer.viewIndex()
    local zoom = getCore():getZoom(index)
    Mark.zoom = zoom
    Tracer.frameView(index, zoom)
    local width, height = getCore():getScreenWidth(), getCore():getScreenHeight()
    local d = Mark.data
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local cx, cy = Tracer.screenPoint(px, py, pz, zoom)
    local night, drawn = nil, 0
    for _, flight in pairs(flights) do
        if Mark.shows(flight) then
            local dx, dy = flight.x - px, flight.y - py
            local distance = math.sqrt(dx * dx + dy * dy)
            if distance < d.nearTiles then
                if nearOn and Mark.standIn() and Mark.overhead((tonumber(flight.heightM) or 0) / d.floorM, pz) and not Mark.presented(flight) then
                    if night == nil then night = Mark.dark() end
                    if Mark.drawNear(renderer, tile, flight, math.floor(pz), now, night) then drawn = drawn + 1 end
                end
            elseif farOn and distance <= d.farTiles then
                local sx, sy = Tracer.screenPoint(flight.x, flight.y, (tonumber(flight.heightM) or 0) / d.floorM, zoom)
                local alpha = Mark.alphaAt(distance)
                if Mark.inside(sx - Tracer.originX, sy - Tracer.originY, width, height) then
                    if night == nil then night = Mark.dark() end
                    Mark.drawDot(renderer, tile, sx, sy, alpha, now, night)
                    Mark.metrics.dots = Mark.metrics.dots + 1
                else
                    local mx, my, ux, uy = Mark.edge(sx, sy, cx, cy, width, height)
                    if mx ~= nil then
                        Mark.drawArrow(renderer, tile, mx + Tracer.originX, my + Tracer.originY, ux, uy, alpha, now)
                        Mark.metrics.arrows = Mark.metrics.arrows + 1
                    end
                end
                drawn = drawn + 1
            end
        end
    end
    Tracer.originX, Tracer.originY = 0, 0
    Mark.metrics.frames = Mark.metrics.frames + 1
    return drawn
end

function Mark.safeDraw()
    local handlers = ProjectALife.Handlers
    if handlers ~= nil and type(handlers.latchedCall) == "function" then
        handlers.latchedCall("ALifeHeliFarMark.draw", Mark.draw)
        return
    end
    pcall(Mark.draw)
end

if type(Events) == "table" and Events.OnPreUIDraw ~= nil then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnPreUIDraw", "ALifeHeliFarMark", Mark.safeDraw, { safe = true })
    else Events.OnPreUIDraw.Add(Mark.safeDraw) end
end

return Mark
