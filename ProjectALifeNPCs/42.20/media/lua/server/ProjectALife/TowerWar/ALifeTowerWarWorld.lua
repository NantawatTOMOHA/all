require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/TowerWar/ALifeTowerWarData"
require "ProjectALife/TowerWar/ALifeTowerWarRules"
require "ProjectALife/TowerWar/ALifeTowerWarPlan"
require "ProjectALife/TowerWar/ALifeTowerWarEdge"

ProjectALife = ProjectALife or {}

local World = { metrics = { zombies = 0, npcs = 0, spawned = 0, refused = 0, scans = 0, tagged = 0 } }
ProjectALife.TowerWarWorld = World

function World.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function World.hours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function World.player()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function World.alive(player)
    local dead = true
    pcall(function() dead = player:isDead() == true end)
    return not dead
end

function World.position(player)
    local x, y, z
    pcall(function() x, y, z = player:getX(), player:getY(), player:getZ() end)
    if x == nil then return nil end
    return { x = x, y = y, z = z }
end

function World.log(text) print("[ALIFE-TOWERWAR] " .. text) end

function World.load()
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.getWorldValue) ~= "function" then return nil end
    return registry.getWorldValue(ProjectALife.TowerWarData.stateKey)
end

function World.save(state)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.setWorldValue) ~= "function" then return false end
    return registry.setWorldValue(ProjectALife.TowerWarData.stateKey, state) == true
end

function World.ending()
    local ending = ProjectALife.EndingWorld
    if ending == nil or type(ending.load) ~= "function" then return nil end
    return ending.load()
end

function World.square(x, y, z)
    local square
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) end)
    return square
end

function World.loaded(x, y, z)
    return World.square(x, y, z) ~= nil
end

function World.inside(x, y, z)
    local square = World.square(x, y, z)
    if square == nil then return false end
    local outside = true
    pcall(function() outside = square:isOutside() == true end)
    return not outside
end

