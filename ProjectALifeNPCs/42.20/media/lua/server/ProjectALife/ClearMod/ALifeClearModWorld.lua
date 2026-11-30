require "ProjectALife/ClearMod/ALifeClearMod"

ProjectALife = ProjectALife or {}

local Core = ProjectALife.ClearMod
local D = Core.defaults

function D.posOf(body)
    if body == nil or type(body.getX) ~= "function" then return nil end
    local ok, x, y, z = pcall(function() return body:getX(), body:getY(), body:getZ() end)
    if not ok then return nil end
    return x, y, z
end

function D.square(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    local ok, square = pcall(cell.getGridSquare, cell, math.floor(x), math.floor(y), math.floor(z or 0))
    if ok then return square end
    return nil
end

function D.rows(now)
    local perception = ProjectALife.Perception
    if perception == nil or type(perception.snapshotFor) ~= "function" then return {} end
    local ok, snapshot = pcall(perception.snapshotFor, now)
    if ok and type(snapshot) == "table" and type(snapshot.bodies) == "table" then return snapshot.bodies end
    return {}
end

function D.actorRows(now)
    local perception = ProjectALife.Perception
    if perception == nil or type(perception.snapshotFor) ~= "function" then return {} end
    local ok, snapshot = pcall(perception.snapshotFor, now)
    if ok and type(snapshot) == "table" and type(snapshot.actors) == "table" then return snapshot.actors end
    return {}
end

function D.alive(body)
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.targetAlive) == "function" then
        local ok, alive = pcall(combat.targetAlive, body)
        return ok and alive == true
    end
    return body ~= nil
end

function D.isZombie(target)
    local combat = ProjectALife.Combat
    return target ~= nil and combat ~= nil and type(combat.kindOf) == "function" and combat.kindOf(target) == "zombie"
end

function D.hasMelee(shell)
    local weapons = ProjectALife.Weapons
    if weapons == nil or type(weapons.bestMelee) ~= "function" then return false end
    local ok, item = pcall(weapons.bestMelee, shell)
    return ok and item ~= nil
end

function D.health(actor, shell)
    local survival = ProjectALife.Survival
    if survival == nil or type(survival.healthRatio) ~= "function" then return 1 end
    local ok, ratio = pcall(survival.healthRatio, actor, shell)
    if not ok then return 1 end
    return tonumber(ratio) or 1
end

function D.contactCount(shell, now)
    local sx, sy, sz = Core.ad("posOf")(shell)
    if sx == nil then return 0 end
    local rows = Core.ad("rows")(now)
    local reach = ProjectALife.ClearModData.travel.contactTiles
    reach = reach * reach * 1.5
    local total = 0
    for index = 1, #rows do
        local row = rows[index]
        if math.abs((row.z or sz) - sz) < 1.5 and (row.x - sx) ^ 2 + (row.y - sy) ^ 2 <= reach then total = total + 1 end
    end
    return total
end

function D.standable(x, y, z)
    local square = D.square(x, y, z)
    if square == nil then return false end
    local ok, free = pcall(function()
        if square:isSolid() == true or square:isSolidTrans() == true then return false end
        if type(square.TreatAsSolidFloor) == "function" and square:TreatAsSolidFloor() ~= true then return false end
        return square:isFree(false) == true
    end)
    return ok and free == true
end

function D.describe(target)
    if type(target) ~= "table" then return nil end
    local square = target.square
    if square == nil and tonumber(target.x) ~= nil then square = D.square(target.x, target.y, target.z or 0) end
    if square == nil then return nil end
    local info
    pcall(function()
        local building = square:getBuilding()
        if building == nil then return end
        local def = building:getDef()
        if def == nil then return end
        local id = target.buildingId
        if id == nil then id = tostring(building:getID()) end
        info = {
            id = tostring(id), x1 = def:getX(), y1 = def:getY(), x2 = def:getX2(), y2 = def:getY2(),
            z = math.floor(square:getZ()), square = square,
            x = target.x or square:getX(), y = target.y or square:getY(),
        }
    end)
    return info
end

function D.rooms(info)
    local clues = ProjectALife.Clues
    if info == nil or info.square == nil or clues == nil or type(clues.roomsToSearch) ~= "function" then return {} end
    local ok, rooms = pcall(clues.roomsToSearch, info.square, 32)
    if ok and type(rooms) == "table" then return rooms end
    return {}
end

function D.members(job)
    local out = {}
    local tactics = ProjectALife.SquadTactics
    local key = job.key
    if type(key) == "string" and string.sub(key, 1, 5) == "solo:" then
        local uid = string.sub(key, 6)
        local watchdog, registry = ProjectALife.Watchdog, ProjectALife.ActorRegistry
        local binding = watchdog ~= nil and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
        local look = registry ~= nil and (registry.peek or registry.read) or nil
        local actor = look ~= nil and look(uid) or nil
        if binding ~= nil and binding.shell ~= nil and actor ~= nil and actor.lifecycle == "active" then
            out[1] = { uid = uid, actor = actor, shell = binding.shell }
        end
        return out
    end
    if tactics == nil or type(tactics.livingMembers) ~= "function" then return out end
    local _, list = tactics.livingMembers(key, nil, 0, 0, 1000000)
    for index = 1, #list do out[index] = list[index] end
    return out
end

function D.moveTo(context, actor, shell, point, intent, options)
    if type(context) ~= "table" or type(context.startMovement) ~= "function" then return nil end
    return context.startMovement(actor, shell, point, intent, options)
end

function D.engage(actor, shell, body, now)
    local loop = ProjectALife.DecisionLoop
    if loop == nil or type(loop.startCombat) ~= "function" then return nil end
    local ok, state = pcall(loop.startCombat, actor, shell, body, "zombie", "clearmod_engage")
    if ok then return state end
    return nil
end

function D.entrance(actor, shell, info)
    local entrances = ProjectALife.Entrances
    if entrances == nil or type(entrances.claim) ~= "function" or info == nil or info.square == nil then return nil end
    local point
    pcall(function()
        local building = info.square:getBuilding()
        if building == nil then return end
        local opening = entrances.claim(actor, shell, building)
        if opening ~= nil then point = { x = opening.x, y = opening.y, z = opening.z } end
        if type(entrances.release) == "function" then entrances.release(actor.uid) end
    end)
    return point
end

function D.hostile(actor, body)
    local perception, relations = ProjectALife.Perception, ProjectALife.Relations
    if perception == nil or relations == nil or type(perception.activeActorForShell) ~= "function"
            or type(relations.status) ~= "function" then return false end
    local ok, other = pcall(perception.activeActorForShell, body)
    if not ok or other == nil then return false end
    local ok2, status = pcall(relations.status, actor, other)
    return ok2 and status == "hostile"
end

function D.stack(actor, shell, x, y, z, now)
    local breach = ProjectALife.ModuleBreach
    if breach == nil or type(breach.proposeAtPoint) ~= "function" then return false end
    local ok, proposed = pcall(breach.proposeAtPoint, actor, shell, x, y, z, now, "clearmod")
    return ok and proposed == true
end

function D.stackRunning(actor)
    local memory = type(actor) == "table" and actor.memory or nil
    local live = type(memory) == "table" and memory.breach or nil
    if type(live) ~= "table" then return false end
    return live.state ~= nil and live.state ~= "none" and live.state ~= "done"
end

function D.stackRelease(key)
    local breach = ProjectALife.ModuleBreach
    if breach ~= nil and type(breach.releaseGroup) == "function" then pcall(breach.releaseGroup, key) end
end

return Core
