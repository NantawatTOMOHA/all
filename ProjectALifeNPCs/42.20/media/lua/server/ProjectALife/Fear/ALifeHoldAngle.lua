require "ProjectALife/Compat/ALifeFeatureGate"
require "ProjectALife/Fear/ALifeThreatWatch"
require "ProjectALife/Decisions/ALifeHostileAct"

ProjectALife = ProjectALife or {}

local Hold = {
    option = "Combat_HoldAngleAvoid",
    settings = {
        tickMs = 100,
        maxSpeed = 0.55,
        turnDegrees = 10,
        keepDegrees = 22,
        exitMs = 1500,
        scanTiles = 12,
        stepTiles = 0.5,
        halfWidth = 1.25,
        spread = 0.14,
        reach = 6,
        stairDepth = 1.2,
        floorTolerance = 0.6,
        backoff = 1.0,
        arriveTiles = 1.6,
        holdMaxMs = 60000,
        waitResetMs = 25000,
        retireTiles = 14,
        retireMs = 25000,
        exposeMs = 500,
        pushGapMs = 3500,
        pushPercent = { fresh = 35, seasoned = 10, veteran = 0, predator = 0 },
        logGapMs = 6000,
        pruneMs = 30000,
        coverMs = 1500,
        sampleCap = 48,
        sweepMs = 250,
        sweepGapMs = 1200,
        sweepTiles = 40,
    },
    rows = {},
    cones = {},
    zones = {},
    waits = {},
    pushed = {},
    pushSeen = {},
    logged = {},
    live = 0,
    swept = {},
    lastTickAtMs = 0,
    nextSweepAtMs = 0,
    nextPruneAtMs = 0,
    nextId = 0,
    metrics = { scans = 0, anchors = 0, held = 0, drops = 0, guards = 0, holds = 0, retreats = 0, walks = 0,
        pushes = 0, exposed = 0, zones = 0, zoneHits = 0, retires = 0, swept = 0, byKind = {} },
}
ProjectALife.HoldAngle = Hold

function Hold.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Hold.enabled()
    local gate = ProjectALife.FeatureGate
    if gate == nil or type(gate.flag) ~= "function" then return true end
    return gate.flag(Hold.option, true)
end

function Hold.holdMs()
    local gate = ProjectALife.FeatureGate
    local seconds = 2.5
    if gate ~= nil and type(gate.number) == "function" then seconds = gate.number("Combat_HoldAngleSeconds", 2.5, 1, 10) end
    return math.floor(seconds * 1000)
end

function Hold.memoryMs()
    local gate = ProjectALife.FeatureGate
    local seconds = 120
    if gate ~= nil and type(gate.number) == "function" then seconds = gate.number("Combat_KillZoneMemorySeconds", 120, 10, 900) end
    return math.floor(seconds * 1000)
end

function Hold.reset()
    Hold.rows, Hold.cones, Hold.zones, Hold.waits, Hold.pushed, Hold.logged, Hold.swept = {}, {}, {}, {}, {}, {}, {}
    Hold.pushSeen = {}
    Hold.live, Hold.lastTickAtMs, Hold.nextPruneAtMs, Hold.nextId, Hold.nextSweepAtMs = 0, 0, 0, 0, 0
    Hold.metrics = { scans = 0, anchors = 0, held = 0, drops = 0, guards = 0, holds = 0, retreats = 0, walks = 0,
        pushes = 0, exposed = 0, zones = 0, zoneHits = 0, retires = 0, swept = 0, byKind = {} }
end

function Hold.hash(text)
    local seed = 0
    text = tostring(text)
    for index = 1, #text do seed = (seed * 31 + string.byte(text, index)) % 2147483647 end
    return seed
end

function Hold.say(key, text, now)
    local last = Hold.logged[key]
    if last ~= nil and now >= last and now - last < Hold.settings.logGapMs then return end
    Hold.logged[key] = now
    pcall(print, "[ALIFE] holdangle " .. text)
end

function Hold.xyz(object)
    local x, y, z
    pcall(function() x, y, z = object:getX(), object:getY(), object:getZ() end)
    return x, y, z
end

function Hold.alive(body)
    if body == nil then return false end
    local ok, dead = pcall(function() return body:isDead() end)
    return ok and dead ~= true
end

function Hold.squareAt(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local ok, square = pcall(function() return getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z)) end)
    if ok then return square end
    return nil
