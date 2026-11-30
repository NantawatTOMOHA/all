require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/World/ALifeWorldData"
require "ProjectALife/World/ALifeRoadGraph"
require "ProjectALife/Offline/ALifeSquadLedger"

ProjectALife = ProjectALife or {}

local Data = ProjectALife.WorldData
local Graph = ProjectALife.RoadGraph

local Hunt = {
    adapters = {},
    metrics = { dispatched = 0, leashed = 0, posted = 0, trailExpired = 0, told = 0, lone = 0, roadTrips = 0,
        revengeCold = 0, revengeLeashed = 0, refused = {} },
}
ProjectALife.WorldHunt = Hunt

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function Hunt.roll()
    if type(Hunt.adapters.roll) == "function" then return Hunt.adapters.roll() end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    if type(ZombRand) == "function" then return ZombRand(1000000) / 1000000 end
    return 0
end

function Hunt.on(name)
    return Data.on(name)
end

function Hunt.reset()
    Hunt.metrics = { dispatched = 0, leashed = 0, posted = 0, trailExpired = 0, told = 0, lone = 0, roadTrips = 0,
        revengeCold = 0, revengeLeashed = 0, refused = {} }
end

function Hunt.refused(reason)
    local bucket = Hunt.metrics.refused
    bucket[reason] = (bucket[reason] or 0) + 1
    local world = ProjectALife.WorldDirector
    if world ~= nil and type(world.noteRefused) == "function" then world.noteRefused(reason) end
end

function Hunt.leashTiles(factionId, lone)
    local row = Data.data.leash
    local cells = tonumber(row.perFaction[factionId]) or tonumber(row.cells) or 3.5
    if lone then cells = cells * (tonumber(Data.data.lone.leashScale) or 1) end
    return Data.tiles(cells)
end

function Hunt.intelHours(default)
    if not Hunt.on("world_trail") then return default end
    return (tonumber(Data.data.trail.days) or 3) * 24
end

function Hunt.nameOf(factionId)
    local catalog = ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    local name = type(faction) == "table" and type(faction.general) == "table" and faction.general.name or nil
    if type(name) ~= "string" or name == "" then return "Some" end
    return name
end

function Hunt.active()
    return Hunt.on("world_leash") or Hunt.on("world_trail") or Hunt.on("world_heat") or Hunt.on("world_telegraph")
end

function Hunt.playerGate(wctx, player, key, factionId, hours)
    local world = ProjectALife.WorldDirector
    if not Hunt.on("world_heat") or world == nil then return "squad" end
    local row = Data.data.heat
    local limits = world.heatLimits(factionId)
    local value = world.heatOf(player.repKey or key, factionId, hours)
    local band
    if value >= limits.threshold then
        band = "squad"
    elseif Data.data.lone.enabled and value >= limits.lone then
        band = "lone"
    else
        return nil, "heat_low"
    end
    if hours < world.cooldownUntil(player.repKey or key, factionId) then return nil, "cooldown" end
    if wctx.active == nil then wctx.active = world.activeCount() end
    if wctx.active >= (tonumber(row.maxActive) or 3) then return nil, "active_cap" end
    return band
end

function Hunt.gate(wctx, player, key, factionId, site, lead, hours)
    local cached = wctx[factionId]
    if cached == nil then
        local band, why = Hunt.playerGate(wctx, player, key, factionId, hours)
        cached = band or (":" .. tostring(why))
        wctx[factionId] = cached
        if band == nil and wctx.reason == nil then wctx.reason = why end
    end
    if string.sub(cached, 1, 1) == ":" then return nil, string.sub(cached, 2) end
    if Hunt.on("world_heat") and site ~= nil then
        local row = Data.data.heat
        local reach = Data.tiles((tonumber(row.zoneCells) or 0) + (tonumber(row.nearCells) or 0))
        local px, py = tonumber(player.x), tonumber(player.y)
        if px ~= nil and py ~= nil and dist(px, py, tonumber(site.x) or 0, tonumber(site.y) or 0) > reach then
            wctx.zoneSkips = (wctx.zoneSkips or 0) + 1
            if wctx.reason == nil then wctx.reason = "outside_zone" end
            return nil, "outside_zone"
        end
    end
    if Hunt.on("world_leash") and site ~= nil and lead ~= nil then
        local tiles = Hunt.leashTiles(factionId, cached == "lone")
        if dist(tonumber(site.x) or 0, tonumber(site.y) or 0, lead.x, lead.y) > tiles then
            wctx.leashSkips = (wctx.leashSkips or 0) + 1
            return nil, "outside_leash"
        end
    end
    return cached
