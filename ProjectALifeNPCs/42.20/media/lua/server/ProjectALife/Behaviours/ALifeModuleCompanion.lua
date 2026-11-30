require "ProjectALife/Behaviours/ALifeModuleRegistry"
require "ProjectALife/Companions/ALifeCompanions"
require "ProjectALife/Companions/ALifeCompanionCqb"
require "ProjectALife/Companions/ALifeCompanionFollow"
require "ProjectALife/Companions/ALifeCompanionRide"
require "ProjectALife/Movement/ALifeLadders"
require "ProjectALife/Companions/ALifeCompanionSheetServer"

ProjectALife = ProjectALife or {}

local Registry = ProjectALife.ModuleRegistry

local M = {
    settings = { idleMs = 400, holdTolerance = 1.2, slotTolerance = 2.0, ownerSlack = 1.2, rosterMs = 2000,
        followTimeoutMs = 5000, floorTimeoutMs = 9000 },
    rosters = {},
    slotCache = {},
    covers = {},
    sneakNow = {},
    floorSince = {},
    threats = { atMs = -1e12, list = {} },
    metrics = { follow = 0, hold = 0, wait = 0, away = 0, floor = 0, refused = 0, slotHits = 0, slotWalls = 0,
        sneak = 0, lights = 0, covers = 0, coverHolds = 0 },
}
ProjectALife.ModuleCompanion = M

function M.companions()
    return ProjectALife.Companions
end

function M.rosterIndex(actor, owner, now)
    local C = M.companions()
    local key = C.entry(actor).owner
    local cached = M.rosters[key]
    if cached == nil or now >= cached.untilMs then
        cached = { uids = C.roster(key), untilMs = now + M.settings.rosterMs }
        M.rosters[key] = cached
    end
    local count = math.max(1, #cached.uids)
    for index, uid in ipairs(cached.uids) do
        if uid == actor.uid then return index, count end
    end
    return 1, count
end

function M.facingOf(player)
    local angle = 0
    pcall(function() angle = player:getForwardDirection():getDirection() end)
    return tonumber(angle) or 0
end

function M.running(player)
    local yes = false
    pcall(function() yes = player:isRunning() == true or player:isSprinting() == true end)
    return yes
end

function M.face(shell, x, y)
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.face) == "function" then return speech.face(shell, { x = x, y = y }) end
    pcall(function() shell:faceLocationF(x, y) end)
    return true
end

function M.mark(shell)
    local data = nil
    pcall(function() data = shell:getModData() end)
    if type(data) == "table" then data.ProjectALifeCompanion = true end
end

function M.idle(actor, context, intent)
    if type(context.setActivity) == "function" then context.setActivity(actor, "idle", intent) end
    return { kind = "idle", intent = intent, cooldownUntilMs = context.now + M.settings.idleMs }
end

function M.go(actor, shell, context, point, intent, pace, timeoutMs, tolerance)
    if type(context.startMovement) ~= "function" then return nil end
    local state = context.startMovement(actor, shell, point, intent,
        { pace = pace, timeoutMs = timeoutMs or M.settings.followTimeoutMs, tolerance = tolerance or 1.0 })
    if state == nil then M.metrics.refused = M.metrics.refused + 1 end
    return state
end

M.DOOR_FLAGS = { "doorN", "doorW", "DoorWallN", "DoorWallW" }

function M.doorAt(x, y, z)
    if type(getCell) ~= "function" or IsoFlagType == nil then return false end
    local cell = getCell()
    local square = cell ~= nil and cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) or nil
    if square == nil or type(square.getProperties) ~= "function" then return false end
    local properties = square:getProperties()
    if properties == nil or type(properties.has) ~= "function" then return false end
    for _, name in ipairs(M.DOOR_FLAGS) do
        local flag = IsoFlagType[name]
        if flag ~= nil and properties:has(flag) == true then return true end
    end
    return false
end

function M.freeNear(x, y, z, radius)
    local bestX, bestY, bestD
    for dx = -radius, radius do
        for dy = -radius, radius do
            local cx, cy = math.floor(x) + dx + 0.5, math.floor(y) + dy + 0.5
            if M.companions().floorState(cx, cy, z) == "ok" and not M.doorAt(cx, cy, z) then
                local d = (cx - x) ^ 2 + (cy - y) ^ 2
                if bestD == nil or d < bestD then bestX, bestY, bestD = cx, cy, d end
            end
        end
    end
    return bestX, bestY
