require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Fiesta/ALifeFiestaData"
require "ProjectALife/Fiesta/ALifeFiestaRules"
require "ProjectALife/Fiesta/ALifeFiestaWorld"
require "ProjectALife/Fiesta/ALifeSoundBudget"

ProjectALife = ProjectALife or {}

local Director = {
    overrides = {}, adapters = nil, state = nil, run = nil, seqNo = 0,
    next = { drive = 0, batch = 0, noise = 0, gun = 0, save = 0 },
    retryAt = {}, fires = {}, bursts = {}, retireQueue = nil, sources = nil,
    gunning = false, gunLast = nil, gunWindow = { at = 0, count = 0 }, driving = false, dist = -1,
    metrics = { ticks = 0, armed = 0, spawns = 0, places = 0, waits = 0, failed = 0, flybys = 0, crashes = 0, held = 0,
        blasts = 0, fires = 0, shots = 0, noises = 0, sequences = 0, resets = 0, last = "none" },
}
ProjectALife.Fiesta = Director

function Director.reset()
    Director.state, Director.adapters, Director.overrides, Director.run, Director.seqNo = nil, nil, {}, nil, 0
    Director.nextTickMs = 0
    Director.zjob = nil
    Director.next ={ drive = 0, batch = 0, noise = 0, gun = 0, save = 0 }
    Director.retryAt, Director.fires, Director.bursts, Director.retireQueue, Director.sources = {}, {}, {}, nil, nil
    Director.gunning, Director.gunLast, Director.gunWindow, Director.driving, Director.dist = false, nil, { at = 0, count = 0 }, false, -1
    Director.metrics = { ticks = 0, armed = 0, spawns = 0, places = 0, waits = 0, failed = 0, flybys = 0, crashes = 0, held = 0,
        blasts = 0, fires = 0, shots = 0, noises = 0, sequences = 0, resets = 0, last = "none" }
    ProjectALife.FiestaRules.reset()
end

function Director.configure(options)
    options = type(options) == "table" and options or {}
    Director.overrides = type(options.adapters) == "table" and options.adapters or {}
    Director.adapters = nil
    return true
end

function Director.api()
    if Director.adapters == nil then
        local merged = {}
        for key, value in pairs(ProjectALife.FiestaWorld) do
            if type(value) == "function" then merged[key] = value end
        end
        for key, value in pairs(Director.overrides) do merged[key] = value end
        Director.adapters = merged
    end
    return Director.adapters
end

function Director.on(name) return ProjectALife.FiestaRules.on(name) end
function Director.n() return ProjectALife.FiestaData.n end

function Director.out(text)
    Director.metrics.last = text
    local api = Director.api()
    if type(api.log) == "function" then api.log(text) end
end

function Director.normalize(state)
    state.v = 1
    state.done = type(state.done) == "table" and state.done or {}
    state.failed = type(state.failed) == "table" and state.failed or {}
    state.tries = type(state.tries) == "table" and state.tries or {}
    state.places = type(state.places) == "table" and state.places or {}
    state.groups = type(state.groups) == "table" and state.groups or {}
    state.seq = type(state.seq) == "table" and state.seq or {}
    state.npcs = tonumber(state.npcs) or 0
    state.ambS = tonumber(state.ambS) or 0
    return state
end

function Director.load()
    if Director.state ~= nil then return Director.state end
    local saved = Director.api().load()
    Director.state = Director.normalize(type(saved) == "table" and saved or {})
    return Director.state
end

function Director.save()
    local api = Director.api()
    if type(api.save) ~= "function" then return false end
    return api.save(Director.load()) == true
end

function Director.recover()
    local state = Director.load()
    if state.seq.started == true and state.seq.done ~= true then
        state.seq.done, state.seq.interrupted = true, true
        Director.save()
        Director.out("sequence interrupted by a reload, marked done")
    end
    return state
end

function Director.allowed()
    local rules = ProjectALife.FiestaRules
    local compat = ProjectALife.MapCompat
    if compat ~= nil and compat.blocks("fiesta") then return false end
    return rules.on("fiesta_master") and rules.allowed(rules.environment())
end

function Director.spawnRequest(item)
    local rules = ProjectALife.FiestaRules
    return { args = rules.spawnArgs(item, "fiesta:" .. item.id), tag = item.id }
end

