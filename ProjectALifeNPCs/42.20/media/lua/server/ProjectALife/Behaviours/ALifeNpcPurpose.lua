require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeNpcLifeData"

ProjectALife = ProjectALife or {}

if ProjectALife.NpcPurpose ~= nil then return ProjectALife.NpcPurpose end

local Purpose = {
    rows = {
        purpose = "npclife_purpose", idle = "npclife_idle", search = "npclife_search",
        trips = "npclife_trips", profiles = "npclife_profiles", diag = "npclife_diag", recover = "npclife_recover",
    },
    actors = {},
    shared = {},
    profiles = {},
    poiCache = {},
    journal = {},
    adapters = {},
    kinds = {},
    sweepAtMs = 0,
    logAtMs = 0,
    metrics = {
        calls = 0, gated = 0, started = {}, finished = {}, abandoned = {}, dwells = {}, recovered = {},
        idleMs = 0, moveMs = 0, searchMs = 0, buildings = 0, rooms = 0, stages = 0, errors = 0,
        trips = 0, arrived = 0, bodies = 0, idlePct = 0, visitCut = 0,
    },
}
ProjectALife.NpcPurpose = Purpose

function Purpose.on(name)
    return ProjectALife.Experiments.enabled(Purpose.rows[name] or name) == true
end

function Purpose.data()
    return ProjectALife.NpcLifeData
end

function Purpose.hash(text)
    text = tostring(text)
    local value = 5381
    for index = 1, #text do
        value = (value * 33 + string.byte(text, index)) % 2147483647
    end
    value = (value * 48271) % 2147483647
    value = (value * 48271) % 2147483647
    return value
end

function Purpose.unit(text)
    return (Purpose.hash(text) % 100003) / 100003
end

function Purpose.roll(shared, salt)
    shared.serial = (shared.serial or 0) + 1
    return Purpose.unit(tostring(shared.key) .. ":" .. tostring(salt) .. ":" .. tostring(shared.serial))
end

function Purpose.skewed(shared, median, p90, low, high)
    local u = math.max(0.001, math.min(0.999, Purpose.roll(shared, "skew")))
    local sigma = 0
    if p90 > median then sigma = math.log(p90 / median) / 1.2816 end
    local z = math.log(u / (1 - u)) / 1.702
    return math.max(low, math.min(high, median * math.exp(sigma * z)))
end

function Purpose.indoorRaw(shell)
    local square = shell:getCurrentSquare()
    return square ~= nil and square:getBuilding() ~= nil
end

function Purpose.indoors(shell)
    if type(Purpose.adapters.indoors) == "function" then return Purpose.adapters.indoors(shell) == true end
    local ok, inside = pcall(Purpose.indoorRaw, shell)
    return ok and inside == true
end

function Purpose.between(shared, range, salt)
    local low, high = tonumber(range[1]) or 0, tonumber(range[2]) or 0
    if high <= low then return low end
    return low + (high - low) * Purpose.roll(shared, salt)
end

function Purpose.bump(bucket, name)
    bucket[name] = (bucket[name] or 0) + 1
end

function Purpose.rawPos(shell)
    return shell:getX(), shell:getY(), shell:getZ()
end

function Purpose.pos(shell)
    if type(Purpose.adapters.position) == "function" then return Purpose.adapters.position(shell) end
    if shell == nil then return nil end
    local ok, x, y, z = pcall(Purpose.rawPos, shell)
    if not ok or type(x) ~= "number" then return nil end
    return { x = x, y = y, z = z }
end

