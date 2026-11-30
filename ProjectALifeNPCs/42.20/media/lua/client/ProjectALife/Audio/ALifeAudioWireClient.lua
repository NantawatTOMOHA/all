require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Audio/ALifeAudioWire"
require "ProjectALife/Audio/ALifeAudioPolicy"
require "ProjectALife/Fiesta/ALifeSoundBudget"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Phones/ALifePhones"
require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Driving/ALifeVehicleProfiles"

ProjectALife = ProjectALife or {}

local Wire = ProjectALife.AudioWire

local Client = {
    adapters = {},
    seen = {},
    seenCount = 0,
    seenMax = 2048,
    rings = {},
    queue = {},
    nextAt = 0,
    stamps = { home = 0, police = 0, ocean = 0, forest = 0, numbers = 0, scan = 0 },
    heliEmit = {},
    devices = {},
    deviceCount = 0,
    devicePos = {},
    deviceCarried = {},
    police = { untilMs = 0, cars = {} },
    metrics = { received = 0, played = 0, dropped = 0, home = 0, police = 0, ocean = 0, forest = 0, numbers = 0,
        gong = 0, creator = 0, type = 0,
        pol = { played = 0, cooldown = 0, not_police = 0, day_gate = 0, roll_miss = 0, no_sound = 0, failed = 0 } },
    logGaps = { played = 0, cooldown = 120000, not_police = 600000, day_gate = 600000, roll_miss = 120000,
        no_sound = 60000, failed = 60000 },
}
ProjectALife.AudioWireClient = Client

function Client.player()
    if type(Client.adapters.player) == "function" then return Client.adapters.player() end
    if type(getSpecificPlayer) ~= "function" then return nil end
    local player = getSpecificPlayer(0)
    if player == nil then return nil end
    local dead = false
    pcall(function() dead = player:isDead() == true end)
    if dead then return nil end
    return player
end

function Client.emitterAt(x, y, z)
    if type(Client.adapters.emitterAt) == "function" then return Client.adapters.emitterAt(x, y, z) end
    local emitter
    pcall(function() emitter = getWorld():getFreeEmitter(x, y, z or 0) end)
    return emitter
end

function Client.distanceToPlayer(x, y)
    local player = Client.player()
    if player == nil then return nil end
    local px, py
    pcall(function() px, py = player:getX(), player:getY() end)
    if px == nil then return nil end
    return math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
end

function Client.playAt(name, x, y, z, volume)
    if not Wire.cueAllowed(name) then return nil end
    local budget = ProjectALife.SoundBudget
    if budget ~= nil and not budget.allow(name, Client.distanceToPlayer(x, y)) then return nil end
    local emitter = Client.emitterAt(x, y, z)
    if emitter == nil then return nil end
    local handle = ProjectALife.AudioPolicy.playLocal(emitter, name, volume)
    if handle ~= nil then Client.metrics.played = Client.metrics.played + 1 end
    return handle, emitter
end

function Client.playUi(name, volume)
    if not Wire.cueAllowed(name) or type(getSoundManager) ~= "function" then return nil end
    local streamer = ProjectALife.StreamerMode
    if streamer ~= nil then name = streamer.resolve(name) if name == nil then return nil end end
    local handle
    pcall(function()
        local manager = getSoundManager()
        handle = ProjectALife.SoundVolume.playUI(ProjectALife.SoundVolume.categoryOf(name, "interface"), name)
        if handle ~= nil and volume ~= nil and type(manager.setUISoundVolume) == "function" then
            manager:setUISoundVolume(handle, volume)
        end
    end)
    return handle
end

function Client.stopUi(handle)
    if handle == nil or type(getSoundManager) ~= "function" then return end
    pcall(function() getSoundManager():stopUISound(handle) end)
end

function Client.isPhone(name)
    return string.sub(tostring(name or ""), 1, 12) == "PALWirePhone"
end