end

function M.slotFor(actor, px, py, pz, facing, index, count, spacing, now)
    local C = M.companions()
    local rules = C.rules()
    local key = math.floor(px) .. ":" .. math.floor(py) .. ":" .. math.floor(pz) .. ":" .. math.floor((facing or 0) * 4)
        .. ":" .. index .. ":" .. count .. ":" .. spacing
    local hit = M.slotCache[actor.uid]
    if hit ~= nil and hit.key == key and now < hit.untilMs then
        M.metrics.slotHits = M.metrics.slotHits + 1
        return hit.x, hit.y
    end
    local x, y = nil, nil
    local ownerInDoor = M.doorAt(px, py, pz)
    for order, point in ipairs(rules.slotCandidates(px, py, facing, index, count, spacing)) do
        local crowds = ownerInDoor and (point[1] - px) ^ 2 + (point[2] - py) ^ 2 < 4
        if C.floorState(point[1], point[2], pz) == "ok" and C.lineClear(px, py, point[1], point[2], pz)
            and not crowds and not M.doorAt(point[1], point[2], pz) then
            x, y = point[1], point[2]
            if order > 1 then M.metrics.slotWalls = M.metrics.slotWalls + 1 end
            break
        end
    end
    if x == nil then
        local bx, by = rules.followSlot(px, py, facing, index, count, spacing)
        x, y = M.freeNear(bx, by, pz, 3)
        if x == nil then x, y = C.groundedNear(bx, by, pz, 3) end
        if x == nil then x, y = C.groundedNear(px, py, pz, 2) end
    end
    M.slotCache[actor.uid] = { key = key, x = x, y = y, untilMs = now + 400 }
    return x, y
end

function M.sneaking(character)
    if character == nil or type(character.isSneaking) ~= "function" then return false end
    local ok, yes = pcall(character.isSneaking, character)
    return ok and yes == true
end

function M.quiet(data)
    data.ProjectALifeSneakWant = true
    data.ProjectALifeSneakUntilMs = M.companions().nowMs() + 1500
    data.ProjectALifeCompanionSneak = true
    M.metrics.sneak = M.metrics.sneak + 1
end

function M.posture(actor, shell, context, state, owner)
    local rules = M.companions().rules()
    local data = nil
    pcall(function() data = shell:getModData() end)
    if type(data) ~= "table" then return false end
    local sneak = rules.sneakWanted(state, M.sneaking(owner))
    if sneak then
        M.quiet(data)
    elseif data.ProjectALifeCompanionSneak == true then
        data.ProjectALifeSneakWant = nil
        data.ProjectALifeCompanionSneak = nil
    end
    M.lamp(shell, data, state)
    return sneak
end

function M.indoors(shell)
    local indoors, powered = false, true
    pcall(function()
        local square = shell:getCurrentSquare()
        if square == nil then return end
        indoors = square:isOutside() ~= true
        if indoors and type(square.haveElectricity) == "function" then powered = square:haveElectricity() == true end
    end)
    return indoors, powered
end

function M.lamp(shell, data, state)
    local hour = nil
    pcall(function() hour = getGameTime():getHour() end)
    local indoors, powered = M.indoors(shell)
    local C = M.companions()
    local owns = C.ownsLight(shell, C.nowMs())
    local want = C.rules().lightWanted(state, hour, indoors, powered, owns) == true
    if (data.ProjectALifeCompanionLight == true) == want then return want end
    data.ProjectALifeFlashlight = want or nil
    data.ProjectALifeCompanionLight = want or nil
    M.metrics.lights = M.metrics.lights + 1
    if type(isServer) == "function" and isServer() then pcall(function() shell:transmitModData() end) end
    return want
end

