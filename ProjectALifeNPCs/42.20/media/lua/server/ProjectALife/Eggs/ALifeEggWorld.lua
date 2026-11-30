ProjectALife = ProjectALife or {}

local World = {
    KEY = "easterEggs",
    metrics = { spawnAsked = 0, spawnRefused = 0, dressed = 0, dressFailed = 0, propsPlaced = 0, propsFailed = 0,
        propsRemoved = 0, anchors = 0, gestures = 0, retired = 0 },
    gestureAt = {},
    goalAt = {},
    danceAt = {},
    danceIndex = {},
}
ProjectALife.EggWorld = World

World.dance = { "wave", "thumbs_up", "yes", "shout", "shrug", "tired" }

function World.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function World.hours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function World.random()
    if type(ZombRand) == "function" then return ZombRand(10000) / 10000 end
    return 0.5
end

function World.isMultiplayer()
    return type(isMultiplayer) == "function" and isMultiplayer() == true
end

function World.keyOf(player)
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.playerKey) == "function" then
        local key = speech.playerKey(player)
        if key ~= nil then return tostring(key) end
    end
    return "sp"
end

function World.players()
    local result = {}
    pcall(function()
        local locator = ProjectALife.PlayerLocator
        if locator == nil then return end
        for _, player in ipairs(locator.list()) do
            local at = locator.position(player)
            if at ~= nil then
                result[#result + 1] = { player = player, key = World.keyOf(player), x = at.x, y = at.y, z = at.z }
            end
        end
    end)
    return result
end

function World.entryFor(player)
    for _, entry in ipairs(World.players()) do
        if entry.player == player then return entry end
    end
    return nil
end

function World.weather()
    local weather = "clear"
    pcall(function()
        if type(getClimateManager) ~= "function" then return end
        local climate = getClimateManager()
        if climate == nil then return end
        local rain = type(climate.getPrecipitationIntensity) == "function" and tonumber(climate:getPrecipitationIntensity()) or 0
        local snow = type(climate.getSnowStrength) == "function" and tonumber(climate:getSnowStrength()) or 0
        local fog = type(climate.getFogIntensity) == "function" and tonumber(climate:getFogIntensity()) or 0
        local clouds = type(climate.getCloudIntensity) == "function" and tonumber(climate:getCloudIntensity()) or 0
        local storm = type(climate.getIsThunderStorming) == "function" and climate:getIsThunderStorming() == true
        if storm then weather = "storm"
        elseif snow > 0.2 then weather = "snow"
        elseif rain > 0.15 then weather = "rain"
        elseif fog > 0.3 then weather = "fog"
        elseif clouds > 0.5 then weather = "cloudy" end
    end)
    return weather
end

function World.countZombies(entry, radius)
    local count = 0
    pcall(function()
        local cell = getCell()
        local list = cell ~= nil and cell:getZombieList() or nil
        if list == nil then return end
        local r2 = radius * radius
        for index = 0, list:size() - 1 do
            local z = list:get(index)
            if z ~= nil and not z:isDead() and z:getModData().ProjectALifeUID == nil then
                local dx, dy = z:getX() - entry.x, z:getY() - entry.y
                if dx * dx + dy * dy <= r2 then count = count + 1 end
            end
        end
    end)
    return count
end

function World.areaTags(entry)
    local tags = {}
    pcall(function()
        local cell = getCell()
        local square = cell ~= nil and cell:getGridSquare(math.floor(entry.x), math.floor(entry.y), math.floor(entry.z)) or nil
        if square == nil then return end
        if square:isOutside() == true then tags.outdoors = true else tags.indoors = true end
        local road = ProjectALife.Road
        if road ~= nil and type(road.isRoadSquare) == "function" and road.isRoadSquare(square) then tags.road = true end
        if tags.outdoors and square:getBuilding() == nil then tags.open = true end
        local regions = ProjectALife.TownRegions
        if regions ~= nil and type(regions.at) == "function" and regions.at({ x = entry.x, y = entry.y }) ~= nil then tags.town = true end
        if type(square.getZone) == "function" then
            local zone = square:getZone()
            local kind = zone ~= nil and type(zone.getType) == "function" and tostring(zone:getType()) or ""
            if string.find(kind, "Forest", 1, true) ~= nil then tags.forest = true end
        end
    end)
    return tags
end

function World.playerState(entry)
    local state = "foot"
    pcall(function()
        if entry.player:getVehicle() ~= nil then state = "car" return end
        local policy = ProjectALife.SpawnPolicy
        if policy ~= nil and policy.inPlayerBase({ x = entry.x, y = entry.y, z = entry.z }, 0) then state = "base" end
    end)
    return state
end

function World.lastShotMs(entry)
    local at = 0
    pcall(function() at = tonumber(entry.player:getModData().ProjectALifeLastShotAtMs) or 0 end)
    return at
end

function World.context(entry, hours)
    local hour = 12
    pcall(function() hour = getGameTime():getTimeOfDay() end)
    local survived = 0
    pcall(function() survived = entry.player:getHoursSurvived() / 24 end)
    local state = World.playerState(entry)
    local shotAge = World.nowMs() - World.lastShotMs(entry)
    local zombies = World.countZombies(entry, 25)
    return {
        day = math.floor(hours / 24), hour = hour, weather = World.weather(), area = World.areaTags(entry),
        playerState = state, daysSurvived = survived, zombiesNear = zombies,
        combatNear = shotAge < 30000 or World.countZombies(entry, 10) > 0,
        inBase = state == "base",
    }
end

function World.nearOutpost(x, y, radius)
    local registry = ProjectALife.OutpostRegistry
    if registry == nil or type(registry.list) ~= "function" then return false end
    local found = false
    pcall(function()
        for _, site in ipairs(registry.list()) do
            local dx, dy = (tonumber(site.x) or 0) - x, (tonumber(site.y) or 0) - y
            if dx * dx + dy * dy <= radius * radius then found = true return end
        end
    end)
    return found
end

function World.nearEncounter(x, y, radius, skipGroup)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.each) ~= "function" then return false end
    local found = false
    pcall(function()
        registry.each(function(record)
            local memory = type(record.memory) == "table" and record.memory or {}
            local at = record.worldPosition
            if record.lifecycle == "active" and memory.encounterId ~= nil and memory.egg == nil
                    and memory.groupId ~= skipGroup and type(at) == "table" then
                local dx, dy = (tonumber(at.x) or 0) - x, (tonumber(at.y) or 0) - y
                if dx * dx + dy * dy <= radius * radius then found = true return true end
            end
            return false
        end)
    end)
    return found