function Purpose.flat(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

function Purpose.profileOf(key, mode)
    local data = Purpose.data()
    local cacheKey = tostring(key) .. "|" .. tostring(mode)
    local cached = Purpose.profiles[cacheKey]
    if cached ~= nil and cached.flat == (not Purpose.on("profiles")) then return cached end
    local flat = not Purpose.on("profiles")
    local id = data.flatArchetype
    if not flat then
        local total = 0
        for index = 1, #data.archetypeOrder do total = total + (data.archetypeDraw[data.archetypeOrder[index]] or 0) end
        local pick = Purpose.unit(tostring(key) .. ":archetype") * total
        for index = 1, #data.archetypeOrder do
            local name = data.archetypeOrder[index]
            pick = pick - (data.archetypeDraw[name] or 0)
            if pick < 0 then id = name break end
        end
    end
    local card = data.archetypes[id]
    local share = card.idleShare
    if not flat then
        share = share + (Purpose.unit(tostring(key) .. ":idle") - 0.5) * 2 * data.spread.idleShare
    end
    share = share * (tonumber(data.idleScale) or 1)
    share = math.max(data.spread.minShare, math.min(data.spread.maxShare, share))
    local modeRow = data.modes[mode] or data.modes.roam
    local profile = {
        key = key, archetype = id, flat = flat, idleShare = share, card = card,
        buildings = card.buildings, stageScale = card.stageScale,
        weights = {
            travel = card.travel * modeRow.travel, scavenge = card.scavenge * modeRow.scavenge,
            rest = card.rest * modeRow.rest, guard = modeRow.guard, patrol = modeRow.patrol,
        },
    }
    local count = 0
    for _ in pairs(Purpose.profiles) do count = count + 1 end
    if count > data.timing.recordCap * 4 then Purpose.profiles = {} end
    Purpose.profiles[cacheKey] = profile
    return profile
end

function Purpose.memoryOf(actor)
    if type(actor.memory) ~= "table" then actor.memory = {} end
    return actor.memory
end

function Purpose.free(actor, context)
    if type(actor) ~= "table" or type(actor.uid) ~= "string" then return false end
    if type(context) ~= "table" or context.threat ~= nil then return false end
    local memory = Purpose.memoryOf(actor)
    if memory.companion == true or memory.dress ~= nil or memory.taskActivity ~= nil then return false end
    if memory.stance ~= nil and memory.stance ~= "" and memory.stance ~= "route" then return false end
    local companions = ProjectALife.Companions
    if companions ~= nil and type(companions.owns) == "function" and companions.owns(actor) then return false end
    return true
end

function Purpose.actorOf(actor, now)
    local rec = Purpose.actors[actor.uid]
    if rec == nil then
        rec = { uid = actor.uid, lastAt = now, bucket = "move", moveMs = 0, idleMs = 0, searchMs = 0, sinceDwellMs = 0,
            walkTargetMs = 0, dwellSerial = 0, posed = false, seenAt = now }
        Purpose.actors[actor.uid] = rec
    end
    rec.seenAt = now
    return rec
end

function Purpose.sharedOf(actor, now)
    local memory = Purpose.memoryOf(actor)
    local key = type(memory.groupId) == "string" and memory.groupId or actor.uid
    local shared = Purpose.shared[key]
    if shared == nil then
        shared = { key = key, dwellUntilMs = 0, dwellSerial = 0, serial = 0, visited = {}, nextPickMs = 0, done = 0 }
        Purpose.shared[key] = shared
    end
    shared.seenAt = now
    return shared
end

function Purpose.account(rec, now)
    local timing = Purpose.data().timing
    local dt = now - rec.lastAt
    rec.lastAt = now
    if dt <= 0 or dt > timing.gapResetMs then return end
    local bucket = rec.bucket
    local metrics = Purpose.metrics
    if bucket == "idle" then
        rec.idleMs = rec.idleMs + dt
        metrics.idleMs = metrics.idleMs + dt
    elseif bucket == "search" then
        rec.searchMs = rec.searchMs + dt
        metrics.searchMs = metrics.searchMs + dt
    else
        rec.moveMs = rec.moveMs + dt
        rec.sinceDwellMs = rec.sinceDwellMs + dt
        metrics.moveMs = metrics.moveMs + dt
    end
    if rec.idleMs + rec.moveMs > timing.windowMs then
        rec.idleMs, rec.moveMs = rec.idleMs * 0.5, rec.moveMs * 0.5
    end
end

function Purpose.share(rec)
    local total = rec.idleMs + rec.moveMs
    if total <= 0 then return 0 end
    return rec.idleMs / total
end

function Purpose.journalAdd(now, text)
    local journal = Purpose.journal
    journal[#journal + 1] = tostring(math.floor((tonumber(now) or 0) / 1000)) .. "s " .. text
    while #journal > 40 do table.remove(journal, 1) end
end

function Purpose.log(now, event, actor, purpose, reason)
    local text = event .. " " .. tostring(actor and actor.uid or "?") .. " " .. tostring(purpose and purpose.kind or "?")
        .. (reason ~= nil and (" " .. tostring(reason)) or "")
    Purpose.journalAdd(now, text)
    if not Purpose.on("diag") then return end
    if now - Purpose.logAtMs < 400 then return end
    Purpose.logAtMs = now
    print("[ALifeNpcLife] " .. text)
end

function Purpose.pose(shell, id)
    if type(Purpose.adapters.pose) == "function" then return Purpose.adapters.pose(shell, id) end
    local animations = ProjectALife.Animations
    if animations == nil or shell == nil then return false end
    if id == nil then
        if type(animations.clear) == "function" then pcall(animations.clear, shell) end
        return true
    end
    if type(animations.apply) ~= "function" then return false end
    local ok, applied = pcall(animations.apply, shell, id)
    return ok and applied == true
end

function Purpose.unpose(shell, rec)
    if rec.posed then
        rec.posed = false
        Purpose.pose(shell, nil)
    end
end

function Purpose.face(shell, x, y, now)
    if type(Purpose.adapters.face) == "function" then return Purpose.adapters.face(shell, x, y, now) end
    local fence = ProjectALife.AIFence
    if fence == nil or type(fence.faceAimPoint) ~= "function" then return false end
    return pcall(fence.faceAimPoint, shell, x, y, now) == true
end

function Purpose.neighbourOf(actor, shell, rec, now)
    local timing = Purpose.data().timing
    if rec.neighbourAt ~= nil and now - rec.neighbourAt < timing.neighbourScanMs then return rec.neighbour end
    rec.neighbourAt = now
    rec.neighbour = nil
    if type(Purpose.adapters.neighbour) == "function" then
        rec.neighbour = Purpose.adapters.neighbour(actor, shell)
        return rec.neighbour
    end
    local here = Purpose.pos(shell)
    local watchdog = ProjectALife.Watchdog
    if here == nil or watchdog == nil or type(watchdog.bindings) ~= "table" then return nil end
    local best, bestDistance = nil, timing.neighbourTiles
    for uid, binding in pairs(watchdog.bindings) do
        if uid ~= actor.uid and type(binding) == "table" and binding.shell ~= nil then
            local other = Purpose.pos(binding.shell)
            if other ~= nil and math.abs(other.z - here.z) < 0.6 then
                local gap = Purpose.flat(here, other)
                if gap < bestDistance and gap > 1.2 then best, bestDistance = other, gap end
            end
        end
    end
    rec.neighbour = best
    return best
end

function Purpose.pickIdleKind(actor, shell, rec, shared, restOnly, guard, now, forced)
    local data = Purpose.data()
    local neighbour = nil
    if forced ~= nil and data.idleKinds[forced] ~= nil then return forced, nil end
    local total, entries = 0, {}
    for name, def in pairs(data.idleKinds) do
        local weight = guard ~= nil and (guard[name] or 0) or def.weight
        if def.restOnly == true and not restOnly then weight = 0 end
        if def.needs == "neighbour" and weight > 0 then
            neighbour = neighbour or Purpose.neighbourOf(actor, shell, rec, now)
            if neighbour == nil then weight = 0 end
        end
        if name == shared.lastIdleKind then weight = weight * 0.4 end
        if weight > 0 then
            entries[#entries + 1] = { name = name, weight = weight }
            total = total + weight
        end
    end
    table.sort(entries, function(a, b) return a.name < b.name end)
    if total <= 0 then return "stand", nil end
    local pick = Purpose.roll(shared, "idle") * total
    for index = 1, #entries do
        pick = pick - entries[index].weight
        if pick < 0 then return entries[index].name, neighbour end
    end
    return entries[#entries].name, neighbour
end

function Purpose.beginDwell(actor, shell, context, shared, rec, profile, now, options)
    options = options or {}
    local data = Purpose.data()
    local kind, neighbour = Purpose.pickIdleKind(actor, shell, rec, shared, options.restOnly == true, options.guard, now,
        options.kind)
    local def = data.idleKinds[kind]
    local ms = options.ms
    if ms == nil then
        if def.skew then
            local stops = data.stops
            local row = Purpose.indoors(shell) and stops.inside or stops.outside
            ms = Purpose.skewed(shared, row.median, row.p90, stops.minMs, stops.maxMs)
        else
            ms = Purpose.between(shared, def.ms, "ms")
        end
    end
    Purpose.unpose(shell, rec)
    local here = Purpose.pos(shell)
    if def.pose ~= nil then
        rec.posed = Purpose.pose(shell, def.pose) or rec.posed
    elseif kind == "talk" and neighbour ~= nil then
        Purpose.face(shell, neighbour.x, neighbour.y, now)
        local gestures = def.gestures
        local gesture = gestures[1 + math.floor(Purpose.roll(shared, "gesture") * #gestures) % #gestures]
        rec.posed = Purpose.pose(shell, gesture) or rec.posed
    elseif kind == "look" and here ~= nil then
        local angle = Purpose.roll(shared, "look") * math.pi * 2
        Purpose.face(shell, here.x + math.cos(angle) * 8, here.y + math.sin(angle) * 8, now)
    end
    Purpose.dwellCounter = (Purpose.dwellCounter or 0) + 1
    rec.dwellSerial = Purpose.dwellCounter
    shared.dwellSerial = rec.dwellSerial
    shared.dwellUntilMs = now + ms
    shared.lastIdleKind = kind
    shared.dwellKind = kind
    rec.dwellKind = kind
    rec.sinceDwellMs = 0
    rec.walkTargetMs = data.timing.minWalkMs + data.timing.walkSpreadMs * Purpose.roll(shared, "walk")
    rec.bucket = "idle"
    Purpose.bump(Purpose.metrics.dwells, kind)
    local intent = "npclife_" .. kind
    if type(context.setActivity) == "function" then context.setActivity(actor, "idle", intent) end
    return { kind = "idle", intent = intent, cooldownUntilMs = now + ms }
end

function Purpose.joinDwell(actor, shell, context, shared, rec, profile, now, options)
    options = options or {}
    local remaining = shared.dwellUntilMs - now
    if remaining < 800 then return nil end
    if rec.dwellSerial == shared.dwellSerial then
        rec.bucket = "idle"
        return { kind = "idle", intent = "npclife_" .. tostring(rec.dwellKind or "stand"), cooldownUntilMs = shared.dwellUntilMs }
    end
    options.ms = remaining
    rec.dwellSerial = shared.dwellSerial - 1
    local state = Purpose.beginDwell(actor, shell, context, shared, rec, profile, now, options)
    shared.dwellUntilMs = now + remaining
    shared.dwellSerial = rec.dwellSerial
    return state
end

function Purpose.dwellDue(rec, profile, shared)
    if rec.sinceDwellMs < rec.walkTargetMs then return false end
    if Purpose.share(rec) >= profile.idleShare then return false end
    return true
end

function Purpose.startMove(actor, shell, context, target, intent, options)
    if type(context.startMovement) ~= "function" then return nil end
    return context.startMovement(actor, shell, target, intent, options)
end

function Purpose.finish(actor, shared, purpose, now, how)
    if purpose == nil then return end
    if how == "done" then
        Purpose.bump(Purpose.metrics.finished, purpose.kind)
        shared.done = shared.done + 1
    else
        Purpose.bump(Purpose.metrics.abandoned, purpose.kind .. ":" .. tostring(how))
        shared.failedAtMs = now
        shared.failedKind = purpose.kind
    end
    Purpose.log(now, how == "done" and "purpose_finished" or "purpose_abandoned", actor, purpose, how ~= "done" and how or nil)
    shared.lastKind = purpose.kind
    if purpose.kind == "rest" then shared.restEndedMs = now end
    if type(purpose.reason) == "string" and string.sub(purpose.reason, 1, 7) == "recover" then shared.recoverEndedMs = now end
    if purpose.kind == "scavenge" and how == "done" then shared.searchEndedMs = now end
    shared.purpose = nil
    if purpose.resume ~= nil then
        shared.purpose = purpose.resume
        shared.why = purpose.resume.why
        shared.lastKind = purpose.resume.kind
    end
end

function Purpose.begin(actor, shared, purpose, now)
    purpose.startedMs = now
    shared.purpose = purpose
    shared.why = purpose.why
    Purpose.bump(Purpose.metrics.started, purpose.kind)
    Purpose.log(now, "purpose_started", actor, purpose, purpose.reason)
    return purpose
end

function Purpose.sweep(now)
    local timing = Purpose.data().timing
    if now < Purpose.sweepAtMs then return end
    Purpose.sweepAtMs = now + timing.sweepMs
    local count = 0
    for uid, rec in pairs(Purpose.actors) do
        if now - rec.seenAt > timing.recordTtlMs then Purpose.actors[uid] = nil else count = count + 1 end
    end
    for key, shared in pairs(Purpose.shared) do
        if now - (shared.seenAt or 0) > timing.recordTtlMs then Purpose.shared[key] = nil end
    end
    local metrics = Purpose.metrics
    local total = metrics.idleMs + metrics.moveMs + metrics.searchMs
    metrics.idlePct = total > 0 and math.floor(metrics.idleMs * 100 / total) or 0
    metrics.actors = count
end

function Purpose.pickKind(actor, shell, context, shared, profile, now)
    local weights = {}
    local total = 0
    for _, kind in ipairs({ "travel", "scavenge", "rest", "guard", "patrol" }) do
        local weight = profile.weights[kind] or 0
        if kind == "travel" and not Purpose.on("trips") then weight = 0 end
        if kind == "rest" and not Purpose.on("idle") then weight = 0 end
        if kind == "travel" and Purpose.data().prepare.enabled == true and profile.card.prepares == true
                and (shared.searchedMs or 0) >= Purpose.data().prepare.searchMs then
            weight = weight * Purpose.data().prepare.travelBoost
        end
        if kind == shared.lastKind then weight = weight * 0.3 end
        if kind == "scavenge" and shared.searchEndedMs ~= nil
                and now - shared.searchEndedMs < Purpose.data().purposes.scavenge.cooldownMs then weight = 0 end
        if kind == "rest" and shared.restEndedMs ~= nil
                and now - shared.restEndedMs < Purpose.data().purposes.rest.cooldownMs then weight = 0 end
        if kind == shared.failedKind and shared.failedAtMs ~= nil
                and now - shared.failedAtMs < Purpose.data().timing.failBackoffMs then weight = 0 end
        if weight > 0 and Purpose.kinds[kind] ~= nil then
            weights[#weights + 1] = { kind = kind, weight = weight }
            total = total + weight
        end
    end
    local order = {}
    local pick = Purpose.roll(shared, "kind") * total
    local rolled = false
    for index = 1, #weights do
        pick = pick - weights[index].weight
        if not rolled and pick < 0 then order[1] = weights[index].kind rolled = true end
    end
    for index = 1, #weights do
        if weights[index].kind ~= order[1] then order[#order + 1] = weights[index].kind end
    end
    local wanted = nil
    if type(shared.queue) == "table" and #shared.queue > 0 then wanted = table.remove(shared.queue, 1) end
    if wanted == "home" then
        wanted = "travel"
        shared.goHome = true
    end
    if wanted ~= nil and Purpose.kinds[wanted] ~= nil then
        for index = #order, 1, -1 do
            if order[index] == wanted then table.remove(order, index) end
        end
        table.insert(order, 1, wanted)
    end
    return order
end

function Purpose.vitals(actor, shell, now)
    if type(Purpose.adapters.vitals) == "function" then return Purpose.adapters.vitals(actor, shell, now) end
    local health, endurance = 1, 1
    local survival = ProjectALife.Survival
    if survival ~= nil and type(survival.healthRatio) == "function" then
        local ok, value = pcall(survival.healthRatio, actor, shell)
        if ok and tonumber(value) ~= nil then health = tonumber(value) end
    end
    local tired = ProjectALife.Endurance
    if tired ~= nil and type(tired.value) == "function" then
        local ok, value = pcall(tired.value, actor, shell, now)
        local maximum = type(tired.settings) == "table" and tonumber(tired.settings.maximum) or 100
        if ok and tonumber(value) ~= nil and maximum > 0 then endurance = tonumber(value) / maximum end
    end
    return health, endurance
end

function Purpose.recoverCheck(actor, shell, context, shared, rec, profile, mode, now)
    local R = Purpose.data().recover
    if now < (rec.nextVitalsMs or 0) then return nil end
    rec.nextVitalsMs = now + R.checkMs
    local current = shared.purpose
    if current ~= nil and current.kind == "rest" then return nil end
    if shared.recoverEndedMs ~= nil and now - shared.recoverEndedMs < R.cooldownMs then return nil end
    local health, endurance = Purpose.vitals(actor, shell, now)
    local why = nil
    if health < (profile.card.hurtBelow or R.hurtBelow) then why = "hurt"
    elseif endurance < R.tiredBelow then why = "tired" end
    if why == nil then return nil end
    local rest = Purpose.kinds.rest.start(actor, shell, context, shared, profile, mode, now)
    if rest == nil then return nil end
    rest.restMs = Purpose.between(shared, R.restMs, "recover")
    rest.untilMs = now + rest.restMs + Purpose.data().purposes.rest.walkMs
    rest.reason = "recover_" .. why
    rest.why = "rest:recover " .. why
    rest.resume = current
    Purpose.begin(actor, shared, rest, now)
    Purpose.bump(Purpose.metrics.recovered, why)
    return Purpose.kinds.rest.step(actor, shell, context, shared, rest, rec, profile, mode, now)
end

function Purpose.traitOf(key, name)
    local profile = Purpose.profiles[tostring(key) .. "|roam"] or Purpose.profileOf(key, "roam")
    return profile.card[name]
end

function Purpose.decide(actor, shell, context, now)
    local metrics = Purpose.metrics
    if not Purpose.on("purpose") then return nil end
    if not Purpose.free(actor, context) then
        metrics.gated = metrics.gated + 1
        return nil
    end
    now = tonumber(now) or tonumber(context.now) or 0
    local data = Purpose.data()
    local mode = context.mode
    if data.modes[mode] == nil then return nil end
    metrics.calls = metrics.calls + 1
    Purpose.sweep(now)
    local rec = Purpose.actorOf(actor, now)
    Purpose.account(rec, now)
    local shared = Purpose.sharedOf(actor, now)
    local profile = Purpose.profileOf(shared.key, mode)
    rec.profile = profile
    rec.key = shared.key
    if rec.searchMs > (shared.searchedMs or 0) then shared.searchedMs = rec.searchMs end
    if now >= shared.dwellUntilMs then Purpose.unpose(shell, rec) end
    if rec.walkTargetMs == 0 then
        rec.walkTargetMs = data.timing.minWalkMs + data.timing.walkSpreadMs * Purpose.roll(shared, "walk")
    end
    local purpose = shared.purpose
    if now < shared.dwellUntilMs then
        local joined = Purpose.joinDwell(actor, shell, context, shared, rec, profile, now,
            purpose ~= nil and purpose.kind == "guard" and { guard = data.idleGuard } or nil)
        if joined ~= nil then return joined end
    end
    if Purpose.on("recover") and now >= shared.dwellUntilMs then
        local resting = Purpose.recoverCheck(actor, shell, context, shared, rec, profile, mode, now)
        if resting ~= nil then
            rec.bucket = resting.kind == "idle" and "idle" or "move"
            return resting
        end
    end
    for _ = 1, 3 do
        purpose = shared.purpose
        if purpose ~= nil then
            local handler = Purpose.kinds[purpose.kind]
            if handler == nil or (purpose.untilMs ~= nil and now >= purpose.untilMs and purpose.kind ~= "scavenge") then
                local how = "done"
                if handler == nil then how = "no_handler"
                elseif purpose.kind ~= "guard" and purpose.kind ~= "patrol" then how = "timeout" end
                Purpose.finish(actor, shared, purpose, now, how)
                purpose = shared.purpose
            end
        end
        if purpose == nil then
            if now < shared.nextPickMs then break end
            local order = Purpose.pickKind(actor, shell, context, shared, profile, now)
            for index = 1, #order do
                local started = Purpose.kinds[order[index]].start(actor, shell, context, shared, profile, mode, now)
                if started ~= nil then
                    purpose = Purpose.begin(actor, shared, started, now)
                    break
                end
            end
            if purpose == nil then
                shared.nextPickMs = now + data.timing.pickRetryMs
                shared.why = "none"
                break
            end
        end
        if (purpose.kind == "travel" or purpose.kind == "patrol") and Purpose.on("idle")
                and Purpose.dwellDue(rec, profile, shared) then
            return Purpose.beginDwell(actor, shell, context, shared, rec, profile, now, nil)
        end
        local state, outcome = Purpose.kinds[purpose.kind].step(actor, shell, context, shared, purpose, rec, profile, mode, now)
        if outcome ~= nil then Purpose.finish(actor, shared, purpose, now, outcome) end
        if state ~= nil then
            rec.bucket = purpose.kind == "scavenge" and "search" or (state.kind == "idle" and "idle" or "move")
            return state
        end
        if outcome == nil then break end
    end
    rec.bucket = "move"
    return nil
end

function Purpose.safeDecide(actor, shell, context, now)
    local ok, state = pcall(Purpose.decide, actor, shell, context, now)
    if not ok then
        Purpose.metrics.errors = Purpose.metrics.errors + 1
        Purpose.lastError = tostring(state)
        return nil
    end
    return state
end

function Purpose.whyOf(uid)
    local rec = Purpose.actors[uid]
    local shared = rec ~= nil and Purpose.shared[rec.key] or nil
    if shared == nil or shared.why == nil or shared.why == "none" then return nil end
    return shared.why
end

function Purpose.reset()
    Purpose.actors, Purpose.shared, Purpose.profiles, Purpose.journal, Purpose.poiCache = {}, {}, {}, {}, {}
    Purpose.sweepAtMs, Purpose.logAtMs, Purpose.lastError = 0, 0, nil
    local metrics = Purpose.metrics
    metrics.started, metrics.finished, metrics.abandoned, metrics.dwells, metrics.recovered = {}, {}, {}, {}, {}
    for _, name in ipairs({ "calls", "gated", "idleMs", "moveMs", "searchMs", "buildings", "rooms", "stages",
            "errors", "trips", "arrived", "bodies", "idlePct", "visitCut" }) do
        metrics[name] = 0
    end
end

function Purpose.sectionText(now)
    if not Purpose.on("diag") then return "" end
    local metrics = Purpose.metrics
    local lines = {}
    lines[#lines + 1] = "calls=" .. metrics.calls .. " gated=" .. metrics.gated .. " errors=" .. metrics.errors
        .. " idlePct=" .. metrics.idlePct .. " idleMs=" .. math.floor(metrics.idleMs) .. " moveMs=" .. math.floor(metrics.moveMs)
        .. " searchMs=" .. math.floor(metrics.searchMs)
    local parts = {}
    for _, bucket in ipairs({ "started", "finished", "abandoned", "dwells", "recovered" }) do
        local names = {}
        for name, count in pairs(metrics[bucket]) do names[#names + 1] = name .. ":" .. count end
        table.sort(names)
        parts[#parts + 1] = bucket .. "={" .. table.concat(names, ",") .. "}"
    end
    lines[#lines + 1] = table.concat(parts, " ")
    local keys = {}
    for key in pairs(Purpose.shared) do keys[#keys + 1] = key end
    table.sort(keys)
    local shown = 0
    for index = 1, #keys do
        local shared = Purpose.shared[keys[index]]
        if shown >= 24 then break end
        shown = shown + 1
        local profile = Purpose.profiles[tostring(shared.key) .. "|roam"] or Purpose.profiles[tostring(shared.key) .. "|patrol"]
            or Purpose.profiles[tostring(shared.key) .. "|scavenge"]
        lines[#lines + 1] = "key=" .. tostring(shared.key) .. " arch=" .. tostring(profile and profile.archetype or "?")
            .. " kind=" .. tostring(shared.purpose and shared.purpose.kind or "-")
            .. " why=" .. tostring(shared.why or "-") .. " dwell=" .. tostring(shared.dwellKind or "-")
            .. " done=" .. tostring(shared.done)
    end
    for index = math.max(1, #Purpose.journal - 11), #Purpose.journal do
        lines[#lines + 1] = "log " .. Purpose.journal[index]
    end
    return table.concat(lines, "\n")
end

function Purpose.qaLine()
    local metrics = Purpose.metrics
    return "NpcPurpose: calls=" .. metrics.calls .. " idlePct=" .. metrics.idlePct .. " errors=" .. metrics.errors
end

require "ProjectALife/Behaviours/ALifeNpcPurposeKinds"

return Purpose