function M.nearestThreat(shell, now)
    local rules = M.companions().rules()
    local cache = M.threats
    if now - cache.atMs >= rules.COVER.scanMs then
        cache.atMs, cache.list = now, {}
        local quiet = ProjectALife.CorpseAnimal
        pcall(function()
            local list = getCell():getZombieList()
            for index = 0, list:size() - 1 do
                local zombie = list:get(index)
                local data = zombie:hasModData() and zombie:getModData() or nil
                if not zombie:isDead() and not (type(data) == "table" and data.ProjectALifeUID ~= nil)
                        and not (ProjectALife.ForeignAllies ~= nil and ProjectALife.ForeignAllies.is(zombie))
                        and not (quiet ~= nil and quiet.skipTarget(zombie)) then
                    cache.list[#cache.list + 1] = zombie
                end
            end
        end)
    end
    local reach = rules.COVER.threatTiles ^ 2
    local best, bestD = nil, reach
    for _, zombie in ipairs(cache.list) do
        local d = (zombie:getX() - shell:getX()) ^ 2 + (zombie:getY() - shell:getY()) ^ 2
        if d < bestD then best, bestD = zombie, d end
    end
    return best
end

function M.cover(actor, shell, context, state)
    local rules = M.companions().rules()
    local threat = M.nearestThreat(shell, context.now)
    local data = nil
    pcall(function() data = shell:getModData() end)
    local finder = ProjectALife.ModuleCover
    local held = M.covers[actor.uid]
    if threat == nil or finder == nil or type(finder.find) ~= "function" then
        M.covers[actor.uid] = nil
        return nil
    end
    if held == nil or context.now >= held.untilMs then
        local point = finder.find(shell, threat, { away = true })
        held = { x = point and point.x, y = point and point.y, z = point and point.z, toSelf = point and point.toSelf,
            untilMs = context.now + rules.COVER.repathMs }
        M.covers[actor.uid] = held
    end
    M.face(shell, threat:getX(), threat:getY())
    if held.x == nil then return nil end
    local off = (shell:getX() - held.x) ^ 2 + (shell:getY() - held.y) ^ 2 > rules.COVER.atTiles ^ 2
    if off then
        local pace = (held.toSelf or 0) > rules.COVER.runTiles and "run" or "walk"
        local moved = M.go(actor, shell, context, { x = held.x, y = held.y, z = held.z or shell:getZ() }, "companion_cover", pace, 6000, 0.6)
        if moved ~= nil then
            M.metrics.covers = M.metrics.covers + 1
            return moved
        end
        return nil
    end
    if type(data) == "table" then M.quiet(data) end
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.noteCoverArrival) == "function" then
        combat.noteCoverArrival(shell, { coverPoint = { x = held.x, y = held.y }, coverUntilMs = context.now + rules.COVER.holdMs })
    end
    M.metrics.coverHolds = M.metrics.coverHolds + 1
    return M.idle(actor, context, "companion_cover_hold")
end

function M.ladderFollow(actor, shell, context, goal)
    local ladders = ProjectALife.Ladders
    if ladders == nil then return nil end
    local since = M.floorSince[actor.uid]
    if not ladders.active(shell) and (since == nil or context.now - since < ladders.data.followStuckMs) then return nil end
    local io = {
        walk = function(point)
            return M.go(actor, shell, context, point, "companion_ladder", "run", M.settings.floorTimeoutMs, ladders.data.arriveTiles)
        end,
    }
    local status, walking = ladders.step(shell, goal, context.now, io)
    if status == "walk" and walking ~= nil then return walking end
    if status == "walk" or status == "climb" then return M.idle(actor, context, "companion_ladder") end
    if status == "done" then M.floorSince[actor.uid] = nil end
    return nil
end

function M.follow(actor, shell, context, state, owner)
    local C = M.companions()
    local rules = C.rules()
    local px, py, pz = owner:getX(), owner:getY(), owner:getZ()
    local sx, sy, sz = shell:getX(), shell:getY(), shell:getZ()
    local spacing = tonumber(state.spacing) or 3
    if state.move == "come" then spacing = 1.6 end
    local gapOwner = math.sqrt((sx - px) ^ 2 + (sy - py) ^ 2)
    if math.abs(sz - pz) > 0.5 then
        M.metrics.floor = M.metrics.floor + 1
        M.floorSince[actor.uid] = M.floorSince[actor.uid] or context.now
        local laddered = M.ladderFollow(actor, shell, context, { x = px, y = py, z = pz })
        if laddered ~= nil then return laddered end
        local moved = M.go(actor, shell, context, { x = px, y = py, z = pz }, "companion_floor", "run",
            M.settings.floorTimeoutMs, 1.6)
        if moved ~= nil then return moved end
        return M.idle(actor, context, "companion_floor_wait")
    end
    M.floorSince[actor.uid] = nil
    local facing = M.facingOf(owner)
    local index, count = M.rosterIndex(actor, owner, context.now)
    local tx, ty = M.slotFor(actor, px, py, pz, facing, index, count, spacing, context.now)
    if tx == nil then return M.idle(actor, context, "companion_follow_blocked") end
    local gapSlot = math.sqrt((sx - tx) ^ 2 + (sy - ty) ^ 2)
    if gapOwner <= spacing + M.settings.ownerSlack and gapSlot <= M.settings.slotTolerance then
        M.metrics.follow = M.metrics.follow + 1
        if state.watchBack == true then
            M.face(shell, px - math.cos(facing) * 6, py - math.sin(facing) * 6)
        elseif not M.running(owner) then
            M.face(shell, px + math.cos(facing) * 6, py + math.sin(facing) * 6)
        end
        return M.idle(actor, context, "companion_follow")
    end
    local pace = "walk"
    if gapOwner > rules.MOVE.runTiles or M.running(owner) or state.move == "come" then pace = "run" end
    if M.sneakNow[actor.uid] == true and state.move ~= "come" and gapOwner <= rules.MOVE.runTiles * 2 then pace = "walk" end
    local moved = M.go(actor, shell, context, { x = tx, y = ty, z = pz }, "companion_follow", pace)
    if moved ~= nil then return moved end
    if gapOwner > spacing + M.settings.ownerSlack then
        moved = M.go(actor, shell, context, { x = px, y = py, z = pz }, "companion_follow", pace, nil, spacing)
        if moved ~= nil then return moved end
    end
    return M.idle(actor, context, "companion_follow_blocked")
