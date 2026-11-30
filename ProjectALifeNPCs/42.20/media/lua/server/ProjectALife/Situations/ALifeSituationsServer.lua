require "ProjectALife/Situations/ALifeSituationsData"
require "ProjectALife/Situations/ALifeSituations"
require "ProjectALife/Situations/ALifeSituationsWorld"

ProjectALife = ProjectALife or {}

local S = ProjectALife.Situations
local Data = ProjectALife.SituationsData

local D = { overrides = {}, adapters = nil, state = nil, runtime = {}, job = nil, lastTickMs = -1e9, metrics = { ticks = 0, faults = 0 } }
ProjectALife.SituationsServer = D

function D.api()
    if D.adapters == nil then
        local merged = {}
        for key, value in pairs(ProjectALife.SituationsWorld) do
            if type(value) == "function" then merged[key] = value end
        end
        for key, value in pairs(D.overrides) do merged[key] = value end
        D.adapters = merged
    end
    return D.adapters
end

function D.on(name)
    return S.enabled(name)
end

function D.reset()
    D.adapters, D.state, D.runtime, D.job = nil, nil, {}, nil
    D.lastTickMs = -1e9
    D.metrics = { ticks = 0, faults = 0 }
    S.resetMetrics()
end

function D.load()
    if D.state ~= nil then return D.state end
    local saved = D.api().load()
    D.state = S.normalize(type(saved) == "table" and saved or {})
    return D.state
end

function D.save()
    local api = D.api()
    if type(api.save) ~= "function" then return false end
    return api.save(D.load()) == true
end

function D.rt(id)
    local row = D.runtime[id]
    if row == nil then
        row = { ring = {}, pending = {}, tries = {}, lured = false, poseCleared = false }
        D.runtime[id] = row
    end
    return row
end

function D.facts(hours)
    local api = D.api()
    local state = D.load()
    local count, ids = S.activeCount(state)
    return { hours = hours, day = math.floor((tonumber(hours) or 0) / 24), hour = api.hourOfDay(), raining = api.raining(),
        active = count, activeIds = ids }
end

