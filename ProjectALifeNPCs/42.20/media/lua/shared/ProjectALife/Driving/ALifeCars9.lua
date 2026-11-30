require "ProjectALife/Core/ALifeExperiments"
ProjectALife = ProjectALife or {}

local C9 = {
    data = { halfW = 0.9, halfL = 2.2, placeSnap = 10, pullRadius = 40, pullMaxSamples = 900, sampleMs = 500, graceMs = 3000,
        pursuitGraceMs = 9000, pullGiveUpMs = 25000, detourGiveUpMs = 20000, rerouteMs = 6000, rerouteBackoffMs = 10000,
        rerouteMax = 3, rerouteWindowMs = 120000, detourDist = { 30, 22 }, detourTurns = { 0.6, -0.6, 1.2, -1.2, 0 },
        detourMin = 12, vergeMs = 12000, holdRetryMs = 2000, turnMin = 0.55, turnTopSpeed = 8, turnLowSpeed = 2.5,
        turnDecel = 2.0, turnRadius = 3, turnFull = 1.5707963, legStep = 8, legMax = 24 },
    metrics = { placed = 0, snapped = 0, refused = 0, pulled = 0, returned = 0, parked = 0, detours = 0, detourNone = 0, held = 0,
        verge = 0, capped = 0, legs = 0, legDropped = 0, seatMoved = 0, seatQuiet = 0, aimSent = 0 },
    world = {},
}
ProjectALife.Cars9 = C9
C9.hold = { vergeAfter = 3, giveUp = 5, capMs = 30000, progressTiles = 6, boardTiles = 20, boardLegs = 2, legKeep = 64,
    vergeMs = 30000 }
C9.legs, C9.legCount = {}, 0
C9.metrics.roadHeld, C9.metrics.holdVerge, C9.metrics.noProgress = 0, 0, 0

function C9.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars9_" .. name) == true
end

function C9.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function C9.dist(ax, ay, bx, by)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function C9.count(name, by)
    C9.metrics[name] = (C9.metrics[name] or 0) + (by or 1)
end

function C9.log(text)
    local log = ProjectALife.DrivingLog
    if log ~= nil and type(log.add) == "function" then pcall(log.add, "[cars9] " .. text) end
end

function C9.world.roadAt(x, y)
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    local square = cell:getGridSquare(math.floor(x), math.floor(y), 0)
    if square == nil then return nil end
    local road = ProjectALife.Road
    if road == nil then return nil end
    if type(road.isRoadSquare) == "function" then
        local ok, answer = pcall(road.isRoadSquare, square)
        if ok and answer == true then return true end
    end
    if type(road.isPavedSurface) == "function" then
        local ok, answer = pcall(road.isPavedSurface, square)
        if ok and answer == true then return true end
    end
    return false
end

function C9.world.streetAt(x, y)
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    local road = ProjectALife.Road
    if cell == nil or road == nil or type(road.isStreetSquare) ~= "function" then return nil end
    local square = cell:getGridSquare(math.floor(x), math.floor(y), 0)
    if square == nil then return nil end
    local ok, answer = pcall(road.isStreetSquare, square, cell, 3)
    return ok and answer == true
end

function C9.world.graphSnap(x, y, radius)
    local offline = ProjectALife.CarOffline
    if offline == nil or type(offline.snap) ~= "function" then return nil end
    local ok, sx, sy = pcall(offline.snap, x, y, radius)
    if ok and sx ~= nil then return sx, sy end
    return nil
end

function C9.world.graphChain(sx, sy, dx, dy)
    local offline = ProjectALife.CarOffline
    if offline == nil or type(offline.chain) ~= "function" then return nil end
    local ok, points = pcall(offline.chain, sx, sy, dx, dy)
    if ok and type(points) == "table" then return points end
    return nil
end

function C9.roadAt(x, y)
    return C9.world.roadAt(x, y)
end

function C9.placementRefusal(x, y, heading)
    local here = C9.roadAt(x, y)
    if here == nil then return nil end
    if here == false then return "off_road" end
    local d = C9.data
    local h = C9.num(heading, 0)
    local fx, fy = math.cos(h), math.sin(h)
    local sx, sy = -fy, fx
    local off = 0
    local corners = { { d.halfL, d.halfW }, { d.halfL, -d.halfW }, { -d.halfL, d.halfW }, { -d.halfL, -d.halfW } }
    for index = 1, #corners do
        local c = corners[index]
        if C9.roadAt(x + fx * c[1] + sx * c[2], y + fy * c[1] + sy * c[2]) == false then off = off + 1 end
    end
    if off > 1 then return "off_road_footprint" end
    return nil
