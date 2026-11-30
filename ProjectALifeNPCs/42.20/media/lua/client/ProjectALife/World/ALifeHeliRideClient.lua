require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeTracer"
require "ProjectALife/World/ALifeHeliRide"
require "ProjectALife/World/ALifeHeliVisual"
require "ProjectALife/World/ALifeHeliBody"

ProjectALife = ProjectALife or {}

local Client = {
    adapters = {},
    data = {
        presentFreshMs = 400,
        revealRadius = 40,
        revealMaxRadius = 72,
        revealBudget = 1200,
        revealLevels = 3,
        viewSendMs = 2000,
        ambientScale = 0.2,
        muffleTrait = true,
        rideSuffix = "Ride",
    },
    drawn = {},
    reveal = nil,
    muffle = nil,
    lastViewMs = 0,
    renderError = nil,
    metrics = { frames = 0, drawn = 0, skipped = 0, revealed = 0, muffled = 0, unmuffled = 0, music = 0, renderErrors = 0 },
}
ProjectALife.HeliRideClient = Client

function Client.on(name)
    return ProjectALife.HeliRide.on(name)
end

function Client.nowMs()
    if type(Client.adapters.now) == "function" then return Client.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Client.player()
    if type(Client.adapters.player) == "function" then return Client.adapters.player() end
    return ProjectALife.Tracer.viewPlayer()
end

function Client.isoView()
    if type(Client.adapters.iso) == "function" then return Client.adapters.iso() == true end
    if type(isServer) == "function" and isServer() then return false end
    local Tracer = ProjectALife.Tracer
    if Tracer == nil or Tracer.projector ~= nil or type(Tracer.inThreeD) ~= "function" then return false end
    return Tracer.inThreeD(Client.nowMs()) ~= true
end

function Client.aircraft(car)
    if car == nil or type(car.getModData) ~= "function" then return false end
    local data = car:getModData()
    if data ~= nil and data.ProjectALifeAircraft ~= nil then return true end
    local script = type(car.getScript) == "function" and car:getScript() or nil
    local name = script ~= nil and type(script.getFullName) == "function" and tostring(script:getFullName()) or ""
    return string.find(name, "ALifeBlackHawk", 1, true) ~= nil or string.find(name, "ALifeHeli", 1, true) ~= nil
end

function Client.groundLevel(car)
    if type(Client.adapters.groundLevel) == "function" then return Client.adapters.groundLevel(car) end
    local cell = type(getCell) == "function" and getCell() or nil
    if cell == nil then return 0 end
    local top = math.floor(car:getZ())
    if top > 31 then top = 31 end
    local x, y = math.floor(car:getX()), math.floor(car:getY())
    for z = top, 1, -1 do
        local square = cell:getGridSquare(x, y, z)
        if square ~= nil and type(square.TreatAsSolidFloor) == "function" and square:TreatAsSolidFloor() then return z end
    end
    return 0
end

function Client.airborne(car)
    if car == nil or type(car.getZ) ~= "function" then return false end
    return Client.airborneAt(car, Client.groundLevel(car))
end

function Client.airborneAt(car, ground)
    local Ride = ProjectALife.HeliRide
    return car:getZ() - ground >= Ride.data.airborneM / Ride.data.metresPerFloor
end

function Client.rideCar(player)
    if player == nil or type(player.getVehicle) ~= "function" then return nil end
    local car = player:getVehicle()
    if not Client.aircraft(car) then return nil end
    return car
end

function Client.hidesRiders(car, player)
    if not Client.on("heliride_iso_visible") or car == nil or player == nil then return false end
    if Client.rideCar(player) ~= car or not Client.isoView() then return false end
    return Client.airborne(car)
end

function Client.presented(vehicleId)
    if vehicleId == nil or not Client.on("heliride_iso_visible") then return false end
    local at = Client.drawn[vehicleId]
    return at ~= nil and Client.nowMs() - at <= Client.data.presentFreshMs
end

function Client.squareOf(car)
    local square = type(car.getCurrentSquare) == "function" and car:getCurrentSquare() or nil
    if square ~= nil then return square end
    local cell = type(getCell) == "function" and getCell() or nil
    if cell == nil then return nil end
    return cell:getGridSquare(math.floor(car:getX()), math.floor(car:getY()), Client.groundLevel(car))
end