function World.sweepZombies(job, cx, cy, radius, slice, cap)
    local guard = ProjectALife.OrphanGuard
    local out = { scanned = 0, removed = 0, done = true }
    if guard == nil or type(guard.plainZombie) ~= "function" or type(getCell) ~= "function" then return out end
    local list
    pcall(function() list = getCell():getZombieList() end)
    if list == nil then return out end
    local size = list:size()
    local first = job.cursor or 0
    if first >= size then job.cursor = 0 return out end
    local victims = {}
    local index = first
    while index < size and out.scanned < slice do
        local zombie = list:get(index)
        out.scanned = out.scanned + 1
        index = index + 1
        if guard.plainZombie(zombie) then
            local dx, dy = zombie:getX() - cx, zombie:getY() - cy
            if dx * dx + dy * dy <= radius * radius then victims[#victims + 1] = zombie end
        end
    end
    for _, zombie in ipairs(victims) do
        if out.removed >= cap then break end
        if guard.dropBody(zombie) then out.removed = out.removed + 1 end
    end
    job.cursor = index
    out.done = index >= size
    if out.done then job.cursor = 0 end
    World.metrics.zombies = World.metrics.zombies + out.removed
    World.metrics.scans = World.metrics.scans + 1
    return out
end

function World.sweepFloor(f, cap)
    local guard = ProjectALife.OrphanGuard
    local row = ProjectALife.TowerWarPlan.floors[f]
    if row == nil or row.zone == nil or guard == nil or type(guard.plainZombie) ~= "function" or type(getCell) ~= "function" then return 0 end
    local list
    pcall(function() list = getCell():getZombieList() end)
    if list == nil then return 0 end
    local zone, margin = row.zone, ProjectALife.TowerWarData.war.floorSweepMargin
    local victims = {}
    for index = 0, list:size() - 1 do
        local zombie = list:get(index)
        if zombie ~= nil and math.floor(zombie:getZ()) == row.z then
            local x, y = zombie:getX(), zombie:getY()
            if x >= zone.x1 - margin and x < zone.x2 + 1 + margin and y >= zone.y1 - margin and y < zone.y2 + 1 + margin
                    and guard.plainZombie(zombie) then
                victims[#victims + 1] = zombie
            end
        end
    end
    local removed = 0
    for _, zombie in ipairs(victims) do
        if removed >= cap then break end
        if guard.dropBody(zombie) then removed = removed + 1 end
    end
    World.metrics.zombies = World.metrics.zombies + removed
    return removed
end

function World.intruders(limit)
    local registry, edge = ProjectALife.ActorRegistry, ProjectALife.TowerWarEdge
    local list = {}
    if registry == nil or edge == nil or type(registry.each) ~= "function" then return list end
    local groups = World.partyGroups()
    registry.each(function(record)
        if #list < limit and edge.intruder(record) and not World.companion(record, groups) then list[#list + 1] = record.uid end
        return false
    end)
    edge.metrics.intruders = edge.metrics.intruders + #list
    return list
end

function World.isTowerRecord(record)
    return type(record) == "table" and ProjectALife.TowerWarData.isTowerId(record.factionId)
end

function World.partyGroups()
    local cleanup = ProjectALife.Cleanup
    local npcs = cleanup ~= nil and cleanup.Npcs or nil
    if npcs == nil or type(npcs.partyGroups) ~= "function" or type(npcs.companion) ~= "function" then return nil end
    local ok, groups = pcall(npcs.partyGroups)
    if not ok or type(groups) ~= "table" then return nil end
    return groups
end

function World.companion(record, groups)
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.companion ~= nil then return true end
    if groups == nil then return false end
    local fine, mine = pcall(ProjectALife.Cleanup.Npcs.companion, record, groups)
    return fine and mine == true
end

function World.areaNpcs(cx, cy, radius)
    local registry = ProjectALife.ActorRegistry
    local list = {}
    if registry == nil or type(registry.each) ~= "function" then return list end
    local groups = World.partyGroups()
    registry.each(function(record)
        local memory = type(record.memory) == "table" and record.memory or {}
        if record.lifecycle ~= "dead" and not World.isTowerRecord(record) and memory.supportRole == nil
                and memory.fiesta == nil and memory.gmPlace == nil then
            local at = type(record.worldPosition) == "table" and record.worldPosition or nil
            if at ~= nil and tonumber(at.x) ~= nil and tonumber(at.y) ~= nil then
                local dx, dy = at.x - cx, at.y - cy
                if dx * dx + dy * dy <= radius * radius and not World.companion(record, groups) then list[#list + 1] = record.uid end
            end
        end
        return false
    end)
    return list
end

function World.retire(uid, reason)
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and registry.read(uid) or nil
    if record == nil then return true end
    local service = ProjectALife.DebugService
    if service ~= nil and type(service.purgeActor) == "function" then
        local ok, done = pcall(service.purgeActor, record, reason or "towerwar")
        if ok and done == true then return true end
        return false
    end
    local spawn = ProjectALife.SpawnService
    if spawn == nil or type(spawn.retire) ~= "function" then return false end
    local ok, done = pcall(spawn.retire, uid, reason or "towerwar")
    return ok and done == true
end

function World.census()
    local registry = ProjectALife.ActorRegistry
    local out = { total = 0, street = 0, floors = {}, uids = {} }
    if registry == nil or type(registry.each) ~= "function" then return out end
    registry.each(function(record)
        if World.isTowerRecord(record) and record.lifecycle ~= "dead" then
            out.total = out.total + 1
            local tag = type(record.memory) == "table" and record.memory.towerWar or nil
            if type(tag) == "table" then
                if tag.floor ~= nil then
                    out.floors[tag.floor] = (out.floors[tag.floor] or 0) + 1
                    out.uids[#out.uids + 1] = { uid = record.uid, floor = tag.floor }
                elseif tag.street ~= nil then
                    out.street = out.street + 1
                    out.uids[#out.uids + 1] = { uid = record.uid, street = tag.street }
                end
            end
        end
        return false
    end)
    return out
end

function World.queueRoom()
    local service = ProjectALife.DebugService
    if service == nil or type(service.queue) ~= "table" then return 0 end
    return (tonumber(service.maximumQueued) or 32) - #service.queue
end

function World.tag(uids, tag)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(uids) ~= "table" then return 0 end
    local done = 0
    for _, uid in ipairs(uids) do
        local record = registry.read(uid)
        if record ~= nil then
            local ok = pcall(registry.update, uid, record.revision, function(row)
                row.memory = type(row.memory) == "table" and row.memory or {}
                row.memory.towerWar = tag
                if ProjectALife.TowerWarRules.on("towerwar_gear") then row.memory.outfitPinned = true end
            end)
            if ok then done = done + 1 end
        end
    end
    World.metrics.tagged = World.metrics.tagged + done
    return done
end

function World.spawn(player, request)
    local service = ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" then return false, "no_service" end
    local args = request.args
    local ok, reason = service.spawnEncounter(player, args, true)
    if not ok then
        World.metrics.refused = World.metrics.refused + 1
        return false, reason or "spawn_refused"
    end
    World.metrics.spawned = World.metrics.spawned + #args.profileIds
    if type(service.watchGroup) == "function" then
        service.watchGroup(args.requestId, function(outcome)
            local uids = type(outcome) == "table" and outcome.actorUids or nil
            if type(uids) == "table" then World.tag(uids, request.tag) end
            if type(request.onDone) == "function" then request.onDone(args.requestId) end
        end)
    end
    return true
end

return World
