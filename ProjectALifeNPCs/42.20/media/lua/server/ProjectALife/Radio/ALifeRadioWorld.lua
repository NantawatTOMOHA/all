require "ProjectALife/Eggs/ALifeEggWorld"
require "ProjectALife/Radio/ALifeRadioRules"

ProjectALife = ProjectALife or {}

local World = {
    KEY = "radioEvents",
    keepOut = 40,
    rooms = {
        house = { "bedroom", "kitchen", "livingroom" },
        gas = { "gasstore", "gasstation" },
        farm = { "farmstorage", "barn" },
        warehouse = { "warehouse" },
        medical = { "medical" },
    },
    metrics = { places = 0, placeMiss = 0, spawnAsked = 0, dressed = 0, named = 0, spoke = 0, given = 0, taken = 0 },
}
ProjectALife.RadioWorld = World

function World.eggs() return ProjectALife.EggWorld end

function World.nowMs() return World.eggs().nowMs() end
function World.hours() return World.eggs().hours() end
function World.random() return World.eggs().random() end
function World.players() return World.eggs().players() end
function World.entryFor(player) return World.eggs().entryFor(player) end

function World.keyOf(player)
    local entry = World.entryFor(player)
    return entry ~= nil and entry.key or nil
end

function World.isDead(player)
    local dead = true
    pcall(function() dead = player:isDead() == true end)
    return dead
end

function World.safety(entry) return World.eggs().safety(entry, World.keepOut) end

function World.frequency()
    local channel = ProjectALife.RadioChannel
    if channel ~= nil and type(channel.frequency) == "function" then return channel.frequency() end
    return ProjectALife.RadioRules.defaults.fieldFrequency
end

