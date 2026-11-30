require "ProjectALife/Radio/ALifeRadioIndex"
require "ProjectALife/Radio/ALifeRadioRules"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFeatures"

ProjectALife = ProjectALife or {}

local Director = {
    adapters = nil,
    overrides = {},
    state = nil,
    live = {},
    seq = 0,
    recovered = false,
    nextStepMs = 0,
    nextSweepMs = 0,
    nextLeftoverMs = 0,
    metrics = { ticks = 0, rolls = 0, started = 0, heard = 0, answered = 0, resolved = 0, cleaned = 0, spawned = 0,
        timeouts = 0, silent = 0, leftoversLeft = 0, refused = 0, refusedBy = {}, resolvedBy = {}, cleanedBy = {}, last = "none" },
}
ProjectALife.RadioDirector = Director

function Director.freshMetrics()
    return { ticks = 0, rolls = 0, started = 0, heard = 0, answered = 0, resolved = 0, cleaned = 0, spawned = 0,
        timeouts = 0, silent = 0, leftoversLeft = 0, refused = 0, refusedBy = {}, resolvedBy = {}, cleanedBy = {}, last = "none" }
end

function Director.reset()
    Director.state, Director.live, Director.seq, Director.recovered = nil, {}, 0, false
    Director.nextStepMs, Director.nextSweepMs, Director.nextLeftoverMs = 0, 0, 0
    Director.adapters, Director.overrides = nil, {}
    Director.lastLogged, Director.report = nil, nil
    Director.metrics = Director.freshMetrics()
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
        local world = ProjectALife.RadioWorld
        if world ~= nil then
            for key, value in pairs(world.adapters()) do merged[key] = value end
        end
        for key, value in pairs(Director.overrides) do merged[key] = value end
        Director.adapters = merged
    end
    return Director.adapters
end

function Director.rules() return ProjectALife.RadioRules end

