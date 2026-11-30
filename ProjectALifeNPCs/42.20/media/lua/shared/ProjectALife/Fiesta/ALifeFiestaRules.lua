require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Fiesta/ALifeFiestaData"

ProjectALife = ProjectALife or {}

if ProjectALife.FiestaRules ~= nil then return ProjectALife.FiestaRules end

local Rules = { cache = nil }
ProjectALife.FiestaRules = Rules

function Rules.on(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("fiesta_master") ~= true then return false end
    if name == nil or name == "fiesta_master" then return true end
    return experiments.enabled(name) == true
end

function Rules.environment()
    return {
        client = type(isClient) == "function" and isClient() == true,
        server = type(isServer) == "function" and isServer() == true,
        coopHost = type(isCoopHost) == "function" and isCoopHost() == true,
    }
end

function Rules.allowed(env)
    env = env or {}
    if env.server == true and env.coopHost ~= true then return false end
    if env.client == true and env.coopHost ~= true then return false end
    return true
end

function Rules.atan2(y, x)
    if type(math.atan2) == "function" then return math.atan2(y, x) end
    return math.atan(y, x)
end

function Rules.distance(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function Rules.clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

function Rules.room(current, cap, want)
    return math.min(cap - current, want)
end

function Rules.factionId(value)
    local text = tostring(value or "")
    if string.sub(text, 1, 6) == "alife_" then return text end
    return ProjectALife.FiestaData.factionNames[text]
end

function Rules.parse(lines)
    local items, bad = {}, {}
    for _, line in ipairs(lines) do
        local label, kind, rest = string.match(line, "^([PS]%d+)%s+(%a+)%s*(.*)$")
        if label == nil or (kind ~= "place" and kind ~= "spawn") then
            bad[#bad + 1] = line
        else
            local item = { id = label, type = kind }
            if kind == "place" then
                local preset = string.match(rest, "^([%w_]+)")
                item.preset = preset
            end
            for key, value in string.gmatch(rest, "([%w_]+)=(%S*)") do
                if key == "x" or key == "y" or key == "z" or key == "count" or key == "length" then
                    item[key] = tonumber(value)
                elseif key == "faction_id" then
                    item.factionId = value
                elseif key == "faction" then
                    item.factionName = value
                else
                    item[key] = value
                end
            end
            if item.factionId == nil then item.factionId = Rules.factionId(item.factionName) end
            local shift = ProjectALife.FiestaData.shift
            if item.x ~= nil then item.x = item.x + shift.x end
            if item.y ~= nil then item.y = item.y + shift.y end
            item.z = item.z or 0
            if item.x == nil or item.y == nil or item.factionId == nil or (kind == "place" and item.preset == nil)
                    or (kind == "spawn" and (item.count == nil or item.count < 1)) then
                bad[#bad + 1] = line
            else
                items[#items + 1] = item
            end
        end
    end
    return items, bad
end

function Rules.items()
    if Rules.cache == nil then
        local items, bad = Rules.parse(ProjectALife.FiestaData.scenario)
        Rules.cache = { items = items, bad = bad, centre = Rules.centreOf(items) }
    end
    return Rules.cache.items, Rules.cache.bad
end

function Rules.centreOf(items)
    local x1, y1, x2, y2
    for _, item in ipairs(items) do
        if x1 == nil or item.x < x1 then x1 = item.x end
        if x2 == nil or item.x > x2 then x2 = item.x end
        if y1 == nil or item.y < y1 then y1 = item.y end
        if y2 == nil or item.y > y2 then y2 = item.y end
    end
    if x1 == nil then return { x = 0, y = 0, x1 = 0, y1 = 0, x2 = 0, y2 = 0 } end
    return { x = (x1 + x2) / 2, y = (y1 + y2) / 2, x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
end

function Rules.centre()
    Rules.items()
    return Rules.cache.centre
end

function Rules.reset()
    Rules.cache = nil
end

function Rules.armed(ending)
    if type(ending) ~= "table" or type(ending.stage) ~= "string" then return false end
    return ProjectALife.FiestaData.n.armStages[ending.stage] == true
end

function Rules.spawnMode(item)
    if item.behaviour == "hold" then return "guard" end
    return item.behaviour or "guard"
end

function Rules.spawnArgs(item, requestId)
    local args = {
        requestId = requestId,
        count = math.max(1, math.min(8, math.floor(item.count))),
        factionId = item.factionId,
        x = item.x, y = item.y, z = item.z,
        mode = Rules.spawnMode(item),
        distance = 0, separation = 2,
        persistent = true, encounterPersistent = true,
        adminPick = true,
    }
    if item.stance == "hostile" then
        args.playerStance = "hostile"
        args.hostileOverride = true
    elseif item.stance == "friendly" then
        args.playerStance = "friendly"
        args.hostileOverride = false
    elseif item.stance ~= nil and item.stance ~= "profile" then
        args.playerStance = item.stance
    end
    if item.role ~= nil and item.role ~= "none" and item.role ~= "profile" then args.conducts = { item.role } end
    if item.behaviour == "hold" then args.stationary = true end
    local side = Rules.towerSide(item)
    local ids = side ~= nil and ProjectALife.TowerWarLooks.profileIds(side, args.count) or {}
    if #ids > 0 then
        args.factionId = ProjectALife.TowerWarData.factionId(side)
        args.profileIds, args.count = ids, #ids
        args.playerStance, args.hostileOverride = "hostile", true
    end
    return args
end

function Rules.towerSide(item)
    local looks, factions = ProjectALife.TowerWarLooks, ProjectALife.TowerWarFactions
    if looks == nil or factions == nil or type(factions.active) ~= "function" or type(item) ~= "table" then return nil end
    if not looks.late() or not looks.active() or not factions.active() then return nil end
    local order = looks.settings.fiestaOrder
    local number = tonumber(string.match(tostring(item.id), "%d+")) or 1
    return order[((number - 1) % #order) + 1]
end

function Rules.placeArgs(item)
    local args = { id = item.preset, x = item.x, y = item.y, z = item.z, dir = item.dir, factionId = item.factionId,
        length = item.length, exempt = true }
    local side = Rules.towerSide(item)
    if side ~= nil then
        args.factionId = ProjectALife.TowerWarData.factionId(side)
        args.crewIds = ProjectALife.TowerWarLooks.crewIds(side, 8)
    end
    return args
end

function Rules.zclearRadius()
    local centre, z = Rules.centre(), ProjectALife.FiestaData.zclear
    local dx, dy = (centre.x2 - centre.x1) / 2, (centre.y2 - centre.y1) / 2
    return math.max(z.minRadius, math.sqrt(dx * dx + dy * dy) + z.margin)
end

function Rules.segmentDistance(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local length = dx * dx + dy * dy
    local t = 0
    if length > 0 then t = Rules.clamp(((px - ax) * dx + (py - ay) * dy) / length, 0, 1) end
    return Rules.distance(px, py, ax + dx * t, ay + dy * t)
end

function Rules.routeTowerGap(s, foot)
    local best = math.huge
    local steps = 64
    for index = 0, steps do
        local t = index / steps
        local x, y = s.from.x + (s.to.x - s.from.x) * t, s.from.y + (s.to.y - s.from.y) * t
        local gx = math.max(foot.x1 - x, 0, x - foot.x2)
        local gy = math.max(foot.y1 - y, 0, y - foot.y2)
        best = math.min(best, math.sqrt(gx * gx + gy * gy))
    end
    return best
end

function Rules.streetGate(pos, s)
    if type(pos) ~= "table" or pos.x == nil or pos.y == nil then return false, "no_position" end
    if (tonumber(pos.z) or 0) > s.maxPlayerZ then return false, "player_too_high" end
    local d = Rules.segmentDistance(pos.x, pos.y, s.from.x, s.from.y, s.to.x, s.to.y)
    if d > s.gateTiles then return false, "street_out_of_view" end
    return true, nil
end

function Rules.streetPlan(s, fleet)
    local mx, my = (s.from.x + s.to.x) / 2, (s.from.y + s.to.y) / 2
    local bearing = Rules.atan2(s.from.y - my, s.from.x - mx)
    local from = Rules.distance(mx, my, s.from.x, s.from.y)
    local rows = {
        { slot = "lead", delayS = 0, offset = 0 },
        { slot = "left", delayS = s.wingDelayS, offset = -s.wingOffset },
        { slot = "right", delayS = s.wingDelayS * 2, offset = s.wingOffset },
    }
    local plan = {}
    for index, row in ipairs(rows) do
        plan[index] = { slot = row.slot, delayS = row.delayS, offset = row.offset, shift = 0, heightM = s.heightM, from = from,
            centreX = mx, centreY = my, bearing = bearing, speedMs = fleet.speedMs * s.speedScale, profile = fleet.profile,
            casualty = index == s.casualty }
    end
    return plan, mx, my
end

function Rules.streetShare(row, x, y)
    local ex, ey = Rules.entryPoint(row.centreX, row.centreY, row.bearing, row.from, row.offset)
    if row.from <= 0 then return 1 end
    return Rules.distance(ex, ey, x, y) / (row.from * 2)
end

function Rules.pending(items, state)
    local list = {}
    for _, item in ipairs(items) do
        if state.done[item.id] ~= true and state.failed[item.id] ~= true then list[#list + 1] = item end
    end
    return list
end

function Rules.npcTotal(items)
    local total = 0
    for _, item in ipairs(items) do
        if item.type == "spawn" then total = total + item.count end
    end
    return total
end

function Rules.unit(dx, dy)
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.001 then return 0, -1 end
    return dx / length, dy / length
end

function Rules.course(px, py, tx, ty)
    local ux, uy = Rules.unit(tx - px, ty - py)
    local cx, cy = -uy, ux
    local seed = math.floor(math.abs(px + py * 7)) % 2
    if seed == 1 then cx, cy = -cx, -cy end
    return ux, uy, cx, cy
end

function Rules.entryPoint(centreX, centreY, bearing, from, offset)
    local side = bearing + math.pi * 0.5
    return centreX + math.cos(bearing) * from + math.cos(side) * offset,
        centreY + math.sin(bearing) * from + math.sin(side) * offset
end

function Rules.pickFrom(wanted, minimum, loaded, centreX, centreY, bearing, offset)
    local from = wanted
    while from >= minimum do
        local x, y = Rules.entryPoint(centreX, centreY, bearing, from, offset)
        if loaded(x, y) then return from end
        from = from - 6
    end
    return nil
end

function Rules.formation(px, py, tx, ty, loaded)
    local f = ProjectALife.FiestaData.fleet
    local ux, uy, cx, cy = Rules.course(px, py, tx, ty)
    local span = Rules.distance(px, py, tx, ty)
    local ahead = Rules.clamp(span * f.centreShare, f.minAhead, f.maxAhead)
    ahead = math.min(ahead, span)
    local centreX, centreY = px + ux * ahead, py + uy * ahead
    local bearing = Rules.atan2(-cy, -cx)
    local rows = {
        { delayS = 0, offset = 0, heightM = f.heightM, slot = "lead" },
        { delayS = f.wingDelayS, offset = -f.wingOffset, heightM = f.wingHeightM, slot = "left" },
        { delayS = f.wingDelayS, offset = f.wingOffset, heightM = f.wingHeightM, slot = "right" },
    }
    local plan = {}
    for _, row in ipairs(rows) do
        local rowX, rowY = centreX + ux * row.offset, centreY + uy * row.offset
        local from = Rules.pickFrom(f.from, f.minFrom, loaded, rowX, rowY, bearing, 0)
        plan[#plan + 1] = { slot = row.slot, delayS = row.delayS, shift = row.offset, offset = 0, heightM = row.heightM, from = from,
            centreX = rowX, centreY = rowY, bearing = bearing, speedMs = f.speedMs, profile = f.profile, ux = ux, uy = uy }
    end
    return plan, centreX, centreY
end

function Rules.crashPlan(px, py, tx, ty, loaded)
    local c = ProjectALife.FiestaData.crash
    local ux, uy, cx, cy = Rules.course(px, py, tx, ty)
    local bearing = Rules.atan2(-cy, -cx)
    local from = Rules.pickFrom(c.from, c.minFrom, loaded, tx, ty, bearing, 0)
    return { centreX = tx, centreY = ty, bearing = bearing, from = from, heightM = c.heightM, speedMs = c.speedMs,
        profile = c.profile, offset = 0 }
end

function Rules.crashTarget(px, py, street, offsets)
    local c = ProjectALife.FiestaData.crash
    local best, bestD
    for _, offset in ipairs(offsets) do
        local x, y = c.target.x + offset[1], c.target.y + offset[2]
        local at = street(x, y)
        if at ~= nil then
            local d = Rules.distance(px, py, at.x, at.y)
            if d >= c.safeTiles and (best == nil or d < bestD) then best, bestD = at, d end
        end
    end
    return best
end

function Rules.predictImpact(Orbit, flight)
    local clone = {}
    for key, value in pairs(flight) do
        if type(value) ~= "table" then clone[key] = value end
    end
    clone.id = "fiesta_predict"
    clone.phase = "crashing"
    clone.crashAgeS = 0
    clone.crashHeight = Orbit.number(flight.heightM, 0, 0, Orbit.settings.heightMax)
    clone.crashX, clone.crashY = flight.x, flight.y
    clone.crashHeading = flight.heading
    clone.crashSpeed = Orbit.number(flight.speed, 0, 0, 80)
    clone.fallSpeed, clone.spin = Orbit.settings.crashFallStartMs, Orbit.settings.crashSpinStart
    local steps = 0
    while clone.phase == "crashing" and steps < 400 do
        Orbit.advanceCrash(clone, 0.1)
        steps = steps + 1
    end
    Orbit.flights["fiesta_predict"] = nil
    return clone.x, clone.y, steps * 0.1
end

function Rules.crashDue(lastD, d, tolerance)
    if d <= tolerance then return true end
    if lastD ~= nil and d > lastD + 0.5 and lastD <= tolerance * 3 then return true end
    return false
end

function Rules.fireSpots(centre, f, random, tries)
    local spots = {}
    for _ = 1, tries do
        local angle = random() * math.pi * 2
        local reach = f.minRadius + random() * (f.radius - f.minRadius)
        spots[#spots + 1] = { x = math.floor(centre.x + math.cos(angle) * reach), y = math.floor(centre.y + math.sin(angle) * reach) }
    end
    return spots
end

function Rules.fireAllowed(spot, playerPos, f)
    if playerPos ~= nil and Rules.distance(spot.x, spot.y, playerPos.x, playerPos.y) < f.playerSafe then return false end
    if Rules.distance(spot.x, spot.y, f.pad.x, f.pad.y) < f.padSafe then return false end
    return true
end

function Rules.fireCap(engineCap, f)
    local cap = tonumber(engineCap)
    if cap == nil then return f.max end
    return math.max(0, math.min(f.max, cap - f.reserve))
end

function Rules.prune(list, now, ttl)
    for index = #list, 1, -1 do
        if now - list[index].at > ttl then table.remove(list, index) end
    end
end

function Rules.gunSources(items)
    local g = ProjectALife.FiestaData.guns
    local list = {}
    for _, item in ipairs(items) do
        local kind, weight
        if item.type == "place" and item.preset == "mg_nest" then kind, weight = "mg", g.weightMg
        elseif item.type == "place" and item.preset == "sniper_nest" then kind, weight = "sniper", g.weightSniper
        elseif item.type == "spawn" then kind, weight = "crew", g.weightCrew end
        if kind ~= nil then list[#list + 1] = { id = item.id, kind = kind, weight = weight, x = item.x, y = item.y, z = item.z } end
    end
    return list
end

function Rules.pickSource(sources, random, usable)
    local total = 0
    for _, source in ipairs(sources) do
        if usable == nil or usable(source) then total = total + source.weight end
    end
    if total <= 0 then return nil end
    local roll = random() * total
    for _, source in ipairs(sources) do
        if usable == nil or usable(source) then
            roll = roll - source.weight
            if roll <= 0 then return source end
        end
    end
    return nil
end

function Rules.loops(name)
    return string.sub(tostring(name), -8) == "FullAuto"
end

function Rules.burst(source, random)
    local g = ProjectALife.FiestaData.guns
    local names = g[source.kind] or g.crew
    local name = names[math.floor(random() * #names) % #names + 1]
    if Rules.loops(name) then name = "M16Shoot" end
    local shots = 1
    if source.kind == "mg" then
        shots = g.burstMin + math.floor(random() * (g.burstMax - g.burstMin + 1))
        if shots > g.burstMax then shots = g.burstMax end
    elseif source.kind == "crew" then
        shots = 1 + math.floor(random() * 3)
    end
    return { name = name, shots = shots, gapMs = g.gapMs, x = source.x, y = source.y, z = source.z, source = source.id }
end

function Rules.blastTimes(b, random)
    local times, at = {}, b.firstS
    for _ = 1, b.count do
        times[#times + 1] = at
        at = at + b.minGapS + random() * (b.maxGapS - b.minGapS)
    end
    return times
end

return Rules