function Client.onEvent(payload)
    if type(payload) ~= "table" or payload.eventId == nil or not Wire.on() then return false end
    Client.metrics.received = Client.metrics.received + 1
    local id = tostring(payload.eventId)
    if Client.seen[id] then
        Client.metrics.dropped = Client.metrics.dropped + 1
        return false
    end
    Client.seen[id] = true
    Client.seenCount = (Client.seenCount or 0) + 1
    if Client.seenCount > Client.seenMax and Wire.on("audiofix_seen_cap") then
        Client.seen, Client.seenCount = { [id] = true }, 1
    end
    local x, y, z = tonumber(payload.x), tonumber(payload.y), tonumber(payload.z) or 0
    if x == nil or y == nil then return false end
    if Client.isPhone(payload.cue) then
        local now = Wire.nowMs()
        Client.rings[math.floor(x) .. ":" .. math.floor(y) .. ":" .. math.floor(z)] = { x = x, y = y, z = z, untilMs = now + 2 * Wire.n.corpsePhone.ringEveryMs }
    end
    if payload.heliId ~= nil and Wire.on("heligun_audio_follow") then return Client.heliGun(payload, x, y, z) end
    return Client.playAt(payload.cue, x, y, z, payload.volume) ~= nil
end

function Client.heliCount()
    local total = 0
    for _ in pairs(Client.heliEmit) do total = total + 1 end
    return total
end

function Client.heliGun(payload, x, y, z)
    local id, now = tostring(payload.heliId), Wire.nowMs()
    local held = Client.heliEmit[id]
    if held ~= nil and now < held.untilMs then
        Client.metrics.heliHeld = (Client.metrics.heliHeld or 0) + 1
        return true
    end
    if held == nil and Client.heliCount() >= Wire.n.heli.maxEmitters then return false end
    local handle, emitter = Client.playAt(payload.cue, x, y, z, payload.volume)
    if handle == nil then return false end
    Client.heliEmit[id] = { emitter = emitter, handle = handle, untilMs = now + (Wire.n.heli.clipMs[payload.cue] or 4000) }
    return true
end

function Client.heliStop(entry)
    local emitter = entry.emitter
    if emitter == nil then return end
    if type(emitter.stopAll) == "function" then pcall(emitter.stopAll, emitter)
    elseif type(emitter.stopSound) == "function" then pcall(emitter.stopSound, emitter, entry.handle) end
end

function Client.heliTick(now)
    local flights = ProjectALife.HeliOrbit ~= nil and ProjectALife.HeliOrbit.flights or nil
    local combat = ProjectALife.HeliCombatClient
    for id, entry in pairs(Client.heliEmit) do
        local flight = type(flights) == "table" and flights[id] or nil
        local firing = combat ~= nil and type(combat.firing) == "function" and combat.firing(id, now, Wire.n.heli.graceMs)
        if flight == nil or not firing or now >= entry.untilMs then
            Client.heliStop(entry)
            Client.heliEmit[id] = nil
        elseif entry.emitter ~= nil and type(entry.emitter.setPos) == "function" and tonumber(flight.x) ~= nil and tonumber(flight.y) ~= nil then
            local floors = ProjectALife.HeliBody ~= nil and ProjectALife.HeliBody.metresPerFloor or 3
            pcall(entry.emitter.setPos, entry.emitter, flight.x, flight.y, (tonumber(flight.heightM) or 0) / floors)
        end
    end
end

function Client.hours()
    return Wire.hours()
end

function Client.roomName(square)
    local name
    pcall(function()
        local room = square:getRoom()
        if room ~= nil then name = room:getName() end
    end)
    return name
end

