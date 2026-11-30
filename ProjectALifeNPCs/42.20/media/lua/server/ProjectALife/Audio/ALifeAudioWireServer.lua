require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Audio/ALifeAudioWire"
require "ProjectALife/Core/ALifePersistence"
require "ProjectALife/World/ALifeMetaDirector"

ProjectALife = ProjectALife or {}
ProjectALife.AudioWireClient = ProjectALife.AudioWireClient or {}

local Wire = ProjectALife.AudioWire

local Server = {
    adapters = {},
    nextCheckAtMs = 0,
    sequence = 0,
    fallback = nil,
    metrics = { checks = 0, sent = 0, shots = 0, screams = 0, church = 0, phones = 0, rings = 0, silenced = 0,
        refused = 0, heli = 0, doors = 0, townRefused = 0 },
}
ProjectALife.AudioWireServer = Server

function Server.fresh()
    return { phones = {}, done = {}, doneCount = 0, shotsHour = -1e9, screamHour = -1e9, churchHour = -1e9, phoneHour = -1e9 }
end

function Server.store()
    if type(Server.adapters.store) == "function" then return Server.adapters.store() end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.bucket) == "function" then
        local value = persistence.bucket("audioWire", Server.fresh())
        if type(value) == "table" then
            if type(value.phones) ~= "table" then value.phones = {} end
            if type(value.done) ~= "table" then value.done = {} end
            return value
        end
    end
    if Server.fallback == nil then Server.fallback = Server.fresh() end
    return Server.fallback
end

function Server.dirty()
    if type(Server.adapters.dirty) == "function" then return Server.adapters.dirty() end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function Server.players()
    if type(Server.adapters.players) == "function" then return Server.adapters.players() end
    local meta = ProjectALife.MetaDirector
    if meta ~= nil and type(meta.roster) == "function" then return meta.roster() end
    return {}
end

function Server.at(player)
    local x, y, z
    pcall(function() x, y, z = player:getX(), player:getY(), player:getZ() end)
    if x == nil then return nil end
    return { x = x, y = y, z = z or 0 }
end

function Server.broadcast(payload)
    if type(Server.adapters.broadcast) == "function" then return Server.adapters.broadcast(payload) ~= false end
    pcall(function()
        if type(isServer) ~= "function" or not isServer() then return end
        local online = getOnlinePlayers and getOnlinePlayers() or nil
        if online == nil then return end
        for index = 0, online:size() - 1 do
            sendServerCommand(online:get(index), "ProjectALife", "AudioWire", payload)
        end
    end)
    pcall(function()
        local client = ProjectALife.AudioWireClient
        if client ~= nil and type(client.onEvent) == "function" then client.onEvent(payload) end
    end)
    return true
end

function Server.send(cue, x, y, z, volume, heliId)
    if not Wire.cueAllowed(cue) or tonumber(x) == nil or tonumber(y) == nil then
        Server.metrics.refused = Server.metrics.refused + 1
        return false
    end
    local meta = ProjectALife.MetaSoundPolicy
    if meta ~= nil and not meta.allowsName(cue) then
        Server.metrics.refused = Server.metrics.refused + 1
        return false
    end
    Server.sequence = Server.sequence + 1
    local payload = {
        eventId = "aw:" .. cue .. ":" .. tostring(math.floor(Wire.nowMs())) .. ":" .. tostring(Server.sequence),
        cue = cue, x = math.floor(x), y = math.floor(y), z = math.floor(tonumber(z) or 0),
        volume = tonumber(volume), heliId = heliId,
    }
    Server.metrics.sent = Server.metrics.sent + 1
    return Server.broadcast(payload)
end

function Server.noise(x, y, z, radius, volume)
    if type(Server.adapters.addSound) == "function" then return Server.adapters.addSound(x, y, z, radius, volume) end
    pcall(function() addSound(nil, x, y, z, radius, volume) end)
end

