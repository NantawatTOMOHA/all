require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Companions/ALifeCompanions"

ProjectALife = ProjectALife or {}

local Follow = {
    data = { teleportTiles = 28, carryTiles = 18, carryGapMs = 3000, jumpTiles = 400, holdMs = 8000,
        watchMs = 120000, maxPlaceTiles = 150, plainTiles = 12, sweepGapMs = 4000 },
    carriedAt = {},
    seen = {}, hold = {}, recent = {}, outfit = {}, sweptAt = {},
    metrics = { accepted = 0, carried = 0, carryRefused = 0, locked = 0, squadHeld = 0,
        transits = 0, held = 0, plainDropped = 0, restored = 0 },
}
ProjectALife.CompanionFollow = Follow

function Follow.row(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Follow.on()
    return Follow.row("companionfollow_all")
end

function Follow.suppress()
    return Follow.row("companionfollow_suppress")
end

function Follow.following(actor)
    local C = ProjectALife.Companions
    local entry = C ~= nil and C.entry(actor) or nil
    if entry == nil then return nil end
    local state = type(entry.state) == "table" and entry.state or {}
    local move = state.move
    if move == nil then move = "follow" end
    if move ~= "follow" and move ~= "come" then return nil end
    if state.cqb ~= nil then return nil end
    return entry, state
end

function Follow.locked(actor)
    if not Follow.suppress() then return false end
    return Follow.following(actor) ~= nil
end

function Follow.carried(actor)
    if not Follow.on() then return false end
    local entry = Follow.following(actor)
    if entry == nil then return false end
    return ProjectALife.Companions.ownerOf(actor) ~= nil
end

function Follow.keepsRendered(record)
    if not Follow.on() then return false end
    local C = ProjectALife.Companions
    return C ~= nil and C.entry(record) ~= nil
end

function Follow.teleportTiles()
    if Follow.on() then return Follow.data.teleportTiles end
    return nil
end

function Follow.accept(uid, shell)
    if not Follow.on() then return false end
    local watchdog = ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.acceptMove) ~= "function" then return false end
    if watchdog.acceptMove(uid, shell) == true then
        Follow.metrics.accepted = Follow.metrics.accepted + 1
        return true
    end
    return false
end

function Follow.guardOn()
    return Follow.row("rv_companion_guard")
end

function Follow.interior(x, y)
    local rv = ProjectALife.RVInteriorAdapter
    return rv ~= nil and type(rv.inside) == "function" and rv.inside(x, y) == true
end

-- Position the follow math uses for the owner: the interior anchor when inside a vehicle interior.
function Follow.ownerPos(owner)
    local C = ProjectALife.Companions
    local x, y, z = C.xyz(owner)
    if x == nil or not Follow.guardOn() or not Follow.interior(x, y) then return x, y, z end
    local locator = ProjectALife.PlayerLocator
    local at = locator ~= nil and type(locator.position) == "function" and locator.position(owner) or nil
    if type(at) == "table" and tonumber(at.x) ~= nil and tonumber(at.y) ~= nil then
        return tonumber(at.x), tonumber(at.y), tonumber(at.z) or 0
    end
    return x, y, z
end

function Follow.noteOwner(owner, key, now)
    local C = ProjectALife.Companions
    local x, y = C.xyz(owner)
    if x == nil then return end
    local d = Follow.data
    local last = Follow.seen[key]
    local moved = last ~= nil and math.sqrt((x - last.x) ^ 2 + (y - last.y) ^ 2) > d.jumpTiles
    if moved or Follow.interior(x, y) then
        Follow.hold[key] = now + d.holdMs
        Follow.recent[key] = now + d.holdMs + d.watchMs
        if moved then Follow.metrics.transits = Follow.metrics.transits + 1 end
    end
    Follow.seen[key] = { x = x, y = y }
end

-- True while the shell must stay where it is instead of being teleported beside the owner.
function Follow.holdPlace(actor, shell, owner, now)
    if not Follow.guardOn() then return false end
    local C = ProjectALife.Companions
    local entry = C.entry(actor)
    if entry == nil then return false end
    Follow.noteOwner(owner, entry.owner, now)
    local held = (Follow.hold[entry.owner] or 0) > now
    if not held then
        local unloaded = false
        if type(shell.getCurrentSquare) == "function" then
            local ok, found = pcall(shell.getCurrentSquare, shell)
            unloaded = ok and found == nil
        end
        local sx, sy = C.xyz(shell)
        local ox, oy = C.xyz(owner)
        held = unloaded or sx == nil or ox == nil
            or math.sqrt((sx - ox) ^ 2 + (sy - oy) ^ 2) > Follow.data.maxPlaceTiles
    end
    if held then Follow.metrics.held = Follow.metrics.held + 1 end
    return held
end