function Client.homeSpot(player)
    if type(Client.adapters.homeSpot) == "function" then return Client.adapters.homeSpot(player) end
    local source = ProjectALife.AudioSource
    if source ~= nil and source.on() then
        local px, py, pz
        pcall(function() px, py, pz = player:getX(), player:getY(), player:getZ() end)
        if px == nil then return nil end
        return source.phoneNear(px, py, pz, Wire.n.homePhone.phoneReach)
    end
    local spot
    pcall(function()
        local px, py, pz = player:getX(), player:getY(), player:getZ()
        local here = player:getCurrentSquare()
        if here ~= nil and here:getBuilding() ~= nil then
            if Wire.isHomeRoom(Client.roomName(here)) then spot = { x = px + 3, y = py + 3, z = pz } end
            return
        end
        local cell = getCell()
        local reach = Wire.n.homePhone.nearTiles
        local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 } }
        for _, d in ipairs(dirs) do
            local square = cell:getGridSquare(math.floor(px + d[1] * reach), math.floor(py + d[2] * reach), 0)
            if square ~= nil and square:getBuilding() ~= nil and Wire.isHomeRoom(Client.roomName(square)) then
                spot = { x = square:getX(), y = square:getY(), z = 0 }
                return
            end
        end
    end)
    return spot
end