function World.deviceFacts(player)
    local Fx = ProjectALife.SafehouseFx
    local facts = {}
    if Fx == nil or type(Fx.carried) ~= "function" then return facts end
    local found, seen = {}, {}
    Fx.carried(player, found, seen)
    local px, py, pz = Fx.position(player)
    local reach = ProjectALife.RadioReach
    local strict = reach ~= nil and reach.on("radio2_tuned")
    local radius = strict and reach.numbers.placedRadius or 12
    if px ~= nil and type(Fx.worldDevices) == "function" and type(Fx.addCandidate) == "function" then
        for _, device in ipairs(Fx.worldDevices() or {}) do
            if not strict or Fx.isKind(device, "IsoWaveSignal") then Fx.addCandidate(found, seen, device, "world", 3, px, py, pz, radius) end
        end
    end
    for _, candidate in ipairs(found) do facts[#facts + 1] = World.factsOf(Fx, candidate, pz) end
    return facts
end

function World.factsOf(Fx, candidate, pz)
    local data, device = candidate.data, candidate.device
    local full = tostring(Fx.ask(device, "getFullType") or "")
    local kind = "other"
    if candidate.kind == "world" or Fx.isKind(device, "IsoWaveSignal") then kind = "ham"
    elseif string.find(full, "WalkieTalkie", 1, true) ~= nil or string.find(full, "ManPackRadio", 1, true) ~= nil then kind = "walkie"
    elseif string.find(full, "HamRadio", 1, true) ~= nil then kind = "ham" end
    return {
        name = full ~= "" and full or kind, kind = kind,
        on = Fx.ask(data, "getIsTurnedOn") == true,
        battery = Fx.ask(data, "getIsBatteryPowered") == true,
        power = tonumber(Fx.ask(data, "getPower")) or 0,
        powered = Fx.ask(data, "canBePoweredHere") == true,
        twoWay = Fx.ask(data, "getIsTwoWay") == true,
        micMuted = Fx.ask(data, "getMicIsMuted") == true,
        min = tonumber(Fx.ask(data, "getMinChannelRange")), max = tonumber(Fx.ask(data, "getMaxChannelRange")),
        television = Fx.ask(data, "getIsTelevision") == true,
        channel = tonumber(Fx.ask(data, "getChannel")), volume = tonumber(Fx.ask(data, "getDeviceVolume")),
        where = candidate.kind, dist = candidate.dist, dz = candidate.z ~= nil and pz ~= nil and candidate.z - pz or 0,
    }
end


function World.farFromTrouble(entry, point)
    local egg = World.eggs()
    local policy = ProjectALife.SpawnPolicy
    if policy ~= nil and type(policy.inPlayerBase) == "function" then
        local ok, inside = pcall(policy.inPlayerBase, { x = point.x, y = point.y, z = 0 }, World.keepOut)
        if ok and inside then return false, "in_base" end
    end
    if egg.nearOutpost(point.x, point.y, World.keepOut) then return false, "near_outpost" end
    if egg.nearEncounter(point.x, point.y, World.keepOut, nil) then return false, "near_encounter" end
    return true
end

function World.roomPoints(entry, rule, kind)
    local POI = ProjectALife.POI
    if POI == nil or type(POI.search) ~= "function" then return {} end
    local wanted = World.rooms[kind]
    if kind == "warehouse" or kind == "medical" then wanted = { kind } end
    local rows = POI.search(entry.x, entry.y, rule.max, wanted)
    local list = {}
    for _, row in ipairs(rows) do
        local dx, dy = row.x - entry.x, row.y - entry.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d >= rule.min and d <= rule.max and (tonumber(row.z) or 0) == 0 then
            list[#list + 1] = { x = row.x, y = row.y, z = 0, kind = kind, room = row.name }
            if #list >= 24 then break end
        end
    end
    return list
end

function World.roadPoint(entry, rule)
    local director = ProjectALife.EncounterDirector
    if director == nil or type(director.roadPointNear) ~= "function" then return nil end
    local ok, point = pcall(director.roadPointNear, entry.x, entry.y, rule.min, rule.max)
    if ok and type(point) == "table" and point.x ~= nil then return { x = point.x, y = point.y, z = 0, kind = "road" } end
    return nil
end

function World.place(entry, def)
    World.metrics.places = World.metrics.places + 1
    local last = "no_place"
    for _, kind in ipairs(def.place.kinds) do
        local candidates
        if kind == "road" then
            local point = World.roadPoint(entry, def.place)
            candidates = point ~= nil and { point } or {}
        else
            candidates = World.roomPoints(entry, def.place, kind)
        end
        local count = #candidates
        if count > 0 then
            local start = math.floor(World.random() * count)
            for step = 0, count - 1 do
                local point = candidates[(start + step) % count + 1]
                local ok, why = World.farFromTrouble(entry, point)
                if ok then return point end
                last = why
            end
        end
    end
    World.metrics.placeMiss = World.metrics.placeMiss + 1
    return nil, last
end


function World.square(x, y)
    return World.eggs().squareAt(x, y, 0)
end

function World.visible(x, y)
    local pressure = ProjectALife.WorldPressure
    if pressure == nil or type(pressure.inSight) ~= "function" then return false end
    local ok, seen = pcall(pressure.inSight, x, y, 0)
    return ok and seen == true
end

function World.slots(point, count)
    local slots, taken = {}, {}
    local loaded = false
    for radius = 2, 9 do
        for dx = -radius, radius do
            for dy = -radius, radius do
                if math.max(math.abs(dx), math.abs(dy)) == radius and #slots < count then
                    local x, y = math.floor(point.x) + dx, math.floor(point.y) + dy
                    local square = World.square(x, y)
                    if square ~= nil then
                        loaded = true
                        local free = false
                        pcall(function()
                            free = square:isFree(false) == true and square:TreatAsSolidFloor() == true and square:isOutside() == true
                        end)
                        local key = math.floor(x / 2) .. "," .. math.floor(y / 2)
                        if free and not taken[key] then
                            taken[key] = true
                            slots[#slots + 1] = { x = x + 0.5, y = y + 0.5, z = 0 }
                        end
                    end
                end
            end
        end
        if #slots >= count then break end
    end
    if not loaded then return nil, "unloaded" end
    if #slots < count then return nil, "no_slots" end
    return slots
end

function World.profileSet()
    if World.profiles ~= nil then return World.profiles end
    local set = {}
    local catalog = ProjectALife.Catalog
    local current = catalog ~= nil and (catalog.current or (type(catalog.load) == "function" and catalog.load())) or nil
    for _, profile in ipairs(current and current.npcOrder or {}) do set[profile.id] = true end
    World.profiles = set
    return set
end

function World.profileFor(member)
    if World.profileSet()[member.profile] then return member.profile end
    local service = ProjectALife.DebugService
    if service ~= nil and type(service.hostileProfileIds) == "function" then
        local ok, ids = pcall(service.hostileProfileIds, 1, math.floor(World.nowMs()), member.faction, true, true)
        if ok and type(ids) == "table" and ids[1] ~= nil then return ids[1] end
    end
    return nil
end

function World.spawnCast(entry, inst, onDone)
    local service = ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" or type(service.watchGroup) ~= "function" then
        return false, "no_service"
    end
    local cast = inst.def.cast
    local slots, why = World.slots(inst.place, #cast)
    if slots == nil then return false, why end
    for _, slot in ipairs(slots) do
        if World.visible(slot.x, slot.y) then return false, "seen" end
    end
    local ids = {}
    for index, member in ipairs(cast) do
        ids[index] = World.profileFor(member)
        if ids[index] == nil then return false, "no_profile" end
    end
    World.metrics.spawnAsked = World.metrics.spawnAsked + 1
    local requestId = "radio:" .. inst.id .. ":" .. tostring(math.floor(World.nowMs()))
    local hostile = cast[1].hostile == true
    local ok, reason = service.spawnEncounter(entry.player, {
        requestId = requestId, origin = "director", count = #ids, profileIds = ids,
        x = inst.place.x, y = inst.place.y, z = 0, distance = 0, separation = 2, radius = 10,
        mode = "guard", stance = "guard", slots = slots, animation = "normal", startGroup = true,
        hostileOverride = false, playerStance = hostile and "careful" or "friendly", playerKeepOut = 0,
        careful = hostile and { warnRadius = 12, closeRadius = 6, contactRadius = 2.5, contactHoldMs = 3000 } or nil,
        adminPick = true, encounterPersistent = false, encounterId = "radio_event",
    }, true)
    if not ok then return false, reason or "spawn_refused" end
    local watched = service.watchGroup(requestId, function(outcome)
        local uids = type(outcome) == "table" and outcome.actorUids or nil
        if type(uids) ~= "table" or #uids == 0 then
            onDone({ ok = false, reason = "spawn_failed" })
            return
        end
        local list = {}
        for index, uid in ipairs(uids) do
            list[index] = uid
            local member = cast[index] or cast[#cast]
            World.name(uid, inst, member)
        end
        onDone({ ok = true, uids = list })
    end)
    if watched ~= true then return false, "watch_failed" end
    return true
end

function World.name(uid, inst, member)
    local egg = World.eggs()
    local first, last = string.match(member.name, "^(%S+)%s+(.+)$")
    first = first or member.name
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and registry.read(uid) or nil
    if record ~= nil then
        local ok = pcall(registry.update, uid, record.revision, function(row)
            row.memory = type(row.memory) == "table" and row.memory or {}
            row.memory.personFirst, row.memory.personLast = first, last or ""
            row.memory.radioCast = { event = inst.def.id, key = member.key, run = inst.id }
        end)
        if ok then World.metrics.named = World.metrics.named + 1 end
    end
    if member.outfit ~= nil or member.weapon ~= nil then
        if egg.dress(uid, { outfit = member.outfit, weapon = member.weapon }) then World.metrics.dressed = World.metrics.dressed + 1 end
    end
end

function World.indexOf(inst, who)
    for index, member in ipairs(inst.def.cast) do
        if member.key == who then return index end
    end
    return nil
end

function World.speak(entry, inst, who, text, name)
    local index = World.indexOf(inst, who)
    local uid = index ~= nil and inst.uids[index] or nil
    if uid == nil then return false end
    local talk, speech = ProjectALife.Talk, ProjectALife.Speech
    local shell = talk ~= nil and type(talk.shellFor) == "function" and talk.shellFor(uid) or nil
    local done = false
    if shell ~= nil and speech ~= nil and type(speech.say) == "function" then
        local ran, said = pcall(speech.say, shell, text, { face = entry.player, earshot = 45 })
        done = ran
        if ran and said == false and ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_radiosay") == true then done = false end
    end
    if not done then done = World.eggs().say(entry, uid, text) == true end
    if done then World.metrics.spoke = World.metrics.spoke + 1 end
    return done
end

function World.turn(entry, inst)
    local careful = ProjectALife.ModuleCareful
    local registry = ProjectALife.ActorRegistry
    if careful == nil or type(careful.turnGroup) ~= "function" or registry == nil then return false end
    local talk = ProjectALife.Talk
    for _, uid in ipairs(inst.uids) do
        local record = registry.read(uid)
        if record ~= nil and record.lifecycle ~= "dead" then
            local shell = talk ~= nil and type(talk.shellFor) == "function" and talk.shellFor(uid) or nil
            return pcall(careful.turnGroup, record, shell, entry.player, true)
        end
    end
    return false
end

function World.purge(uids, reason)
    local service = ProjectALife.DebugService
    local registry = ProjectALife.ActorRegistry
    local count = 0
    if service == nil or registry == nil or type(service.purgeActor) ~= "function" then return 0 end
    for _, uid in ipairs(uids or {}) do
        local record = registry.read(uid)
        if record ~= nil and record.lifecycle ~= "dead" then
            if pcall(service.purgeActor, record, reason or "radio") then count = count + 1 end
        end
    end
    return count
end

function World.positions(uids) return World.eggs().positions(uids) end

function World.placeProps(point, def) return World.eggs().placeProps(point, def) end

function World.removeProp(handle)
    if handle.kit ~= nil then return World.removeKit(handle.kit) end
    if World.eggs().squareAt(handle.x, handle.y, handle.z) == nil then return false end
    World.eggs().removeHandle(handle)
    return true
end

function World.buildKit(name, point, key)
    local kit = ProjectALife.SceneKit
    if kit == nil or type(kit.build) ~= "function" then return nil end
    local heading = World.random() * 2 * math.pi
    local ok, done = pcall(kit.build, name, { x = math.floor(point.x), y = math.floor(point.y), z = 0 }, heading, key, nil)
    if ok and done == true then return key end
    return nil
end

function World.removeKit(key)
    local kit = ProjectALife.SceneKit
    if kit == nil or type(kit.remove) ~= "function" then return true end
    local ok, done, why = pcall(kit.remove, key)
    if not ok then return false end
    return done == true or why == "scene_not_found"
end


function World.give(player, list)
    local inventory
    pcall(function() inventory = player:getInventory() end)
    if inventory == nil then return 0 end
    local count = 0
    for _, pair in ipairs(list or {}) do
        for _ = 1, pair[2] or 1 do
            local ok, item = pcall(inventory.AddItem, inventory, pair[1])
            if ok and item ~= nil then
                count = count + 1
                if type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
                    pcall(sendAddItemToContainer, inventory, item)
                end
            end
        end
    end
    World.metrics.given = World.metrics.given + count
    return count
end

function World.hasItems(player, list)
    local ok, inventory = pcall(function() return player:getInventory() end)
    if not ok or inventory == nil then return false end
    for _, pair in ipairs(list) do
        local have = 0
        pcall(function() have = tonumber(inventory:getCountTypeRecurse(pair[1])) or 0 end)
        if have < (pair[2] or 1) then return false end
    end
    return true
end

function World.takeItems(player, list)
    local ok, inventory = pcall(function() return player:getInventory() end)
    if not ok or inventory == nil then return false end
    for _, pair in ipairs(list) do
        for _ = 1, pair[2] or 1 do
            local item = nil
            pcall(function() item = inventory:getFirstTypeRecurse(pair[1]) end)
            if item == nil then return false end
            pcall(function()
                local container = item:getContainer() or inventory
                container:Remove(item)
                if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
                    sendRemoveItemFromContainer(container, item)
                end
            end)
            World.metrics.taken = World.metrics.taken + 1
        end
    end
    return true
end

function World.playerKey(player)
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.playerKey) == "function" then
        local ok, key = pcall(reputation.playerKey, player)
        if ok and key ~= nil then return tostring(key) end
    end
    return nil
end

function World.repDeed(player, faction, deed, token)
    local standing = ProjectALife.Standing
    local key = World.playerKey(player)
    if standing == nil or key == nil or type(standing.onDeed) ~= "function" then return false end
    local ok, done = pcall(standing.onDeed, deed, key, faction, nil, tostring(token))
    return ok and done == true
end

function World.repProvoke(player, faction)
    local reputation = ProjectALife.Reputation
    if reputation == nil or type(reputation.onPlayerProvoked) ~= "function" then return false end
    return pcall(reputation.onPlayerProvoked, player, faction)
end

function World.spawnZombies(point, count, radius)
    if type(addZombiesInOutfit) ~= "function" or point == nil then return 0, {} end
    local plus = ProjectALife.RadioPlus
    local low, high = plus.data.hordeRingMin, tonumber(radius) or plus.data.hordeRingMax
    if high <= low then high = low + 2 end
    local made, handles = 0, {}
    for index = 1, count do
        local angle = World.random() * 6.2832
        local reach = low + World.random() * (high - low)
        local x, y = math.floor(point.x + math.cos(angle) * reach), math.floor(point.y + math.sin(angle) * reach)
        local square = World.square(x, y)
        local free = false
        if square ~= nil then pcall(function() free = square:TreatAsSolidFloor() == true and square:isOutside() == true end) end
        if free then
            local ok, list = pcall(addZombiesInOutfit, x, y, math.floor(point.z or 0), 1, nil, 50)
            if ok then
                made = made + 1
                if list ~= nil and type(list.size) == "function" and list:size() > 0 then handles[#handles + 1] = list:get(0) end
            end
        end
    end
    return made, handles
end

function World.dropZombies(handles, entry, keepNear)
    local guard = ProjectALife.OrphanGuard
    local dropped, kept = 0, 0
    for _, zombie in ipairs(handles or {}) do
        local alive, near = false, false
        pcall(function()
            alive = type(zombie.isDead) == "function" and zombie:isDead() ~= true
            if alive and entry ~= nil then
                local dx, dy = zombie:getX() - entry.x, zombie:getY() - entry.y
                near = dx * dx + dy * dy <= keepNear * keepNear
            end
        end)
        if alive then
            if near or guard == nil or type(guard.dropBody) ~= "function" then kept = kept + 1
            elseif guard.dropBody(zombie) then dropped = dropped + 1 end
        end
    end
    return dropped, kept
end

function World.noise(x, y, z)
    if type(addSound) ~= "function" then return false end
    local plus = ProjectALife.RadioPlus
    return pcall(addSound, nil, math.floor(x), math.floor(y), math.floor(z or 0), plus.data.lureRadius, plus.data.lureVolume)
end

function World.tipOff(player)
    local director = ProjectALife.RaidDirector
    if director == nil or type(director.tipOff) ~= "function" then return false end
    local ok, result = pcall(director.tipOff, player)
    return ok and result == true
end

function World.missionSync(player)
    local missions = ProjectALife.MissionService
    if missions ~= nil and type(missions.sync) == "function" then pcall(missions.sync, player) end
end


function World.send(player, command, payload)
    local channel = ProjectALife.AnswerChannel
    if channel == nil or type(channel.send) ~= "function" then return false end
    return channel.send(player, command, payload) == true
end

function World.ask(entry, inst, payload) return World.send(entry.player, "standoffAsk", payload) end

function World.closeAsk(entry, inst, reason, id)
    if entry == nil or id == nil then return false end
    return World.send(entry.player, "standoffAskClose", { id = id, reason = reason })
end

function World.card(entry, payload)
    if entry == nil then return false end
    return World.send(entry.player, "radioCard", payload)
end

function World.air(inst, rendered)
    local channel = ProjectALife.RadioChannel
    if channel == nil or type(channel.air) ~= "function" then return false end
    return channel.air(inst, rendered)
end

function World.airIdle(inst, rendered)
    local channel = ProjectALife.RadioChannel
    if channel == nil or type(channel.air) ~= "function" then return false end
    return channel.air(inst, rendered, true)
end

function World.band(entry, payload)
    if entry == nil then return false end
    return World.send(entry.player, "radioBand", payload)
end

function World.clock()
    local hour = 12
    local pz = getGameTime and getGameTime() or nil
    if pz ~= nil and type(pz.getHour) == "function" then hour = tonumber(pz:getHour()) or 12 end
    return hour, World.eggs().weather()
end

function World.airEnd(inst)
    local channel = ProjectALife.RadioChannel
    if channel ~= nil and type(channel.release) == "function" then channel.release(inst) end
end


function World.load()
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.getWorldValue) ~= "function" then return nil end
    return registry.getWorldValue(World.KEY)
end

function World.save(state)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.setWorldValue) ~= "function" then return false end
    return registry.setWorldValue(World.KEY, state) == true
end

function World.log(text) print(text) end

function World.adapters()
    return {
        nowMs = World.nowMs, hours = World.hours, random = World.random, players = World.players, entryFor = World.entryFor,
        keyOf = World.keyOf, isDead = World.isDead, safety = World.safety, frequency = World.frequency,
        deviceFacts = World.deviceFacts, place = World.place, spawnCast = World.spawnCast, speak = World.speak,
        turn = World.turn, purge = World.purge, positions = World.positions, placeProps = World.placeProps,
        removeProp = World.removeProp, buildKit = World.buildKit, removeKit = World.removeKit, give = World.give,
        hasItems = World.hasItems, takeItems = World.takeItems, repDeed = World.repDeed, repProvoke = World.repProvoke,
        missionSync = World.missionSync, ask = World.ask, closeAsk = World.closeAsk, card = World.card, air = World.air,
        airEnd = World.airEnd, airIdle = World.airIdle, band = World.band, clock = World.clock, load = World.load, save = World.save, log = World.log,
        noise = World.noise, spawnZombies = World.spawnZombies, dropZombies = World.dropZombies, tipOff = World.tipOff,
    }
end

return World