function Director.settleItem(state, item, ok, why, key)
    local n = Director.n()
    if ok then
        state.done[item.id] = true
        if key ~= nil then state.places[item.id] = key end
        if item.type == "spawn" then
            state.npcs = state.npcs + item.count
            state.groups[item.id] = "fiesta:" .. item.id
            Director.metrics.spawns = Director.metrics.spawns + 1
        else
            Director.metrics.places = Director.metrics.places + 1
            Director.driving, Director.next.drive = true, 0
        end
        Director.out("item " .. item.id .. " " .. item.type .. " placed at " .. tostring(item.x) .. "," .. tostring(item.y))
        Director.save()
        return
    end
    if why == "spawn_queue_full" or why == "spawn_queue_capacity" or why == "runtime_not_started" then
        Director.metrics.waits = Director.metrics.waits + 1
        return
    end
    local terminal = why == "gm_place_unknown" or why == "gm_target_invalid" or why == "no_gm_place" or why == "no_service"
    state.tries[item.id] = (state.tries[item.id] or 0) + 1
    if terminal or state.tries[item.id] >= n.maxTries then
        state.failed[item.id] = true
        Director.metrics.failed = Director.metrics.failed + 1
        Director.out("item " .. item.id .. " given up: " .. tostring(why))
        Director.save()
    end
end

function Director.trySpawn(player, item, now)
    local api, state, n = Director.api(), Director.load(), Director.n()
    if ProjectALife.TowerWarEdge ~= nil and ProjectALife.TowerWarEdge.fiestaBlocked(item) then
        state.failed[item.id] = true
        Director.metrics.towerSkipped = (Director.metrics.towerSkipped or 0) + 1
        Director.out("item " .. item.id .. " skipped: inside the tower, tower factions only")
        Director.save()
        return
    end
    if api.queueRoom() < item.count + n.queueMargin then
        Director.metrics.waits = Director.metrics.waits + 1
        return
    end
    if state.npcs + item.count > n.npcCap then
        state.failed[item.id] = true
        Director.metrics.failed = Director.metrics.failed + 1
        Director.out("item " .. item.id .. " skipped: npc cap " .. tostring(n.npcCap))
        Director.save()
        return
    end
    local ok, why = api.spawn(player, Director.spawnRequest(item))
    if not ok and why == "spawn_request_duplicate" then ok = true end
    Director.retryAt[item.id] = now + n.retryMs
    Director.settleItem(state, item, ok, why)
end

function Director.tryPlace(player, item, now)
    local api, state, n = Director.api(), Director.load(), Director.n()
    local ok, why, key = api.place(player, item)
    Director.retryAt[item.id] = now + n.retryMs
    Director.settleItem(state, item, ok, why, key)
end

function Director.spawnStep(player, now, items)
    local api, state, n = Director.api(), Director.load(), Director.n()
    if now < Director.next.batch then return end
    Director.next.batch = now + n.batchEveryMs
    if Director.on("fiesta_spawn") == false and Director.on("fiesta_places") == false then return end
    local spawns, places = n.batchSpawns, n.batchPlaces
    local left = 0
    for _, item in ipairs(items) do
        if state.done[item.id] ~= true and state.failed[item.id] ~= true then
            local ready = now >= (Director.retryAt[item.id] or 0) and api.loaded(item.x, item.y, 0)
            if ready and item.type == "spawn" and spawns > 0 and Director.on("fiesta_spawn") then
                spawns = spawns - 1
                Director.trySpawn(player, item, now)
            elseif ready and item.type == "place" and places > 0 and Director.on("fiesta_places") then
                places = places - 1
                Director.tryPlace(player, item, now)
            end
            if state.done[item.id] ~= true and state.failed[item.id] ~= true then left = left + 1 end
        end
    end
    if left == 0 then
        state.spawned = true
        local done, failed = 0, 0
        for _ in pairs(state.done) do done = done + 1 end
        for _ in pairs(state.failed) do failed = failed + 1 end
        Director.out("scene complete: " .. done .. " items placed, " .. failed .. " given up, " .. state.npcs .. " actors")
        Director.save()
    end
end

function Director.loaded2d(x, y)
    return Director.api().loaded(x, y, 0)
end

function Director.seqBegin(now, why)
    local api, state = Director.api(), Director.load()
    if Director.run ~= nil then
        for _, id in ipairs(Director.run.flights) do api.stopFlight(id) end
    end
    Director.seqNo = Director.seqNo + 1
    state.seq = { started = true, done = false, crashed = false }
    Director.run = { t0 = now, phase = "wait", flights = {}, fires = 0, blastIdx = 1, blastTimes = {}, aftershocks = {}, no = Director.seqNo }
    Director.metrics.sequences = Director.metrics.sequences + 1
    Director.save()
    Director.out("sequence start (" .. tostring(why) .. "), helicopters in " .. tostring(Director.n().sequenceDelayS) .. " s")