function Server.pointFor(origin, minDistance, maxDistance)
    local n = Wire.n
    minDistance = minDistance or n.pointMin
    maxDistance = maxDistance or n.pointMax
    for _ = 1, n.pointTries do
        local radius = minDistance + (maxDistance - minDistance) * Wire.roll()
        local angle = Wire.roll() * math.pi * 2
        local x = math.floor(origin.x + math.cos(angle) * radius)
        local y = math.floor(origin.y + math.sin(angle) * radius)
        if Wire.townGate(x, y) then
            local source = ProjectALife.AudioSource
            if source == nil then return { x = x, y = y, z = 0 } end
            local point = source.distant(origin, { x = x, y = y, z = 0 }, true)
            if point ~= nil then return point end
        end
        Server.metrics.townRefused = Server.metrics.townRefused + 1
    end
    return nil
end

function Server.shots(player, origin, hours, store)
    if not Wire.on("audiowire_shots") then return false end
    local n = Wire.n.shots
    if hours - store.shotsHour < n.minGapHours or not Wire.chance(n.chancePct) then return false end
    local point = Server.pointFor(origin)
    if point == nil then return false end
    store.shotsHour = hours
    Server.dirty()
    Server.metrics.shots = Server.metrics.shots + 1
    return Server.send(Wire.pick("shots"), point.x, point.y, point.z, n.volume)
end

function Server.screams(player, origin, hours, store)
    if not Wire.on("audiowire_screams") then return false end
    local n = Wire.n.screams
    if hours - store.screamHour < n.minGapHours or not Wire.chance(n.chancePct) then return false end
    local point = Server.pointFor(origin)
    if point == nil then return false end
    store.screamHour = hours
    Server.dirty()
    Server.metrics.screams = Server.metrics.screams + 1
    return Server.send(Wire.screamPick(), point.x, point.y, point.z, n.volume)
end

function Server.rooms(bx, by, box)
    if type(Server.adapters.rooms) == "function" then return Server.adapters.rooms(bx, by, box) end
    local list = ArrayList.new()
    getWorld():getMetaGrid():getRoomsIntersecting(bx, by, box, box, list)
    return list
end