function Client.fadeOf(vehicleId)
    local flights = ProjectALife.HeliOrbit ~= nil and ProjectALife.HeliOrbit.flights or nil
    if type(flights) ~= "table" then return 1 end
    for _, flight in pairs(flights) do
        if flight.vehicleId == vehicleId then
            local fade = tonumber(flight.fade)
            if fade == nil or fade ~= fade or fade > 1 then return 1 end
            if fade < 0 then return 0 end
            return fade
        end
    end
    return 1
end

function Client.drawOne(car, player, index, now)
    if type(car.render) ~= "function" or not Client.aircraft(car) then return false end
    if not ProjectALife.HeliBody.alive(car) then return false end
    if type(car.getZ) ~= "function" then return false end
    local ground = Client.groundLevel(car)
    if not Client.airborneAt(car, ground) then return false end
    local square = Client.squareOf(car)
    if square == nil or type(square.getLightInfo) ~= "function" then return false end
    local riding = Client.rideCar(player) == car
    local clean = Client.on("helivis2_clean")
    if not clean and not riding and not square:isSeen(index) and not square:isCouldSee(index) then
        Client.metrics.skipped = Client.metrics.skipped + 1
        return false
    end
    local alpha = Client.fadeOf(car:getId())
    if alpha <= 0 then return false end
    car:setAlpha(index, alpha)
    car:setTargetAlpha(index, alpha)
    Client.shadowOf(car, ground, alpha, now)
    local light = square:getLightInfo(index)
    if clean then light = Client.skyLight(car, square, light, index) end
    car:render(car:getX(), car:getY(), car:getZ(), light, true, false, nil)
    Client.drawn[car:getId()] = now
    Client.metrics.drawn = Client.metrics.drawn + 1
    return true
end

function Client.present()
    if type(isIngameState) == "function" and not isIngameState() then return 0 end
    local player = Client.player()
    local cell = type(getCell) == "function" and getCell() or nil
    if player == nil or cell == nil or type(cell.getVehicles) ~= "function" then return 0 end
    local now = Client.nowMs()
    local aircraft = Client.aircraftList(cell, now)
    local visual = ProjectALife.HeliVisual
    if visual ~= nil and #Client.cachedRotors > 0 then visual.spin(Client.cachedRotors, now) end
    if not Client.on("heliride_iso_visible") or not Client.isoView() then return 0 end
    local index, drawn = player:getPlayerNum(), 0
    for i = 1, #aircraft do
        if Client.drawOne(aircraft[i], player, index, now) then drawn = drawn + 1 end
    end
    Client.metrics.frames = Client.metrics.frames + 1
    return drawn
end

Client.scanEveryMs = 1000
Client.scanAtMs = -1000000
Client.cachedAircraft = {}
Client.cachedRotors = {}
Client.quieted = {}