function Client.queueRing(name, x, y, z, volume, count, gapMs, now)
    for step = 0, count - 1 do
        Client.queue[#Client.queue + 1] = { at = now + step * gapMs, name = name, x = x, y = y, z = z, volume = volume }
    end
end

function Client.drain(now)
    local queue = Client.queue
    local keep = 0
    for index = 1, #queue do
        local item = queue[index]
        if item.at <= now then
            Client.playAt(item.name, item.x, item.y, item.z, item.volume)
        else
            keep = keep + 1
            queue[keep] = item
        end
    end
    for index = #queue, keep + 1, -1 do queue[index] = nil end
end

function Client.homeTick(player, now)
    if not Wire.on("audiowire_home_phone") or not Wire.firstDays() then return false end
    local n = Wire.n.homePhone
    if now - Client.stamps.home < n.checkMs then return false end
    Client.stamps.home = now
    if not Wire.ready("home", now, n.cooldownMs) then return false end
    local day = math.floor(Client.hours() / 24)
    Client.homeDays = Client.homeDays or {}
    local source = ProjectALife.AudioSource
    local phones = ProjectALife.Phones
    if phones ~= nil and not phones.enabled() then return false end
    if source ~= nil and not source.dayCap(Client.homeDays, day, n.dailyCap) then return false end
    local chancePct = n.chancePct
    local weekly = phones ~= nil and phones.row("phones_frequency")
    if weekly then
        local rates = phones.rates()
        Client.homeWeeks = Client.homeWeeks or {}
        if not phones.weekOpen(Client.homeWeeks, Client.hours(), rates.weekCap) then return false end
        chancePct = rates.homeChancePct
    end
    if not Wire.chance(chancePct) then return false end
    local spot = Client.homeSpot(player)
    if spot == nil then return false end
    Wire.stamp("home", now, 0)
    if source ~= nil then source.dayCount(Client.homeDays, day) end
    if weekly then phones.weekNote(Client.homeWeeks, Client.hours()) end
    Client.metrics.home = Client.metrics.home + 1
    Client.queueRing(Wire.pick("phoneHome"), spot.x, spot.y, spot.z, n.volume, 3, 5200, now)
    return true
end

function Client.vehicles()
    if type(Client.adapters.vehicles) == "function" then return Client.adapters.vehicles() end
    local rows = {}
    pcall(function()
        ProjectALife.VehicleList.each(getCell(), function(car)
            if car ~= nil and type(car.getScriptName) == "function" and type(car.getX) == "function" then
                local id = type(car.getId) == "function" and car:getId() or #rows + 1
                local bar = false
                pcall(function() bar = type(car.hasLightbar) == "function" and car:hasLightbar() == true end)
                rows[#rows + 1] = { id = id, script = car:getScriptName(), x = car:getX(), y = car:getY(), z = car:getZ(), lightbar = bar }
            end
        end)
    end)
    return rows
end

function Client.policeKind(car)
    if Wire.policeScript(car.script) then return true end
    if car.lightbar ~= true or not Wire.on("polradio_log_modded") then return false end
    local profiles = ProjectALife.VehicleProfiles
    return profiles ~= nil and type(profiles.lightbarPolice) == "function" and profiles.lightbarPolice(car.script) == true
end

function Client.policeNote(car, result, roll, now)
    local pol = Client.metrics.pol
    pol[result] = (pol[result] or 0) + 1
    local gap = Client.logGaps[result] or 60000
    if gap > 0 and not Wire.stamp("polog:" .. tostring(car.id) .. ":" .. result, now, gap) then return false end
    local say = Client.adapters.log or print
    say("[ALIFE-POLRADIO] car=" .. tostring(car.id) .. " script=" .. tostring(car.script)
        .. " day=" .. math.floor(Client.hours() / 24) .. " roll=" .. (roll ~= nil and string.format("%.2f", roll) or "-")
        .. " result=" .. result)
    return true
end

function Client.policeTick(player, now)
    if not Wire.on("audiowire_police_radio") then return false end
    local logOn = Wire.on("polradio_log_modded")
    local late = not Wire.firstDays()
    if late and not logOn then return false end
    local n = Wire.n.policeRadio
    if now - Client.stamps.police < n.scanMs or now < Client.police.untilMs then return false end
    Client.stamps.police = now
    local px, py
    pcall(function() px, py = player:getX(), player:getY() end)
    if px == nil then return false end
    for _, car in ipairs(Client.vehicles()) do
        if (car.x - px) ^ 2 + (car.y - py) ^ 2 <= n.nearTiles ^ 2 then
            local key = "police:" .. tostring(car.id)
            local police = logOn and Client.policeKind(car) or Wire.policeScript(car.script)
            if not police then
                if logOn then Client.policeNote(car, "not_police", nil, now) end
            elseif late then
                Client.policeNote(car, "day_gate", nil, now)
            elseif not Wire.ready(key, now, n.cooldownMs) then
                if logOn then Client.policeNote(car, "cooldown", nil, now) end
            else
                local roll, hit = nil, false
                if logOn then
                    roll = Wire.roll()
                    hit = roll * 100 < n.chancePct
                else
                    hit = Wire.chance(n.chancePct)
                end
                if not hit then
                    if logOn then Client.policeNote(car, "roll_miss", roll, now) end
                else
                    Wire.stamp(key, now, 0)
                    local name = Wire.pick("police")
                    if name == nil then
                        if logOn then Client.policeNote(car, "no_sound", roll, now) end
                    elseif Client.playAt(name, car.x, car.y, car.z, n.volume) ~= nil then
                        Client.police.untilMs = now + 30000
                        Client.metrics.police = Client.metrics.police + 1
                        if logOn then Client.policeNote(car, "played", roll, now) end
                        return true
                    elseif logOn then
                        Client.policeNote(car, "failed", roll, now)
                    end
                end
            end
        end
    end
    return false
end

function Client.isWater(square)
    local water = false
    pcall(function()
        local properties = square:getProperties()
        if properties ~= nil and properties:has(IsoFlagType.water) == true then water = true end
    end)
    return water
end

function Client.waterScan(player)
    if type(Client.adapters.waterScan) == "function" then return Client.adapters.waterScan(player) end
    local hits, rings, spot = 0, 0, nil
    pcall(function()
        local px, py = player:getX(), player:getY()
        local cell = getCell()
        local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 0.7, 0.7 }, { -0.7, -0.7 }, { 0.7, -0.7 }, { -0.7, 0.7 } }
        for _, radius in ipairs({ 12, 24, 36 }) do
            local ring = 0
            for _, d in ipairs(dirs) do
                local square = cell:getGridSquare(math.floor(px + d[1] * radius), math.floor(py + d[2] * radius), 0)
                if square ~= nil and Client.isWater(square) then
                    ring = ring + 1
                    if spot == nil then spot = { x = square:getX(), y = square:getY(), z = 0 } end
                end
            end
            hits = hits + ring
            if ring > 0 then rings = rings + 1 end
        end
    end)
    return hits, rings, spot
end