function Director.enabled(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil then return false end
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Radio")) then return false end
    return experiments.enabled(name or "radio_director")
end

function Director.refuse(reason)
    local m = Director.metrics
    m.refused = m.refused + 1
    m.last = tostring(reason)
    m.refusedBy[reason] = (m.refusedBy[reason] or 0) + 1
    return false, reason
end

function Director.out(text)
    local api = Director.api()
    if type(api.log) == "function" then api.log("[ALIFE-RADIO] " .. text) return end
    print("[ALIFE-RADIO] " .. text)
end


function Director.load()
    if Director.state ~= nil then return Director.state end
    local saved = Director.api().load()
    local state = type(saved) == "table" and saved or {}
    for _, key in ipairs({ "seen", "memory", "players", "live", "leftovers" }) do
        if type(state[key]) ~= "table" then state[key] = {} end
    end
    if type(state.recent) ~= "table" then state.recent = {} end
    Director.state = state
    return state
end

function Director.save()
    local api = Director.api()
    if type(api.save) ~= "function" then return false end
    return api.save(Director.load()) == true
end

function Director.playerRow(key)
    local state = Director.load()
    local row = state.players[key]
    if row == nil then
        row = {}
        state.players[key] = row
    end
    return row
end

function Director.liveCount()
    local count = 0
    for _ in pairs(Director.live) do count = count + 1 end
    return count
end

function Director.leftoverCount()
    local count = 0
    for _ in pairs(Director.load().leftovers) do count = count + 1 end
    return count
end

function Director.plain(handles)
    local rows = {}
    for _, handle in ipairs(handles or {}) do
        local copy = {}
        for key, value in pairs(handle) do
            if key ~= "object" then copy[key] = value end
        end
        rows[#rows + 1] = copy
    end
    return rows
end

function Director.mirror(inst)
    local state = Director.load()
    state.live[inst.id] = { id = inst.id, event = inst.def.id, key = inst.key, uids = inst.uids, props = Director.plain(inst.props),
        kit = inst.kitKey }
    Director.save()
end


function Director.setNext(key, hours, first)
    local api = Director.api()
    Director.playerRow(key).nextDue = Director.rules().nextDue(hours, api.random(), first == true)
end

function Director.retryLater(key, hours)
    Director.playerRow(key).nextDue = hours + Director.rules().defaults.retryHours
end

function Director.frequency()
    local api = Director.api()
    if type(api.frequency) == "function" then return api.frequency() end
    return Director.rules().defaults.fieldFrequency
end

function Director.hint(entry, reason, hours)
    local reach = ProjectALife.RadioReach
    local api = Director.api()
    if reach == nil or reach.hintable[reason] ~= true or not Director.enabled("radio2_hint") or type(api.card) ~= "function" then
        return false
    end
    local row = Director.playerRow(entry.key)
    if not reach.hintDue(row, hours) then return false end
    row.hintAt = hours
    Director.metrics.hints = (Director.metrics.hints or 0) + 1
    api.card(entry, { id = "hint", kind = "hint", reason = reason, freq = Director.frequency() })
    return true
end

function Director.noteRoll(entry, hours, ok, why)
    local row = Director.playerRow(entry.key)
    local text = tostring(why)
    if ok == true then text = "started " .. tostring(type(why) == "table" and why.def ~= nil and why.def.id or "?") end
    row.lastAt, row.lastWhy = hours, text
    if Director.lastLogged ~= text then
        Director.lastLogged = text
        Director.out("roll day " .. string.format("%.1f", hours / 24) .. ": " .. text)
    end
end

function Director.roll(entry, hours, now, forced)
    local ok, why = Director.rollInner(entry, hours, now, forced)
    Director.noteRoll(entry, hours, ok, why)
    return ok, why
end

function Director.hearing(inst, entry)
    if inst.adminForced == true then return true end
    if inst.cards == nil or not Director.enabled("radio2_tuned") then return true end
    local api = Director.api()
    local caps = Director.rules().best(api.deviceFacts(entry.player), Director.frequency())
    inst.retune = caps.retune == true
    return caps.receive == true
end

function Director.rollInner(entry, hours, now, forced)
    local api = Director.api()
    local rules = Director.rules()
    Director.metrics.rolls = Director.metrics.rolls + 1
    if Director.live[entry.key] ~= nil then return Director.refuse("event_active") end
    local ending = ProjectALife.EndingDirector
    if ending ~= nil and ending.quiet() then return Director.refuse("ending_quiet") end
    local push = type(forced) == "string" and Director.enabled("radio3_force")
    local why = type(api.safety) == "function" and api.safety(entry) or nil
    Director.report = { safety = why, bypassed = push and why ~= nil or false }
    if why ~= nil and not push then
        Director.retryLater(entry.key, hours)
        return Director.refuse(why)
    end
    local caps = rules.best(api.deviceFacts(entry.player), Director.frequency())
    local report = Director.report
    report.receive, report.reason, report.retune, report.where = caps.receive == true, caps.reason, caps.retune == true, caps.where
    if caps.receive ~= true and push then
        caps = { receive = true, transmit = false, reason = caps.reason, forced = true }
    elseif caps.receive ~= true then
        Director.retryLater(entry.key, hours)
        Director.hint(entry, caps.reason, hours)
        return Director.refuse(caps.reason)
    end
    local state = Director.load()
    local events = ProjectALife.RadioEvents
    local list = {}
    for _, id in ipairs(events.ids()) do
        local candidate = events.get(id)
        if Director.enabled(candidate.experiment or ("radio_event_" .. id)) then list[#list + 1] = candidate end
    end
    local def
    if type(forced) == "string" then
        def = events.get(forced)
        if def == nil then return Director.refuse("unknown_event") end
    else
        local reason
        local day = ProjectALife.Radio3.pickDay(math.floor(hours / 24), state.seen)
        def, reason = rules.pick(list, { day = day, seen = state.seen, recent = state.recent }, api.random())
        if def == nil then
            Director.retryLater(entry.key, hours)
            return Director.refuse(reason or "no_event")
        end
    end
    local place, placeWhy = api.place(entry, def)
    if place == nil then
        Director.retryLater(entry.key, hours)
        return Director.refuse(placeWhy or "no_place")
    end
    return Director.start(entry, def, caps, place, hours, now, forced ~= nil)
end

function Director.start(entry, def, caps, place, hours, now, admin)
    local api = Director.api()
    Director.seq = Director.seq + 1
    local inst = { id = "radio_" .. tostring(Director.seq) .. "_" .. def.id, def = def, key = entry.key, player = entry.player,
        phase = "call", startedHours = hours, startedMs = now, place = place, uids = {}, props = {}, used = {}, flags = {},
        timeline = {}, transmit = caps.transmit == true and Director.enabled("radio_replies"), device = caps.device, asks = 0,
        admin = admin == true, adminForced = caps.forced == true, retune = caps.retune == true }
    inst.lie = def.liar ~= nil and def.liar > 0 and api.random() < def.liar
    inst.vars = Director.rules().vars(place, { x = entry.x, y = entry.y }, def)
    Director.live[entry.key] = inst
    Director.metrics.started = Director.metrics.started + 1
    Director.setNext(entry.key, hours, false)
    Director.mirror(inst)
    Director.out("start " .. inst.id .. " transmit=" .. tostring(inst.transmit) .. " lie=" .. tostring(inst.lie)
        .. " at " .. tostring(math.floor(place.x)) .. "," .. tostring(math.floor(place.y)))
    Director.enterNode(inst, "call", now)
    return true, inst
end


function Director.schedule(inst, at, kind, data)
    local list = inst.timeline
    list[#list + 1] = { at = at, kind = kind, data = data }
end

function Director.person(inst, who)
    return ProjectALife.RadioEvents.castOf(inst.def, who)
end

function Director.render(inst, line)
    local member = Director.person(inst, line.who)
    local vars = inst.vars
    return { who = line.who, name = member ~= nil and Director.rules().text(member.name) or "",
        text = Director.rules().text(line.text, vars) }
end

function Director.callLines(inst, node)
    local def, state = inst.def, Director.load()
    local out = {}
    for _, row in ipairs(def.callbacks or {}) do
        local from = state.memory[row.from]
        if from == row.outcome then
            for _, line in ipairs(row.lines) do out[#out + 1] = line end
            break
        end
    end
    if #out == 0 and state.memory[def.id] ~= nil then
        for _, line in ipairs(def.memory or {}) do out[#out + 1] = line end
    end
    for _, line in ipairs(node.lines or {}) do out[#out + 1] = line end
    for _, line in ipairs(inst.lie and node.lie or node.truth or {}) do out[#out + 1] = line end
    return out
end

function Director.nodeLines(inst, node, nodeId)
    if nodeId == "call" then return Director.callLines(inst, node) end
    local out = {}
    for _, line in ipairs(node.lines or {}) do out[#out + 1] = line end
    for _, line in ipairs(inst.lie and node.lie or node.truth or {}) do out[#out + 1] = line end
    return out
end

function Director.lineGap(text)
    return math.max(2200, #tostring(text) * 55)
end

function Director.enterNode(inst, nodeId, now)
    local node = inst.def.nodes[nodeId]
    inst.node = nodeId
    inst.used = {}
    local plus = ProjectALife.RadioPlus
    if plus ~= nil then plus.enter(inst, nodeId, node) end
    local lines = Director.nodeLines(inst, node, nodeId)
    local at = now
    if nodeId == "call" then
        Director.air(inst, lines)
        at = now + Director.rules().askMs(lines)
    else
        for _, line in ipairs(lines) do
            Director.schedule(inst, at, "say", line)
            at = at + Director.lineGap(line.text)
        end
    end
    if #Director.rules().options(inst.def, node, inst.lie, inst.used) > 0 then
        if nodeId == "call" and not inst.transmit then Director.schedule(inst, at, "silent", nodeId)
        else Director.schedule(inst, at, "ask", nodeId) end
    end
end

function Director.entryOf(inst)
    local api = Director.api()
    for _, entry in ipairs(api.players()) do
        if entry.key == inst.key then return entry end
    end
    return nil
end

function Director.air(inst, lines)
    local api = Director.api()
    local rendered = {}
    for index, line in ipairs(lines) do rendered[index] = Director.render(inst, line) end
    if #rendered == 0 then return false end
    local entry = Director.entryOf(inst)
    local aired = type(api.air) == "function" and api.air(inst, rendered) == true
    inst.aired = (inst.aired or 0) + (aired and 1 or 0)
    if entry ~= nil and type(api.card) == "function" and not Director.hearing(inst, entry) then
        Director.metrics.heldBack = (Director.metrics.heldBack or 0) + 1
    elseif entry ~= nil and type(api.card) == "function" then
        inst.cards = (inst.cards or 0) + 1
        api.card(entry, { id = inst.id, kind = "call", title = Director.rules().text(inst.def.title), name = rendered[1].name,
            text = rendered[1].text, freq = Director.frequency(), aired = aired, transmit = inst.transmit, retune = inst.retune == true })
    end
    return aired
end

function Director.say(inst, line, radio, now)
    local api = Director.api()
    if line == nil then return end
    if radio then
        Director.air(inst, { line })
        return
    end
    local rendered = Director.render(inst, line)
    local entry = Director.entryOf(inst)
    if entry ~= nil and type(api.speak) == "function" then api.speak(entry, inst, line.who, rendered.text, rendered.name) end
end


function Director.offer(inst, nodeId, now)
    local api = Director.api()
    local node = inst.def.nodes[nodeId]
    local rows = Director.rules().options(inst.def, node, inst.lie, inst.used)
    if #rows == 0 then return Director.go(inst, node.onTimeout, now) end
    local entry = Director.entryOf(inst)
    if entry == nil then return Director.cleanup(inst, "player_gone") end
    inst.asks = inst.asks + 1
    local ask = node.ask or {}
    local seconds = tonumber(ask.seconds) or 45
    local options, byId = {}, {}
    for index, option in ipairs(rows) do
        options[index] = { id = option.id, label = Director.rules().text(option.text, inst.vars), tone = option.tone or "normal" }
        byId[option.id] = option
    end
    local member = Director.person(inst, ask.who)
    inst.ask = { id = "RADIO#" .. inst.id .. "#" .. tostring(inst.asks), node = nodeId, byId = byId, expiresMs = now + seconds * 1000 }
    local sent = api.ask(entry, inst, { id = inst.ask.id, uid = inst.id, name = member ~= nil and Director.rules().text(member.name) or nil,
        kind = "callout", text = Director.rules().text(ask.text or "", inst.vars), options = options, seconds = seconds })
    if sent ~= true then
        inst.ask = nil
        return Director.go(inst, node.onTimeout, now)
    end
end

function Director.liveFor(player)
    local api = Director.api()
    local key = type(api.keyOf) == "function" and api.keyOf(player) or nil
    if key == nil then return nil end
    return Director.live[key]
end

function Director.owns(id)
    return type(id) == "string" and string.sub(id, 1, 6) == "RADIO#"
end

function Director.answer(player, args)
    local api = Director.api()
    local inst = Director.liveFor(player)
    if inst == nil or inst.ask == nil then return Director.refuse("no_ask") end
    if type(args) ~= "table" or args.id ~= inst.ask.id then return Director.refuse("stale_ask") end
    local option = inst.ask.byId[args.option]
    if option == nil then return Director.refuse("bad_option") end
    local now = api.nowMs()
    if now > inst.ask.expiresMs + 1500 then return Director.refuse("late_answer") end
    local node, askId = inst.ask.node, inst.ask.id
    inst.ask = nil
    api.closeAsk(Director.entryOf(inst), inst, "answered", askId)
    Director.choose(inst, node, option, now)
    return true
end

function Director.takeCost(inst, option, entry)
    local api = Director.api()
    if option.cost == nil then return true end
    if type(api.hasItems) == "function" and api.hasItems(entry.player, option.cost) ~= true then return false end
    return api.takeItems(entry.player, option.cost) == true
end

function Director.choose(inst, nodeId, option, now)
    local api = Director.api()
    local def = inst.def
    local radio = nodeId == "call"
    local entry = Director.entryOf(inst)
    if entry == nil then return Director.cleanup(inst, "player_gone") end
    if not Director.takeCost(inst, option, entry) then
        Director.say(inst, option.lack, radio, now)
        Director.schedule(inst, now + Director.lineGap(option.lack.text), "ask", nodeId)
        return
    end
    if radio then Director.metrics.answered = Director.metrics.answered + 1 end
    inst.used[option.id] = true
    if option.lure == true and ProjectALife.RadioPlus ~= nil then ProjectALife.RadioPlus.lure(inst) end
    if option.flag ~= nil then inst.flags[option.flag] = true end
    local at = now
    for _, line in ipairs({ option.say, option.say2 }) do
        if line ~= nil then
            Director.schedule(inst, at, "say", { line = line, radio = radio })
            at = at + Director.lineGap(line.text)
        end
    end
    if option.again == true then
        Director.schedule(inst, at, "ask", nodeId)
        return
    end
    local target = option.next
    if option.branch ~= nil then
        target = inst.flags[option.branch.flag] and option.branch.yes or option.branch.no
    end
    Director.schedule(inst, at, "go", target)
end

function Director.go(inst, target, now)
    if target == "wait" then return Director.wait(inst, now) end
    local outcome = type(target) == "string" and string.match(target, "^end:(.+)$") or nil
    if outcome ~= nil then return Director.finish(inst, outcome, now) end
    if type(target) == "string" and inst.def.nodes[target] ~= nil then return Director.enterNode(inst, target, now) end
    return Director.cleanup(inst, "bad_target")
end


function Director.wait(inst, now)
    local api = Director.api()
    if not Director.enabled("radio_scenes") then return Director.finish(inst, "silence", now) end
    inst.phase = "waiting"
    inst.deadlineHours = api.hours() + inst.def.windowHours
    inst.blind = not inst.transmit
    local plus = ProjectALife.RadioPlus
    if plus ~= nil then plus.accepted(inst) end
    Director.touchMission(inst)
    Director.mirror(inst)
end

function Director.touchMission(inst)
    local api = Director.api()
    if type(api.missionSync) == "function" then api.missionSync(inst.player) end
end

function Director.distanceTo(inst, entry)
    local dx, dy = entry.x - inst.place.x, entry.y - inst.place.y
    return math.sqrt(dx * dx + dy * dy)
end

function Director.spawnScene(inst, entry, now)
    local api = Director.api()
    inst.phase = "spawning"
    inst.spawnAt = now
    local ok, why = api.spawnCast(entry, inst, function(result)
        if Director.live[inst.key] ~= inst or inst.phase ~= "spawning" then
            if type(result) == "table" and type(result.uids) == "table" then api.purge(result.uids, "radio_late") end
            return
        end
        if type(result) ~= "table" or result.ok ~= true then
            Director.refuse(result and result.reason or "spawn_failed")
            return Director.cleanup(inst, "spawn_failed")
        end
        inst.uids = result.uids
        Director.metrics.spawned = Director.metrics.spawned + #inst.uids
        inst.phase = "arrival"
        Director.mirror(inst)
    end)
    if ok ~= true then
        if why == "seen" or why == "unloaded" then
            inst.phase, inst.retryAt = "waiting", now + 3000
            Director.metrics.spawnDeferred = (Director.metrics.spawnDeferred or 0) + 1
            return
        end
        Director.refuse(why or "spawn_refused")
        return Director.cleanup(inst, "spawn_refused")
    end
    inst.props = api.placeProps(inst.place, inst.def) or {}
    if inst.def.kit ~= nil and type(api.buildKit) == "function" then
        inst.kitKey = api.buildKit(inst.def.kit, inst.place, inst.id)
    end
    Director.mirror(inst)
end

function Director.castNear(inst, entry)
    local api = Director.api()
    local best = math.huge
    for _, row in ipairs(api.positions(inst.uids)) do
        if row.alive then
            local d = math.sqrt((row.x - entry.x) ^ 2 + (row.y - entry.y) ^ 2)
            if d < best then best = d end
        end
    end
    return best
end

function Director.reminderDue(inst, hours)
    local def = inst.def
    if inst.reminded == true or def.reminder == nil then return false end
    local started = inst.deadlineHours - def.windowHours
    return hours >= started + def.windowHours * Director.rules().defaults.reminderFraction
end

function Director.step(inst, now, hours)
    local api = Director.api()
    local entry = Director.entryOf(inst)
    if entry == nil then return Director.cleanup(inst, "player_gone") end
    if api.isDead(entry.player) then return Director.cleanup(inst, "player_dead") end
    local list = inst.timeline
    if #list > 0 then
        local due = {}
        local keep = {}
        for _, item in ipairs(list) do
            if item.at <= now then due[#due + 1] = item else keep[#keep + 1] = item end
        end
        inst.timeline = keep
        for _, item in ipairs(due) do
            if Director.live[inst.key] ~= inst then return end
            Director.fire(inst, item, now)
        end
    end
    if Director.live[inst.key] ~= inst then return end
    if inst.ask ~= nil and now > inst.ask.expiresMs then
        local node, askId = inst.def.nodes[inst.ask.node], inst.ask.id
        inst.ask = nil
        Director.metrics.timeouts = Director.metrics.timeouts + 1
        api.closeAsk(entry, inst, "timeout", askId)
        return Director.go(inst, node.onTimeout, now)
    end
    local phase = inst.phase
    if phase == "waiting" or phase == "spawning" or phase == "arrival" or phase == "scene" then
        if hours >= inst.deadlineHours then return Director.finish(inst, "expired", now) end
    end
    if phase == "waiting" then
        if Director.reminderDue(inst, hours) then
            inst.reminded = true
            Director.air(inst, inst.def.reminder)
        end
        if Director.distanceTo(inst, entry) <= Director.rules().defaults.spawnRadius and now >= (inst.retryAt or 0) then
            Director.spawnScene(inst, entry, now)
        end
    elseif phase == "spawning" then
        if now - inst.spawnAt > 60000 then Director.refuse("spawn_timeout"); Director.cleanup(inst, "spawn_timeout") end
    elseif phase == "arrival" then
        if inst.scouted ~= true and ProjectALife.Scout ~= nil then pcall(ProjectALife.Scout.radioAhead, inst, entry, now) end
        local near = Director.castNear(inst, entry)
        if near == math.huge then
            if now - (inst.spawnAt or now) > 20000 then return Director.cleanup(inst, "cast_lost") end
            return
        end
        if near <= Director.rules().defaults.sceneRadius then
            inst.phase = "scene"
            Director.touchMission(inst)
            Director.enterNode(inst, "scene", now)
        end
    elseif phase == "scene" then
        if Director.castNear(inst, entry) == math.huge and inst.ask == nil and #inst.timeline == 0 then
            return Director.cleanup(inst, "cast_lost")
        end
    elseif phase == "ending" then
        local gone = inst.endAt ~= nil and now >= inst.endAt
        if not gone and inst.turned == true and #inst.uids > 0 and Director.castNear(inst, entry) == math.huge then gone = true end
        if gone then return Director.cleanup(inst, inst.endReason or "resolved") end
    end
end

function Director.fire(inst, item, now)
    if item.kind == "say" then
        local data = item.data
        if data.line ~= nil then Director.say(inst, data.line, data.radio, now)
        else Director.say(inst, data, false, now) end
    elseif item.kind == "ask" then
        Director.offer(inst, item.data, now)
    elseif item.kind == "go" then
        Director.go(inst, item.data, now)
    elseif item.kind == "silent" then
        Director.metrics.silent = Director.metrics.silent + 1
        local node = inst.def.nodes[item.data]
        Director.go(inst, node.onSilent or node.onTimeout, now)
    end
end

function Director.finish(inst, outcomeId, now)
    local api = Director.api()
    local def = inst.def
    if inst.phase == "ending" or inst.phase == "done" then return end
    local outcome = def.outcomes[outcomeId] or def.outcomes.expired
    local entry = Director.entryOf(inst)
    local openAsk = inst.ask
    inst.outcome, inst.phase = outcomeId, "ending"
    inst.timeline, inst.ask = {}, nil
    local m = Director.metrics
    m.resolved = m.resolved + 1
    m.resolvedBy[outcomeId] = (m.resolvedBy[outcomeId] or 0) + 1
    local state = Director.load()
    state.seen[def.id] = (state.seen[def.id] or 0) + 1
    state.recent[#state.recent + 1] = def.id
    while #state.recent > 6 do table.remove(state.recent, 1) end
    if outcome.memory ~= nil then state.memory[def.id] = outcome.memory end
    if entry ~= nil then
        if openAsk ~= nil then api.closeAsk(entry, inst, "done", openAsk.id) end
        local faction = def.cast[1].faction
        if outcome.rep ~= nil and type(api.repDeed) == "function" then api.repDeed(entry.player, faction, outcome.rep, inst.id) end
        if outcome.provoke == true and type(api.repProvoke) == "function" then api.repProvoke(entry.player, faction) end
        if outcome.give ~= nil then api.give(entry.player, outcome.give) end
        if outcome.say ~= nil and #inst.uids > 0 then Director.say(inst, outcome.say, false, now) end
        if outcome.say ~= nil and #inst.uids == 0 then Director.say(inst, outcome.say, true, now) end
        api.card(entry, { id = inst.id, kind = "end", title = Director.rules().text(def.title),
            text = Director.rules().text(outcome.text, inst.vars), good = outcome.rep ~= nil or outcome.give ~= nil })
    end
    local plus = ProjectALife.RadioPlus
    if plus ~= nil then plus.finished(inst, outcome) end
    if outcome.sooner ~= nil then
        local row = Director.playerRow(inst.key)
        row.nextDue = math.max(api.hours() + 1, (row.nextDue or 0) - outcome.sooner)
    end
    if outcome.turn == true and #inst.uids > 0 then
        inst.turned = true
        if entry ~= nil then api.turn(entry, inst) end
    end
    local linger = #inst.uids > 0 and 20000 or 0
    if inst.turned then linger = 300000 end
    inst.endReason = "resolved"
    inst.endAt = now + linger
    Director.touchMission(inst)
    Director.mirror(inst)
    if linger == 0 then Director.cleanup(inst, "resolved") end
end


function Director.cleanup(inst, reason)
    local api = Director.api()
    if inst == nil or inst.cleaned == true then return false end
    inst.cleaned = true
    local entry = Director.entryOf(inst)
    if inst.ask ~= nil then
        local askId = inst.ask.id
        inst.ask = nil
        if entry ~= nil then api.closeAsk(entry, inst, "done", askId) end
    end
    if #inst.uids > 0 then api.purge(inst.uids, "radio_" .. tostring(reason)) end
    inst.uids = {}
    if ProjectALife.RadioPlus ~= nil then ProjectALife.RadioPlus.cleanup(inst, reason) end
    local stuck = {}
    for _, handle in ipairs(inst.props or {}) do
        if api.removeProp(handle) ~= true then stuck[#stuck + 1] = handle end
    end
    inst.props = {}
    if inst.kitKey ~= nil then
        local gone = api.removeKit(inst.kitKey)
        if gone ~= true then stuck[#stuck + 1] = { kit = inst.kitKey } end
        inst.kitKey = nil
    end
    local state = Director.load()
    state.live[inst.id] = nil
    if #stuck > 0 then state.leftovers[inst.id] = { props = Director.plain(stuck), since = api.hours() } end
    if type(api.airEnd) == "function" then api.airEnd(inst) end
    inst.phase = "done"
    inst.timeline = {}
    if Director.live[inst.key] == inst then Director.live[inst.key] = nil end
    local m = Director.metrics
    m.cleaned = m.cleaned + 1
    m.cleanedBy[reason] = (m.cleanedBy[reason] or 0) + 1
    if entry ~= nil and type(api.card) == "function" then api.card(entry, { id = inst.id, kind = "drop" }) end
    Director.touchMission(inst)
    Director.save()
    Director.out("cleaned " .. inst.id .. " reason=" .. tostring(reason) .. " stuck=" .. tostring(#stuck))
    return true
end

function Director.cleanAll(reason)
    local count = 0
    local keys = {}
    for key in pairs(Director.live) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do
        if Director.cleanup(Director.live[key], reason or "forced") then count = count + 1 end
    end
    return count
end

function Director.sweepLeftovers()
    local api = Director.api()
    local state = Director.load()
    local changed = false
    local ids = {}
    for id in pairs(state.leftovers) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        local row = state.leftovers[id]
        local keep = {}
        for _, handle in ipairs(row.props or {}) do
            local gone
            if handle.kit ~= nil then gone = api.removeKit(handle.kit) else gone = api.removeProp(handle) end
            if gone ~= true then keep[#keep + 1] = handle end
        end
        if #keep == 0 or api.hours() - (tonumber(row.since) or 0) > 72 then
            state.leftovers[id] = nil
            changed = true
        elseif #keep ~= #row.props then
            row.props = keep
            changed = true
        end
    end
    if changed then Director.save() end
    Director.metrics.leftoversLeft = Director.leftoverCount()
    return changed
end

function Director.recover()
    local api = Director.api()
    Director.recovered = true
    local state = Director.load()
    local count = 0
    local ids = {}
    for id in pairs(state.live) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        local row = state.live[id]
        if Director.live[row.key] == nil or Director.live[row.key].id ~= id then
            if type(row.uids) == "table" and #row.uids > 0 then api.purge(row.uids, "radio_recover") end
            local stuck = {}
            for _, handle in ipairs(row.props or {}) do
                if api.removeProp(handle) ~= true then stuck[#stuck + 1] = handle end
            end
            if row.kit ~= nil and api.removeKit(row.kit) ~= true then stuck[#stuck + 1] = { kit = row.kit } end
            if #stuck > 0 then state.leftovers[id] = { props = Director.plain(stuck), since = api.hours() } end
            state.live[id] = nil
            count = count + 1
            if type(api.airEnd) == "function" then api.airEnd({ id = id }) end
            for _, entry in ipairs(api.players()) do
                if entry.key == row.key and type(api.card) == "function" then api.card(entry, { id = id, kind = "drop" }) end
            end
        end
    end
    local m = Director.metrics
    m.cleaned = m.cleaned + count
    if count > 0 then
        m.cleanedBy.reload = (m.cleanedBy.reload or 0) + count
        Director.out("recovered " .. tostring(count) .. " leftover event(s)")
    end
    Director.save()
    return count
end

function Director.onPlayerDeath(player)
    local inst = Director.liveFor(player)
    if inst ~= nil then return Director.cleanup(inst, "player_dead") end
    return false
end


function Director.tick(now, hours)
    local api = Director.api()
    if not Director.recovered then
        Director.recover()
        Director.out("director running, band " .. ProjectALife.Radio3.mhz(Director.frequency()) .. " MHz")
    end
    now = tonumber(now) or api.nowMs()
    hours = tonumber(hours) or api.hours()
    if not Director.enabled("radio_director") then
        if Director.liveCount() > 0 then Director.cleanAll("disabled") end
        return 0
    end
    if now < Director.nextStepMs then return 0 end
    Director.nextStepMs = now + Director.rules().defaults.stepMs
    Director.metrics.ticks = Director.metrics.ticks + 1
    local work = 0
    local list = {}
    for _, inst in pairs(Director.live) do list[#list + 1] = inst end
    for _, inst in ipairs(list) do
        if Director.live[inst.key] == inst then
            Director.step(inst, now, hours)
            work = work + 1
        end
    end
    if now >= Director.nextLeftoverMs then
        Director.nextLeftoverMs = now + 10000
        if Director.leftoverCount() > 0 then Director.sweepLeftovers() end
    end
    for _, entry in ipairs(api.players()) do
        local row = Director.playerRow(entry.key)
        if row.nextDue == nil then
            Director.setNext(entry.key, hours, true)
        elseif hours >= row.nextDue and Director.live[entry.key] == nil then
            Director.roll(entry, hours, now, nil)
            work = work + 1
        end
        local live = ProjectALife.RadioLive
        if live ~= nil then live.step(entry, hours, now) end
    end
    return work
end


function Director.adminStart(player, id)
    local api = Director.api()
    local entry = api.entryFor(player)
    if entry == nil then return false, "no_player" end
    if not Director.recovered then Director.recover() end
    if Director.live[entry.key] ~= nil then return false, "event_active" end
    Director.report = nil
    local ok, result = Director.roll(entry, api.hours(), api.nowMs(), id or Director.pickId(api))
    if ok then return true, result.def.id, Director.report end
    return false, result, Director.report
end

function Director.reportText(report)
    if type(report) ~= "table" then return "no radio check ran" end
    local text
    if report.receive == true then
        text = "your radio hears it (" .. tostring(report.reason) .. (report.where ~= nil and (", " .. tostring(report.where)) or "")
            .. (report.retune and ", retuned when the card shows" or "") .. ")"
    else
        text = "your radio does NOT hear it (" .. tostring(report.reason) .. "), the card is shown anyway"
    end
    if report.bypassed == true then text = text .. "; safety check bypassed (" .. tostring(report.safety) .. ")" end
    return text
end

function Director.pickId(api)
    local ids = ProjectALife.RadioEvents.ids()
    return ids[math.floor(api.random() * #ids) + 1]
end

function Director.list()
    local lines = {}
    for key, inst in pairs(Director.live) do
        lines[#lines + 1] = inst.id .. " player=" .. tostring(key) .. " phase=" .. tostring(inst.phase) .. " node=" .. tostring(inst.node)
            .. " cast=" .. tostring(#inst.uids) .. " props=" .. tostring(#inst.props)
    end
    table.sort(lines)
    local leftover = Director.leftoverCount()
    if leftover > 0 then lines[#lines + 1] = "leftovers=" .. tostring(leftover) end
    return lines
end

function Director.countText(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = key .. ":" .. tostring(map[key]) end
    return #parts == 0 and "-" or table.concat(parts, ";")
end

function Director.qaLine()
    local m = Director.metrics
    return "RadioDirector: enabled=" .. tostring(Director.enabled("radio_director")) .. " events=" .. tostring(#ProjectALife.RadioEvents.order)
        .. " rolls=" .. tostring(m.rolls) .. " started=" .. tostring(m.started) .. " heard=" .. tostring(m.heard)
        .. " answered=" .. tostring(m.answered) .. " resolved=" .. tostring(m.resolved) .. " cleaned=" .. tostring(m.cleaned)
        .. " live=" .. tostring(Director.liveCount()) .. " leftovers=" .. tostring(Director.leftoverCount())
        .. " spawned=" .. tostring(m.spawned) .. " timeouts=" .. tostring(m.timeouts) .. " silent=" .. tostring(m.silent) .. " hints=" .. tostring(m.hints or 0) .. " heldBack=" .. tostring(m.heldBack or 0)
        .. " refused{" .. Director.countText(m.refusedBy) .. "} resolvedBy{" .. Director.countText(m.resolvedBy) .. "}"
        .. " cleanedBy{" .. Director.countText(m.cleanedBy) .. "} last=" .. tostring(m.last)
        .. (ProjectALife.RadioPlus ~= nil and ProjectALife.RadioPlus.qaText() or "")
        .. (ProjectALife.RadioLive ~= nil and ProjectALife.RadioLive.qaText() or "")
        .. Director.statusSuffix()
end

function Director.statusSuffix()
    local live = ProjectALife.RadioLive
    if live == nil or not Director.enabled("radio3_diag") then return "" end
    local api = Director.api()
    local out = {}
    local ok = pcall(function()
        for _, entry in ipairs(api.players()) do out[#out + 1] = " | player " .. tostring(entry.key) .. ": " .. live.statusText(entry) end
    end)
    if not ok then return " | status unavailable" end
    return table.concat(out)
end

function Director.heard(player, id)
    local inst = Director.liveFor(player)
    if inst == nil or inst.id ~= id or inst.heard == true then return false end
    inst.heard = true
    Director.metrics.heard = Director.metrics.heard + 1
    return true
end

return Director