end

function M.hold(actor, shell, context, state, relaxed)
    local anchor = type(state.anchor) == "table" and state.anchor or state.point
    local sx, sy, sz = shell:getX(), shell:getY(), shell:getZ()
    if type(anchor) == "table" and tonumber(anchor.x) ~= nil then
        local off = (sx - anchor.x) ^ 2 + (sy - anchor.y) ^ 2 > M.settings.holdTolerance ^ 2
            or math.abs(sz - (tonumber(anchor.z) or sz)) > 0.5
        if off then
            local moved = M.go(actor, shell, context, { x = anchor.x, y = anchor.y, z = tonumber(anchor.z) or sz },
                "companion_hold", "walk", 8000, 0.8)
            if moved ~= nil then return moved end
        end
    end
    local look = type(state.look) == "table" and state.look or nil
    if look ~= nil and tonumber(look.x) ~= nil then M.face(shell, look.x, look.y) end
    if relaxed then
        M.metrics.wait = M.metrics.wait + 1
        local life = ProjectALife.ModuleIdleLife
        if life ~= nil and type(life.postBeat) == "function" then
            local rest = life.postBeat(actor, shell, context)
            if rest ~= nil then return rest end
        end
        return M.idle(actor, context, "companion_wait")
    end
    M.metrics.hold = M.metrics.hold + 1
    return M.idle(actor, context, "companion_hold")
end

function M.evaluate(actor, shell, context)
    local C = M.companions()
    if C == nil or shell == nil then return nil end
    local state = C.stateOf(actor)
    if state == nil then return nil end
    M.mark(shell)
    local owner = C.ownerOf(actor)
    local ride = ProjectALife.CompanionRide
    if ride ~= nil then ride.leaveIfNeeded(actor, shell, state, owner, context.now) end
    if type(state.cqb) == "table" then
        local cqb = ProjectALife.CompanionCqb
        local held = cqb ~= nil and cqb.step(actor, shell, context, state) or nil
        if held ~= nil then return held end
        if cqb ~= nil and cqb.active(actor, state) then return M.idle(actor, context, "cqb_wait") end
    end
    local move = state.move or "follow"
    M.sneakNow[actor.uid] = M.posture(actor, shell, context, state, owner)
    if move == "cover" then
        local covered = M.cover(actor, shell, context, state)
        if covered ~= nil then return covered end
    end
    if move == "hold" or move == "cover" then return M.hold(actor, shell, context, state, false) end
    if move == "wait" then return M.hold(actor, shell, context, state, true) end
    if owner == nil then
        M.metrics.away = M.metrics.away + 1
        return M.idle(actor, context, "companion_owner_away")
    end
    if ride ~= nil then
        local riding = ride.step(actor, shell, context, state, owner)
        if riding ~= nil then return riding end
    end
    return M.follow(actor, shell, context, state, owner)
end

Registry.register({
    id = "companion",
    label = "Companion",
    summary = "Follows, holds and waits for the player who recruited this NPC.",
    kind = "orders",
    priority = 6,
    evaluate = function(actor, shell, context) return M.evaluate(actor, shell, context) end,
})

return M
