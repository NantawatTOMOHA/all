require "ProjectALife/Situations/ALifeSituations"

ProjectALife = ProjectALife or {}

local W = { metrics = { ringCalls = 0, ringFailed = 0, sounds = 0 } }
ProjectALife.SituationsWorld = W

function W.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function W.hours()
    local hours
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours)
end

function W.hourOfDay()
    local hour
    pcall(function() hour = getGameTime():getTimeOfDay() end)
    return tonumber(hour)
end

function W.raining()
    local raining
    pcall(function() raining = getClimateManager():isRaining() == true end)
    return raining
end

function W.random()
    if type(ZombRand) == "function" then return ZombRand(10000) / 10000 end
    return 0.5
end

function W.log(text)
    print("[ALIFE-SITUATIONS] " .. tostring(text))
end

function W.players()
    local locator = ProjectALife.PlayerLocator
    if locator ~= nil and type(locator.list) == "function" then
        local list = locator.list()
        if type(list) == "table" and #list > 0 then return list end
    end
    local player
    pcall(function() player = getSpecificPlayer(0) end)
    if player ~= nil then return { player } end
    return {}
end

function W.position(player)
    if player == nil then return nil end
    local x, y, z
    pcall(function() x, y, z = player:getX(), player:getY(), player:getZ() end)
    if x == nil then return nil end
    return { x = x, y = y, z = z }
end

function W.playerFor(player)
    local director = ProjectALife.EncounterDirector
    if director ~= nil and type(director.anyPlayer) == "function" then return director.anyPlayer() end
    return W.players()[1]
end

function W.directorOn()
    local director = ProjectALife.EncounterDirector
    return director ~= nil and director.enabled ~= false
end

function W.capacityLeft()
    local director = ProjectALife.EncounterDirector
    if director == nil or type(director.capacityLeft) ~= "function" then return 8 end
    return director.capacityLeft()
end

function W.factionExists(id)
    local catalog = ProjectALife.Catalog
    if catalog == nil or type(catalog.faction) ~= "function" then return true end
    return catalog.faction(id) ~= nil
end

function W.baseDefinition(def)
    local service = ProjectALife.DebugService
    local base
    if service ~= nil and type(service.encounterDefinitionOf) == "function" then base = service.encounterDefinitionOf(def.base.encounter) end
    if type(base) ~= "table" then return nil end
    local copy = {}
    for key, value in pairs(base) do copy[key] = value end
    if def.base.placement ~= nil then copy.placement = def.base.placement end
    if def.base.poi ~= nil then copy.poi = def.base.poi end
    if def.base.locations ~= nil then copy.locations = def.base.locations end
    return copy
end

function W.placeBegin(base, player)
    local director = ProjectALife.EncounterDirector
    if director == nil or type(director.placeBegin) ~= "function" then return nil end
    return director.placeBegin(base, player)
end

function W.placeStep(job, budgetMs)
    local director = ProjectALife.EncounterDirector
    if director == nil or type(director.placeStep) ~= "function" then return true end
    local clock = type(director.sliceClock) == "function" and director.sliceClock(budgetMs) or nil
    return director.placeStep(job, budgetMs, clock)
end

function W.headingFor(base, point)
    local director = ProjectALife.EncounterDirector
    if director == nil or type(director.headingFor) ~= "function" then return nil end
    return director.headingFor(base, point)
end

function W.profileIds(count, factionId)
    local service = ProjectALife.DebugService
    if service == nil or type(service.hostileProfileIds) ~= "function" then return nil, "service_unavailable" end
    return service.hostileProfileIds(count, W.nowMs(), factionId, true)
end

function W.spawn(player, args, hours, admin)
    local service, pressure = ProjectALife.DebugService, ProjectALife.WorldPressure
    if service == nil or pressure == nil or type(pressure.spawn) ~= "function" then return false, "service_unavailable" end
    local ok, reason, result = pressure.spawn(service, player, args, hours, nil, admin == true)
    if ok then
        local director = ProjectALife.EncounterDirector
        if type(result) == "table" and director ~= nil and type(director.bindScene) == "function" then director.bindScene(result) end
    end
    return ok, reason, result
end

function W.watch(requestId, listener)
    local service = ProjectALife.DebugService
    if service == nil or type(service.watchGroup) ~= "function" then return false end
    return service.watchGroup(requestId, listener)
end

function W.record(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    return registry.read(uid)
end

function W.shell(uid)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.shellFor) ~= "function" then return nil end
    return talk.shellFor(uid)
end

function W.write(uid, mutate)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.writeMemory) ~= "function" then return false end
    return talk.writeMemory(uid, mutate)
end

function W.say(record, shell, player, records, context)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.speak) ~= "function" or record == nil or shell == nil then return nil end
    return talk.speak(record, shell, player, records, context or {}, {})
end

function W.pose(shell, id)
    local script = ProjectALife.EncounterScript
    if script ~= nil and type(script.gesture) == "function" then return script.gesture(shell, id) end
    return false
end

function W.holdPose(shell, id)
    local animations = ProjectALife.Animations
    if shell == nil or animations == nil or type(animations.apply) ~= "function" then return false end
    if type(animations.presetOf) == "function" and animations.presetOf(id) == nil then return false end
    if type(animations.active) == "table" and animations.active[shell] ~= nil then return false end
    local ok, applied = pcall(animations.apply, shell, id)
    return ok and applied == true