end

function C9.nearest(x, y, radius, inset)
    local budget = C9.data.pullMaxSamples
    local bx, by = math.floor(x), math.floor(y)
    local reach = inset or 1
    local need = reach > 1 and 4 or 3
    local function good(px, py)
        budget = budget - 1
        if C9.roadAt(px + 0.5, py + 0.5) ~= true then return false end
        local run = 0
        for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            if C9.roadAt(px + 0.5 + o[1] * reach, py + 0.5 + o[2] * reach) == true then run = run + 1 end
        end
        return run >= need
    end
    if good(bx, by) then return bx + 0.5, by + 0.5, 0 end
    local bestX, bestY, bestD = nil, nil, nil
    for r = 1, radius do
        local step = r > 6 and 2 or 1
        for dx = -r, r, step do
            for dy = -r, r, step do
                if dx == -r or dx == r or dy == -r or dy == r then
                    if budget <= 0 then return bestX, bestY, bestD end
                    local d = math.sqrt(dx * dx + dy * dy)
                    if (bestD == nil or d < bestD) and good(bx + dx, by + dy) then bestX, bestY, bestD = bx + dx + 0.5, by + dy + 0.5, d end
                end
            end
        end
        if bestD ~= nil and r >= bestD then break end
    end
    return bestX, bestY, bestD
end

function C9.snapPoint(x, y, radius)
    local gx, gy = C9.world.graphSnap(x, y, radius)
    if gx ~= nil and C9.roadAt(gx, gy) ~= false then return gx, gy end
    local nx, ny = C9.nearest(x, y, radius)
    if nx ~= nil then return nx, ny end
    return nil
end

function C9.placeAt(x, y, heading)
    if not C9.on("place_road") then return x, y end
    local why = C9.placementRefusal(x, y, heading)
    if why == nil then
        C9.count("placed")
        return x, y
    end
    local nx, ny = C9.nearest(x, y, C9.data.placeSnap, 2)
    if nx ~= nil and C9.placementRefusal(nx, ny, heading) == nil then
        C9.count("snapped")
        C9.log(string.format("spawn spot %.0f,%.0f is off the road (%s); moved to %.0f,%.0f", x, y, why, nx, ny))
        return nx, ny
    end
    C9.count("refused")
    C9.log(string.format("spawn spot %.0f,%.0f refused: %s", x, y, why))
    return nil, nil, why
end

function C9.streetSite(x, y)
    if not C9.on("site_street") then return true end
    local answer = C9.world.streetAt(x, y)
    return answer ~= false
end