function D.crewOf(inst)
    local out = {}
    for _, row in ipairs(inst.uids) do
        if row.role == "crew" then out[#out + 1] = row.uid end
    end
    return out
end

function D.writeAll(inst, mutate)
    local api = D.api()
    for _, row in ipairs(inst.uids) do api.write(row.uid, mutate) end
end

function D.syncFlags(inst)
    local flags = {}
    for key, value in pairs(inst.flags) do flags[key] = value end
    D.writeAll(inst, function(memory)
        if type(memory.situation) == "table" then memory.situation.flags = flags end
    end)
end

function D.nearest(point)
    local api = D.api()
    local best, bestPlayer
    for _, player in ipairs(api.players()) do
        local at = api.position(player)
        if at ~= nil then
            local dx, dy = at.x - point.x, at.y - point.y
            local distance = math.sqrt(dx * dx + dy * dy)
            if best == nil or distance < best then best, bestPlayer = distance, player end
        end
    end
    return best, bestPlayer
end

function D.attach(instId, role, outcome)
    local api = D.api()
    local state = D.load()
    local inst = state.active[instId]
    if inst == nil or type(outcome) ~= "table" then return 0 end
    local uids = type(outcome.actorUids) == "table" and outcome.actorUids or {}
    local flags = {}
    for key, value in pairs(inst.flags) do flags[key] = value end
    local def = S.byId[inst.sit]
    local stamped = 0
    for _, uid in ipairs(uids) do
        local block = { sit = inst.sit, inst = instId, role = role, flags = flags, faction = def ~= nil and def.factionId or nil }
        if api.write(uid, function(memory) memory.situation = block end) then
            inst.uids[#inst.uids + 1] = { uid = uid, role = role }
            stamped = stamped + 1
            S.metrics.stamped = S.metrics.stamped + 1
        end
    end
    if stamped == 0 and (tonumber(outcome.active) or 0) == 0 and role == "crew" then
        D.finish(inst, "no_crew")
    else
        D.save()
    end
    return stamped
end

function D.spawnGroup(def, player, point, inst, role, factionId, count, hours, admin)
    local api = D.api()
    local base = api.baseDefinition(def) or {}
    local ids, why = api.profileIds(count, factionId)
    if ids == nil then return false, S.refuse("profiles:" .. tostring(why)) end
    local extra = role == "hostage" and def.spawn.extra or nil
    local requestId = "situation:" .. def.id .. ":" .. role .. ":" .. tostring(api.nowMs())
    local args = {
        requestId = requestId, origin = (not admin) and "director" or nil, count = #ids,
        x = point.x, y = point.y, z = point.z or 0, distance = 0, separation = 2, radius = 24,
        mode = def.crew.mode, profile = base.profile, profileIds = ids, factionId = factionId,
        conducts = role == "crew" and base.conducts or nil, animation = "normal", anchor = true,
        encounterId = role == "crew" and def.base.encounter or nil,
        encounterPersistent = base.persistent == true or role == "hostage",
        persistent = base.persistent == true or role == "hostage",
        stance = role == "crew" and def.crew.stance or "defend",
        roles = role == "crew" and base.roles or nil,
        heading = api.headingFor(base, point),
        playerStance = role == "crew" and def.crew.playerStance or (extra ~= nil and extra.playerStance or "friendly"),
        moduleOverrides = type(base.modules) == "table" and base.modules or nil,
    }
    local ok, reason, result = api.spawn(player, args, hours, admin)
    if not ok then return false, S.refuse("spawn:" .. tostring(reason)) end
    inst.requestIds = inst.requestIds or {}
    inst.requestIds[#inst.requestIds + 1] = requestId
    api.watch(requestId, function(outcome) D.attach(inst.id, role, outcome) end)
    return true, nil, result
end

function D.spawnAt(def, player, point, opts)
    opts = opts or {}
    local api = D.api()
    local state = D.load()
    if not api.factionExists(def.factionId) then return false, S.refuse("no_faction") end
    local hours = tonumber(api.hours()) or 0
    local room = api.capacityLeft()
    local wanted = S.countIn(def.crew.count, api.random())
    if room < Data.n.crewMin then return false, S.refuse("capacity_full") end
    local count = math.min(wanted, room)
    state.seq = state.seq + 1
    local instId = "sit" .. tostring(state.seq) .. ":" .. def.id
    local inst = S.newInstance(def, instId, point, hours, { admin = opts.admin == true or nil })
    state.active[instId] = inst
    local ok, why = D.spawnGroup(def, player, point, inst, "crew", def.factionId, count, hours, opts.admin == true)
    if not ok then
        state.active[instId] = nil
        state.seq = state.seq - 1
        return false, why
    end
    local extra = def.spawn.extra
    if extra ~= nil and room - count >= extra.count then
        D.spawnGroup(def, player, point, inst, "hostage", extra.factionId, extra.count, hours, opts.admin == true)
    end
    local ring = D.rt(instId)
    local ringRoom = Data.n.ringGlobalCap - D.ringTotalAlive()
    local ringCount = S.ringCount(def, api.random(), ringRoom)
    if ringCount > 0 then
        local spec = def.spawn.ring
        ring.pending = S.ringPoints(point.x, point.y, ringCount, spec.radiusMin, spec.radiusMax, instId)
    end
    if opts.admin ~= true then S.noteDone(state, def, hours) end
    if opts.admin == true then S.metrics.adminSpawned = S.metrics.adminSpawned + 1 else S.metrics.spawned = S.metrics.spawned + 1 end
    S.prune(state)
    D.save()
    api.log("spawned " .. def.id .. " " .. instId .. " crew=" .. tostring(count) .. " ring=" .. tostring(ringCount)
        .. " at " .. tostring(math.floor(point.x)) .. "," .. tostring(math.floor(point.y)) .. (opts.admin and " (admin)" or ""))
    return true, nil, inst
end

function D.ringAlive(inst)
    local api = D.api()
    local ring = D.runtime[inst.id]
    if ring == nil then return 0 end
    if inst.ringTotal == 0 and #ring.pending > 0 then return nil end
    local alive = 0
    for _, zombie in ipairs(ring.ring) do
        if api.zombieAlive(zombie) then alive = alive + 1 end
    end
    return alive
end

function D.ringTotalAlive()
    local total = 0
    for id, row in pairs(D.runtime) do
        local api = D.api()
        for _, zombie in ipairs(row.ring) do
            if api.zombieAlive(zombie) then total = total + 1 end
        end
    end
    return total
end

function D.ringFeed(def, inst, distance)
    local ring = D.runtime[inst.id]
    if ring == nil or #ring.pending == 0 then return 0 end
    if distance == nil or distance > Data.n.ringFeedRadius then return 0 end
    local api = D.api()
    local made, tried = 0, 0
    local keep = {}
    for _, point in ipairs(ring.pending) do
        if made >= Data.n.ringPerTick then
            keep[#keep + 1] = point
        else
            local key = tostring(point.x) .. "," .. tostring(point.y)
            local z = math.floor(inst.z or 0)
            local zombie = nil
            if api.free(point.x, point.y, z) then zombie = api.spawnZombie(point.x, point.y, z) end
            if zombie ~= nil then
                ring.ring[#ring.ring + 1] = zombie
                inst.ringTotal = inst.ringTotal + 1
                S.metrics.ringMade = S.metrics.ringMade + 1
                made = made + 1
            else
                tried = (ring.tries[key] or 0) + 1
                ring.tries[key] = tried
                if tried < Data.n.ringTries then keep[#keep + 1] = point end
            end
        end
    end
    ring.pending = keep
    if #keep == 0 and ring.lured ~= true and inst.ringTotal > 0 then
        ring.lured = true
        api.lure(inst.x, inst.y, inst.z)
    end
    return made
end

function D.speaker(inst)
    local api = D.api()
    for _, uid in ipairs(D.crewOf(inst)) do
        local record, shell = api.record(uid), api.shell(uid)
        if record ~= nil and shell ~= nil and not api.deadOrGone(shell) then return record, shell, uid end
    end
    return nil, nil, nil
end

function D.react(def, inst, player, now)
    local api = D.api()
    local reaction = Data.reactions[def.entry.reaction]
    if reaction == nil then return false end
    local record, shell = D.speaker(inst)
    if record ~= nil then
        api.say(record, shell, player, S.lineRecords(def, reaction.line), { stance = "neutral" })
    end
    if reaction.pose ~= nil then
        for _, uid in ipairs(D.crewOf(inst)) do
            local crewShell = api.shell(uid)
            if crewShell ~= nil and not api.deadOrGone(crewShell) then api.holdPose(crewShell, reaction.pose) end
        end
        inst.poseUntilMs = now + (reaction.poseMs or Data.n.poseMs)
    end
    if reaction.turnHostile == true then D.turnHostile(inst) end
    S.metrics.reacted = S.metrics.reacted + 1
    D.save()
    return true
end

function D.turnHostile(inst)
    local api = D.api()
    inst.flags.hostile = true
    D.writeAll(inst, function(memory)
        memory.hostileOverride = true
    end)
    D.syncFlags(inst)
    for _, uid in ipairs(D.crewOf(inst)) do api.clearPose(api.shell(uid)) end
    S.metrics.hostile = S.metrics.hostile + 1
end

function D.release(inst)
    local api = D.api()
    for _, row in ipairs(inst.uids) do
        if row.role == "hostage" then api.clearPose(api.shell(row.uid)) end
    end
    S.metrics.released = S.metrics.released + 1
end

function D.routine(def, inst, now)
    if not D.on("factionscript_routine") then return 0 end
    local api = D.api()
    inst.beat = (tonumber(inst.beat) or 0) + 1
    local done = 0
    local count = #inst.uids
    if count == 0 then return 0 end
    for step = 1, math.min(count, Data.n.beatsPerTick) do
        local row = inst.uids[(inst.beat + step) % count + 1]
        local record, shell = api.record(row.uid), api.shell(row.uid)
        local memory = record ~= nil and type(record.memory) == "table" and record.memory or {}
        local held = tonumber(memory.talkHoldUntilMs)
        if shell ~= nil and not api.deadOrGone(shell) and not (held ~= nil and held > now) then
            if row.role == "hostage" then
                if inst.flags.released ~= true then api.holdPose(shell, "surrender") end
            elseif inst.flags.hostile ~= true then
                local beat = S.beatFor(def, inst, step)
                local pose = Data.routineBeats[beat].pose
                if pose ~= nil and api.holdPose(shell, pose) then done = done + 1 end
            end
        end
    end
    S.metrics.beats = S.metrics.beats + done
    return done
end

function D.releasePoses(inst, now)
    if inst.poseUntilMs == nil or now < inst.poseUntilMs then return end
    inst.poseUntilMs = nil
    local api = D.api()
    for _, uid in ipairs(D.crewOf(inst)) do api.clearPose(api.shell(uid)) end
end

function D.finish(inst, why)
    local api = D.api()
    local state = D.load()
    inst.phase = "ended"
    inst.flags.ended = true
    D.syncFlags(inst)
    local ring = D.runtime[inst.id]
    local dropped = 0
    if ring ~= nil then
        local anyone = api.players()
        for _, zombie in ipairs(ring.ring) do
            if api.zombieAlive(zombie) then
                local near = false
                for _, player in ipairs(anyone) do
                    local at = api.position(player)
                    if at ~= nil then
                        local dx, dy = at.x - inst.x, at.y - inst.y
                        if math.sqrt(dx * dx + dy * dy) <= Data.n.ringKeepNear then near = true end
                    end
                end
                if not near and api.dropZombie(zombie) then dropped = dropped + 1 end
            end
        end
        D.runtime[inst.id] = nil
    end
    S.metrics.ringDropped = S.metrics.ringDropped + dropped
    if why == "expire" then S.metrics.expired = S.metrics.expired + 1 end
    state.active[inst.id] = nil
    D.save()
    api.log("ended " .. inst.id .. " (" .. tostring(why) .. ") ringDropped=" .. tostring(dropped))
    return dropped
end

function D.step(inst, now, hours)
    local def = S.byId[inst.sit]
    if def == nil then return D.finish(inst, "unknown") end
    local distance, player = D.nearest(inst)
    D.ringFeed(def, inst, distance)
    D.releasePoses(inst, now)
    local facts = { distance = distance, nowMs = now, hours = hours, ringAlive = D.ringAlive(inst) }
    local events = S.step(def, inst, facts)
    for _, event in ipairs(events) do
        if event == "react" then D.react(def, inst, player, now)
        elseif event == "broken" then
            S.metrics.broken = S.metrics.broken + 1
            D.syncFlags(inst)
            D.save()
        elseif event == "routine" then D.routine(def, inst, now)
        elseif event == "expire" then D.finish(inst, "expire") end
    end
end

function D.placeStep(now)
    local job = D.job
    if job == nil then return false end
    local api = D.api()
    if now - job.startMs > Data.n.placeMaxAgeMs then
        D.job = nil
        S.refuse("place_timeout")
        return false
    end
    if api.placeStep(job.place, Data.n.placeBudgetMs) ~= true then return true end
    D.job = nil
    local point = job.place.point
    if point == nil then
        S.refuse("no_placement")
        return false
    end
    local player = api.playerFor()
    if player == nil then
        S.refuse("no_player")
        return false
    end
    D.spawnAt(job.def, player, point, {})
    return false
end

function D.natural(now)
    if not D.on("factionscript_natural") or D.job ~= nil then return false end
    local api = D.api()
    local state = D.load()
    local hours = tonumber(api.hours())
    if hours == nil or hours < state.nextRollH or not api.directorOn() then return false end
    local player = api.playerFor()
    if player == nil then return false end
    state.nextRollH = hours + Data.n.naturalGapHours
    S.metrics.rolls = S.metrics.rolls + 1
    if api.random() >= Data.n.naturalChance then
        S.refuse("chance")
        D.save()
        return false
    end
    local def, why = S.pick(D.facts(hours), state, api.random())
    D.save()
    if def == nil then
        S.refuse(why or "none")
        return false
    end
    local base = api.baseDefinition(def)
    if base == nil then
        S.refuse("no_base")
        return false
    end
    local place = api.placeBegin(base, player)
    if place == nil then
        S.refuse("no_place_job")
        return false
    end
    D.job = { def = def, place = place, startMs = now }
    return true
end

function D.tick(now)
    if not D.on("factionscript_situations") then return 0 end
    now = tonumber(now) or D.api().nowMs()
    if now - D.lastTickMs < Data.n.tickMs then return 0 end
    D.lastTickMs = now
    D.metrics.ticks = D.metrics.ticks + 1
    local state = D.load()
    local hours = tonumber(D.api().hours()) or 0
    D.placeStep(now)
    local ids = {}
    for id in pairs(state.active) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local inst = state.active[id]
        if inst ~= nil then D.step(inst, now, hours) end
    end
    D.natural(now)
    return #ids
end

function D.recover()
    local state = D.load()
    local fixed = 0
    for _, inst in pairs(state.active) do
        inst.ringTotal, inst.nextBeatMs, inst.farTicks = 0, 0, 0
        fixed = fixed + 1
    end
    return fixed
end

function D.clearAll(why)
    local state = D.load()
    local ids = {}
    for id in pairs(state.active) do ids[#ids + 1] = id end
    table.sort(ids)
    local dropped = 0
    for _, id in ipairs(ids) do dropped = dropped + D.finish(state.active[id], why or "clear") end
    return #ids, dropped
end

function D.talk(def, row, record, shell, player, ctx, now)
    local api = D.api()
    local state = D.load()
    local block = S.flagsOf(record)
    if block == nil then return nil end
    local inst = state.active[block.inst]
    local flags = inst ~= nil and inst.flags or block.flags or {}
    local plan = S.plan(def, row, flags, {
        hours = api.hours(),
        have = function(fullType) return api.have(player, fullType) end,
    })
    S.metrics.asked = S.metrics.asked + 1
    if plan.ok and plan.take ~= nil and not api.take(player, plan.take[1], plan.take[2]) then
        plan = S.plan(def, row, flags, { have = function() return 0 end })
    end
    local speech = type(ctx) == "table" and type(ctx.speech) == "table" and ctx.speech or { stance = "neutral" }
    local text = api.say(record, shell, player, S.lineRecords(def, plan.key), speech)
    if plan.ok then
        S.metrics.outcomes[plan.effect] = (S.metrics.outcomes[plan.effect] or 0) + 1
        if plan.items ~= nil then api.give(player, plan.items) end
        if plan.deed ~= nil then api.deed(player, def.factionId, plan.deed, block.inst .. ":" .. row.key) end
        if plan.rep ~= nil and plan.rep ~= 0 then api.opinion(record, player, plan.rep, "A crew in trouble remembers what you did") end
        if plan.mission ~= nil then
            S.metrics.missionHooks = S.metrics.missionHooks + 1
            api.missionHook(player, plan.mission, inst)
        end
        local changed = false
        for key, value in pairs(plan.set) do
            flags[key] = value
            changed = true
        end
        if inst ~= nil then
            if plan.hostile then D.turnHostile(inst) end
            if plan.release then D.release(inst) end
            if plan.set.paid then S.metrics.paid = S.metrics.paid + 1 end
            if plan.set.ignored then S.metrics.ignored = S.metrics.ignored + 1 end
            if plan.set.passed then S.metrics.passed = S.metrics.passed + 1 end
            if changed then D.syncFlags(inst) D.save() end
        else
            local hostile = plan.hostile == true
            api.write(record.uid, function(memory)
                if type(memory.situation) == "table" then memory.situation.flags = flags end
                if hostile then memory.hostileOverride = true end
            end)
        end
    end
    if text == nil then return nil end
    return text, "answered"
end

function D.spawnNow(def, player, opts)
    local api = D.api()
    local at = api.position(player)
    if at == nil then return false, "no_position" end
    local reach = Data.n.adminSpawnReach
    local best
    for turn = 0, 7 do
        local angle = turn * (math.pi / 4)
        local x, y = math.floor(at.x + math.cos(angle) * reach), math.floor(at.y + math.sin(angle) * reach)
        if api.free(x, y, math.floor(at.z or 0)) then
            best = { x = x, y = y, z = math.floor(at.z or 0) }
            break
        end
    end
    if best == nil then return false, "no_free_square" end
    return D.spawnAt(def, player, best, { admin = true })
end

function D.admin(player, action)
    if not D.on("factionscript_admin") then return { ok = false, text = "Situation admin rows are off" } end
    if not D.on("factionscript_situations") then return { ok = false, text = "Situations are off" } end
    local api = D.api()
    if action == "situation_qa" then return { ok = true, text = D.qaLine() } end
    if action == "situation_clear" then
        local count, dropped = D.clearAll("admin")
        return { ok = true, text = "Situations cleared: " .. tostring(count) .. " active, " .. tostring(dropped) .. " ring zombies removed" }
    end
    if action == "situation_reset" then
        D.state = S.normalize({})
        D.save()
        return { ok = true, text = "Situation save state reset: cooldowns and once-per-save marks forgotten" }
    end
    local id = type(action) == "string" and string.match(action, "^situation_spawn_(.+)$") or nil
    local def = id ~= nil and S.byId[id] or nil
    if def == nil then return { ok = false, text = "Unknown situation action " .. tostring(action) } end
    local ok, why = D.spawnNow(def, player, nil)
    if not ok then return { ok = false, text = "Situation " .. def.label .. " refused: " .. tostring(why) } end
    return { ok = true, text = "Situation started: " .. def.label .. ". The crew and the ring settle in over the next seconds" }
end

function D.qaLine()
    local state = D.load()
    local count = S.activeCount(state)
    return S.qaLine("active=" .. tostring(count) .. " ringAlive=" .. tostring(D.ringTotalAlive()) .. " job=" .. tostring(D.job ~= nil)
        .. " ticks=" .. tostring(D.metrics.ticks) .. " faults=" .. tostring(D.metrics.faults))
end

return D