end

function World.talking(entry)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.states) ~= "table" then return false end
    local prefix = tostring(entry.key) .. ":"
    for key, state in pairs(talk.states) do
        if type(state) == "table" and state.menuOpen == true and string.sub(tostring(key), 1, #prefix) == prefix then return true end
    end
    return false
end

function World.safety(entry, keepOut)
    local reason
    pcall(function()
        local player = entry.player
        if player:isDead() then reason = "player_dead" return end
        local car = player:getVehicle()
        if car ~= nil and math.abs(tonumber(car:getCurrentSpeedKmHour()) or 0) > 6 then reason = "driving_fast" return end
        if World.nowMs() - World.lastShotMs(entry) < 30000 or World.countZombies(entry, 10) > 0 then reason = "combat" return end
        if World.talking(entry) then reason = "in_talk" return end
        local policy = ProjectALife.SpawnPolicy
        if policy ~= nil and policy.inPlayerBase({ x = entry.x, y = entry.y, z = entry.z }, keepOut) then reason = "in_base" return end
        if World.nearOutpost(entry.x, entry.y, keepOut) then reason = "near_outpost" return end
        if World.nearEncounter(entry.x, entry.y, keepOut, nil) then reason = "near_encounter" end
    end)
    return reason
end

function World.ringPoint(entry, low, high)
    local angle = World.random() * 2 * math.pi
    local distance = low + World.random() * (high - low)
    return { x = math.floor(entry.x + math.cos(angle) * distance), y = math.floor(entry.y + math.sin(angle) * distance), z = 0 }
end

function World.sitePoint(entry, def, try)
    local low, high = def.site.minDist, def.site.maxDist
    if def.site.ground == "road" and try <= 2 then
        local director = ProjectALife.EncounterDirector
        if director ~= nil and type(director.roadPointNear) == "function" then
            local ok, point = pcall(director.roadPointNear, entry.x, entry.y, low, high)
            if ok and type(point) == "table" then return point end
        end
    end
    return World.ringPoint(entry, low, high)
end

function World.siteFacts(entry, def, point, keepOut)
    local facts = { loaded = false, free = false }
    pcall(function()
        local cell = getCell()
        local square = cell ~= nil and cell:getGridSquare(math.floor(point.x), math.floor(point.y), 0) or nil
        if square == nil then return end
        facts.loaded = true
        facts.free = square:isFree(false) == true and square:TreatAsSolidFloor() == true
        facts.outdoor = square:isOutside() == true and square:getBuilding() == nil
        local road = ProjectALife.Road
        facts.road = road ~= nil and type(road.isRoadSquare) == "function" and road.isRoadSquare(square) == true
        facts.open = facts.outdoor == true and not facts.road
        local pressure = ProjectALife.WorldPressure
        facts.visible = pressure ~= nil and type(pressure.inSight) == "function" and pressure.inSight(point.x, point.y, 0) == true
        local policy = ProjectALife.SpawnPolicy
        if policy ~= nil and type(policy.check) == "function" then
            local allowed, why = policy.check({ x = point.x + 0.5, y = point.y + 0.5, z = 0 },
                { playerKeepOut = 0, fairness = false })
            if allowed ~= true then
                facts.free = false
                facts.checkWhy = why
                if string.sub(tostring(why), 1, 7) == "inside_" then facts.inBase = true end
                if why == "square_water" then facts.water = true end
            end
        end
        facts.nearOutpost = World.nearOutpost(point.x, point.y, keepOut)
        facts.nearEncounter = World.nearEncounter(point.x, point.y, keepOut, nil)
    end)
    return facts
end

function World.slotsFor(def, point)
    return ProjectALife.EggRules.slots(def, point)
end

function World.blocFor(spec, point, hours)
    local catalog = ProjectALife.Catalog
    local wanted = spec.faction or "civilian"
    if catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(wanted) ~= nil then return wanted end
    local welcome, rules = ProjectALife.TownWelcome, ProjectALife.FactionSpawnRules
    local current = catalog ~= nil and catalog.current or nil
    if welcome == nil or rules == nil or current == nil then return nil end
    local faction = rules.pick(current, point, nil, World.random(), nil, hours / 24, math.floor((hours + 7) % 24), nil,
        function(candidate) return welcome.allowed(candidate, wanted) end)
    return faction ~= nil and faction.id or nil
end

function World.spawnActors(entry, point, def, hours, onDone)
    World.metrics.spawnAsked = World.metrics.spawnAsked + 1
    local service = ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" or type(service.hostileProfileIds) ~= "function" then
        World.metrics.spawnRefused = World.metrics.spawnRefused + 1
        return false, "service_unavailable"
    end
    local slots = World.slotsFor(def, point)
    local profiles = {}
    for _, row in ipairs(def.actors) do
        local faction = World.blocFor(row, point, hours)
        if faction == nil then
            World.metrics.spawnRefused = World.metrics.spawnRefused + 1
            return false, "no_faction"
        end
        local ids = service.hostileProfileIds(row.count or 1, math.floor(World.nowMs()) + #profiles, faction, true, true)
        if type(ids) ~= "table" or #ids == 0 then
            World.metrics.spawnRefused = World.metrics.spawnRefused + 1
            return false, "no_profiles"
        end
        for _, id in ipairs(ids) do profiles[#profiles + 1] = id end
    end
    local requestId = "egg:" .. def.id .. ":" .. tostring(math.floor(World.nowMs()))
    local ok, reason = service.spawnEncounter(entry.player, {
        requestId = requestId, origin = "director", count = #profiles, profileIds = profiles,
        x = point.x, y = point.y, z = 0, distance = 0, separation = 2, radius = 10,
        mode = "guard", stance = "guard", slots = slots, animation = "normal", startGroup = true,
        hostileOverride = false, playerStance = "friendly", encounterId = "easter_egg",
    }, true)
    if not ok then
        World.metrics.spawnRefused = World.metrics.spawnRefused + 1
        return false, reason or "spawn_refused"
    end
    local watched = service.watchGroup(requestId, function(outcome)
        local uids = type(outcome) == "table" and outcome.actorUids or nil
        if type(uids) ~= "table" or #uids == 0 then
            onDone({ ok = false, reason = "spawn_failed" })
            return
        end
        World.afterSpawn(def, uids, outcome.groupId)
        onDone({ ok = true, uids = uids })
    end)
    if watched ~= true then return false, "watch_failed" end
    return true
end

function World.afterSpawn(def, uids, groupId)
    local rows = {}
    for _, row in ipairs(def.actors) do
        for _ = 1, row.count or 1 do rows[#rows + 1] = row end
    end
    for index, uid in ipairs(uids) do
        local row = rows[index] or rows[#rows]
        World.mark(uid, def.id, groupId)
        if row.outfit ~= nil or row.weapon ~= nil then World.dress(uid, row) end
    end
end

function World.shellOf(uid)
    local watchdog = ProjectALife.Watchdog
    local binding = watchdog ~= nil and watchdog.bindings ~= nil and watchdog.bindings[uid] or nil
    return binding ~= nil and binding.shell or nil
end

function World.mark(uid, eggId, groupId)
    local registry = ProjectALife.ActorRegistry
    if registry == nil then return false end
    local record = registry.read(uid)
    if record == nil then return false end
    local ok, updated = pcall(registry.update, uid, record.revision, function(row)
        row.memory = type(row.memory) == "table" and row.memory or {}
        row.memory.egg = { id = eggId }
        row.memory.eggGroup = groupId
    end)
    return ok and updated ~= nil
end

function World.dress(uid, row)
    local shell = World.shellOf(uid)
    if shell == nil then
        World.metrics.dressFailed = World.metrics.dressFailed + 1
        return false
    end
    local done = false
    pcall(function()
        if row.outfit ~= nil and type(shell.dressInNamedOutfit) == "function" then
            shell:dressInNamedOutfit(row.outfit)
            done = true
        end
        if row.weapon ~= nil and type(shell.setPrimaryHandItem) == "function" then
            local make = type(instanceItem) == "function" and instanceItem or nil
            local item = make ~= nil and make(row.weapon) or nil
            if item ~= nil then shell:setPrimaryHandItem(item) done = true end
        end
    end)
    local key = done and "dressed" or "dressFailed"
    World.metrics[key] = World.metrics[key] + 1
    return done
end

function World.squareAt(x, y, z)
    local square
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) end)
    return square
end

function World.placeItem(item, x, y, z)
    local handle
    pcall(function()
        local square = World.squareAt(x, y, z)
        if square == nil then return end
        local made = square:AddWorldInventoryItem(item, 0.5, 0.5, 0)
        if made ~= nil then handle = { item = item, x = math.floor(x), y = math.floor(y), z = math.floor(z or 0), object = made } end
    end)
    return handle
end

function World.placeProps(point, def)
    local handles = {}
    for _, prop in ipairs(def.props or {}) do
        local handle = World.placeItem(prop.item, point.x + (prop.dx or 0), point.y + (prop.dy or 0), 0)
        if handle ~= nil then
            handles[#handles + 1] = handle
            World.metrics.propsPlaced = World.metrics.propsPlaced + 1
        else
            World.metrics.propsFailed = World.metrics.propsFailed + 1
        end
    end
    return handles
end

function World.removeHandle(handle)
    local removed = false
    pcall(function()
        local object = handle.object
        local world = object ~= nil and type(object.getWorldItem) == "function" and object:getWorldItem() or nil
        if world ~= nil then
            world:removeFromWorld()
            world:removeFromSquare()
            removed = true
            return
        end
        local square = World.squareAt(handle.x, handle.y, handle.z)
        local list = square ~= nil and square:getWorldObjects() or nil
        if list == nil then return end
        for index = list:size() - 1, 0, -1 do
            local found = list:get(index)
            local item = found ~= nil and found:getItem() or nil
            if item ~= nil and item:getFullType() == handle.item then
                found:removeFromWorld()
                found:removeFromSquare()
                removed = true
                return
            end
        end
    end)
    if removed then World.metrics.propsRemoved = World.metrics.propsRemoved + 1 end
    return removed
end

function World.removeProps(handles)
    local count = 0
    for _, handle in ipairs(handles or {}) do
        if World.removeHandle(handle) then count = count + 1 end
    end
    return count
end

function World.placeLoot(point, def)
    local handles = {}
    for _, row in ipairs(def.loot or {}) do
        for _ = 1, row.count or 1 do
            local handle = World.placeItem(row.item, point.x, point.y, point.z or 0)
            if handle ~= nil then handles[#handles + 1] = handle end
        end
    end
    return handles
end

function World.placeVehicle()
    return nil, "vehicle_unsupported"
end

function World.positions(uids)
    local rows = {}
    local registry = ProjectALife.ActorRegistry
    local read = registry ~= nil and registry.read or nil
    local lab = ProjectALife.Experiments
    if registry ~= nil and type(registry.peek) == "function" and lab ~= nil and lab.enabled("audfix_a16_eggpeek") == true then
        read = registry.peek
    end
    for _, uid in ipairs(uids) do
        local record = read ~= nil and read(uid) or nil
        local at = record ~= nil and record.worldPosition or nil
        local alive = record ~= nil and record.lifecycle ~= "dead"
        rows[#rows + 1] = { uid = uid, x = at and tonumber(at.x) or 0, y = at and tonumber(at.y) or 0, z = at and tonumber(at.z) or 0,
            alive = alive == true and at ~= nil }
    end
    return rows
end

function World.setAnchor(uid, x, y)
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and registry.read(uid) or nil
    if record == nil then return false end
    local ok, updated = pcall(registry.update, uid, record.revision, function(row)
        row.memory = type(row.memory) == "table" and row.memory or {}
        row.memory.stance = "guard"
        row.memory.stanceAnchor = { x = x, y = y, z = 0 }
    end)
    if ok and updated ~= nil then World.metrics.anchors = World.metrics.anchors + 1 end
    return ok and updated ~= nil
end

function World.gesture(uid, id)
    local shell = World.shellOf(uid)
    local script = ProjectALife.EncounterScript
    if shell == nil or script == nil or type(script.gesture) ~= "function" then return false end
    local done = script.gesture(shell, id) == true
    if done then World.metrics.gestures = World.metrics.gestures + 1 end
    return done
end

function World.face(uid, x, y)
    local shell = World.shellOf(uid)
    local fence = ProjectALife.AIFence
    if shell == nil or fence == nil or type(fence.faceAimPoint) ~= "function" then return false end
    return pcall(fence.faceAimPoint, shell, x, y, World.nowMs()) == true
end

function World.awayPoint(from, threat, distance)
    local dx, dy = from.x - threat.x, from.y - threat.y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.1 then dx, dy, length = 1, 0, 1 end
    return from.x + dx / length * distance, from.y + dy / length * distance
end

function World.act(uid, act, params)
    local now = params.now
    local at, player = params.at, params.player
    if act == "stand" then
        if params.entered then World.setAnchor(uid, params.slot.x, params.slot.y) end
    elseif act == "gesture" then
        World.gesture(uid, params.id)
    elseif act == "face" then
        if params.entered then World.setAnchor(uid, at.x, at.y) end
        World.face(uid, player.x, player.y)
    elseif act == "wave" then
        if params.entered then World.gesture(uid, "wave") end
        World.face(uid, player.x, player.y)
    elseif act == "dance" then
        if now - (World.danceAt[uid] or 0) >= 4000 then
            World.danceAt[uid] = now
            local index = (World.danceIndex[uid] or 0) % #World.dance + 1
            World.danceIndex[uid] = index
            World.gesture(uid, World.dance[index])
        end
    elseif act == "wander" then
        if now - (World.goalAt[uid] or 0) >= 9000 then
            World.goalAt[uid] = now
            local angle, radius = World.random() * 2 * math.pi, 2 + World.random() * (params.radius or 8)
            World.setAnchor(uid, params.anchor.x + math.cos(angle) * radius, params.anchor.y + math.sin(angle) * radius)
        end
    elseif act == "follow" then
        if now - (World.goalAt[uid] or 0) >= 3000 then
            World.goalAt[uid] = now
            local gap = params.gap or 6
            local dx, dy = at.x - player.x, at.y - player.y
            local length = math.max(0.1, math.sqrt(dx * dx + dy * dy))
            World.setAnchor(uid, player.x + dx / length * gap, player.y + dy / length * gap)
        end
    elseif act == "flee" then
        if now - (World.goalAt[uid] or 0) >= 3000 then
            World.goalAt[uid] = now
            local x, y = World.awayPoint(at, player, 22)
            World.setAnchor(uid, x, y)
        end
    end
end

function World.say(entry, uid, text)
    local script = ProjectALife.EncounterScript
    if script == nil or type(script.deliver) ~= "function" then return false end
    return script.deliver(entry.player, uid, text) == true
end

function World.retire(uids, reason)
    local service = ProjectALife.SpawnService
    local count = 0
    if service == nil or type(service.retire) ~= "function" then return 0 end
    for _, uid in ipairs(uids or {}) do
        local ok = pcall(service.retire, uid, reason or "egg_done")
        if ok then count = count + 1 end
        World.goalAt[uid], World.danceAt[uid], World.danceIndex[uid] = nil, nil, nil
    end
    World.metrics.retired = World.metrics.retired + count
    return count
end

function World.shotNear(entry, anchor, sinceMs)
    local shot = World.lastShotMs(entry)
    if shot <= sinceMs then return false, shot end
    local dx, dy = entry.x - anchor.x, entry.y - anchor.y
    return dx * dx + dy * dy <= 3600, shot
end

function World.talkOpen(uids)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.sessionOpenFor) ~= "function" then return false end
    for _, uid in ipairs(uids) do
        if talk.sessionOpenFor(uid) == true then return true end
    end
    return false
end

function World.seen(entry, positions)
    local seen = false
    pcall(function()
        local forward = entry.player:getForwardDirection()
        local fx, fy = forward:getX(), forward:getY()
        for _, row in ipairs(positions) do
            local dx, dy = row.x - entry.x, row.y - entry.y
            local length = math.sqrt(dx * dx + dy * dy)
            if length <= 10 or (length <= 70 and (dx * fx + dy * fy) / math.max(0.01, length) > 0.3) then
                seen = true
                return
            end
        end
    end)
    return seen
end

function World.halo(entry, text)
    pcall(function()
        local service = ProjectALife.DebugService
        if service == nil or type(service.authorizedPlayer) ~= "function" or service.authorizedPlayer(entry.player) ~= true then return end
        if ProjectALife.Notice ~= nil and ProjectALife.Notice.line("system", text, "info") then return end
        if type(HaloTextHelper) == "table" and type(HaloTextHelper.addText) == "function" then
            HaloTextHelper.addText(entry.player, text)
        elseif type(service.sendReply) == "function" then
            service.sendReply(entry.player, "adminEggsResult", { ok = true, text = text })
        end
    end)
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

function World.cleanup(live)
    if type(live) ~= "table" then return 0 end
    World.retire(live.uids, "egg_recover")
    local removed = 0
    for _, handle in ipairs(live.props or {}) do
        if World.removeHandle(handle) then removed = removed + 1 end
    end
    return removed
end

function World.adapters()
    return {
        nowMs = World.nowMs, hours = World.hours, random = World.random, isMultiplayer = World.isMultiplayer,
        players = World.players, entryFor = World.entryFor, context = World.context, safety = World.safety,
        sitePoint = World.sitePoint, siteFacts = World.siteFacts, spawnActors = World.spawnActors,
        placeProps = World.placeProps, removeProps = World.removeProps, placeLoot = World.placeLoot,
        placeVehicle = World.placeVehicle, positions = World.positions, act = World.act, say = World.say,
        retire = World.retire, shotNear = World.shotNear, talkOpen = World.talkOpen, seen = World.seen,
        halo = World.halo, load = World.load, save = World.save, cleanup = World.cleanup,
    }
end

return World