function C9.snapLeg(points, fromX, fromY, keepLast)
    local out = {}
    local lx, ly = fromX, fromY
    local d = C9.data
    local total = type(points) == "table" and #points or 0
    for index = 1, total do
        local p = points[index]
        local last = index == total
        local gap = C9.dist(lx, ly, p.x, p.y)
        local steps = math.min(d.legMax, math.floor(gap / d.legStep))
        for k = 1, steps do
            local t = k / (steps + 1)
            local px, py = lx + (p.x - lx) * t, ly + (p.y - ly) * t
            local sx, sy = C9.snapPoint(px, py, d.legStep)
            if sx ~= nil and (#out == 0 or C9.dist(out[#out].x, out[#out].y, sx, sy) >= 2) then out[#out + 1] = { x = sx, y = sy } end
        end
        local sx, sy = C9.snapPoint(p.x, p.y, d.legStep * 2)
        if sx ~= nil then
            if #out == 0 or C9.dist(out[#out].x, out[#out].y, sx, sy) >= 2 then out[#out + 1] = { x = sx, y = sy, id = p.id } end
        elseif last and keepLast == true then
            out[#out + 1] = { x = p.x, y = p.y, id = p.id }
        else
            C9.count("legDropped")
        end
        lx, ly = p.x, p.y
    end
    C9.count("legs")
    return out
end

function C9.roadChain(sx, sy, dx, dy)
    local points = C9.world.graphChain(sx, sy, dx, dy)
    if points == nil then return nil end
    if not C9.on("leg_road") then return points end
    local clean = C9.snapLeg(points, sx, sy, false)
    if #clean == 0 and #points > 0 then return {} end
    return clean
end

function C9.eligible(s)
    if type(s) ~= "table" or s.vehicle == nil then return false end
    if ProjectALife.CarAttack and ProjectALife.CarAttack.active(s) then return false end
    if s.manual ~= true or s.phase ~= "driving" or s.braking or s.exitAt or s.detaching then return false end
    local drive = ProjectALife.Cars6Drive
    if drive == nil or type(drive.eligible) ~= "function" then return false end
    return drive.eligible(s) == true
end

function C9.row(s)
    local row = s.cars9
    if row == nil then
        row = { nextAt = 0, offMs = 0, blockedMs = 0, reroutes = 0, windowAt = 0, backoffUntil = 0 }
        s.cars9 = row
    end
    return row
end

function C9.setPull(s, x, y, kind, now)
    local n = s.navigation
    s.cars9Pull = { x = x, y = y, kind = kind, at = now }
    s.navigation = { retryAt = 0, index = 1, failedApproaches = n ~= nil and n.failedApproaches or nil,
        reverseTotal = n ~= nil and n.reverseTotal or nil }
    s.detourPoints, s.detourIndex, s.pathCurvature, s.reversing, s.plannedReverse = nil, nil, 0, nil, nil
end

function C9.pullDone(s, n, now)
    local pull = s.cars9Pull
    s.cars9Pull = nil
    if type(n) == "table" then
        n.path, n.search, n.retryAt, n.complete = nil, nil, 0, nil
        n.obstacle, n.failedAt, n.deadEndPath, n.offPath = nil, nil, nil, false
        n.markers = {}
    end
    s.detourPoints, s.detourIndex = nil, nil
    if pull ~= nil then
        if pull.kind == "return" then C9.count("returned") end
        C9.log("car " .. tostring(s.vehicle ~= nil and s.vehicle:getId() or "?") .. " reached its " .. tostring(pull.kind) .. " point; resuming the route")
    end
end

function C9.park(s, why)
    s.cars9Pull = nil
    s.braking = true
    s.stopReason = s.stopReason or why
    C9.count("parked")
    C9.log("car " .. tostring(s.vehicle ~= nil and s.vehicle:getId() or "?") .. " parked: " .. why)
end

function C9.guard(s, row, x, y, speed, now, dt)
    local d = C9.data
    local here = C9.roadAt(x, y)
    if here ~= false then
        row.offMs = 0
        local back = s.cars9Pull
        if here == true and back ~= nil and back.kind == "return" and now - back.at > 1500 then C9.pullDone(s, s.navigation, now) end
        return
    end
    row.offMs = row.offMs + dt
    if s.cars9VergeUntil ~= nil and now < s.cars9VergeUntil then return end
    local pursuit = (type(s.pursuit) == "table" and s.pursuit.over ~= true) or s.ram ~= nil
    if row.offMs < (pursuit and d.pursuitGraceMs or d.graceMs) then return end
    local pull = s.cars9Pull
    if pull == nil then
        local px, py = C9.snapPoint(x, y, d.pullRadius)
        if px == nil then
            C9.park(s, "Left the road and no road square within reach; parked.")
            return
        end
        C9.setPull(s, px, py, "return", now)
        C9.count("pulled")
        C9.log(string.format("car %s left the road at %.0f,%.0f for %.1f s; steering back to %.0f,%.0f", tostring(s.vehicle:getId()), x, y,
            row.offMs / 1000, px, py))
        return
    end
    if pull.kind == "return" and now - pull.at > d.pullGiveUpMs then
        C9.park(s, "Still off the road after steering back; parked.")
    end
end

function C9.detourPoint(x, y, heading)
    local d = C9.data
    for _, dist in ipairs(d.detourDist) do
        for _, turn in ipairs(d.detourTurns) do
            local px, py = x + math.cos(heading + turn) * dist, y + math.sin(heading + turn) * dist
            local sx, sy = C9.snapPoint(px, py, 8)
            if sx ~= nil and C9.dist(x, y, sx, sy) >= d.detourMin then return sx, sy end
        end
    end
    return nil
end

function C9.reroute(s, row, x, y, heading, speed, now, dt)
    local d = C9.data
    local n = s.navigation
    local pull = s.cars9Pull
    if pull ~= nil then
        row.blockedMs = 0
        if pull.kind == "detour" and now - pull.at > d.detourGiveUpMs then
            s.cars9Pull = nil
            if n ~= nil then n.path, n.search, n.retryAt = nil, nil, 0 end
        end
        return
    end
    if n == nil or n.failedAt == nil or speed > 0.5 or now < row.backoffUntil then
        row.blockedMs = 0
        return
    end
    row.blockedMs = row.blockedMs + dt
    if row.blockedMs < d.rerouteMs then return end
    row.blockedMs = 0
    if now - row.windowAt > d.rerouteWindowMs then row.windowAt, row.reroutes = now, 0 end
    if row.reroutes >= d.rerouteMax then
        row.backoffUntil = now + d.rerouteBackoffMs
        return
    end
    row.reroutes = row.reroutes + 1
    local px, py = C9.detourPoint(x, y, heading)
    if px == nil then
        row.backoffUntil = now + d.rerouteBackoffMs
        C9.count("detourNone")
        return
    end
    C9.setPull(s, px, py, "detour", now)
    C9.count("detours")
    C9.log(string.format("car %s blocked on its road; detour point %.0f,%.0f", tostring(s.vehicle:getId()), px, py))
end

function C9.junctionCap(s, x, y)
    local d = C9.data
    local route = s.route
    if type(route) ~= "table" or s.cars9Pull ~= nil then return nil end
    local index = s.waypoint or 1
    local a, b = route[index], route[index + 1]
    if a == nil or b == nil or a.kind == "dismount" then return nil end
    local ax, ay = a.x - x, a.y - y
    local bx, by = b.x - a.x, b.y - a.y
    local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
    if la < 0.5 or lb < 0.5 then return nil end
    local cross = ax * by - ay * bx
    local dot = ax * bx + ay * by
    local angle = math.abs(math.atan2(cross, dot))
    if angle < d.turnMin then return nil end
    local corner = math.max(d.turnLowSpeed, d.turnTopSpeed - (d.turnTopSpeed - d.turnLowSpeed) * math.min(1, angle / d.turnFull))
    return math.sqrt(corner * corner + 2 * d.turnDecel * math.max(0, la - d.turnRadius))
end

function C9.tick(s, now, speed, heading)
    local v = s.vehicle
    if v == nil then return end
    if ProjectALife.CarAttack and ProjectALife.CarAttack.active(s) then
        s.cars9, s.cars9Pull, s.cars9Cap = nil, nil, nil
        return
    end
    local row = C9.row(s)
    if now < row.nextAt then
        s.cars9Cap = row.cap
        return
    end
    local dt = row.lastAt ~= nil and math.min(1500, now - row.lastAt) or C9.data.sampleMs
    row.nextAt, row.lastAt = now + C9.data.sampleMs, now
    if not C9.eligible(s) then
        row.offMs, row.blockedMs, row.cap = 0, 0, nil
        s.cars9Pull, s.cars9Cap = nil, nil
        if s.phase ~= "driving" then row.legSeen = nil end
        return
    end
    local x, y = v:getX(), v:getY()
    heading = C9.num(heading, 0)
    if C9.on("offroad_guard") then C9.guard(s, row, x, y, speed, now, dt) end
    if C9.on("reroute") then C9.reroute(s, row, x, y, heading, speed, now, dt) end
    row.cap = nil
    if C9.on("curve_speed") then
        local cap = C9.junctionCap(s, x, y)
        if cap ~= nil and cap < C9.num(s.cruiseSpeed, 1e9) then
            row.cap = cap
            C9.count("capped")
        end
    end
    s.cars9Cap = row.cap
end

function C9.tagSearch(s, search, n)
    if type(search) ~= "table" or not C9.on("road_only") or not C9.eligible(s) then return end
    local o = type(n) == "table" and n.obstacle or nil
    search.cars9 = { npc = true, parked = type(o) == "table" and o.reason == "vehicle" and o.moving ~= true }
    if C9.on("hold_giveup") or C9.on("board_progress") then C9.holdTag(s, search.cars9) end
end

function C9.holdTag(s, tag)
    local row = C9.row(s)
    local v = s.vehicle
    local x, y = v:getX(), v:getY()
    tag.row = row
    if C9.on("board_progress") and row.legSeen ~= true then
        row.legSeen = true
        C9.legStart(row, v, x, y)
    end
    if row.roadHeld == true and row.holdX ~= nil and C9.dist(x, y, row.holdX, row.holdY) > C9.hold.boardTiles then
        row.roadHeld, row.holds, row.vergeTried, row.holdX, row.holdY = nil, 0, nil, nil, nil
        C9.log("car " .. tostring(v:getId()) .. " moved on after a road hold; road-only searches again")
    end
end

function C9.legStart(row, v, x, y)
    local h = C9.hold
    local id = v:getId()
    local leg = C9.legs[id]
    if leg == nil then
        if C9.legCount >= h.legKeep then C9.legs, C9.legCount = {}, 0 end
        C9.legs[id] = { x = x, y = y, stuck = 0 }
        C9.legCount = C9.legCount + 1
        return
    end
    if C9.dist(x, y, leg.x, leg.y) <= h.boardTiles then leg.stuck = leg.stuck + 1 else leg.stuck = 0 end
    leg.x, leg.y = x, y
    if leg.stuck < h.boardLegs then return end
    row.roadHeld, row.holdX, row.holdY = true, x, y
    C9.count("noProgress")
    C9.log("car " .. tostring(id) .. " started " .. leg.stuck .. " legs in a row within " .. h.boardTiles
        .. " tiles; a failed road-only search may cross open ground this leg")
end

function C9.holdVerge(tag)
    local row = tag.row
    if row == nil then return false end
    if row.roadHeld ~= true then
        if not C9.on("hold_giveup") or (row.holds or 0) < C9.hold.vergeAfter or row.vergeTried == true then return false end
        row.vergeTried = true
    end
    tag.heldVerge = true
    C9.count("holdVerge")
    return true
end

function C9.holdDelay(s, now)
    local d, h = C9.data, C9.hold
    if not C9.on("hold_giveup") then return d.holdRetryMs end
    local row = C9.row(s)
    local v = s.vehicle
    if v ~= nil then
        local x, y = v:getX(), v:getY()
        if row.holdX == nil or C9.dist(x, y, row.holdX, row.holdY) > h.progressTiles then
            row.holds, row.vergeTried, row.holdX, row.holdY = 0, nil, x, y
        end
    end
    row.holds = (row.holds or 0) + 1
    if row.holds >= h.giveUp and row.roadHeld ~= true then
        row.roadHeld = true
        C9.count("roadHeld")
        C9.log("car " .. tostring(v ~= nil and v:getId() or "?") .. " held on the road " .. row.holds
            .. " times without moving; the next search may cross open ground")
        return d.holdRetryMs
    end
    local delay = d.holdRetryMs
    for _ = 2, row.holds do
        delay = delay * 2
        if delay >= h.capMs then return h.capMs end
    end
    return delay
end

function C9.fallbackAllowed(search)
    local tag = search.cars9
    if tag == nil or tag.npc ~= true then return true end
    if tag.parked == true and tag.used ~= true then
        tag.used = true
        C9.count("verge")
        return true
    end
    if C9.holdVerge(tag) then return true end
    search.holdRoad = true
    C9.count("held")
    return false
end

function C9.accepted(s, search, now)
    if type(search) == "table" and search.cars9 ~= nil and search.offroadFallback == true then
        s.cars9VergeUntil = now + C9.data.vergeMs
        if search.cars9.heldVerge == true then s.cars9VergeUntil = now + C9.hold.vergeMs end
    end
end

function C9.seatMove(vehicle, member, taken)
    if not C9.on("seat_quiet") or vehicle == nil or type(vehicle.getMaxPassengers) ~= "function" then return nil end
    if (member.seat or 0) == 0 then return nil end
    for seat = 1, vehicle:getMaxPassengers() - 1 do
        if not taken[seat] and vehicle:isSeatInstalled(seat) and not vehicle:getCharacter(seat) then return seat end
    end
    return nil
end

function C9.qaLine()
    local m = C9.metrics
    return "Cars9: placed=" .. m.placed .. " snapped=" .. m.snapped .. " refused=" .. m.refused .. " pulled=" .. m.pulled
        .. " returned=" .. m.returned .. " parked=" .. m.parked .. " detours=" .. m.detours .. " detourNone=" .. m.detourNone
        .. " held=" .. m.held .. " verge=" .. m.verge .. " capped=" .. m.capped .. " legs=" .. m.legs .. " legDropped=" .. m.legDropped
        .. " seatMoved=" .. m.seatMoved .. " seatQuiet=" .. m.seatQuiet .. " aimSent=" .. m.aimSent
        .. " roadHeld=" .. m.roadHeld .. " holdVerge=" .. m.holdVerge .. " noProgress=" .. m.noProgress
end

return C9