function Follow.plainNear(cell, x, y, z, outfit)
    local guard = ProjectALife.OrphanGuard
    if guard == nil or type(guard.plainZombie) ~= "function" then return nil end
    local reach = Follow.data.plainTiles
    local fx, fy = math.floor(x), math.floor(y)
    for sx = fx - reach, fx + reach do
        for sy = fy - reach, fy + reach do
            local square = cell:getGridSquare(sx, sy, z)
            local list = square ~= nil and type(square.getMovingObjects) == "function" and square:getMovingObjects() or nil
            for index = 0, (list ~= nil and list:size() or 0) - 1 do
                local body = list:get(index)
                if guard.plainZombie(body) and type(body.getPersistentOutfitID) == "function"
                        and tonumber(body:getPersistentOutfitID()) == outfit then
                    return body
                end
            end
        end
    end
    return nil
end

-- A companion body that came back as an unmarked zombie is removed; the record respawns her once.
function Follow.guardTick(record, now)
    if not Follow.guardOn() then return false end
    local C = ProjectALife.Companions
    local entry = C.entry(record)
    local owner = entry ~= nil and C.ownerOf(record) or nil
    if owner == nil then return false end
    Follow.noteOwner(owner, entry.owner, now)
    local shell = C.shellOf(record.uid)
    if shell ~= nil and type(shell.getPersistentOutfitID) == "function" then
        local outfit = tonumber(shell:getPersistentOutfitID())
        if outfit ~= nil then Follow.outfit[record.uid] = outfit end
    end
    local outfit = Follow.outfit[record.uid]
    if outfit == nil or (Follow.recent[entry.owner] or 0) <= now then return false end
    if now - (Follow.sweptAt[record.uid] or -1e12) < Follow.data.sweepGapMs then return false end
    Follow.sweptAt[record.uid] = now
    local cell = type(getCell) == "function" and getCell() or nil
    local ox, oy, oz = Follow.ownerPos(owner)
    if cell == nil or ox == nil then return false end
    local body = Follow.plainNear(cell, ox, oy, math.floor(oz or 0), outfit)
    local guard = ProjectALife.OrphanGuard
    if body == nil or type(guard.dropBody) ~= "function" or not guard.dropBody(body) then return false end
    Follow.metrics.plainDropped = Follow.metrics.plainDropped + 1
    local fresh = ProjectALife.ActorRegistry.read(record.uid)
    local watchdog = ProjectALife.Watchdog
    if fresh ~= nil and fresh.lifecycle == "dormant" and (watchdog == nil or watchdog.bindings[record.uid] == nil) then
        local spot = Follow.spot(owner, ox, oy, oz)
        if spot ~= nil and ProjectALife.ActorRegistry.update(fresh.uid, fresh.revision,
                function(r) r.worldPosition = spot end) ~= nil then
            Follow.metrics.restored = Follow.metrics.restored + 1
        end
    end
    return true
end

function Follow.spot(owner, px, py, pz)
    local C = ProjectALife.Companions
    if px == nil then px, py, pz = C.xyz(owner) end
    if px == nil then return nil end
    local facing = 0
    pcall(function() facing = owner:getForwardDirection():getDirection() end)
    for ring = 1, C.settings.placeReach do
        for step = 0, 7 do
            local angle = facing + math.pi + (step - 3.5) * 0.45
            local square = C.safeSquare(px + math.cos(angle) * (ring + 1), py + math.sin(angle) * (ring + 1), pz)
            if square ~= nil then return { x = square:getX() + 0.5, y = square:getY() + 0.5, z = square:getZ() } end
        end
    end
    return nil
end

function Follow.carry(record, now)
    if record.lifecycle ~= "dormant" or not Follow.on() then return false end
    local C = ProjectALife.Companions
    if Follow.following(record) == nil then return false end
    local owner = C.ownerOf(record)
    local at = record.worldPosition
    if owner == nil or type(at) ~= "table" then return false end
    local ox, oy, oz = Follow.ownerPos(owner)
    if ox == nil or tonumber(at.x) == nil or tonumber(at.y) == nil then return false end
    local gap = math.sqrt((at.x - ox) ^ 2 + (at.y - oy) ^ 2)
    if gap <= Follow.data.carryTiles then return false end
    local last = Follow.carriedAt[record.uid]
    if last ~= nil and now - last < Follow.data.carryGapMs then return false end
    Follow.carriedAt[record.uid] = now
    local spot = Follow.spot(owner, ox, oy, oz)
    local actors = ProjectALife.ActorRegistry
    if spot == nil or actors == nil or type(actors.update) ~= "function" then
        Follow.metrics.carryRefused = Follow.metrics.carryRefused + 1
        return false
    end
    local updated = actors.update(record.uid, record.revision, function(r) r.worldPosition = spot end)
    if updated == nil then
        Follow.metrics.carryRefused = Follow.metrics.carryRefused + 1
        return false
    end
    Follow.metrics.carried = Follow.metrics.carried + 1
    return true
end

function Follow.qaLine()
    local m = Follow.metrics
    return "[ALIFE-QA] CompanionFollow: all=" .. tostring(Follow.on()) .. " suppress=" .. tostring(Follow.suppress())
        .. " accepted=" .. m.accepted .. " carried=" .. m.carried .. " carryRefused=" .. m.carryRefused
        .. " locked=" .. m.locked .. " squadHeld=" .. m.squadHeld .. " transits=" .. m.transits
        .. " held=" .. m.held .. " plainDropped=" .. m.plainDropped .. " restored=" .. m.restored
end

return Follow