end

function Hunt.carFor(q, length, onRoad, tx, ty)
    if type(Hunt.adapters.car) ~= "function" then return false end
    if length < (tonumber(Data.data.trail.carMinTiles) or 600) then return false end
    local out = Hunt.adapters.car(q, length, onRoad, tx, ty)
    if type(out) == "table" then return out.mounted == true and out or false end
    return out == true
end

function Hunt.build(q, tx, ty)
    local xs, ys = { tonumber(q.x) or 0 }, { tonumber(q.y) or 0 }
    local straight = dist(xs[1], ys[1], tx, ty)
    local from, to = Graph.nearest(xs[1], ys[1]), Graph.nearest(tx, ty)
    local chain = (from ~= nil and to ~= nil) and Graph.route(from, to) or nil
    if type(chain) == "table" then
        for _, id in ipairs(chain) do
            local node = Graph.nodes[id]
            if node ~= nil then
                xs[#xs + 1], ys[#ys + 1] = node.x, node.y
            end
        end
    end
    xs[#xs + 1], ys[#ys + 1] = tx, ty
    local length = 0
    for index = 2, #xs do length = length + dist(xs[index - 1], ys[index - 1], xs[index], ys[index]) end
    local detour = tonumber(Data.data.trail.detourMax) or 2.5
    local slack = tonumber(Data.data.trail.detourSlack) or 0
    if #xs <= 2 or length > math.max(1, straight) * detour + slack then
        return { xs[1], tx }, { ys[1], ty }, straight, false
    end
    return xs, ys, length, true
end

function Hunt.route(q, task, w, hours, tx, ty)
    local offline = ProjectALife.OfflineDirector
    local settings = offline ~= nil and offline.settings or {}
    local speed = math.max(1, tonumber(settings.travelTilesPerHour) or 150)
    local xs, ys, length, onRoad
    if Hunt.on("world_trail") then
        xs, ys, length, onRoad = Hunt.build(q, tx, ty)
    else
        xs, ys = { tonumber(q.x) or 0, tx }, { tonumber(q.y) or 0, ty }
        length = dist(xs[1], ys[1], tx, ty)
    end
    if onRoad then Hunt.metrics.roadTrips = Hunt.metrics.roadTrips + 1 end
    local mul = 1
    if w.band == "lone" then mul = tonumber(Data.data.lone.speedMul) or 0.5 end
    local baseMul = mul
    local ride = Hunt.carFor(q, length, onRoad, tx, ty)
    w.car = nil
    if type(ride) == "table" then
        mul = mul * (tonumber(ride.mul) or 1)
        w.car = { tail = tonumber(ride.tail) or 0, inTown = ride.inTown == true }
    elseif ride then
        mul = mul * (tonumber(Data.data.trail.carSpeedMul) or 1)
    end
    w.px, w.py, w.len, w.tx, w.ty, w.mul = xs, ys, length, tx, ty, mul
    task.fromX, task.fromY, task.targetX, task.targetY = xs[1], ys[1], tx, ty
    task.assignedHours = hours
    local travel = length / (speed * mul)
    if type(w.car) == "table" and w.car.tail > 0 then
        local tail = math.min(length, w.car.tail)
        travel = (length - tail) / (speed * mul) + tail / (speed * baseMul)
    end
    task.untilHours = hours + math.max(tonumber(settings.approachMinHours) or 1, travel)
    w.warned = false
    w.warnAt = nil
    if Hunt.on("world_telegraph") then
        local at = task.untilHours - (tonumber(Data.data.telegraph.closeHours) or 1.5)
        if at > hours + 0.05 then w.warnAt = at end
    end
end

function Hunt.decorate(q, lead, site, hours, band)
    local task = q.task
    local w = { band = band, homeX = tonumber(site.x) or q.x, homeY = tonumber(site.y) or q.y, siteId = site.id }
    if Hunt.on("world_leash") then w.leash = Hunt.leashTiles(q.factionId, band == "lone") end
    if Hunt.on("world_trail") then w.trailHours = Hunt.intelHours(12) end
    task.world = w
    Hunt.route(q, task, w, hours, tonumber(task.targetX) or lead.x, tonumber(task.targetY) or lead.y)
end

function Hunt.sent(q, key, player, hours)
    local task = q.task
    local w = type(task) == "table" and task.world or nil
    if type(w) ~= "table" then return end
    local world = ProjectALife.WorldDirector
    Hunt.metrics.dispatched = Hunt.metrics.dispatched + 1
    if w.band == "lone" then Hunt.metrics.lone = Hunt.metrics.lone + 1 end
    if world ~= nil then
        if type(world.noteDispatched) == "function" then world.noteDispatched(w.band) end
        if Hunt.on("world_heat") then
            world.setCooldown(player.repKey or key, q.factionId, hours + (tonumber(Data.data.heat.cooldownHours) or 96))
        end
    end
    Hunt.mounted = type(w.car) == "table"
    if Hunt.on("world_telegraph") then Hunt.tell(key, q.factionId, "sent", w.band) end
end

function Hunt.line(which, band, factionId)
    local Text = ProjectALife.Text
    local v = { faction = Hunt.nameOf(factionId) }
    local list
    if Hunt.mounted == true and which == "sent" and band == "lone" then
        list = { Text.forPlayer("One {faction} guy took a car, he's after you", v),
            Text.forPlayer("A lone {faction} man is driving out to find you", v) }
    elseif Hunt.mounted == true and which == "sent" then
        list = { Text.forPlayer("{faction} loaded up their trucks, word is they're coming for you", v),
            Text.forPlayer("Heard {faction} are driving out to find you", v) }
    elseif Hunt.mounted == true and band == "lone" then
        list = { Text.forPlayer("Single engine on the road, one {faction} man, close", v) }
    elseif Hunt.mounted == true then
        list = { Text.forPlayer("Engines, more than one, {faction} most likely", v),
            Text.forPlayer("{faction} cars on the road, they're close", v) }
    elseif which == "sent" and band == "lone" then
        list = { Text.forPlayer("Somebody's asking around for you, one {faction} guy on his own", v),
            Text.forPlayer("A lone {faction} man has your name", v) }
    elseif which == "sent" then
        list = { Text.forPlayer("Word is {faction} people are asking around about you", v),
            Text.forPlayer("{faction} haven't forgotten what you did", v),
            Text.forPlayer("Heard {faction} sent people to find you", v) }
    elseif band == "lone" then
        list = { Text.forPlayer("He's close, one {faction} man, keep your eyes open", v),
            Text.forPlayer("That {faction} loner is almost on you", v) }
    else
        list = { Text.forPlayer("{faction} are close, watch the roads", v),
            Text.forPlayer("Scouts say {faction} are almost here", v),
            Text.forPlayer("Engines on the road, could be {faction}", v) }
    end
    return list[1 + math.floor(Hunt.roll() * #list) % #list]
end

function Hunt.tell(key, factionId, which, band)
    local notify = Hunt.adapters.notify
    if type(notify) ~= "function" then
        local standoff = ProjectALife.Standoff
        notify = standoff ~= nil and standoff.notify or nil
    end
    if type(notify) ~= "function" or key == nil then return false end
    local text = Hunt.line(which, band, factionId)
    local scout = ProjectALife.Scout
    if scout ~= nil and type(scout.deliver) == "function" and scout.deliver(key, text, which) == true then
        Hunt.metrics.told = Hunt.metrics.told + 1
        return true
    end
    local sent = notify(key, text)
    if sent == true then Hunt.metrics.told = Hunt.metrics.told + 1 end
    return sent == true
end

function Hunt.warn(task, w, q, hours)
    if w.warnAt == nil or w.warned == true or hours < w.warnAt then return end
    Hunt.mounted = type(w.car) == "table"
    if Hunt.tell(task.playerKey, q.factionId, "close", w.band) or hours >= (tonumber(task.untilHours) or 0) then
        w.warned = true
    end
end

function Hunt.along(w, target)
    local x, y = w.px[1], w.py[1]
    local left = target
    for index = 2, #w.px do
        local sx, sy = w.px[index], w.py[index]
        local seg = dist(x, y, sx, sy)
        if left <= seg then
            local f = seg > 0 and left / seg or 0
            return x + (sx - x) * f, y + (sy - y) * f
        end
        left = left - seg
        x, y = sx, sy
    end
    return x, y
end

function Hunt.clamp(task, w, d)
    local f = w.leash / d
    local tx, ty = tonumber(task.targetX), tonumber(task.targetY)
    local bx = w.homeX + (tx - w.homeX) * f
    local by = w.homeY + (ty - w.homeY) * f
    local pad = tonumber(Data.data.leash.borderPad) or 20
    local node = Graph.nearest(bx, by)
    local n = node ~= nil and Graph.nodes[node] or nil
    if n ~= nil and dist(w.homeX, w.homeY, n.x, n.y) <= w.leash - pad then
        bx, by = n.x, n.y
    else
        bx = w.homeX + (bx - w.homeX) * math.max(0, (w.leash - pad)) / math.max(1, w.leash)
        by = w.homeY + (by - w.homeY) * math.max(0, (w.leash - pad)) / math.max(1, w.leash)
    end
    task.targetX, task.targetY = bx, by
    w.border = true
    Hunt.metrics.leashed = Hunt.metrics.leashed + 1
    local world = ProjectALife.WorldDirector
    if world ~= nil and type(world.noteLeashed) == "function" then world.noteLeashed() end
end

function Hunt.post(q, hours, x, y)
    q.x, q.y = x, y
    q.nodeId = Graph.nearest(x, y)
    q.route = {}
    q.legFrom, q.legHours, q.legStartedHours = nil, nil, nil
    local untilHours = hours + (tonumber(Data.data.leash.postHours) or 4)
    q.task = { kind = "patrol", label = "holding the border", dest = q.nodeId, stationary = true,
        assignedHours = hours, untilHours = untilHours, borderPost = true }
    q.decisionDueHours = untilHours
    Hunt.metrics.posted = Hunt.metrics.posted + 1
end

function Hunt.home(q, hours, w)
    local here, home = Graph.nearest(q.x, q.y), Graph.nearest(w.homeX, w.homeY)
    local route = (here ~= nil and home ~= nil) and Graph.route(here, home) or nil
    local offline = ProjectALife.OfflineDirector
    if type(route) ~= "table" or #route < 2 or offline == nil or type(offline.applyTask) ~= "function" then return false end
    q.nodeId = here
    offline.applyTask(q, { kind = "return", label = "return home", dest = home }, route, hours)
    return true
end

function Hunt.expire(q, hours, assassins)
    local w = q.task.world
    Hunt.metrics.trailExpired = Hunt.metrics.trailExpired + 1
    local world = ProjectALife.WorldDirector
    if world ~= nil and type(world.noteTrailExpired) == "function" then world.noteTrailExpired() end
    assassins.drop(q, hours, "trail_expired")
    Hunt.home(q, hours, w)
end

function Hunt.step(q, hours, assassins)
    local task = q.task
    local w = task.world
    if type(w) ~= "table" or task.phase ~= "travel" then return false end
    Hunt.warn(task, w, q, hours)
    local tx, ty = tonumber(task.targetX), tonumber(task.targetY)
    if tx == nil or ty == nil then return false end
    if w.leash ~= nil and w.border ~= true then
        local d = dist(w.homeX, w.homeY, tx, ty)
        if d > w.leash then
            Hunt.clamp(task, w, d)
            tx, ty = task.targetX, task.targetY
        end
    end
    if type(w.px) ~= "table" or w.tx ~= tx or w.ty ~= ty then Hunt.route(q, task, w, hours, tx, ty) end
    local first, last = tonumber(task.assignedHours) or hours, tonumber(task.untilHours) or hours
    if hours < last then
        local offline = ProjectALife.OfflineDirector
        local near = tonumber(offline.settings.approachNearTiles) or 95
        local run = math.max(0, w.len - near)
        local share = math.max(0, math.min(1, (hours - first) / math.max(0.01, last - first)))
        q.x, q.y = Hunt.along(w, run * share)
        q.nodeId = nil
        return true
    end
    if w.trailHours ~= nil and hours - (tonumber(task.intelHours) or hours) > w.trailHours then
        Hunt.expire(q, hours, assassins)
        return true
    end
    if w.border == true then
        Hunt.post(q, hours, tx, ty)
        return true
    end
    local count = #w.px
    if count >= 2 then task.fromX, task.fromY = w.px[count - 1], w.py[count - 1] end
    return false
end

function Hunt.huntHours(task, default)
    local w = type(task) == "table" and task.world or nil
    if type(w) == "table" and w.band == "lone" then return tonumber(Data.data.lone.huntHours) or default end
    return default
end

function Hunt.leashed(x, y, tx, ty, factionId)
    if not Hunt.on("world_leash") then return false end
    return dist(x, y, tx, ty) > Hunt.leashTiles(factionId, false)
end

function Hunt.revengeFix(contract, squad, hours)
    local trail = Data.data.trail
    local best
    local last = type(contract.lastKnown) == "table" and contract.lastKnown or nil
    if last ~= nil and tonumber(last.x) ~= nil and tonumber(last.y) ~= nil then
        local at = tonumber(contract.lastKnownHours) or ((tonumber(contract.dueHours) or hours) - 48)
        best = { x = tonumber(last.x), y = tonumber(last.y), at = at, source = "fight" }
    end
    local assassins = ProjectALife.Assassins
    local store = assassins ~= nil and type(assassins.bucket) == "function" and assassins.bucket() or nil
    local own = store ~= nil and type(store.intel) == "table" and store.intel[contract.playerKey] or nil
    local lead = type(own) == "table" and own[squad.factionId] or nil
    if type(lead) == "table" and tonumber(lead.x) ~= nil and tonumber(lead.y) ~= nil and tonumber(lead.hours) ~= nil
            and (best == nil or lead.hours > best.at) then
        best = { x = tonumber(lead.x), y = tonumber(lead.y), at = tonumber(lead.hours), source = "last_seen" }
    end
    if best == nil or hours - best.at > (tonumber(trail.revengeDays) or 5) * 24 then
        Hunt.metrics.revengeCold = Hunt.metrics.revengeCold + 1
        return nil, "trail_cold"
    end
    if Hunt.leashed(tonumber(squad.x) or 0, tonumber(squad.y) or 0, best.x, best.y, squad.factionId) then
        Hunt.metrics.revengeLeashed = Hunt.metrics.revengeLeashed + 1
        return nil, "outside_leash"
    end
    return { x = best.x, y = best.y, z = 0, key = contract.playerKey, source = best.source, searches = 0 }
end

function Hunt.qa()
    return Hunt.metrics
end

return Hunt