function Client.oceanTick(player, now)
    if not Wire.on("audiowire_ocean") then return false end
    local n = Wire.n.ocean
    if now - Client.stamps.ocean < n.checkMs then return false end
    Client.stamps.ocean = now
    if not Wire.ready("ocean", now, n.cooldownMs) or not Wire.chance(n.chancePct) then return false end
    local hits, rings, spot = Client.waterScan(player)
    if spot == nil or not Wire.waterVerdict(hits, rings) then return false end
    Wire.stamp("ocean", now, 0)
    Client.metrics.ocean = Client.metrics.ocean + 1
    return Client.playAt(Wire.pick("ocean"), spot.x, spot.y, spot.z, n.volume) ~= nil
end

function Client.zoneTypes(x, y)
    if type(Client.adapters.zoneTypes) == "function" then return Client.adapters.zoneTypes(x, y) end
    local list = {}
    pcall(function()
        local zones = getWorld():getMetaGrid():getZonesAt(math.floor(x), math.floor(y), 0)
        if zones == nil then return end
        for index = 0, zones:size() - 1 do
            local zone = zones:get(index)
            if zone ~= nil then list[#list + 1] = tostring(zone:getType()) end
        end
    end)
    return list
end

function Client.forestTick(player, now)
    if not Wire.on("audiowire_forest") then return false end
    local n = Wire.n.forest
    if now - Client.stamps.forest < n.checkMs then return false end
    Client.stamps.forest = now
    if not Wire.ready("forest", now, n.cooldownMs) or not Wire.chance(n.chancePct) then return false end
    local px, py, pz, outside
    pcall(function() px, py, pz, outside = player:getX(), player:getY(), player:getZ(), player:isOutside() end)
    if px == nil or outside == false then return false end
    if not Wire.forestVerdict(Client.zoneTypes(px, py)) then return false end
    Wire.stamp("forest", now, 0)
    Client.metrics.forest = Client.metrics.forest + 1
    return Client.playAt(Wire.pick("forest"), px + 6, py + 6, pz, n.volume) ~= nil
end

function Client.deviceData(thing)
    if thing == nil or type(thing.getDeviceData) ~= "function" then return nil end
    local ok, data = pcall(thing.getDeviceData, thing)
    if ok then return data end
    return nil
end

function Client.nearbyDevices(player, now)
    if type(Client.adapters.devices) == "function" then return Client.adapters.devices(player) end
    local list = {}
    Client.deviceCarried = {}
    pcall(function()
        list[#list + 1] = Client.deviceData(player:getPrimaryHandItem())
        list[#list + 1] = Client.deviceData(player:getSecondaryHandItem())
        local car = player:getVehicle()
        if car ~= nil then
            local part = car:getPartById("Radio")
            if part ~= nil then list[#list + 1] = part:getDeviceData() end
        end
    end)
    for _, data in ipairs(list) do Client.deviceCarried[data] = true end
    if now - Client.stamps.scan >= Wire.n.numbers.scanMs then
        Client.stamps.scan = now
        Client.devicePos = {}
        pcall(function()
            local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
            local reach = Wire.n.numbers.scanTiles
            local cell = getCell()
            for dx = -reach, reach do
                for dy = -reach, reach do
                    local square = cell:getGridSquare(px + dx, py + dy, pz)
                    local objects = square ~= nil and square:getObjects() or nil
                    if objects ~= nil then
                        for index = 0, objects:size() - 1 do
                            local data = Client.deviceData(objects:get(index))
                            if data ~= nil then
                                list[#list + 1] = data
                                Client.devicePos[data] = { x = px + dx, y = py + dy, z = pz }
                            end
                        end
                    end
                end
            end
        end)
        Client.scanned = list
    elseif Client.scanned ~= nil then
        for _, data in ipairs(Client.scanned) do list[#list + 1] = data end
    end
    return list
end

function Client.deviceOn(data)
    local on = false
    pcall(function() on = data:getIsTurnedOn() == true end)
    return on
end

function Client.deviceChannel(data)
    local channel
    pcall(function() channel = data:getChannel() end)
    return channel
end

function Client.devicePlay(data, name, player)
    local meta = ProjectALife.MetaSoundPolicy
    if meta ~= nil and not meta.allowsName(name) then return false end
    local sliders = ProjectALife.SoundVolume
    local category = sliders.categoryOf(name, nil, "radio")
    if sliders.deny(category) then return false end
    local full = (meta == nil or meta.scale() >= 1) and sliders.factor(category) >= 1
    if meta ~= nil and meta.audio2Cue(name) then full = false end
    local played = false
    pcall(function()
        if full and type(data.playSoundLocal) == "function" then
            data:playSoundLocal(name, false)
            played = true
        end
    end)
    if played then return true end
    local x, y, z
    local source = ProjectALife.AudioSource
    local spot = Client.devicePos ~= nil and Client.devicePos[data] or nil
    if spot ~= nil then
        x, y, z = spot.x, spot.y, spot.z
    elseif source ~= nil and source.on() and Client.deviceCarried[data] ~= true then
        source.metrics.deviceNoSpot = source.metrics.deviceNoSpot + 1
        return false
    else
        pcall(function() x, y, z = player:getX(), player:getY(), player:getZ() end)
    end
    if x == nil then return false end
    return Client.playAt(name, x, y, z, Wire.n.numbers.volume) ~= nil
end

function Client.gongMemory(player)
    local memory
    pcall(function()
        local data = player:getModData()
        if type(data.ProjectALifeWireGong) ~= "table" then data.ProjectALifeWireGong = {} end
        memory = data.ProjectALifeWireGong
    end)
    return memory
end

function Client.numbersTick(player, now)
    if not Wire.on("audiowire_numbers") then return false end
    local n = Wire.n.numbers
    if now - Client.stamps.numbers < n.checkMs then return false end
    Client.stamps.numbers = now
    local played = false
    for _, data in ipairs(Client.nearbyDevices(player, now)) do
        if Client.deviceOn(data) then
            local seen = Client.devices[data]
            if seen == nil then
                if Client.deviceCount >= 60 then Client.devices, Client.deviceCount = {}, 0 end
                Client.devices[data] = { first = now, last = -1e9 }
                Client.deviceCount = Client.deviceCount + 1
                seen = Client.devices[data]
            end
            if not played and now - seen.first >= n.firstDelayMs and now - seen.last >= n.cooldownMs
                    and Wire.numbersChannelOk(Client.deviceChannel(data)) then
                local memory = Client.gongMemory(player)
                local day = math.floor(Client.hours() / 24)
                local name = "PALWireNumbers"
                if memory ~= nil and Wire.gongDue(memory.day, day) then
                    name = "PALWireGong"
                elseif not Wire.chance(n.chancePct) then
                    name = nil
                end
                if name ~= nil and Client.devicePlay(data, name, player) then
                    seen.last = now
                    played = true
                    if name == "PALWireGong" then
                        Client.metrics.gong = Client.metrics.gong + 1
                        if memory ~= nil then memory.day = day end
                    else
                        Client.metrics.numbers = Client.metrics.numbers + 1
                    end
                end
            end
        else
            Client.devices[data] = nil
        end
    end
    return played
end

function Client.ringNear(player)
    local now = Wire.nowMs()
    local px, py
    pcall(function() px, py = player:getX(), player:getY() end)
    if px == nil then return nil end
    local reach = Wire.n.corpsePhone.reach + 1
    for key, ring in pairs(Client.rings) do
        if ring.untilMs < now then
            Client.rings[key] = nil
        elseif (ring.x - px) ^ 2 + (ring.y - py) ^ 2 <= reach * reach then
            return ring
        end
    end
    return nil
end

function Client.answer(ring, take)
    Client.rings[math.floor(ring.x) .. ":" .. math.floor(ring.y) .. ":" .. math.floor(ring.z)] = nil
    if type(sendClientCommand) ~= "function" then return end
    local player = Client.player()
    pcall(sendClientCommand, player, "ProjectALife", "AudioWirePhone", { x = ring.x, y = ring.y, z = ring.z, take = take == true })
end

function Client.onContext(playerNum, context, worldObjects, test)
    if test == true or not Wire.on("audiowire_corpse_phone") then return end
    -- menu group: functional, on by default
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.menuRows) == "function" and not prefs.menuRows() then return end
    local player = Client.player()
    if player == nil then return end
    local ring = Client.ringNear(player)
    if ring == nil then return end
    context:addOption(ProjectALife.Text.ui("Silence phone"), ring, function(target) Client.answer(target, false) end)
    context:addOption(ProjectALife.Text.ui("Take phone"), ring, function(target) Client.answer(target, true) end)
end

Client.creatorNames = {
    tick = "PALWireCreatorTick", select = "PALWireCreatorSelect",
    switch = "PALWireCreatorSwitch", scroll = "PALWireCreatorScroll",
}
Client.scrollGestureMs = 250

function Client.creator(kind)
    if not Wire.on("audiowire_creator") then return false end
    local name = Client.creatorNames[kind]
    if name == nil then return false end
    if kind == "scroll" and Wire.on("uitracker_scroll_once") then
        local now, last = Wire.nowMs(), Client.scrollEventAt
        Client.scrollEventAt = now
        if last ~= nil and now >= last and now - last < Client.scrollGestureMs then return true end
    end
    if kind == "scroll" and not Wire.stamp("creatorScroll", Wire.nowMs(), 120) then return true end
    if Wire.on("zt_ui_tick_gate") then
        local now = Wire.nowMs()
        if kind == "scroll" then Client.creatorScrollAt = now end
        if kind == "tick" then
            if now - (Client.creatorScrollAt or -1000000) < 200 then return true end
            if not Wire.stamp("creatorTick", now, 70) then return true end
        end
    end
    Client.metrics.creator = Client.metrics.creator + 1
    return Client.playUi(name) ~= nil
end

function Client.typeBegin()
    if not Wire.on("audiowire_typewriter") then return nil end
    Client.metrics.type = Client.metrics.type + 1
    return Client.playUi("PALWireTypeBurst")
end

function Client.typeLine()
    if not Wire.on("audiowire_typewriter") then return nil end
    return Client.playUi("PALWireTypeKey")
end

function Client.typeEnd(handle)
    Client.stopUi(handle)
    if not Wire.on("audiowire_typewriter") then return nil end
    return Client.playUi("PALWireTypeBell")
end

function Client.talkKey(count, last, now)
    if not Wire.on("audiowire_type_talk") then return last end
    local n = Wire.n.talk
    count = tonumber(count) or 0
    if count <= 0 or count % n.tickEvery ~= 0 then return last end
    now = now or Wire.nowMs()
    if last ~= nil and now - last < n.minGapMs then return last end
    Client.playUi("PALWireTypeKey", n.volume)
    return now
end

function Client.tick()
    if Client.heliCount() > 0 then pcall(Client.heliTick, Wire.nowMs()) end
    if type(Client.adapters.tick) == "function" then return Client.adapters.tick() end
    local now = Wire.nowMs()
    if now < Client.nextAt then return 0 end
    Client.nextAt = now + 1000
    if #Client.queue > 0 then Client.drain(now) end
    if not Wire.on() then return 0 end
    local player = Client.player()
    if player == nil then return 0 end
    Client.homeTick(player, now)
    Client.policeTick(player, now)
    Client.oceanTick(player, now)
    Client.forestTick(player, now)
    Client.numbersTick(player, now)
    return 1
end

function Client.reset()
    Client.seen, Client.rings, Client.queue, Client.devices, Client.deviceCount = {}, {}, {}, {}, 0
    Client.seenCount = 0
    Client.scanned = nil
    Client.devicePos, Client.deviceCarried, Client.homeDays = {}, {}, {}
    Wire.state.stamps = {}
end

if type(Events) == "table" then
    local function onServerCommand(module, command, payload)
        if module == "ProjectALife" and command == "AudioWire" then Client.onEvent(payload) end
    end
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(onServerCommand) end
    if Events.OnFillWorldObjectContextMenu ~= nil then Events.OnFillWorldObjectContextMenu.Add(Client.onContext) end
    if Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(Client.reset) end
    if Events.OnTick ~= nil then
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeAudioWireClient", Client.tick)
        else Events.OnTick.Add(Client.tick) end
    end
end

return Client