end

function Director.launch(player, row, now)
    local api, run = Director.api(), Director.run
    row.launched = true
    if row.from == nil then
        Director.out("formation " .. row.slot .. " skipped: no loaded ground at the entry")
        return false
    end
    if not Director.on("fiesta_flyby") then return false end
    local id = "fiesta:" .. tostring(run.no) .. ":" .. row.slot
    local flight, why = api.fleetStart({ id = id, profile = row.profile, centreX = row.centreX, centreY = row.centreY,
        bearing = row.bearing, from = row.from, offset = row.offset, heightM = row.heightM, speedMs = row.speedMs,
        targetKey = api.username(player), soundGroup = "fiesta:" .. tostring(run.no) })
    if flight == nil then
        Director.out("formation " .. row.slot .. " refused: " .. tostring(why))
        return false
    end
    run.flights[#run.flights + 1] = id
    row.flightId, row.flight = id, flight
    Director.metrics.flybys = Director.metrics.flybys + 1
    Director.out("formation " .. row.slot .. " flying, height " .. tostring(row.heightM))
    return true
end

function Director.formationBegin(player, pos, now)
    local api, run, rules = Director.api(), Director.run, ProjectALife.FiestaRules
    local centre = rules.centre()
    local plan, cx, cy = rules.formation(pos.x, pos.y, centre.x, centre.y, Director.loaded2d)
    run.plan, run.formationAt, run.phase = plan, now, "formation"
    run.blastTimes = rules.blastTimes(ProjectALife.FiestaData.blast, api.random)
    run.fireNext = now + ProjectALife.FiestaData.fire.startAfterS * 1000
    Director.out("formation: three helicopters cross at " .. tostring(math.floor(cx)) .. "," .. tostring(math.floor(cy)))
end

function Director.formationStep(player, now)
    local run = Director.run
    local waiting = false
    for _, row in ipairs(run.plan) do
        if row.launched ~= true then
            if now >= run.formationAt + row.delayS * 1000 then Director.launch(player, row, now) else waiting = true end
        end
    end
    if not waiting then
        if run.street == true then
            run.phase = "street"
        else
            run.phase, run.gapAt = "gap", now + ProjectALife.FiestaData.crash.gapS * 1000
        end
    end
end

function Director.streetBegin(player, pos, now)
    local run, rules, s = Director.run, ProjectALife.FiestaRules, ProjectALife.FiestaData.street
    local ok, why = rules.streetGate(pos, s)
    if not ok then
        if run.streetWhy ~= why then
            run.streetWhy = why
            Director.out("street pass waits: " .. tostring(why))
        end
        Director.metrics.streetWaits = (Director.metrics.streetWaits or 0) + 1
        return false
    end
    local plan, mx, my = rules.streetPlan(s, ProjectALife.FiestaData.fleet)
    run.plan, run.formationAt, run.phase, run.street = plan, now, "formation", true
    run.gunAt, run.gauShots = now, 0
    run.blastTimes = rules.blastTimes(ProjectALife.FiestaData.blast, Director.api().random)
    run.fireNext = now + ProjectALife.FiestaData.fire.startAfterS * 1000
    Director.metrics.streetPasses = (Director.metrics.streetPasses or 0) + 1
    Director.out("street pass: three helicopters down the street at " .. math.floor(mx) .. "," .. math.floor(my))
    return true
end

function Director.streetGuns(now)
    local api, run, s = Director.api(), Director.run, ProjectALife.FiestaData.street
    if now < (run.gunAt or 0) then return end
    run.gunAt = now + s.gunGapMs
    if run.burstLeft == nil or run.burstLeft <= 0 then
        run.gunAt = now + s.gunEveryMs
        run.burstLeft = s.gunBurstMin + math.floor(api.random() * (s.gunBurstMax - s.gunBurstMin + 1))
        run.gunner = ((run.gunner or 0) % #run.plan) + 1
    end
    local row = run.plan[run.gunner]
    local flight = row ~= nil and row.flightId ~= nil and api.flight(row.flightId) or nil
    run.burstLeft = run.burstLeft - 1
    if flight == nil or flight.phase == "crashing" or flight.phase == "crashed" then return end
    run.gauShots = (run.gauShots or 0) + 1
    local name = s.gunSounds[((run.gauShots - 1) % #s.gunSounds) + 1]
    if api.sound(name, flight.x, flight.y, 0) then Director.metrics.gauShots = (Director.metrics.gauShots or 0) + 1 end
    if run.gauShots % 6 == 1 then api.noise(flight.x, flight.y, 0, s.noiseRadius, s.noiseVolume) end
end

function Director.streetHit(pos, now)
    local api, run, rules, s, c = Director.api(), Director.run, ProjectALife.FiestaRules, ProjectALife.FiestaData.street, ProjectALife.FiestaData.crash
    local row = run.plan[s.casualty]
    if row == nil or row.flightId == nil then return Director.tail(now, "street pass without a casualty flight") end
    local flight = api.flight(row.flightId)
    if flight == nil then return Director.tail(now, "casualty left before the hit") end
    local share = rules.streetShare(row, flight.x, flight.y)
    if share < s.hitShare then return end
    local ix, iy = rules.predictImpact(api.orbit(), flight)
    local safe = rules.distance(ix, iy, pos.x, pos.y) >= c.safeTiles
    if not safe and share < s.hitLast then
        Director.metrics.held = Director.metrics.held + 1
        return
    end
    if not safe then return Director.tail(now, "street hit skipped: the player is under the casualty") end
    api.sound(s.hitSound, flight.x, flight.y, 0)
    api.noise(flight.x, flight.y, 0, ProjectALife.FiestaData.blast.noiseRadius, ProjectALife.FiestaData.blast.noiseVolume)
    if not api.crash(flight) then return Director.tail(now, "street hit: crash refused") end
    run.casualty = { id = row.flightId, flight = flight, target = { x = ix, y = iy }, at = now, smokes = 0, smokeAt = 0, pollAt = 0, struck = true }
    run.phase = "crash"
    Director.metrics.streetHits = (Director.metrics.streetHits or 0) + 1
    Director.out("street pass: " .. row.slot .. " hit at " .. math.floor(flight.x) .. "," .. math.floor(flight.y) .. ", going down")
end

function Director.streetStep(pos, now)
    Director.streetGuns(now)
    if Director.run ~= nil and Director.run.phase == "street" then
        if Director.on("fiesta_crash") then Director.streetHit(pos, now) else Director.tail(now, nil) end
    end
end

function Director.tail(now, why)
    local run = Director.run
    run.phase, run.tailAt = "tail", now
    if why ~= nil then Director.out("casualty: " .. why) end
end

function Director.crashLaunch(player, pos, now)
    local api, run, rules, c = Director.api(), Director.run, ProjectALife.FiestaRules, ProjectALife.FiestaData.crash
    if not Director.on("fiesta_crash") then return Director.tail(now, nil) end
    local target = rules.crashTarget(pos.x, pos.y, function(x, y) return api.street(x, y, c.search) end, c.candidates)
    if target == nil then return Director.tail(now, "no street square far enough from the player, no crash") end
    local plan = rules.crashPlan(pos.x, pos.y, target.x, target.y, Director.loaded2d)
    if plan.from == nil then return Director.tail(now, "no loaded ground at the entry, no crash") end
    local id = "fiesta:" .. tostring(run.no) .. ":casualty"
    local flight, why = api.fleetStart({ id = id, profile = plan.profile, centreX = plan.centreX, centreY = plan.centreY,
        bearing = plan.bearing, from = plan.from, offset = 0, heightM = plan.heightM, speedMs = plan.speedMs,
        targetKey = api.username(player), soundGroup = "fiesta:" .. tostring(run.no) })
    if flight == nil then return Director.tail(now, "refused: " .. tostring(why)) end
    run.flights[#run.flights + 1] = id
    run.casualty = { id = id, flight = flight, target = target, at = now, smokes = 0, smokeAt = 0, pollAt = 0 }
    run.phase = "crash"
    Director.metrics.flybys = Director.metrics.flybys + 1
    Director.out("casualty launched toward " .. tostring(math.floor(target.x)) .. "," .. tostring(math.floor(target.y)))
end

function Director.impact(now, x, y)
    local state, run, c = Director.load(), Director.run, ProjectALife.FiestaData.crash
    state.seq.crashed = true
    Director.save()
    run.impact = { x = x, y = y }
    run.aftershocks = {}
    for index = 1, c.aftershocks do run.aftershocks[index] = now + index * c.aftershockGapS * 1000 end
    Director.metrics.crashes = Director.metrics.crashes + 1
    Director.out("impact at " .. tostring(math.floor(x)) .. "," .. tostring(math.floor(y)))
    Director.tail(now, nil)
end

function Director.crashStep(pos, now)
    local api, run, rules, c = Director.api(), Director.run, ProjectALife.FiestaRules, ProjectALife.FiestaData.crash
    local cas = run.casualty
    local flight = cas.flight
    if flight.phase == "crashed" then return Director.impact(now, flight.x, flight.y) end
    if api.flight(cas.id) == nil then return Director.tail(now, "left before the crash") end
    if flight.phase == "crashing" then return end
    if cas.smokes < c.smokeMax and now - cas.smokeAt >= c.smokeEveryMs then
        cas.smokeAt, cas.smokes = now, cas.smokes + 1
        api.burn(api.topSquare(math.floor(flight.x), math.floor(flight.y), 0) or api.square(flight.x, flight.y, 0), "smoke", ProjectALife.FiestaData.fire)
    end
    if now < cas.pollAt then return end
    cas.pollAt = now + c.pollMs
    local ix, iy = rules.predictImpact(api.orbit(), flight)
    local d = rules.distance(ix, iy, cas.target.x, cas.target.y)
    if rules.distance(ix, iy, pos.x, pos.y) < c.safeTiles then
        cas.held = (cas.held or 0) + 1
        Director.metrics.held = Director.metrics.held + 1
        if cas.held == 1 then Director.out("crash held: the player is too close to the impact point") end
    elseif rules.crashDue(cas.lastD, d, c.tolerance) or now - cas.at >= c.maxFlightS * 1000 then
        if api.crash(flight) then
            Director.out("crash: predicted impact " .. tostring(math.floor(ix)) .. "," .. tostring(math.floor(iy)))
        end
    end
    cas.lastD = d
end

function Director.fireRoom(now)
    local api, f = Director.api(), ProjectALife.FiestaData.fire
    ProjectALife.FiestaRules.prune(Director.fires, now, f.ttlMs)
    local cap = ProjectALife.FiestaRules.fireCap(api.fireCap(), f)
    return cap - #Director.fires
end

function Director.fireStep(pos, now)
    local api, run, rules, f = Director.api(), Director.run, ProjectALife.FiestaRules, ProjectALife.FiestaData.fire
    if not Director.on("fiesta_fire") or run.fires >= f.buildings or run.fireNext == nil or now < run.fireNext then return end
    if now - run.formationAt > f.untilS * 1000 then
        run.fires = f.buildings
        return
    end
    run.fireNext = now + f.everyS * 1000
    if Director.fireRoom(now) <= 0 then return end
    local spots = rules.fireSpots(rules.centre(), f, api.random, f.tries)
    for _, spot in ipairs(spots) do
        if rules.fireAllowed(spot, pos, f) then
            local square = api.topSquare(spot.x, spot.y, f.topLevel)
            if square ~= nil and not api.safehouse(square) and api.burn(square, "fire", f) then
                Director.fires[#Director.fires + 1] = { at = now, square = square, kind = "fire" }
                run.fires = run.fires + 1
                Director.metrics.fires = Director.metrics.fires + 1
                Director.out("fire " .. run.fires .. "/" .. f.buildings .. " at " .. tostring(spot.x) .. "," .. tostring(spot.y))
                return
            end
        end
    end
end

function Director.blastOne(pos, now)
    local api, run, rules, b = Director.api(), Director.run, ProjectALife.FiestaRules, ProjectALife.FiestaData.blast
    local centre = rules.centre()
    for _ = 1, 4 do
        local angle = api.random() * math.pi * 2
        local reach = api.random() * b.radius
        local x, y = math.floor(centre.x + math.cos(angle) * reach), math.floor(centre.y + math.sin(angle) * reach)
        if rules.distance(x, y, pos.x, pos.y) >= b.playerSafe and api.loaded(x, y, 0) then
            local name = b.sounds[math.floor(api.random() * #b.sounds) % #b.sounds + 1]
            if api.sound(name, x, y, 0) then
                api.noise(x, y, 0, b.noiseRadius, b.noiseVolume)
                Director.metrics.blasts = Director.metrics.blasts + 1
                if b.smoke and Director.fireRoom(now) > 0 then
                    local square = api.topSquare(x, y, ProjectALife.FiestaData.fire.topLevel)
                    if square ~= nil and api.burn(square, "smoke", ProjectALife.FiestaData.fire) then
                        Director.fires[#Director.fires + 1] = { at = now, square = square, kind = "smoke" }
                    end
                end
                return true
            end
        end
    end
    return false
end

function Director.blastStep(pos, now)
    local run = Director.run
    if not Director.on("fiesta_sound") or run.blastIdx > #run.blastTimes then return end
    if (now - run.formationAt) / 1000 < run.blastTimes[run.blastIdx] then return end
    run.blastIdx = run.blastIdx + 1
    Director.blastOne(pos, now)
end

function Director.aftershockStep(now)
    local api, run, c, b = Director.api(), Director.run, ProjectALife.FiestaData.crash, ProjectALife.FiestaData.blast
    if run.impact == nil or not Director.on("fiesta_sound") then return end
    for index = #run.aftershocks, 1, -1 do
        if now >= run.aftershocks[index] then
            table.remove(run.aftershocks, index)
            local x = run.impact.x + (api.random() * 2 - 1) * 8
            local y = run.impact.y + (api.random() * 2 - 1) * 8
            local name = b.sounds[math.floor(api.random() * #b.sounds) % #b.sounds + 1]
            if api.sound(name, x, y, 0) then
                api.noise(x, y, 0, b.noiseRadius, b.noiseVolume)
                Director.metrics.blasts = Director.metrics.blasts + 1
            end
        end
    end
end

function Director.runFinish(now)
    local run, state, f = Director.run, Director.load(), ProjectALife.FiestaData.fire
    if run.phase ~= "tail" or now < run.tailAt + Director.n().tailS * 1000 then return end
    if run.blastIdx <= #run.blastTimes and Director.on("fiesta_sound") then return end
    if #run.aftershocks > 0 and Director.on("fiesta_sound") then return end
    if run.fires < f.buildings and Director.on("fiesta_fire") and run.formationAt ~= nil then return end
    state.seq.done = true
    Director.save()
    Director.out("sequence done: flybys " .. #run.flights .. ", crash " .. tostring(state.seq.crashed == true) .. ", fires " .. run.fires)
    Director.run = nil
end

function Director.runStep(player, pos, now)
    local run, n = Director.run, Director.n()
    if run == nil then return end
    if run.phase == "wait" then
        if (now - run.t0) / 1000 >= n.sequenceDelayS then
            if Director.on("fiesta_street_pass") then Director.streetBegin(player, pos, now) else Director.formationBegin(player, pos, now) end
        end
    elseif run.phase == "formation" then
        Director.formationStep(player, now)
        if run.street == true then Director.streetGuns(now) end
    elseif run.phase == "street" then
        Director.streetStep(pos, now)
    elseif run.phase == "gap" then
        if now >= run.gapAt then Director.crashLaunch(player, pos, now) end
    elseif run.phase == "crash" then
        if run.street == true then Director.streetGuns(now) end
        Director.crashStep(pos, now)
    end
    if Director.run == nil then return end
    if run.formationAt ~= nil then
        Director.blastStep(pos, now)
        Director.fireStep(pos, now)
    end
    Director.aftershockStep(now)
    Director.runFinish(now)
end

function Director.gunSources()
    if Director.sources == nil then Director.sources = ProjectALife.FiestaRules.gunSources((ProjectALife.FiestaRules.items())) end
    return Director.sources
end

function Director.gunShot(now, burst)
    local api, g = Director.api(), ProjectALife.FiestaData.guns
    local window = Director.gunWindow
    if now - window.at >= 1000 then window.at, window.count = now, 0 end
    if window.count >= g.perSecondMax then return false end
    local budget = ProjectALife.SoundBudget
    if budget ~= nil then
        local pos = Director.lastPos
        local distance = pos ~= nil and ProjectALife.FiestaRules.distance(burst.x, burst.y, pos.x, pos.y) or nil
        if not budget.allow("fiesta:" .. tostring(burst.source), distance, now) then
            local bed = budget.bedDue(now)
            if bed ~= nil then api.sound(bed, burst.x, burst.y, burst.z) end
            return false
        end
    end
    window.count = window.count + 1
    Director.metrics.shots = Director.metrics.shots + 1
    return api.sound(burst.name, burst.x, burst.y, burst.z)
end

function Director.gunsOff(why)
    Director.gunning = false
    Director.bursts = {}
    Director.save()
    Director.out("gunfire ambience off (" .. why .. ")")
end

function Director.gunStep(pos, dist, now)
    local api, state, g, rules = Director.api(), Director.load(), ProjectALife.FiestaData.guns, ProjectALife.FiestaRules
    if not Director.on("fiesta_sound") or state.ambS >= g.totalS then return end
    if state.seq.done == true and state.spawned == true then
        state.ambDoneAt = state.ambDoneAt or state.ambS
        if state.ambS - state.ambDoneAt >= g.afterDoneS then
            if Director.gunning then Director.gunsOff("scene done") end
            return
        end
    end
    if not Director.gunning then
        if dist > g.startRange then return end
        Director.gunning, Director.gunLast, Director.next.gun = true, now, now
        Director.out("gunfire ambience on, " .. tostring(math.floor(state.ambS)) .. " of " .. tostring(g.totalS) .. " s used")
    elseif dist > g.stopRange then
        return Director.gunsOff("player left")
    end
    local dt = math.min(5000, now - (Director.gunLast or now))
    Director.gunLast = now
    state.ambS = state.ambS + dt / 1000
    if state.ambS >= g.totalS then return Director.gunsOff("budget spent") end
    if now >= Director.next.save then
        Director.next.save = now + 30000
        Director.save()
    end
    for index = #Director.bursts, 1, -1 do
        local burst = Director.bursts[index]
        if now >= burst.nextAt then
            Director.gunShot(now, burst)
            burst.shots = burst.shots - 1
            burst.nextAt = now + burst.gapMs
            if burst.shots <= 0 then table.remove(Director.bursts, index) end
        end
    end
    if now >= Director.next.gun and #Director.bursts < 3 then
        Director.next.gun = now + g.everyMs * (0.6 + api.random() * 0.8)
        local source = rules.pickSource(Director.gunSources(), api.random, function(s)
            return rules.distance(s.x, s.y, pos.x, pos.y) <= g.hearTiles and api.loaded(s.x, s.y, 0)
        end)
        if source ~= nil then
            local burst = rules.burst(source, api.random)
            burst.nextAt = now
            Director.bursts[#Director.bursts + 1] = burst
            if now >= Director.next.noise then
                Director.next.noise = now + g.noiseEveryMs
                if api.noise(source.x, source.y, source.z, g.noiseRadius, g.noiseVolume) then Director.metrics.noises = Director.metrics.noises + 1 end
            end
        end
    end
end

function Director.driveStep(now)
    local api, state = Director.api(), Director.load()
    if now < Director.next.drive then return end
    Director.next.drive = now + 3000
    local pending = false
    for _, key in pairs(state.places) do
        local placed = api.placeState(key)
        if placed ~= nil and placed ~= "ready" then pending = true end
    end
    if pending ~= Director.driving then
        Director.driving = pending
        api.placeDrive(pending)
    end
end

function Director.retireStep()
    local queue = Director.retireQueue
    if queue == nil then return end
    local api, budget = Director.api(), Director.n().retirePerStep
    while budget > 0 and #queue > 0 do
        api.retire(table.remove(queue), "fiesta")
        budget = budget - 1
    end
    if #queue == 0 then
        Director.retireQueue = nil
        Director.out("reset: actors removed")
    end
end

function Director.zclearStep(state, dist, now)
    if not Director.on("fiesta_zclear_fix") then return false end
    local z, rules, api = ProjectALife.FiestaData.zclear, ProjectALife.FiestaRules, Director.api()
    if state.forced ~= true and dist > z.range then return false end
    if now < (Director.next.zclear or 0) or type(api.sweepZombies) ~= "function" then return false end
    local first = state.zcleared ~= true
    Director.next.zclear = now + (first and z.firstEveryMs or z.everyMs)
    Director.zjob = Director.zjob or { cursor = 0 }
    local centre = rules.centre()
    local out = api.sweepZombies(Director.zjob, centre.x, centre.y, rules.zclearRadius(),
        first and z.firstSlice or z.slice, first and z.firstCap or z.cap)
    Director.metrics.zombies = (Director.metrics.zombies or 0) + (out.removed or 0)
    Director.metrics.zsweeps = (Director.metrics.zsweeps or 0) + 1
    if first and out.done == true and (out.removed or 0) == 0 then
        state.zcleared = true
        Director.save()
        Director.out("zombies cleared inside " .. math.floor(rules.zclearRadius()) .. " tiles, " .. Director.metrics.zombies .. " removed")
    end
    return true
end

function Director.active()
    return Director.run ~= nil or #Director.bursts > 0 or Director.gunning or Director.retireQueue ~= nil
end

function Director.step(now)
    local api, n = Director.api(), Director.n()
    local rules = ProjectALife.FiestaRules
    local state = Director.load()
    if state.stopped == true then return end
    local player = api.player()
    if player == nil or api.alive(player) ~= true then return end
    local pos = api.position(player)
    if pos == nil then return end
    Director.retireStep()
    if state.armed ~= true then
        local ending = api.ending()
        if not rules.armed(ending) then return end
        state.armed = true
        Director.metrics.armed = Director.metrics.armed + 1
        Director.save()
        Director.out("armed: the extraction quest started, stage " .. tostring(ending.stage))
    end
    local centre = rules.centre()
    local dist = rules.distance(pos.x, pos.y, centre.x, centre.y)
    Director.dist, Director.lastPos = dist, pos
    Director.zclearStep(state, dist, now)
    if state.spawned ~= true and (state.forced == true or dist <= n.triggerRange) then
        Director.spawnStep(player, now, (rules.items()))
    end
    if state.seq.started ~= true and Director.run == nil and dist <= n.sequenceRange then Director.seqBegin(now, "player within " .. n.sequenceRange) end
    Director.runStep(player, pos, now)
    Director.gunStep(pos, dist, now)
    Director.driveStep(now)
end

function Director.tick()
    if not Director.allowed() then return end
    local api, n = Director.api(), Director.n()
    local now = api.nowMs()
    if now < (Director.nextTickMs or 0) then return end
    Director.nextTickMs = now + (Director.active() and n.activeMs or n.checkMs)
    Director.metrics.ticks = Director.metrics.ticks + 1
    Director.step(now)
end

function Director.wipe()
    local api, state = Director.api(), Director.load()
    local removed = 0
    for _, key in pairs(state.places) do
        if api.placeRemove(key) then removed = removed + 1 end
    end
    api.placeDrive(false)
    local run = Director.run
    if run ~= nil then
        for _, id in ipairs(run.flights) do api.stopFlight(id) end
    end
    for _, fire in ipairs(Director.fires) do
        if fire.square ~= nil then api.putOut(fire.square) end
    end
    Director.fires, Director.bursts, Director.run, Director.gunning, Director.driving = {}, {}, nil, false, false
    Director.retryAt, Director.sources = {}, nil
    Director.retireQueue = api.tagged()
    for key in pairs(state) do state[key] = nil end
    Director.normalize(state)
    Director.save()
    Director.metrics.resets = Director.metrics.resets + 1
    Director.out("reset: " .. removed .. " structures removed, " .. #Director.retireQueue .. " actors queued")
    return removed, #Director.retireQueue
end

function Director.qaLine()
    local state = Director.load()
    local done, failed = 0, 0
    for _ in pairs(state.done) do done = done + 1 end
    for _ in pairs(state.failed) do failed = failed + 1 end
    local m = Director.metrics
    return string.format("armed=%s spawned=%s items=%d/%d npcs=%d seq=%s/%s/%s dist=%d spawns=%d places=%d flybys=%d crashes=%d held=%d blasts=%d fires=%d shots=%d amb=%ds",
        tostring(state.armed == true), tostring(state.spawned == true), done, failed, state.npcs,
        tostring(state.seq.started == true), tostring(state.seq.crashed == true), tostring(state.seq.done == true),
        math.floor(Director.dist), m.spawns, m.places, m.flybys, m.crashes, m.held, m.blasts, m.fires, m.shots, math.floor(state.ambS))
end

function Director.admin(player, action)
    local api, state, n = Director.api(), Director.load(), Director.n()
    if not Director.on("fiesta_admin") then return { ok = false, text = "Fiesta admin rows are off" } end
    local now = api.nowMs()
    if action == "fiesta_qa" then return { ok = true, text = Director.qaLine() }
    elseif action == "fiesta_reset" then
        local removed, queued = Director.wipe()
        return { ok = true, text = "Fiesta reset: " .. removed .. " structures removed, " .. queued .. " actors on the way out" }
    elseif action == "fiesta_goto" then
        local spot = ProjectALife.FiestaData.gotoSpot
        local moved = api.placePlayer(player, spot.x, spot.y, spot.z)
        return { ok = moved == true, text = moved and "Moved to the plaza, about 60 tiles from the scene" or "Could not move you" }
    elseif action == "fiesta_now" then
        state.armed, state.forced = true, true
        Director.save()
        Director.seqBegin(now, "admin")
        local text = state.spawned == true and "The scene is already placed (reset first to place it again)"
            or "The scene places itself as the squares load"
        return { ok = true, text = "Fiesta forced. " .. text .. ", the helicopters come in " .. n.sequenceDelayS .. " s" }
    elseif action == "fiesta_seq" then
        Director.seqBegin(now, "admin")
        return { ok = true, text = "Fiesta sequence only: the helicopters come in " .. n.sequenceDelayS .. " s" }
    end
    return { ok = false, text = "Unknown fiesta action " .. tostring(action) }
end

return Director