function Client.aircraftList(cell, now)
    if now - Client.scanAtMs >= 0 and now - Client.scanAtMs < Client.scanEveryMs then return Client.cachedAircraft end
    Client.scanAtMs = now
    local found, rotors, seen = {}, {}, {}
    local visual = ProjectALife.HeliVisual
    local list = cell:getVehicles()
    if list ~= nil and type(list.iterator) == "function" then
        local iterator = list:iterator()
        while iterator:hasNext() do
            local car = iterator:next()
            if car ~= nil and type(car.render) == "function" and Client.aircraft(car) then
                found[#found + 1] = car
                if visual ~= nil then visual.collect(car, rotors, seen) end
                Client.quietDebug(car)
            end
        end
    end
    Client.cachedAircraft = found
    Client.cachedRotors = rotors
    return found
end

function Client.diagnostics()
    local prefs = ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
end

function Client.quietDebug(car)
    if not Client.on("helivisual_no_standin") or type(car.setDebugPhysicsRender) ~= "function" or type(car.getId) ~= "function" then return false end
    local id = car:getId()
    local keep = Client.diagnostics()
    if keep and Client.on("helivis2_clean") then keep = Client.on("helivis2_debug_standin") end
    if Client.quieted[id] == car or keep then return false end
    Client.quieted[id] = car
    car:setDebugPhysicsRender(false)
    return true
end

function Client.headingOf(vehicleId)
    local flights = ProjectALife.HeliOrbit ~= nil and ProjectALife.HeliOrbit.flights or nil
    if type(flights) ~= "table" then return nil end
    for _, flight in pairs(flights) do
        if flight.vehicleId == vehicleId then return tonumber(flight.heading) end
    end
    return nil
end

function Client.shadowOf(car, ground, alpha, now)
    local visual = ProjectALife.HeliVisual
    if visual == nil or not visual.on("helivisual_shadow") or type(getRenderer) ~= "function" then return false end
    return visual.drawShadow(getRenderer(), car, Client.headingOf(car:getId()), ground, alpha, now)
end

Client.data.skyLightMin = 0.55
Client.data.skyLightNightMin = 0.38

function Client.skyLight(car, square, light, index)
    local seenSq = type(car.getSquare) == "function" and car:getSquare() or nil
    if seenSq ~= nil and type(seenSq.setIsSeen) == "function" and not seenSq:isSeen(index) then seenSq:setIsSeen(index, true) end
    if square ~= seenSq and type(square.setIsSeen) == "function" and not square:isSeen(index) then square:setIsSeen(index, true) end
    if type(ColorInfo) ~= "table" or type(ColorInfo.new) ~= "function" or light == nil or type(light.getR) ~= "function" then return light end
    if Client.skyInfo == nil then Client.skyInfo = ColorInfo.new(1, 1, 1, 1) end
    local d = Client.data
    local floor = d.skyLightMin
    local mark, now = ProjectALife.HeliFarMark, Client.nowMs()
    if Client.darkAtMs == nil or now - Client.darkAtMs >= 2000 or now < Client.darkAtMs then
        Client.darkAtMs = now
        Client.darkNow = mark ~= nil and type(mark.dark) == "function" and mark.dark() == true
    end
    if Client.darkNow then floor = d.skyLightNightMin end
    Client.skyInfo:set(math.max(light:getR(), floor), math.max(light:getG(), floor), math.max(light:getB(), floor), 1)
    return Client.skyInfo
end

function Client.loaded(vehicleId)
    if vehicleId == nil then return false end
    local list = Client.cachedAircraft
    for i = 1, #list do
        local car = list[i]
        if car ~= nil and car:getId() == vehicleId and ProjectALife.HeliBody.alive(car) then return true end
    end
    return false
end

Client.seatUi = { colPx = 30, rowPx = 66, exitPx = 94, rowGapM = 0.3 }

function Client.forward(real, overrides)
    return setmetatable(overrides, { __index = function(_, key)
        return function(_, ...) return real[key](real, ...) end
    end })
end

function Client.seatGrid(vehicle)
    local script = vehicle:getScript()
    local seats = {}
    for i = 0, vehicle:getMaxPassengers() - 1 do
        local passenger = script:getPassenger(i)
        local pos = passenger ~= nil and passenger:getPositionById("inside") or nil
        if pos ~= nil then
            local offset = pos:getOffset()
            seats[#seats + 1] = { index = i, x = offset:get(0), z = offset:get(2) }
        end
    end
    table.sort(seats, function(a, b)
        if math.abs(a.z - b.z) > 0.001 then return a.z > b.z end
        if math.abs(a.x - b.x) > 0.001 then return a.x > b.x end
        return a.index < b.index
    end)
    local row, rowZ, inRow = -1, nil, 0
    for _, seat in ipairs(seats) do
        if rowZ == nil or math.abs(seat.z - rowZ) > Client.seatUi.rowGapM or inRow >= 2 then
            row, rowZ, inRow = row + 1, seat.z, 0
        end
        inRow = inRow + 1
        seat.row = row
    end
    return seats, row + 1
end

function Client.seatProxy(vehicle, panelH)
    local cache = Client.seatCache
    if cache ~= nil and cache.vehicle == vehicle and cache.h == panelH then return cache.proxy end
    local script = vehicle:getScript()
    local extentZ = script:getExtents():z()
    if extentZ == nil or extentZ <= 0 then return nil end
    local scale, ui = panelH * 0.7 / extentZ, Client.seatUi
    local seats, rows = Client.seatGrid(vehicle)
    local byIndex = {}
    for _, seat in ipairs(seats) do
        local side = 0
        if seat.x > 0.05 then side = 1 elseif seat.x < -0.05 then side = -1 end
        local z = ((rows - 1) / 2 - seat.row) * ui.rowPx / scale
        local inside = { x = side * ui.colPx / scale, y = 0, z = z }
        local outside = { x = (side == 0 and 1 or side) * ui.exitPx / scale, y = 0, z = z }
        byIndex[seat.index] = { inside = inside, outside = outside }
    end
    local function position(spot)
        local vec = { get = function(_, i) if i == 0 then return spot.x elseif i == 2 then return spot.z end return spot.y end }
        return { getOffset = function() return vec end }
    end
    local passengers = {}
    local scriptProxy = Client.forward(script, {
        getPassenger = function(_, i)
            if passengers[i] == nil then
                local real, spots = script:getPassenger(i), byIndex[i]
                local inside, outside = spots ~= nil and position(spots.inside) or nil, spots ~= nil and position(spots.outside) or nil
                passengers[i] = Client.forward(real, { getPositionById = function(_, id)
                    if spots == nil then return real:getPositionById(id) end
                    if id == "inside" then return inside end
                    if id == "outside" then return real:getPositionById(id) ~= nil and outside or nil end
                    return real:getPositionById(id)
                end })
            end
            return passengers[i]
        end,
    })
    local proxy = Client.forward(vehicle, { getScript = function() return scriptProxy end })
    Client.seatCache = { vehicle = vehicle, h = panelH, proxy = proxy }
    return proxy
end

function Client.installSeatUi()
    if Client.seatUiWrapped or type(ISVehicleSeatUI) ~= "table" or type(ISVehicleSeatUI.render) ~= "function" then return false end
    Client.seatUiWrapped = true
    local original = ISVehicleSeatUI.render
    ISVehicleSeatUI.render = function(self)
        local real = self.vehicle
        if real == nil or not Client.on("heliseat_layout") or not Client.aircraft(real) then return original(self) end
        local proxy = Client.seatProxy(real, self.height)
        if proxy == nil then return original(self) end
        self.vehicle = proxy
        local ok, err = pcall(original, self)
        self.vehicle = real
        if not ok and Client.seatUiError ~= tostring(err) then
            Client.seatUiError = tostring(err)
            print("[ALIFE-HELIRIDE] seat panel layout failed: " .. Client.seatUiError)
        end
    end
    return true
end

function Client.sendView(player, iso, now)
    if now - Client.lastViewMs < Client.data.viewSendMs then return false end
    Client.lastViewMs = now
    local key = type(player.getUsername) == "function" and player:getUsername() or nil
    if type(isClient) == "function" and isClient() then
        if type(sendClientCommand) == "function" then sendClientCommand(player, "ProjectALife", "alifeHeliRideView", { iso = iso == true }) end
    else
        ProjectALife.HeliRide.noteView(key, iso, now)
    end
    return true
end

function Client.revealStep(car, index)
    local d = Client.data
    local floors = car:getZ() - Client.groundLevel(car)
    local cx, cy = car:getX() + floors * 1.5, car:getY() + floors * 1.5
    local radius = math.floor(math.min(d.revealMaxRadius, d.revealRadius + floors * 1.5))
    local state = Client.reveal
    if state == nil or math.abs(state.cx - cx) > 12 or math.abs(state.cy - cy) > 12 or state.r ~= radius then
        state = { cx = cx, cy = cy, r = radius, dx = -radius, dy = -radius, z = 0 }
        Client.reveal = state
    end
    local cell = getCell()
    local budget = d.revealBudget
    local x0, y0 = math.floor(state.cx), math.floor(state.cy)
    while budget > 0 do
        local square = cell:getGridSquare(x0 + state.dx, y0 + state.dy, state.z)
        if square ~= nil and not square:isSeen(index) then
            square:setIsSeen(index, true)
            Client.metrics.revealed = Client.metrics.revealed + 1
        end
        budget = budget - 1
        state.z = state.z + 1
        if state.z >= d.revealLevels then
            state.z = 0
            state.dx = state.dx + 1
            if state.dx > state.r then
                state.dx = -state.r
                state.dy = state.dy + 1
                if state.dy > state.r then state.dy = -state.r end
            end
        end
    end
    return true
end

function Client.engageMuffle(player)
    local d = Client.data
    local sound = type(getSoundManager) == "function" and getSoundManager() or nil
    local entry = { player = player, gen = Client.endingGen() }
    if sound ~= nil and not Client.endingHushed() and type(sound.getAmbientVolume) == "function" and type(sound.setAmbientVolume) == "function" then
        entry.ambient = sound:getAmbientVolume()
        sound:setAmbientVolume(entry.ambient * d.ambientScale)
    end
    local trait = type(CharacterTrait) == "table" and CharacterTrait.HARD_OF_HEARING or nil
    if d.muffleTrait and trait ~= nil and type(player.hasTrait) == "function" and not player:hasTrait(trait) then
        local traits = player:getCharacterTraits()
        if traits ~= nil then
            traits:add(trait)
            entry.trait = trait
            player:getModData().ALifeRideMuffle = true
        end
    end
    Client.muffle = entry
    Client.metrics.muffled = Client.metrics.muffled + 1
    print("[ALIFE-HELIRIDE] world sound muffled aboard (ambient x" .. tostring(d.ambientScale) .. ", hard of hearing filter " .. tostring(entry.trait ~= nil) .. ")")
end

function Client.releaseMuffle()
    local entry = Client.muffle
    Client.muffle = nil
    if entry == nil then return false end
    local sound = type(getSoundManager) == "function" and getSoundManager() or nil
    if entry.ambient ~= nil and (Client.endingHushed() or entry.gen ~= Client.endingGen()) then entry.ambient = nil end
    if entry.ambient ~= nil and sound ~= nil then sound:setAmbientVolume(entry.ambient) end
    if entry.trait ~= nil and entry.player ~= nil then
        pcall(function()
            entry.player:getCharacterTraits():remove(entry.trait)
            entry.player:getModData().ALifeRideMuffle = nil
        end)
    end
    Client.metrics.unmuffled = Client.metrics.unmuffled + 1
    print("[ALIFE-HELIRIDE] world sound restored")
    return true
end

function Client.endingHushed()
    local ending = ProjectALife.EndingClient
    return ending ~= nil and ending.saved ~= nil
end

function Client.endingGen()
    local ending = ProjectALife.EndingClient
    if ending == nil then return 0 end
    return tonumber(ending.volumeGen) or 0
end

function Client.yieldMuffle()
    local entry = Client.muffle
    if entry == nil or entry.ambient == nil then return false end
    local sound = type(getSoundManager) == "function" and getSoundManager() or nil
    if sound ~= nil and type(sound.setAmbientVolume) == "function" then sound:setAmbientVolume(entry.ambient) end
    entry.ambient = nil
    Client.metrics.yielded = (Client.metrics.yielded or 0) + 1
    return true
end

function Client.cleanStale(index, player)
    if player == nil or type(player.getModData) ~= "function" then return end
    local data = player:getModData()
    if data.ALifeRideMuffle ~= true then return end
    data.ALifeRideMuffle = nil
    local trait = type(CharacterTrait) == "table" and CharacterTrait.HARD_OF_HEARING or nil
    if trait ~= nil then pcall(function() player:getCharacterTraits():remove(trait) end) end
end

function Client.musicFor(name)
    if not Client.on("heliride_music_mono") then return name end
    local ok, car = pcall(Client.rideCar, Client.player())
    if not ok or car == nil then return name end
    Client.metrics.music = Client.metrics.music + 1
    return tostring(name) .. Client.data.rideSuffix
end

function Client.tick()
    local player = Client.player()
    local car = player ~= nil and Client.rideCar(player) or nil
    local flying = car ~= nil and Client.airborne(car)
    local wantMuffle = flying and Client.on("heliride_muffle")
    if wantMuffle and Client.muffle == nil then Client.engageMuffle(player)
    elseif not wantMuffle and Client.muffle ~= nil then Client.releaseMuffle() end
    if not flying then
        Client.reveal = nil
        return
    end
    local now = Client.nowMs()
    local iso = Client.isoView()
    Client.sendView(player, iso and Client.on("heliride_camera"), now)
    if iso and Client.on("heliride_camera") then Client.revealStep(car, player:getPlayerNum()) end
end

function Client.safeTick()
    local ok, err = pcall(Client.tick)
    if not ok and Client.tickError ~= tostring(err) then
        Client.tickError = tostring(err)
        print("[ALIFE-HELIRIDE] tick failed: " .. Client.tickError)
    end
end

Client.presentFailures = 0
Client.presentFailLimit = 5

function Client.safePresent()
    if Client.presentFailures >= Client.presentFailLimit then return end
    local ok, err = pcall(Client.present)
    if ok then return end
    Client.presentFailures = Client.presentFailures + 1
    Client.metrics.renderErrors = Client.metrics.renderErrors + 1
    if Client.renderError ~= tostring(err) then
        Client.renderError = tostring(err)
        print("[ALIFE-HELIRIDE] helicopter render failed: " .. Client.renderError)
    end
    if Client.presentFailures >= Client.presentFailLimit then
        print("[ALIFE-HELIRIDE] helicopter iso render disabled after repeated failures")
    end
end

if type(Events) == "table" then
    if Events.OnTick ~= nil then
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliRideClient", Client.safeTick, { safe = true })
        else Events.OnTick.Add(Client.safeTick) end
    end
    if Events.OnPostRender ~= nil then Events.OnPostRender.Add(Client.safePresent) end
    if Events.OnCreatePlayer ~= nil then Events.OnCreatePlayer.Add(Client.cleanStale) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Client.installSeatUi) end
end
Client.installSeatUi()

return Client