end

function W.clearPose(shell)
    local animations = ProjectALife.Animations
    if shell == nil or animations == nil or type(animations.clear) ~= "function" then return false end
    return pcall(animations.clear, shell) == true
end

function W.deadOrGone(shell)
    if shell == nil then return true end
    local dead = false
    pcall(function() dead = shell:isDead() == true end)
    return dead
end

function W.distance(shell, point)
    local dx, dy
    pcall(function() dx, dy = shell:getX() - point.x, shell:getY() - point.y end)
    if dx == nil then return nil end
    return math.sqrt(dx * dx + dy * dy)
end

function W.free(x, y, z)
    local square
    pcall(function() square = getCell():getGridSquare(x, y, z) end)
    if square == nil then return false end
    local free = false
    pcall(function()
        free = square:TreatAsSolidFloor() == true and square:isOutside() == true and square:isFree(false) == true
    end)
    return free
end

function W.spawnZombie(x, y, z)
    if type(addZombiesInOutfit) ~= "function" then return nil end
    W.metrics.ringCalls = W.metrics.ringCalls + 1
    local ok, list = pcall(addZombiesInOutfit, x, y, z, 1, nil, 50)
    if not ok then
        W.metrics.ringFailed = W.metrics.ringFailed + 1
        return nil
    end
    if list ~= nil and type(list.size) == "function" and list:size() > 0 then return list:get(0) end
    return nil
end

function W.zombieAlive(zombie)
    local alive = false
    pcall(function() alive = type(zombie.isDead) == "function" and zombie:isDead() ~= true end)
    return alive
end

function W.dropZombie(zombie)
    local guard = ProjectALife.OrphanGuard
    if guard == nil or type(guard.dropBody) ~= "function" then return false end
    local ok, dropped = pcall(guard.dropBody, zombie)
    return ok and dropped == true
end

function W.lure(x, y, z)
    if type(addSound) ~= "function" then return false end
    W.metrics.sounds = W.metrics.sounds + 1
    return pcall(addSound, nil, math.floor(x), math.floor(y), math.floor(z or 0), 25, 30) == true
end

function W.have(player, fullType)
    if player == nil or type(player.getInventory) ~= "function" then return 0 end
    local inventory = player:getInventory()
    if inventory == nil then return 0 end
    local count = 0
    pcall(function()
        if type(inventory.getAllTypeRecurse) == "function" then
            local list = inventory:getAllTypeRecurse(fullType)
            if list ~= nil and type(list.size) == "function" then count = list:size() end
        elseif type(inventory.getFirstTypeRecurse) == "function" then
            count = inventory:getFirstTypeRecurse(fullType) ~= nil and 1 or 0
        end
    end)
    return count
end

function W.take(player, fullType, count)
    if player == nil or type(player.getInventory) ~= "function" then return false end
    local inventory = player:getInventory()
    if inventory == nil or W.have(player, fullType) < count then return false end
    local removed = 0
    for _ = 1, count do
        local item
        pcall(function() item = inventory:getFirstTypeRecurse(fullType) end)
        if item == nil then break end
        local container
        pcall(function() container = item:getContainer() end)
        container = container or inventory
        local ok = pcall(function() container:Remove(item) end)
        if ok then
            removed = removed + 1
            if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
                pcall(sendRemoveItemFromContainer, container, item)
            end
        end
    end
    return removed == count
end

function W.give(player, items)
    local missions = ProjectALife.MissionService
    if missions ~= nil and type(missions.give) == "function" then
        missions.give(player, items)
        return true
    end
    if player == nil or type(player.getInventory) ~= "function" then return false end
    local inventory = player:getInventory()
    for _, pair in ipairs(items or {}) do
        for _ = 1, pair[2] or 1 do
            local ok, item = pcall(inventory.AddItem, inventory, pair[1])
            if ok and item ~= nil and type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
                pcall(sendAddItemToContainer, inventory, item)
            end
        end
    end
    return true
end

function W.playerKey(player)
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.playerKey) == "function" then
        local ok, key = pcall(reputation.playerKey, player)
        if ok and key ~= nil then return tostring(key) end
    end
    return nil
end

function W.deed(player, factionId, kind, token)
    local standing = ProjectALife.Standing
    local key = W.playerKey(player)
    if standing == nil or key == nil or type(standing.onDeed) ~= "function" then return false end
    local ok, done = pcall(standing.onDeed, kind, key, factionId, nil, tostring(token))
    return ok and done == true
end

function W.opinion(record, player, delta, why)
    local server = ProjectALife.FactionTalkServer
    if server == nil or type(server.bump) ~= "function" then return false end
    return server.bump(record, player, delta, why) == true
end

function W.load()
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.getWorldValue) ~= "function" then return nil end
    return registry.getWorldValue(ProjectALife.SituationsData.stateKey)
end

function W.save(state)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.setWorldValue) ~= "function" then return false end
    return registry.setWorldValue(ProjectALife.SituationsData.stateKey, state) == true
end

function W.missionHook(player, missionId, inst)
    local missions = ProjectALife.MissionService
    if missions == nil or type(missions.offerSituation) ~= "function" then return false end
    local ok, done = pcall(missions.offerSituation, player, missionId, inst)
    return ok and done == true
end

return W
