require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingFire ~= nil then return ProjectALife.EndingFire end

local Fire = { metrics = { scans = 0, chunks = 0, probes = 0, lit = 0, smoked = 0, misses = 0, putOut = 0, safe = 0 } }
ProjectALife.EndingFire = Fire

function Fire.fresh(cut)
    cut.fire = { seen = {}, queue = {}, head = 1, cur = nil, nextScan = 0, left = 0 }
    cut.tracked, cut.trackAt = {}, 0
    return cut.fire
end

function Fire.budget(fx, engineCap)
    local flames, smokes = fx.flamesMax, fx.smokeMax
    local cap = tonumber(engineCap)
    if cap ~= nil then
        local room = math.max(8, cap - 5)
        if flames + smokes > room then
            local scale = room / (flames + smokes)
            flames = math.max(1, math.floor(flames * scale))
            smokes = math.max(1, math.floor(smokes * scale))
        end
    end
    return flames, smokes
end

function Fire.key(bx, by)
    return bx * 4096 + by
end

function Fire.near(a, b)
    return a.d2 < b.d2
end

function Fire.scan(state, flight, fx, vx, vy, burst)
    local queue = {}
    local cosH, sinH = math.cos(flight.heading), math.sin(flight.heading)
    local size = fx.chunk
    local hold = state.cur ~= nil and state.cur.key or nil
    local ahead = burst and -fx.surround or fx.minAhead
    local room = fx.pending * 2
    while ahead <= fx.ahead and #queue < room do
        local side = -fx.side
        while side <= fx.side and #queue < room do
            local px = vx + cosH * ahead - sinH * side
            local py = vy + sinH * ahead + cosH * side
            local bx, by = math.floor(px / size), math.floor(py / size)
            local key = Fire.key(bx, by)
            if state.seen[key] ~= true and key ~= hold then
                local twice = false
                for index = 1, #queue do
                    if queue[index].key == key then twice = true break end
                end
                if not twice then queue[#queue + 1] = { bx = bx, by = by, key = key, n = 0, d2 = ahead * ahead + side * side } end
            end
            side = side + size
        end
        ahead = ahead + size
    end
    table.sort(queue, Fire.near)
    while #queue > fx.pending do table.remove(queue) end
    state.queue, state.head = queue, 1
    return #queue
end

function Fire.nextChunk(state)
    if state.cur ~= nil then return state.cur end
    local item = state.queue[state.head]
    if item == nil then return nil end
    state.head = state.head + 1
    state.cur = item
    return item
end

function Fire.light(cut, api, square, kind, fx, now)
    if not api.burn(square, kind, fx) then return false end
    local list = kind == "fire" and cut.flames or cut.smokes
    list[#list + 1] = { at = now }
    cut.trackAt = cut.trackAt % fx.trackCap + 1
    cut.tracked[cut.trackAt] = square
    return true
end

function Fire.probe(cut, api, fx, x, y, now, flameRoom, smokeRoom, pad, allowed)
    local rules = ProjectALife.EndingRules
    Fire.metrics.probes = Fire.metrics.probes + 1
    if rules.distance(x, y, pad.x, pad.y) < fx.safeRadius then
        Fire.metrics.safe = Fire.metrics.safe + 1
        return 0, flameRoom, smokeRoom
    end
    local lit = 0
    local cluster = fx.cluster
    if fx.strict == true and allowed ~= nil and allowed < cluster then cluster = allowed end
    for index = 1, cluster do
        local px, py = x, y
        if index > 1 then
            px = px + (api.random() * 2 - 1) * fx.clusterSpread
            py = py + (api.random() * 2 - 1) * fx.clusterSpread
        end
        local square = api.topSquare(math.floor(px), math.floor(py), fx.topLevel)
        if square == nil then
            if index == 1 then Fire.metrics.misses = Fire.metrics.misses + 1 end
            break
        end
        if flameRoom > 0 and Fire.light(cut, api, square, "fire", fx, now) then
            flameRoom = flameRoom - 1
            lit = lit + 1
            Fire.metrics.lit = Fire.metrics.lit + 1
        elseif smokeRoom > 0 and Fire.light(cut, api, square, "smoke", fx, now) then
            smokeRoom = smokeRoom - 1
            lit = lit + 1
            Fire.metrics.smoked = Fire.metrics.smoked + 1
        end
    end
    return lit, flameRoom, smokeRoom
end

function Fire.step(cut, flight, now, api, fx, pad, view)
    local rules = ProjectALife.EndingRules
    local state = cut.fire or Fire.fresh(cut)
    if now >= state.nextScan then
        local vx, vy = flight.x, flight.y
        if view ~= nil and view.x ~= nil then vx, vy = view.x, view.y end
        local burst = cut.burstUntil ~= nil and now < cut.burstUntil
        state.nextScan = now + fx.everyMs
        state.left = fx.perStep * (burst and fx.burstFactor or 1)
        state.burst = burst
        Fire.metrics.scans = Fire.metrics.scans + 1
        if burst then Fire.metrics.bursts = (Fire.metrics.bursts or 0) + 1 end
        rules.prune(cut.flames, now, fx.ttlMs)
        rules.prune(cut.smokes, now, fx.ttlMs)
        Fire.scan(state, flight, fx, vx, vy, burst)
    end
    if state.left <= 0 then return 0 end
    if state.cap == nil then
        state.cap = fx.engineCap
        if type(api.fireCap) == "function" then state.cap = api.fireCap(fx.raiseCap) or fx.engineCap end
    end
    local flamesMax, smokesMax = Fire.budget(fx, state.cap)
    if fx.realFire ~= true then flamesMax = 0 end
    local flameRoom = math.max(0, flamesMax - #cut.flames)
    local smokeRoom = math.max(0, smokesMax - #cut.smokes)
    local spent = 0
    while spent < fx.perTick and state.left > 0 and (flameRoom > 0 or smokeRoom > 0) do
        local item = Fire.nextChunk(state)
        if item == nil then break end
        item.n = item.n + 1
        local x, y = (item.bx + api.random()) * fx.chunk, (item.by + api.random()) * fx.chunk
        if item.n >= fx.perChunk then
            state.seen[item.key] = true
            state.cur = nil
            Fire.metrics.chunks = Fire.metrics.chunks + 1
        end
        local lit
        lit, flameRoom, smokeRoom = Fire.probe(cut, api, fx, x, y, now, flameRoom, smokeRoom, pad, fx.perTick - spent)
        spent = spent + math.max(1, lit)
        state.left = state.left - lit
    end
    return spent
end

function Fire.putOut(list, api, fx)
    if list == nil or type(api.putOut) ~= "function" then return 0 end
    local done = 0
    while #list > 0 and done < fx.putOutPerStep do
        api.putOut(table.remove(list))
        done = done + 1
        Fire.metrics.putOut = Fire.metrics.putOut + 1
    end
    return done
end

return Fire
