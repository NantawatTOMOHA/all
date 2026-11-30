require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFeatures"
require "ProjectALife/Ending/ALifeEndingData"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingRules ~= nil then return ProjectALife.EndingRules end

local Rules = {}
ProjectALife.EndingRules = Rules

function Rules.on(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil then return false end
    if experiments.enabled("ending_master") ~= true then return false end
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Endings")) then return false end
    if name == nil or name == "ending_master" then return true end
    return experiments.enabled(name) == true
end

function Rules.allowed(env)
    env = env or {}
    if env.server == true and env.coopHost ~= true then return false end
    if env.client == true and env.coopHost ~= true then return false end
    return true
end

function Rules.environment()
    return {
        client = type(isClient) == "function" and isClient() == true,
        server = type(isServer) == "function" and isServer() == true,
        coopHost = type(isCoopHost) == "function" and isCoopHost() == true,
    }
end

function Rules.survivedDays(hours)
    local value = tonumber(hours)
    if value == nil or value ~= value or value < 0 then return 0 end
    return math.floor(value / 24)
end

function Rules.due(hours, day)
    return Rules.survivedDays(hours) >= (tonumber(day) or ProjectALife.EndingData.numbers.day)
end

function Rules.fill(text, vars)
    return (string.gsub(tostring(text or ""), "{(%w+)}", function(key)
        if vars ~= nil and vars[key] ~= nil then return tostring(vars[key]) end
        return "{" .. key .. "}"
    end))
end

function Rules.clock(hour)
    local value = tonumber(hour) or 0
    local whole = math.floor(value)
    local minutes = math.floor((value - whole) * 60 + 0.5)
    if minutes >= 60 then whole, minutes = whole + 1, 0 end
    return string.format("%02d:%02d", whole % 24, minutes)
end

function Rules.pad()
    local d = ProjectALife.EndingData
    if Rules.on("ending2_pad") then return d.pad end
    return d.padOld
end

function Rules.landing(pad)
    local d = ProjectALife.EndingData
    local out = { x = pad.x, y = pad.y, heading = pad.heading or 0, liftM = 0, heightM = pad.z * 2.44949 }
    if not Rules.on("ending3_landz") then return out end
    local n2 = d.n2
    local lift = -(n2.skidBottomM + n2.modelLiftM)
    if lift < 0 then lift = 0 end
    out.liftM = lift + n2.landMarginM
    out.heightM = pad.z * 2.44949 + out.liftM
    out.heading = pad.landHeading or out.heading
    out.x = pad.x + n2.tileCentre - math.cos(out.heading) * n2.skidCentreZ
    out.y = pad.y + n2.tileCentre - math.sin(out.heading) * n2.skidCentreZ
    return out
end

function Rules.fx()
    local d = ProjectALife.EndingData
    if Rules.on("ending2_fire") then
        if Rules.on("ending5_fire") and d.fxFive ~= nil then return d.fxFive end
        return d.fxBig
    end
    return d.fx
end

function Rules.n2(key)
    return ProjectALife.EndingData.n2[key]
end

function Rules.boardRadius(numbers)
    local base = (numbers or ProjectALife.EndingData.numbers).boardRadius
    if Rules.on("ending2_pad") then return math.max(base, ProjectALife.EndingData.n2.boardRadius) end
    return base
end

function Rules.vars(landHour)
    local n, d = ProjectALife.EndingData.numbers, ProjectALife.EndingData
    return { days = n.leadDays, time = Rules.clock(landHour or n.landHour), minutes = n.stayMinutes, place = Rules.pad().label }
end

function Rules.spot(pad, key)
    local at = pad[key] or pad.arrive
    return pad.x + at.dx, pad.y + at.dy, at.z
end

function Rules.lines(kind, vars, who)
    local data = ProjectALife.EndingData
    local source = data.lines[kind]
    who = who or "mil"
    local out = {}
    if type(source) ~= "table" then return out end
    for index, text in ipairs(source) do
        out[index] = { who = who, name = data.who[who], text = Rules.fill(text, vars) }
    end
    return out
end

function Rules.landAt(hours, timeOfDay, leadDays, landHour)
    local midnight = (tonumber(hours) or 0) - (tonumber(timeOfDay) or 0)
    return midnight + (tonumber(leadDays) or 3) * 24 + (tonumber(landHour) or 14)
end

function Rules.nextTry(landAt, leadDays)
    return (tonumber(landAt) or 0) + (tonumber(leadDays) or 3) * 24
end

function Rules.windowOpen(state, hours)
    return state.landAt ~= nil and hours >= state.landAt
end

function Rules.leaveAt(state, hours)
    local n = ProjectALife.EndingData.numbers
    local base = (state.landAt or hours) + n.stayMinutes / 60
    local floor = hours + n.minStayMinutes / 60
    if base < floor then return floor end
    return base
end

function Rules.distance(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function Rules.center(bounds)
    return (bounds.minX + bounds.maxX) / 2, (bounds.minY + bounds.maxY) / 2
end

function Rules.routeList(data)
    if Rules.on("ending2_route") and type(data.route2) == "table" then return data.route2 end
    return data.route
end

function Rules.route(data, regions)
    local pad = Rules.pad()
    local points = { { x = pad.x, y = pad.y, label = data.startLabel } }
    for _, stop in ipairs(Rules.routeList(data)) do
        if tonumber(stop.x) ~= nil and tonumber(stop.y) ~= nil then
            points[#points + 1] = { x = stop.x, y = stop.y, label = stop.label, id = stop.id }
        else
            local bounds = regions ~= nil and type(regions.get) == "function" and regions.get(stop.id) or nil
            if bounds ~= nil then
                local x, y = Rules.center(bounds)
                points[#points + 1] = { x = x, y = y, label = stop.label, id = stop.id }
            end
        end
    end
    return points
end

function Rules.flown(total, seconds)
    if not Rules.on("ending2_route") then return total end
    local cap = tonumber(ProjectALife.EndingData.n2.maxSpeedMs)
    if cap == nil then return total end
    return math.min(total, cap * math.max(1, tonumber(seconds) or 1))
end

function Rules.legsOn(data)
    return Rules.on("ending2_route") and type(data.route2) == "table" and #data.route2 > 0
end

function Rules.timeline(count, weights, durationMs, n2)
    local cutMs = n2.cutOutMs + n2.cutHoldMs + n2.cutInMs
    local fly = durationMs - (count - 1) * cutMs
    local sum = 0
    for index = 1, count do sum = sum + weights[index] end
    local segs, at = {}, 0
    for index = 1, count do
        local ms = fly * weights[index] / sum
        segs[#segs + 1] = { kind = "fly", leg = index, startMs = at, ms = ms }
        at = at + ms
        if index < count then
            segs[#segs + 1] = { kind = "cut", index = index, startMs = at, ms = cutMs }
            at = at + cutMs
        end
    end
    return segs
end

function Rules.segAt(segs, ms)
    for index = 1, #segs do
        if ms < segs[index].startMs + segs[index].ms then return segs[index] end
    end
    return segs[#segs]
end

function Rules.legs(data, regions)
    local pad = Rules.pad()
    local n2 = data.n2
    local towns, weights = {}, {}
    for _, stop in ipairs(data.route2) do
        local bounds = regions ~= nil and type(regions.get) == "function" and regions.get(stop.id) or nil
        if bounds ~= nil then
            local x, y = Rules.center(bounds)
            towns[#towns + 1] = { id = stop.id, label = stop.label, x = x, y = y, fromPad = stop.fromPad == true }
            weights[#weights + 1] = tonumber(stop.weight) or 1
        end
    end
    if #towns == 0 then return {}, {}, 0 end
    local segs = Rules.timeline(#towns, weights, data.numbers.cutSeconds * 1000, n2)
    local legs, total = {}, 0
    for index, town in ipairs(towns) do
        local ms
        for _, seg in ipairs(segs) do
            if seg.kind == "fly" and seg.leg == index then ms = seg.ms end
        end
        local len = Rules.flySpeed(n2) * ms / 1000
        local ax, ay = town.x, town.y
        local dx, dy
        if towns[index + 1] ~= nil then
            local from = town.fromPad and pad or town
            dx, dy = towns[index + 1].x - from.x, towns[index + 1].y - from.y
        elseif towns[index - 1] ~= nil then
            dx, dy = town.x - towns[index - 1].x, town.y - towns[index - 1].y
        else
            dx, dy = 1, 0
        end
        local span = math.sqrt(dx * dx + dy * dy)
        if span <= 0 then dx, dy, span = 1, 0, 1 end
        local ux, uy = dx / span, dy / span
        local leg = { id = town.id, label = town.label, len = len, heading = math.atan2(uy, ux), ms = ms }
        if town.fromPad then
            leg.from = { x = pad.x, y = pad.y }
            leg.to = { x = pad.x + ux * len, y = pad.y + uy * len }
        else
            leg.from = { x = ax - ux * len / 2, y = ay - uy * len / 2 }
            leg.to = { x = ax + ux * len / 2, y = ay + uy * len / 2 }
        end
        legs[index] = leg
        total = total + len
    end
    return legs, segs, total
end

function Rules.lengths(points)
    local lens, total = { 0 }, 0
    for index = 2, #points do
        total = total + Rules.distance(points[index - 1].x, points[index - 1].y, points[index].x, points[index].y)
        lens[index] = total
    end
    return lens, total
end

function Rules.speed(total, seconds, cap)
    local wanted = total / math.max(1, tonumber(seconds) or 1)
    local limit = tonumber(cap)
    if limit ~= nil and wanted > limit then return limit, true end
    return wanted, false
end

function Rules.pathAt(points, lens, distance)
    local count = #points
    if count == 0 then return nil end
    if count == 1 then return points[1].x, points[1].y, 0 end
    local at = math.max(0, math.min(distance, lens[count]))
    local index = 2
    while index < count and lens[index] < at do index = index + 1 end
    local a, b = points[index - 1], points[index]
    local span = lens[index] - lens[index - 1]
    local share = span > 0 and (at - lens[index - 1]) / span or 0
    local heading = math.atan2(b.y - a.y, b.x - a.x)
    return a.x + (b.x - a.x) * share, a.y + (b.y - a.y) * share, heading
end

function Rules.cities(points, lens, regions, step, limit)
    local seen, order = {}, {}
    if regions == nil or type(regions.at) ~= "function" then return order end
    local total = lens[#points] or 0
    if tonumber(limit) ~= nil and limit < total then total = limit end
    local stride = tonumber(step) or 100
    local at = 0
    while at <= total + stride do
        local x, y = Rules.pathAt(points, lens, at)
        local found = x ~= nil and regions.at({ x = x, y = y }) or nil
        if found ~= nil and seen[found.id] == nil then
            seen[found.id] = true
            order[#order + 1] = found.label or found.id
        end
        at = at + stride
    end
    return order
end

function Rules.offset(heightM, shift)
    local floors = (tonumber(heightM) or 0) / 2.44949
    return -(tonumber(shift) or 3) * floors
end

function Rules.flySpeed(n2)
    local simple = ProjectALife.EndingData.nh.simple
    if Rules.on("helienter3_speed") then return simple.flySpeed3Ms end
    if Rules.on("helienter2_fly") then return simple.flySpeedMs end
    return n2.flySpeedMs
end

function Rules.ramp(cutMs)
    if not Rules.on("helienter3_speed") then return 1 end
    local t = (tonumber(cutMs) or 0) / ProjectALife.EndingData.nh.simple.rampMs
    if t >= 1 then return 1 end
    if t <= 0 then return 0 end
    return t * t * (3 - 2 * t)
end

function Rules.shiftFor(flight, numbers)
    local shift = Rules.offset(flight.heightM, numbers.followShift)
    if not Rules.on("helienter_keepnear") then return shift end
    if flight.nearBoost == true then return 0 end
    if flight.takeoff == true and Rules.on("ending_heli_view") then return shift end
    local cap = ProjectALife.EndingData.nh.keepNear.maxShiftTiles
    if shift < -cap then return -cap end
    return shift
end

function Rules.candidates(x, y, heading, spec, random, count)
    local out = {}
    local cosH, sinH = math.cos(heading), math.sin(heading)
    for index = 1, count do
        local forward = random() * spec.ahead
        local lateral = (random() * 2 - 1) * spec.side
        local px = x + cosH * forward - sinH * lateral
        local py = y + sinH * forward + cosH * lateral
        out[index] = { x = math.floor(px / spec.stride + 0.5) * spec.stride, y = math.floor(py / spec.stride + 0.5) * spec.stride }
    end
    return out
end

function Rules.room(live, cap, per)
    local free = cap - live
    if free <= 0 then return 0 end
    if free > per then return per end
    return free
end

function Rules.prune(list, nowMs, ttlMs)
    local kept = 0
    for index = #list, 1, -1 do
        if nowMs - list[index].at > ttlMs then table.remove(list, index) else kept = kept + 1 end
    end
    return kept
end

function Rules.slides(stats)
    local rows = {}
    local function add(key, value)
        if value ~= nil and tostring(value) ~= "" then rows[#rows + 1] = { key = key, value = tostring(value) } end
    end
    add("days", stats.days)
    add("zombies", stats.zombies)
    add("humans", stats.humans)
    add("reputation", stats.reputation)
    if (tonumber(stats.cities) or 0) > 0 then add("cities", stats.cities) end
    if (tonumber(stats.km) or 0) > 0 then add("km", string.format("%.1f km", stats.km)) end
    if (tonumber(stats.factions) or 0) > 0 then add("factions", stats.factions) end
    if type(stats.talk) == "table" then
        for _, answer in ipairs(stats.talk) do add(answer.key, answer.value) end
    end
    return rows
end

function Rules.padSquares(pad)
    local half = math.floor(pad.size / 2)
    local out = {}
    for dx = -half, half do
        for dy = -half, half do
            out[#out + 1] = { x = pad.x + dx, y = pad.y + dy, z = pad.z }
        end
    end
    return out
end

function Rules.boardable(player, pad, numbers, heliLanded)
    if heliLanded ~= true then return false end
    local flat = Rules.distance(player.x, player.y, pad.x, pad.y)
    if flat > Rules.boardRadius(numbers) then return false end
    if numbers.boardAnyFloor == true then return true end
    return math.abs((player.z or 0) - pad.z) <= 1
end

return Rules