end

function Hold.stairsAt(x, y, z)
    local square = Hold.squareAt(x, y, z)
    if square == nil or type(square.HasStairs) ~= "function" then return false end
    local ok, has = pcall(square.HasStairs, square)
    return ok and has == true
end

function Hold.blockedBetween(a, b)
    if a == nil or b == nil or type(a.isBlockedTo) ~= "function" then return false end
    local ok, blocked = pcall(a.isBlockedTo, a, b)
    return ok and blocked == true
end

function Hold.lineClear(px, py, pz, tx, ty)
    if LosUtil == nil or type(getCell) ~= "function" then return true end
    local ok, result = pcall(function()
        return LosUtil.lineClear(getCell(), math.floor(px), math.floor(py), math.floor(pz), math.floor(tx), math.floor(ty),
            math.floor(pz), false)
    end)
    if not ok or result == nil then return true end
    local line = ProjectALife.LineOfFire
    if line ~= nil and type(line.rayBlocked) == "function" then return not line.rayBlocked(result) end
    return result ~= LosUtil.TestResults.Blocked
end

function Hold.stairSquares(cx, cy, z)
    local list = {}
    for x = math.floor(cx) - 4, math.floor(cx) + 4 do
        for y = math.floor(cy) - 4, math.floor(cy) + 4 do
            if Hold.stairsAt(x, y, math.floor(z) - 1) then list[#list + 1] = { x = x, y = y } end
        end
    end
    return list
end

function Hold.probe(px, py, pz, fx, fy)
    local s = Hold.settings
    local steps = math.floor(s.scanTiles / s.stepTiles)
    local lastKey, tiles = nil, {}
    local alongX = math.abs(fx) >= math.abs(fy)
    local lat = alongX and { 0, 1 } or { 1, 0 }
    local ahead = alongX and { fx >= 0 and 1 or -1, 0 } or { 0, fy >= 0 and 1 or -1 }
    local previous
    local door
    local choke
    for index = 1, steps do
        local x, y = px + fx * index * s.stepTiles, py + fy * index * s.stepTiles
        local tx, ty = math.floor(x), math.floor(y)
        local key = tx .. "," .. ty
        if key ~= lastKey then
            lastKey = key
            local square = Hold.squareAt(tx, ty, pz)
            if Hold.stairsAt(tx, ty, math.floor(pz) - 1) then
                choke = { kind = "stairs", x = tx + 0.5, y = ty + 0.5, dist = index * s.stepTiles }
                break
            end
            if previous ~= nil and square ~= nil and Hold.blockedBetween(previous, square) then break end
            local left = Hold.squareAt(tx + lat[1], ty + lat[2], pz)
            local right = Hold.squareAt(tx - lat[1], ty - lat[2], pz)
            local both = square ~= nil and left ~= nil and right ~= nil
                and Hold.blockedBetween(square, left) and Hold.blockedBetween(square, right)
            local gate = false
            if square ~= nil and left ~= nil and right ~= nil and not both then
                local front = Hold.squareAt(tx + ahead[1], ty + ahead[2], pz)
                local leftFront = Hold.squareAt(tx + lat[1] + ahead[1], ty + lat[2] + ahead[2], pz)
                local rightFront = Hold.squareAt(tx - lat[1] + ahead[1], ty - lat[2] + ahead[2], pz)
                gate = front ~= nil and leftFront ~= nil and rightFront ~= nil and not Hold.blockedBetween(square, front)
                    and Hold.blockedBetween(left, leftFront) and Hold.blockedBetween(right, rightFront)
            end
            tiles[#tiles + 1] = { x = tx + 0.5, y = ty + 0.5, dist = index * s.stepTiles, both = both, gate = gate }
            previous = square
        end
    end
    if choke ~= nil then return choke end
    local closed = 0
    for index = 1, #tiles do
        if tiles[index].both then closed = closed + 1 end
    end
    for index = 1, #tiles do
        local tile = tiles[index]
        if tile.gate and tile.dist >= 1.5 then
            door = tile
            break
        end
    end
    if door ~= nil then return { kind = "door", x = door.x, y = door.y, dist = door.dist } end
    if #tiles >= 3 and closed >= math.floor(#tiles * 0.6) then
        local last = tiles[#tiles]
        return { kind = "corridor", x = last.x, y = last.y, dist = last.dist }
    end
    return nil
end

function Hold.build(row, player, px, py, pz, fx, fy)
    local choke = Hold.probe(px, py, pz, fx, fy)
    if choke == nil then return nil end
    if not Hold.lineClear(px, py, pz, choke.x, choke.y) then return nil end
    Hold.nextId = Hold.nextId + 1
    local cone = {
        id = Hold.nextId, key = row.key, player = player, kind = choke.kind,
        ox = px, oy = py, oz = pz, dx = fx, dy = fy, cx = choke.x, cy = choke.y, dist = choke.dist,
        range = choke.dist + Hold.settings.reach, held = false, stairs = {},
    }
    if choke.kind == "stairs" then
        cone.stairs = Hold.stairSquares(choke.x, choke.y, pz)
        local far, farD = nil, -1
        for index = 1, #cone.stairs do
            local tile = cone.stairs[index]
            local d = (tile.x + 0.5 - choke.x) ^ 2 + (tile.y + 0.5 - choke.y) ^ 2
            if d > farD then far, farD = tile, d end
        end
        if far ~= nil then cone.bx, cone.by = far.x + 0.5, far.y + 0.5 end
    end
    return cone
end

function Hold.contains(cone, x, y, z, margin)
    if type(cone) ~= "table" or x == nil then return false end
    margin = tonumber(margin) or 0
    local s = Hold.settings
    local rx, ry = x - cone.ox, y - cone.oy
    local along = rx * cone.dx + ry * cone.dy
    if along < -0.5 or along > cone.range + margin then return false end
    local lateral = math.abs(rx * cone.dy - ry * cone.dx)
    if lateral > s.halfWidth + margin + math.max(0, along) * s.spread then return false end
    local dz = (z or cone.oz) - cone.oz
    if math.abs(dz) <= s.floorTolerance then return true end
    if cone.kind == "stairs" and dz < 0 and dz >= -s.stairDepth then
        for index = 1, #cone.stairs do
            local tile = cone.stairs[index]
            if math.abs(x - (tile.x + 0.5)) <= 0.5 + margin and math.abs(y - (tile.y + 0.5)) <= 0.5 + margin then
                return true
            end
        end
    end
    return false
end

function Hold.exposedReason(player)
    local weapon
    pcall(function() weapon = player:getPrimaryHandItem() end)
    if weapon ~= nil and type(weapon.getCurrentAmmoCount) == "function" then
        local ok, count = pcall(weapon.getCurrentAmmoCount, weapon)
        if ok and tonumber(count) ~= nil and tonumber(count) <= 0 then return "empty" end
    end
    local down = false
    pcall(function() down = type(player.isOnFloor) == "function" and player:isOnFloor() == true end)
    if down then return "down" end
    return nil
end

function Hold.release(row, now)
    local cone = row.cone
    if cone ~= nil and cone.held then
        cone.held = false
        Hold.metrics.drops = Hold.metrics.drops + 1
        Hold.say("drop|" .. tostring(row.key), "drop key=" .. tostring(row.key) .. " kind=" .. tostring(cone.kind), now)
    end
    row.cone, row.sinceMs, row.badSinceMs, row.exposedSinceMs, row.ax, row.ay = nil, nil, nil, nil, nil, nil
end

function Hold.update(player, key, now)
    local s = Hold.settings
    local watch = ProjectALife.ThreatWatch
    local px, py, pz = Hold.xyz(player)
    if px == nil then return end
    local row = Hold.rows[key]
    if row == nil then
        row = { key = key }
        Hold.rows[key] = row
    end
    local speed = 0
    if row.px ~= nil and now > row.atMs then
        speed = math.sqrt((px - row.px) ^ 2 + (py - row.py) ^ 2) / ((now - row.atMs) / 1000)
        speed = (row.speed or 0) * 0.5 + speed * 0.5
    end
    row.px, row.py, row.pz, row.atMs, row.speed = px, py, pz, now, speed
    local weapon, ranged = watch.weaponOf(player)
    local entry = type(watch.hands) == "table" and watch.hands[key] or nil
    local aiming = weapon ~= nil and ranged == true and type(watch.aiming) == "function" and watch.aiming(player, entry, now) == true
    local fx, fy
    if aiming then
        pcall(function()
            local face = player:getForwardDirection()
            fx, fy = face:getX(), face:getY()
        end)
        local length = fx ~= nil and math.sqrt(fx * fx + fy * fy) or 0
        if length < 0.001 then aiming = false else fx, fy = fx / length, fy / length end
    end
    Hold.metrics.scans = Hold.metrics.scans + 1
    if not aiming then
        if row.aimLostMs == nil then row.aimLostMs = now end
        if now - row.aimLostMs > s.exitMs then Hold.release(row, now) end
        return
    end
    row.aimLostMs = nil
    local cone = row.cone
    local turned, kept = false, true
    if row.ax ~= nil then
        local dot = fx * row.ax + fy * row.ay
        turned = dot < math.cos(math.rad(s.turnDegrees))
        kept = dot >= math.cos(math.rad(s.keepDegrees))
    end
    local moving = speed > s.maxSpeed
    if row.ax == nil or ((cone == nil or not cone.held) and (turned or moving)) then
        row.ax, row.ay, row.sinceMs, row.badSinceMs = fx, fy, now, nil
        row.cone, row.nextProbeMs = nil, now
        cone = nil
    end
    if cone == nil then
        if not moving and now >= (row.nextProbeMs or 0) then
            row.nextProbeMs = now + 400
            row.cone = Hold.build(row, player, px, py, pz, row.ax, row.ay)
            if row.cone ~= nil then Hold.metrics.anchors = Hold.metrics.anchors + 1 end
        end
        return
    end
    if cone.held then
        if moving or not kept then
            if row.badSinceMs == nil then row.badSinceMs = now end
            if now - row.badSinceMs > s.exitMs then
                Hold.release(row, now)
                row.ax, row.ay, row.sinceMs, row.nextProbeMs = fx, fy, now, now
            end
        else
            row.badSinceMs = nil
        end
    elseif now - row.sinceMs >= Hold.holdMs() then
        cone.held = true
        cone.heldAtMs = now
        Hold.metrics.held = Hold.metrics.held + 1
        Hold.metrics.byKind[cone.kind] = (Hold.metrics.byKind[cone.kind] or 0) + 1
        Hold.say("held|" .. tostring(key) .. "|" .. cone.id, string.format("held key=%s kind=%s at=%.1f,%.1f,%d range=%.1f seconds=%.1f",
            tostring(key), cone.kind, cone.cx, cone.cy, math.floor(pz), cone.range, (now - row.sinceMs) / 1000), now)
    end
    if cone.held then
        local why = Hold.exposedReason(player)
        if why ~= nil then
            if row.exposedSinceMs == nil then
                row.exposedSinceMs = now
                Hold.metrics.exposed = Hold.metrics.exposed + 1
            end
            cone.exposed = now - row.exposedSinceMs >= s.exposeMs and why or nil
        else
            row.exposedSinceMs = nil
            cone.exposed = nil
        end
        cone.seenMs = now
    end
end

function Hold.refreshLive()
    local live = 0
    for _, row in pairs(Hold.rows) do
        if row.cone ~= nil and row.cone.held then live = live + 1 end
    end
    for _ in pairs(Hold.zones) do live = live + 1 end
    Hold.live = live
end

function Hold.prune(now)
    if now < Hold.nextPruneAtMs then return end
    Hold.nextPruneAtMs = now + Hold.settings.pruneMs
    for key, row in pairs(Hold.rows) do
        if row.cone == nil and (row.atMs == nil or now < row.atMs or now - row.atMs > Hold.settings.pruneMs) then Hold.rows[key] = nil end
    end
    for id, zone in pairs(Hold.zones) do
        if now < zone.untilMs - Hold.memoryMs() - 1000 or not Hold.zoneLive(zone, now) then Hold.zones[id] = nil end
    end
    for uid, wait in pairs(Hold.waits) do
        if now < wait.seenMs or now - wait.seenMs > Hold.settings.pruneMs then Hold.waits[uid] = nil end
    end
    for key, at in pairs(Hold.logged) do
        if now < at or now - at > Hold.settings.pruneMs then Hold.logged[key] = nil end
    end
    for key, at in pairs(Hold.pushSeen) do
        if now < at or now - at > Hold.settings.pruneMs then Hold.pushSeen[key] = nil end
    end
end

function Hold.tick(now)
    if not Hold.enabled() then
        if Hold.live > 0 then Hold.reset() end
        return 0
    end
    now = tonumber(now) or Hold.now()
    if now - Hold.lastTickAtMs < Hold.settings.tickMs then return 0 end
    Hold.lastTickAtMs = now
    Hold.prune(now)
    local speech, watch = ProjectALife.Speech, ProjectALife.ThreatWatch
    local presence = ProjectALife.ModuleTalkPresence
    if speech == nil or type(speech.authoritative) ~= "function" or not speech.authoritative() then return 0 end
    if watch == nil or presence == nil or type(presence.players) ~= "function" then return 0 end
    for _, player in ipairs(presence.players()) do
        if Hold.alive(player) then
            local key = type(speech.playerKey) == "function" and speech.playerKey(player) or nil
            if key ~= nil then pcall(Hold.update, player, key, now) end
        end
    end
    Hold.refreshLive()
    if Hold.live > 0 and now >= Hold.nextSweepAtMs then
        Hold.nextSweepAtMs = now + Hold.settings.sweepMs
        pcall(Hold.sweep, now)
    end
    return Hold.live
end

function Hold.recordOf(shell)
    local data
    pcall(function() data = shell:getModData() end)
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    local registry = ProjectALife.ActorRegistry
    if uid == nil or registry == nil then return nil, data end
    local reader = registry.peek or registry.read
    if type(reader) ~= "function" then return nil, data end
    local ok, record = pcall(reader, uid)
    if ok then return record, data end
    return nil, data
end

function Hold.groupOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory ~= nil and memory.groupId ~= nil then return tostring(memory.groupId) end
    return type(record) == "table" and record.uid ~= nil and tostring(record.uid) or nil
end

function Hold.stanceFor(record, cone)
    local relations = ProjectALife.Relations
    local stance = "hostile"
    if relations ~= nil and type(relations.playerStance) == "function" and cone.player ~= nil then
        local ok, answer = pcall(relations.playerStance, record, cone.player)
        if ok and type(answer) == "string" then stance = answer end
    end
    if stance == "hostile" or stance == "careful" then return stance end
    return nil
end

function Hold.coneFor(record, x, y, z, margin, now)
    local best, source
    for _, row in pairs(Hold.rows) do
        local cone = row.cone
        if cone ~= nil and cone.held and Hold.contains(cone, x, y, z, margin) then
            local stance = Hold.stanceFor(record, cone)
            if stance ~= nil then
                best, source = cone, stance
                break
            end
        end
    end
    if best ~= nil then return best, source end
    local group = Hold.groupOf(record)
    if group ~= nil then
        for _, zone in pairs(Hold.zones) do
            if zone.group == group and Hold.zoneLive(zone, now) and Hold.contains(zone, x, y, z, margin) then return zone, "zone" end
        end
    end
    return nil
end

function Hold.zoneLive(zone, now)
    return now < zone.untilMs
end

function Hold.pinnedBy(record, shell, now)
    local x, y, z = Hold.xyz(shell)
    if x == nil then return false end
    return Hold.coneFor(record, x, y, z, 0, now) ~= nil
end

function Hold.survivalShaken(record, shell, now)
    local survival = ProjectALife.Survival
    if survival == nil or type(survival.recentLoss) ~= "function" then return false end
    local ok, shaken = pcall(survival.recentLoss, record, shell, now)
    return ok and shaken == true
end

function Hold.mayPush(record, shell, cone, source, now)
    if cone.exposed ~= nil then
        local key = tostring(record.uid) .. "|" .. tostring(cone.id)
        if Hold.pushSeen[key] == nil then
            Hold.pushSeen[key] = now
            Hold.metrics.pushes = Hold.metrics.pushes + 1
        end
        return true, "exposed"
    end
    if source ~= "hostile" then return false end
    local risk = ProjectALife.Risk
    local temper = "seasoned"
    if risk ~= nil and type(risk.temperament) == "function" and type(record) == "table" and record.uid ~= nil then
        local ok, value = pcall(risk.temperament, record, now)
        if ok and type(value) == "string" then temper = value end
    end
    local percent = Hold.settings.pushPercent[temper] or 0
    local uid = tostring(record.uid)
    if percent <= 0 or Hold.hash(uid .. "|" .. tostring(cone.id)) % 100 >= percent then return false end
    if Hold.survivalShaken(record, shell, now) then return false end
    local last = Hold.pushed[cone.id]
    if last ~= nil and last.uid ~= uid and now >= last.atMs and now - last.atMs < Hold.settings.pushGapMs then return false end
    if last == nil or last.uid ~= uid then
        Hold.pushed[cone.id] = { uid = uid, atMs = now }
        Hold.metrics.pushes = Hold.metrics.pushes + 1
    end
    return true, "reckless"
end

function Hold.firstEntry(cone, sx, sy, sz, tx, ty, tz)
    local length = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
    local steps = math.min(Hold.settings.sampleCap, math.max(1, math.ceil(length / Hold.settings.stepTiles)))
    local previous = { x = sx, y = sy }
    for index = 1, steps do
        local f = index / steps
        local x, y, z = sx + (tx - sx) * f, sy + (ty - sy) * f, sz + (tz - sz) * f
        if Hold.contains(cone, x, y, z, 0) then return index, previous end
        previous = { x = x, y = y }
    end
    return nil
end

function Hold.retreatPoint(cone, sx, sy, sz, record)
    local side = (Hold.hash(tostring(record and record.uid)) % 2 == 0) and 1 or -1
    if cone.bx ~= nil then
        local ax, ay = cone.bx - cone.cx, cone.by - cone.cy
        local length = math.sqrt(ax * ax + ay * ay)
        if length < 0.01 then ax, ay, length = -cone.dx, -cone.dy, 1 end
        ax, ay = ax / length, ay / length
        return { x = cone.bx + ax * 2.2 - ay * side * 1.5, y = cone.by + ay * 2.2 + ax * side * 1.5, z = math.floor(cone.oz) - 1 }
    end
    local out = cone.range + 2
    local width = Hold.settings.halfWidth + out * Hold.settings.spread + 1.5
    return { x = cone.ox + cone.dx * out - cone.dy * side * width, y = cone.oy + cone.dy * out + cone.dx * side * width, z = sz }
end

function Hold.stamp(shell, data, point, now)
    if type(data) ~= "table" then return end
    data.ProjectALifeCoverUntilMs = now + Hold.settings.coverMs
    data.ProjectALifeCoverX, data.ProjectALifeCoverY = point.x, point.y
end

function Hold.exempt(data)
    if type(data) ~= "table" then return true end
    local conduct = data.ProjectALifeConduct
    return conduct == "sniper" or conduct == "overwatch" or data.ProjectALifeViewpoint == true
end

function Hold.guard(shell, destination, pace, force)
    if Hold.live == 0 or type(destination) ~= "table" or destination.x == nil or not Hold.enabled() then return nil end
    local now = Hold.now()
    local record, data = Hold.recordOf(shell)
    if record == nil or Hold.exempt(data) then return nil end
    local sx, sy, sz = Hold.xyz(shell)
    if sx == nil then return nil end
    local tz = tonumber(destination.z) or sz
    local margin = 0.35
    local here, source = Hold.coneFor(record, sx, sy, sz, 0, now)
    local metrics = Hold.metrics
    metrics.guards = metrics.guards + 1
    local cone = here
    local entryIndex, before
    if cone == nil then
        for _, row in pairs(Hold.rows) do
            local candidate = row.cone
            if candidate ~= nil and candidate.held and entryIndex == nil then
                local index, previous = Hold.firstEntry(candidate, sx, sy, sz, destination.x, destination.y, tz)
                if index ~= nil then
                    local answer = Hold.stanceFor(record, candidate)
                    if answer ~= nil then cone, source, entryIndex, before = candidate, answer, index, previous end
                end
            end
        end
        if cone == nil then
            local group = Hold.groupOf(record)
            for _, zone in pairs(Hold.zones) do
                if cone == nil and zone.group == group and Hold.zoneLive(zone, now) then
                    local index, previous = Hold.firstEntry(zone, sx, sy, sz, destination.x, destination.y, tz)
                    if index ~= nil then cone, source, entryIndex, before = zone, "zone", index, previous end
                end
            end
        end
        if cone == nil then return nil end
    end
    local uid = tostring(record.uid)
    local push, why = Hold.mayPush(record, shell, cone, source, now)
    if push then
        Hold.say("push|" .. uid .. "|" .. cone.id, "push uid=" .. uid .. " cone=" .. cone.id .. " why=" .. tostring(why), now)
        return nil
    end
    local wait = Hold.waits[uid]
    if wait == nil or wait.coneId ~= cone.id or now < wait.seenMs or now - wait.seenMs > Hold.settings.waitResetMs then
        wait = { sinceMs = now, coneId = cone.id, seenMs = now }
        Hold.waits[uid] = wait
    end
    wait.seenMs = now
    if wait.retireUntilMs ~= nil and now < wait.retireUntilMs then
        local point = wait.retirePoint
        if point ~= nil and (point.x - sx) ^ 2 + (point.y - sy) ^ 2 > Hold.settings.arriveTiles ^ 2 then
            metrics.walks = metrics.walks + 1
            return { x = point.x, y = point.y, z = point.z, pace = "walk" }
        end
        wait.sinceMs, wait.retireUntilMs, wait.retirePoint = now, nil, nil
    end
    if now - wait.sinceMs >= Hold.settings.holdMaxMs then
        wait.retireUntilMs = now + Hold.settings.retireMs
        local out = Hold.settings.retireTiles
        local ax, ay = sx - cone.cx, sy - cone.cy
        local length = math.sqrt(ax * ax + ay * ay)
        if length < 0.01 then ax, ay, length = -cone.dx, -cone.dy, 1 end
        wait.retirePoint = { x = cone.cx + ax / length * out, y = cone.cy + ay / length * out, z = sz }
        metrics.retires = metrics.retires + 1
        Hold.say("retire|" .. uid, "retire uid=" .. uid .. " cone=" .. cone.id .. " after=" .. math.floor((now - wait.sinceMs) / 1000) .. "s", now)
        return { x = wait.retirePoint.x, y = wait.retirePoint.y, z = wait.retirePoint.z, pace = "walk" }
    end
    if here ~= nil then
        local dNow = (sx - cone.cx) ^ 2 + (sy - cone.cy) ^ 2
        local dThere = (destination.x - cone.cx) ^ 2 + (destination.y - cone.cy) ^ 2
        if dThere >= dNow + 0.25 and not Hold.contains(cone, destination.x, destination.y, tz, 0) then return nil end
        metrics.retreats = metrics.retreats + 1
        local point = Hold.retreatPoint(cone, sx, sy, sz, record)
        Hold.say("retreat|" .. uid .. "|" .. cone.id, "retreat uid=" .. uid .. " cone=" .. cone.id .. " source=" .. tostring(source), now)
        return { x = point.x, y = point.y, z = point.z, pace = "run" }
    end
    local back = Hold.settings.backoff
    local hx, hy = before.x, before.y
    local ax, ay = sx - hx, sy - hy
    local gap = math.sqrt(ax * ax + ay * ay)
    local holdPoint = { x = hx, y = hy, z = sz }
    if gap > 0.01 and entryIndex > 1 then
        local pull = math.min(back, gap)
        holdPoint.x, holdPoint.y = hx + ax / gap * pull, hy + ay / gap * pull
    end
    if (holdPoint.x - sx) ^ 2 + (holdPoint.y - sy) ^ 2 > Hold.settings.arriveTiles ^ 2 then
        metrics.walks = metrics.walks + 1
        return { x = holdPoint.x, y = holdPoint.y, z = sz, pace = "walk" }
    end
    metrics.holds = metrics.holds + 1
    Hold.stamp(shell, data, { x = sx, y = sy }, now)
    Hold.say("hold|" .. uid .. "|" .. cone.id, "hold uid=" .. uid .. " cone=" .. cone.id .. " kind=" .. tostring(cone.kind)
        .. " source=" .. tostring(source) .. " at=" .. string.format("%.1f,%.1f", sx, sy), now)
    return true
end

function Hold.zoneFrom(cone, group, now)
    Hold.nextId = Hold.nextId + 1
    local zone = {}
    for k, v in pairs(cone) do zone[k] = v end
    zone.id, zone.group, zone.held, zone.player, zone.exposed = Hold.nextId, group, nil, nil, nil
    zone.untilMs = now + Hold.memoryMs()
    return zone
end

function Hold.noteLoss(groupId, position, now)
    if groupId == nil or type(position) ~= "table" or position.x == nil or Hold.live == 0 then return false end
    now = tonumber(now) or Hold.now()
    local group = tostring(groupId)
    for _, row in pairs(Hold.rows) do
        local cone = row.cone
        if cone ~= nil and cone.held and Hold.contains(cone, position.x, position.y, position.z, 0.5) then
            local found
            for _, zone in pairs(Hold.zones) do
                if zone.group == group and zone.sourceId == cone.id then found = zone end
            end
            if found ~= nil then
                found.untilMs = now + Hold.memoryMs()
            else
                local zone = Hold.zoneFrom(cone, group, now)
                zone.sourceId = cone.id
                Hold.zones[zone.id] = zone
                Hold.metrics.zones = Hold.metrics.zones + 1
                Hold.say("zone|" .. group .. "|" .. cone.id, string.format("killzone group=%s kind=%s at=%.1f,%.1f,%d for=%ds", group, cone.kind,
                    cone.cx, cone.cy, math.floor(cone.oz), math.floor(Hold.memoryMs() / 1000)), now)
            end
            Hold.metrics.zoneHits = Hold.metrics.zoneHits + 1
            Hold.refreshLive()
            return true
        end
    end
    return false
end

function Hold.noteHurt(shell, now)
    if Hold.live == 0 or shell == nil then return false end
    local record, data = Hold.recordOf(shell)
    if record == nil or type(data) ~= "table" then return false end
    local x, y, z = Hold.xyz(shell)
    local group = Hold.groupOf(record)
    if x == nil or group == nil then return false end
    return Hold.noteLoss(group, { x = x, y = y, z = z }, now)
end

function Hold.sweep(now)
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.pathToward) ~= "function" then return 0 end
    local s = Hold.settings
    local done = 0
    local requests = type(combat.pathRequests) == "table" and combat.pathRequests or {}
    for shell, request in pairs(requests) do
        if type(request) == "table" and request.x ~= nil and Hold.alive(shell) then
            local record = Hold.recordOf(shell)
            local uid = record ~= nil and tostring(record.uid) or nil
            local last = uid ~= nil and Hold.swept[uid] or nil
            if uid ~= nil and (last == nil or now < last or now - last >= s.sweepGapMs) then
                local verdict = Hold.guard(shell, request, request.pace, true)
                if verdict ~= nil then
                    Hold.swept[uid] = now
                    Hold.metrics.swept = Hold.metrics.swept + 1
                    done = done + 1
                    pcall(combat.pathToward, shell, { x = request.x, y = request.y, z = request.z }, request.pace or "walk", true)
                end
            end
        end
    end
    local registry, act = ProjectALife.ActorRegistry, ProjectALife.HostileAct
    if registry == nil or type(registry.each) ~= "function" or act == nil or type(act.shellFor) ~= "function" then return done end
    registry.each(function(record)
        if type(record) ~= "table" or record.lifecycle ~= "active" or record.uid == nil then return end
        local uid = tostring(record.uid)
        local last = Hold.swept[uid]
        if last ~= nil and now >= last and now - last < s.sweepGapMs then return end
        local shell = act.shellFor(record.uid)
        if shell == nil or not Hold.alive(shell) then return end
        local x, y, z = Hold.xyz(shell)
        if x == nil then return end
        local cone, source = Hold.coneFor(record, x, y, z, 0, now)
        if cone == nil then return end
        local _, data = Hold.recordOf(shell)
        if Hold.exempt(data) then return end
        local push = Hold.mayPush(record, shell, cone, source, now)
        if push then return end
        local point = Hold.retreatPoint(cone, x, y, z, record)
        Hold.swept[uid] = now
        Hold.metrics.swept = Hold.metrics.swept + 1
        done = done + 1
        pcall(combat.pathToward, shell, { x = point.x, y = point.y, z = point.z }, "run", true)
    end)
    return done
end

function Hold.qaLine()
    local m = Hold.metrics
    local kinds = {}
    for name, count in pairs(m.byKind) do kinds[#kinds + 1] = name .. "=" .. count end
    table.sort(kinds)
    return string.format("[ALIFE-QA] HoldAngle: scans=%d anchors=%d held=%d drops=%d guards=%d holds=%d walks=%d retreats=%d pushes=%d exposed=%d "
        .. "zones=%d zoneHits=%d retires=%d swept=%d live=%d kinds=%s", m.scans, m.anchors, m.held, m.drops, m.guards, m.holds, m.walks, m.retreats,
        m.pushes, m.exposed, m.zones, m.zoneHits, m.retires, m.swept, Hold.live, #kinds > 0 and table.concat(kinds, ",") or "-")
end

return Hold