function Server.churches(origin)
    local n = Wire.n.church
    local half = math.floor(n.searchBox / 2)
    local ok, rooms = pcall(Server.rooms, math.floor(origin.x) - half, math.floor(origin.y) - half, n.searchBox)
    local found = {}
    if not ok or rooms == nil then return found end
    local count = math.min(rooms:size(), n.maxRooms)
    for index = 0, count - 1 do
        local def = rooms:get(index)
        local name = def ~= nil and type(def.getName) == "function" and def:getName() or nil
        if name ~= nil and Wire.isChurchName(name) then
            local x, y = def:getX(), def:getY()
            local dx, dy = x - origin.x, y - origin.y
            local distance = math.sqrt(dx * dx + dy * dy)
            local source = ProjectALife.AudioSource
            local based = source ~= nil and source.on() and source.inBase(x, y)
            if distance >= n.rangeMin and distance <= n.rangeMax and not based and Wire.townGate(x, y) then
                found[#found + 1] = { x = x, y = y, z = 0 }
            end
        end
    end
    return found
end

function Server.church(player, origin, hours, store)
    if not Wire.on("audiowire_church") then return false end
    local n = Wire.n.church
    if hours - store.churchHour < n.cooldownDays * 24 or not Wire.chance(n.chancePct) then return false end
    local found = Server.churches(origin)
    if #found == 0 then return false end
    local target = found[1 + math.floor(Wire.roll() * #found) % #found]
    store.churchHour = hours
    Server.dirty()
    Server.metrics.church = Server.metrics.church + 1
    Server.noise(target.x, target.y, target.z, n.pullRadius, n.pullVolume)
    return Server.send(Wire.pick("church"), target.x, target.y, target.z, n.volume)
end

function Server.key(x, y, z)
    return math.floor(x) .. ":" .. math.floor(y) .. ":" .. math.floor(z or 0)
end

function Server.corpses(origin)
    if type(Server.adapters.corpses) == "function" then return Server.adapters.corpses(origin) end
    local found = {}
    local radius = Wire.n.corpsePhone.scanRadius
    pcall(function()
        local cell = getCell()
        for dx = -radius, radius do
            for dy = -radius, radius do
                local square = cell:getGridSquare(math.floor(origin.x) + dx, math.floor(origin.y) + dy, math.floor(origin.z))
                local bodies = square ~= nil and square:getDeadBodys() or nil
                if bodies ~= nil and bodies:size() > 0 then
                    found[#found + 1] = { x = square:getX(), y = square:getY(), z = square:getZ() }
                end
            end
        end
    end)
    return found
end

function Server.activePhones(store)
    local count = 0
    for _ in pairs(store.phones) do count = count + 1 end
    return count
end

function Server.phoneRoll(origin, hours, store)
    if not Wire.on("audiowire_corpse_phone") then return false end
    if ProjectALife.Phones ~= nil and not ProjectALife.Phones.enabled() then return false end
    local meta = ProjectALife.MetaSoundPolicy
    if meta ~= nil and not meta.allowed("phones") then return false end
    local n = Wire.n.corpsePhone
    if hours - store.phoneHour < n.minGapHours or not Wire.chance(n.chancePct) then return false end
    if Server.activePhones(store) >= n.maxActive then return false end
    local found = Server.corpses(origin)
    if #found == 0 then return false end
    local spot = found[1 + math.floor(Wire.roll() * #found) % #found]
    local key = Server.key(spot.x, spot.y, spot.z)
    if store.phones[key] ~= nil or store.done[key] ~= nil then return false end
    local source = ProjectALife.AudioSource
    if source ~= nil and source.on() and source.inBase(spot.x, spot.y, source.squareAt(spot.x, spot.y, spot.z)) then
        return false
    end
    store.phoneHour = hours
    store.phones[key] = { x = spot.x, y = spot.y, z = spot.z, untilHour = hours + n.durationHours,
        cue = Wire.pick("phoneMobile"), nextAtMs = 0 }
    Server.metrics.phones = Server.metrics.phones + 1
    Server.dirty()
    return true
end

function Server.finishPhone(store, key, hours)
    store.phones[key] = nil
    if store.doneCount >= 300 then
        store.done, store.doneCount = {}, 0
    end
    store.done[key] = hours
    store.doneCount = store.doneCount + 1
    Server.dirty()
end

function Server.phoneTick(now, hours, store, players)
    local n = Wire.n.corpsePhone
    local expired
    for key, phone in pairs(store.phones) do
        if hours >= phone.untilHour then
            expired = expired or {}
            expired[#expired + 1] = key
        elseif now >= (phone.nextAtMs or 0) then
            for _, player in ipairs(players) do
                local at = Server.at(player)
                if at ~= nil then
                    local dx, dy = at.x - phone.x, at.y - phone.y
                    if dx * dx + dy * dy <= 3600 then
                        phone.nextAtMs = now + n.ringEveryMs
                        Server.metrics.rings = Server.metrics.rings + 1
                        Server.noise(phone.x, phone.y, phone.z, n.noiseRadius, n.noiseVolume)
                        Server.send(phone.cue, phone.x, phone.y, phone.z, n.volume)
                        break
                    end
                end
            end
        end
    end
    if expired ~= nil then
        for _, key in ipairs(expired) do Server.finishPhone(store, key, hours) end
    end
end

function Server.giveItem(player)
    if type(Server.adapters.giveItem) == "function" then return Server.adapters.giveItem(player) end
    local ok = false
    pcall(function()
        local inventory = player:getInventory()
        local item = inventory:AddItem("Base.CordlessPhone")
        if item ~= nil and type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
            sendAddItemToContainer(inventory, item)
        end
        ok = item ~= nil
    end)
    return ok
end

function Server.silence(player, args)
    if type(args) ~= "table" or not Wire.on("audiowire_corpse_phone") then return false end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
    if x == nil or y == nil then return false end
    local store = Server.store()
    local key = Server.key(x, y, z)
    local phone = store.phones[key]
    if phone == nil then return false end
    local at = Server.at(player)
    local reach = Wire.n.corpsePhone.reach + 2
    if at == nil or (at.x - phone.x) ^ 2 + (at.y - phone.y) ^ 2 > reach * reach then return false end
    Server.finishPhone(store, key, Wire.hours())
    Server.metrics.silenced = Server.metrics.silenced + 1
    if args.take == true then Server.giveItem(player) end
    return true
end

function Server.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "AudioWirePhone" then return end
    pcall(Server.silence, player, args)
end

function Server.heliBurst(flight)
    if type(flight) ~= "table" or not Wire.on("audiowire_heli_guns") then return false end
    local now = Wire.nowMs()
    if not Wire.stamp("heli:" .. tostring(flight.id), now, Wire.n.heli.burstGapMs) then return false end
    local cue = Wire.heliCue(flight.model)
    if cue == nil or tonumber(flight.x) == nil or tonumber(flight.y) == nil then return false end
    Server.metrics.heli = Server.metrics.heli + 1
    return Server.send(cue, flight.x, flight.y, tonumber(flight.heightM) or 0, Wire.n.heli.volume, Wire.on("heligun_audio_follow") and tostring(flight.id) or nil)
end

function Server.heliDoor(flight, opening)
    if type(flight) ~= "table" or not Wire.on("audiowire_heli_doors") then return false end
    if tonumber(flight.x) == nil or tonumber(flight.y) == nil then return false end
    Server.metrics.doors = Server.metrics.doors + 1
    return Server.send(opening and "VehicleDoorOpen" or "VehicleDoorClose", flight.x, flight.y, 0, 1)
end

function Server.tick()
    if not Wire.mayRoll() or not Wire.on() then return 0 end
    local now = Wire.nowMs()
    local players = Server.players()
    if #players == 0 then return 0 end
    local hours = Wire.hours()
    local store = Server.store()
    Server.phoneTick(now, hours, store, players)
    if now < Server.nextCheckAtMs then return 0 end
    Server.nextCheckAtMs = now + Wire.n.checkMs
    Server.metrics.checks = Server.metrics.checks + 1
    local player = players[1 + math.floor(Wire.roll() * #players) % #players]
    local origin = Server.at(player)
    if origin == nil then return 0 end
    local fired = 0
    if Server.shots(player, origin, hours, store) then fired = fired + 1 end
    if Server.screams(player, origin, hours, store) then fired = fired + 1 end
    if Server.church(player, origin, hours, store) then fired = fired + 1 end
    Server.phoneRoll(origin, hours, store)
    return fired
end

function Server.debug(kind, player)
    local origin = Server.at(player)
    if origin == nil then return false, "no_player" end
    local hours = Wire.hours()
    local store = Server.store()
    if kind == "shots" then
        store.shotsHour = -1e9
        local point = Server.pointFor(origin) or { x = origin.x + 200, y = origin.y, z = 0 }
        return Server.send(Wire.pick("shots"), point.x, point.y, point.z, 1)
    elseif kind == "screams" then
        local point = Server.pointFor(origin) or { x = origin.x + 200, y = origin.y, z = 0 }
        return Server.send(Wire.screamPick(), point.x, point.y, point.z, 1)
    elseif kind == "church" then
        local found = Server.churches(origin)
        local target = found[1] or { x = origin.x + 150, y = origin.y, z = 0 }
        Server.noise(target.x, target.y, target.z, Wire.n.church.pullRadius, Wire.n.church.pullVolume)
        return Server.send(Wire.pick("church"), target.x, target.y, target.z, 1)
    elseif kind == "phone" then
        local found = Server.corpses(origin)
        local spot = found[1] or { x = origin.x + 3, y = origin.y, z = origin.z }
        local key = Server.key(spot.x, spot.y, spot.z)
        store.done[key] = nil
        store.phones[key] = { x = spot.x, y = spot.y, z = spot.z, untilHour = hours + Wire.n.corpsePhone.durationHours,
            cue = Wire.pick("phoneMobile"), nextAtMs = 0 }
        Server.dirty()
        return true, key
    end
    return false, "unknown_kind"
end

if type(Events) == "table" and Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then
    Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Server.onClientCommand", Server.onClientCommand) or Server.onClientCommand)
end

return Server
