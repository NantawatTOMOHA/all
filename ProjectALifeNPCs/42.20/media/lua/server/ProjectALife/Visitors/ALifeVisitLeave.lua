require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"

ProjectALife = ProjectALife or {}

local Leave = {
    settings = { homeCacheMs = 2000, homePad = 1, sleepNights = 1, orderHours = 24, retryMs = 15000, forceMs = 60000,
        vanishMs = 180000, hushMs = 45000, orderHushMs = 600000, insideHushMs = 60000, logMs = 10000, maxGuestHours = 24,
        scanMs = 1000 },
    orders = {},
    hush = {},
    logAt = {},
    adapters = {},
    metrics = { orders = 0, refusedOrders = 0, walked = 0, left = 0, forced = 0, homesListed = 0, spawnRefused = 0,
        entryRefused = 0, lootRefused = 0, hushed = 0, guestCapped = 0, visitorLeave = 0, offered = 0 },
}
ProjectALife.VisitLeave = Leave

Leave.question = { id = "VQ_HOME_LEAVE", tab = "talk", kind = "leave", visibility = "open", labels = { "It's time for you to go" } }

Leave.lines = {
    order = { "Alright, alright, I'm going", "Sorry, I thought nobody lived here", "Okay, no trouble, I'm leaving",
        "My bad, I'll head out", "Fine, I'll go, I only needed a roof for a minute", "Easy, I'm going, I'm going" },
    guest = { "Oh, right, I'll get going, thanks for having me", "Sure, I've stayed long enough", "Okay, I'm on my way",
        "Yeah, fair enough, thanks for the roof" },
}

function Leave.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Leave.nowMs()
    if type(Leave.adapters.nowMs) == "function" then return Leave.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Leave.hours()
    if type(Leave.adapters.hours) == "function" then return Leave.adapters.hours() end
    local time = type(getGameTime) == "function" and getGameTime() or nil
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function Leave.log(key, text)
    local now = Leave.nowMs()
    local last = Leave.logAt[key]
    if last ~= nil and now >= last and now - last < Leave.settings.logMs then return false end
    Leave.logAt[key] = now
    local gate = ProjectALife.LogGate
    if gate ~= nil and type(gate.admit) == "function" and not gate.admit("visit-" .. key, Leave.settings.logMs) then return false end
    print("[ALIFE-VISIT] " .. tostring(text))
    return true
end

function Leave.ask(object, name)
    if object == nil then return nil end
    local method = object[name]
    if type(method) ~= "function" then return nil end
    local ok, value = pcall(method, object)
    if not ok then return nil end
    return value
end

function Leave.roll(count)
    if type(ZombRand) == "function" then return ZombRand(count) + 1 end
    return 1
end

function Leave.line(kind)
    local pool = Leave.lines[kind] or Leave.lines.order
    return pool[Leave.roll(#pool)] or pool[1]
end

function Leave.lived(row)
    if row.flagged == true or row.legacy == true or row.occupied == true then return true end
    if (tonumber(row.nights) or 0) >= Leave.settings.sleepNights then return true end
    if (tonumber(row.days) or 0) >= 1 then return true end
    local why = row.why
    return why == "safehouse" or why == "dwell" or why == "barricades" or why == "builds" or why == "generator"
end

function Leave.add(list, row)
    if type(row) ~= "table" or not Leave.lived(row) then return end
    local x1, y1, x2, y2 = tonumber(row.x1), tonumber(row.y1), tonumber(row.x2), tonumber(row.y2)
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return end
    list[#list + 1] = { key = tostring(row.key), x1 = x1, y1 = y1, x2 = x2, y2 = y2, owner = tostring(row.owner),
        occupied = row.occupied == true }
end

function Leave.collect()
    if type(Leave.adapters.homes) == "function" then return Leave.adapters.homes() or {} end
    local list, heat = {}, ProjectALife.BaseHeat
    if heat == nil then return list end
    if type(heat.collect) == "function" then
        local ok, rows = pcall(heat.collect, false)
        if ok and type(rows) == "table" then
            for index = 1, #rows do Leave.add(list, rows[index]) end
        end
    end
    if type(heat.occupiedBases) == "function" then
        local ok, rows = pcall(heat.occupiedBases)
        if ok and type(rows) == "table" then
            for index = 1, #rows do Leave.add(list, rows[index]) end
        end
    end
    return list
end

function Leave.homes()
    local now = Leave.nowMs()
    local cache = Leave.cache
    if cache ~= nil and now >= cache.atMs and now - cache.atMs < Leave.settings.homeCacheMs then return cache.list end
    local list = Leave.collect()
    Leave.cache = { atMs = now, list = list }
    Leave.metrics.homesListed = #list
    return list
end

function Leave.homeAt(x, y, pad)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return nil end
    x, y, pad = math.floor(x), math.floor(y), tonumber(pad) or 0
    local list = Leave.homes()
    for index = 1, #list do
        local home = list[index]
        if x >= home.x1 - pad and x <= home.x2 + pad and y >= home.y1 - pad and y <= home.y2 + pad then return home end
    end
    return nil
end

function Leave.spawnRefused(position)
    if type(position) ~= "table" or not Leave.on("visitleave_nospawn") then return false end
    local home = Leave.homeAt(position.x, position.y, Leave.settings.homePad)
    if home == nil then return false end
    Leave.metrics.spawnRefused = Leave.metrics.spawnRefused + 1
    Leave.log("spawn", "spawn or site refused inside a player home key=" .. home.key .. " at=" .. math.floor(tonumber(position.x) or 0)
        .. "," .. math.floor(tonumber(position.y) or 0) .. " total=" .. Leave.metrics.spawnRefused)
    return true
end

function Leave.privateHome(x, y)
    if not Leave.on("visitleave_invite") then return nil end
    local home = Leave.homeAt(x, y, 0)
    if home == nil then return nil end
    local owners = {}
    if home.owner ~= "" and home.owner ~= "nil" then owners[1] = home.owner end
    return { kind = "home", id = "h:" .. home.key, owners = owners }
end

function Leave.ordered(actor, x, y)
    if type(actor) ~= "table" or actor.uid == nil then return false end
    local order = Leave.orders[actor.uid]
    if order == nil or not Leave.on("visitleave_order") then return false end
    if Leave.hours() > order.untilHours then return false end
    return Leave.inBox(order, x, y)
end

function Leave.inBox(box, x, y)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    x, y = math.floor(x), math.floor(y)
    return x >= box.x1 and x <= box.x2 and y >= box.y1 and y <= box.y2
end

function Leave.entryOrdered(shell, fx, fy, tx, ty)
    if (Leave.live or 0) <= 0 then return false end
    local policy = ProjectALife.DoorPolicy
    local actor = policy ~= nil and type(policy.actorOf) == "function" and policy.actorOf(shell) or nil
    if not Leave.ordered(actor, tx, ty) or Leave.ordered(actor, fx, fy) then return false end
    Leave.metrics.entryRefused = Leave.metrics.entryRefused + 1
    Leave.log("entry", "ordered-out npc kept outside uid=" .. tostring(actor.uid))
    return true
end

function Leave.noteInside(uid)
    if type(uid) ~= "string" then return end
    local now = Leave.nowMs()
    local row = Leave.hush[uid]
    if row == nil then
        Leave.hush[uid] = { untilMs = now + Leave.settings.insideHushMs }
    elseif row.untilMs < now + Leave.settings.insideHushMs then
        row.untilMs = now + Leave.settings.insideHushMs
    end
end

function Leave.hushed(uid)
    if uid == nil then return false end
    local row = Leave.hush[uid]
    if row == nil or not Leave.on("visitleave_stay") then return false end
    local now = Leave.nowMs()
    if now >= row.untilMs then
        Leave.hush[uid] = nil
        return false
    end
    if row.lastMs ~= nil and now >= row.lastMs and now - row.lastMs < Leave.settings.hushMs then
        Leave.metrics.hushed = Leave.metrics.hushed + 1
        return true
    end
    row.lastMs = now
    return false
end

function Leave.buildingOf(object)
    local square = Leave.ask(object, "getCurrentSquare") or Leave.ask(object, "getSquare")
    return Leave.ask(square, "getBuilding")
end

function Leave.boxOf(building)
    local definition = Leave.ask(building, "getDef")
    local x1, y1 = tonumber(Leave.ask(definition, "getX")), tonumber(Leave.ask(definition, "getY"))
    local x2, y2 = tonumber(Leave.ask(definition, "getX2")), tonumber(Leave.ask(definition, "getY2"))
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return nil end
    return { x1 = math.floor(x1), y1 = math.floor(y1), x2 = math.floor(x2), y2 = math.floor(y2) }
end

function Leave.keyOf(player)
    local heat = ProjectALife.BaseHeat
    if heat ~= nil and type(heat.keyOf) == "function" then
        local ok, key = pcall(heat.keyOf, player)
        if ok and key ~= nil then return tostring(key) end
    end
    local name = Leave.ask(player, "getUsername")
    if name ~= nil then return tostring(name) end
    return nil
end

function Leave.stance(actor, player)
    local relations = ProjectALife.Relations
    if relations == nil or type(relations.playerStance) ~= "function" then return "neutral" end
    local ok, stance = pcall(relations.playerStance, actor, player)
    if not ok or type(stance) ~= "string" then return "neutral" end
    return stance
end

function Leave.ownerPlayer(owner)
    local policy = ProjectALife.DoorPolicy
    if policy == nil or type(policy.players) ~= "function" then return nil end
    local players = policy.players()
    for index = 1, #players do
        local player = players[index]
        if Leave.keyOf(player) == owner or Leave.ask(player, "getUsername") == owner then return player end
    end
    return nil
end

function Leave.crew(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or {}
    if memory.companion ~= nil or memory.visitorCrew == true then return true end
    local companions = ProjectALife.Companions
    return companions ~= nil and type(companions.entry) == "function" and companions.entry(actor) ~= nil
end

function Leave.held(actor)
    local captives = ProjectALife.Captives
    return captives ~= nil and type(captives.holds) == "function" and captives.holds(actor) == true
end

function Leave.homeExempt(actor)
    return Leave.crew(actor) or Leave.held(actor)
end

function Leave.offerable(record, shell, player)
    if not Leave.on("visitleave_order") or type(record) ~= "table" or shell == nil or player == nil then return false end
    if record.lifecycle ~= nil and record.lifecycle ~= "active" then return false end
    local memory = type(record.memory) == "table" and record.memory or {}
    if Leave.homeExempt(record) or type(memory.guest) == "table" or type(memory.visit) == "table" then return false end
    local building = Leave.buildingOf(shell)
    if building == nil or Leave.buildingOf(player) ~= building then return false end
    local x, y = tonumber(Leave.ask(shell, "getX")), tonumber(Leave.ask(shell, "getY"))
    local home = Leave.homeAt(x, y, 0)
    local mine = home ~= nil and home.owner == Leave.keyOf(player)
    if not mine and (memory.havenId ~= nil or memory.outpostId ~= nil) then return false end
    local policy = ProjectALife.DoorPolicy
    if not mine and policy ~= nil and type(policy.ownPost) == "function" and x ~= nil and policy.ownPost(record, x, y) then return false end
    if Leave.stance(record, player) == "hostile" then return false end
    return true
end

function Leave.decorate(result, uid, player)
    if type(result) ~= "table" then return result end
    result.homeLeave = false
    if not Leave.on("visitleave_order") then return result end
    local registry, talk = ProjectALife.ActorRegistry, ProjectALife.Talk
    if registry == nil or type(registry.read) ~= "function" or talk == nil or type(talk.shellFor) ~= "function" then return result end
    local record = registry.read(uid)
    local shell = record ~= nil and talk.shellFor(uid) or nil
    if record ~= nil and shell ~= nil and Leave.offerable(record, shell, player) then
        result.homeLeave = true
        Leave.metrics.offered = Leave.metrics.offered + 1
    end
    return result
end

function Leave.say(shell, text, player)
    local speech = ProjectALife.Speech
    if shell == nil or speech == nil or type(speech.say) ~= "function" then return false end
    return speech.say(shell, text, { face = player }) == true
end

function Leave.walk(record, shell, order, pace)
    local policy, decisions = ProjectALife.DoorPolicy, ProjectALife.DecisionLoop
    order.lastWalkMs = Leave.nowMs()
    if policy == nil or decisions == nil or type(policy.doorStep) ~= "function" or type(decisions.startMovement) ~= "function" then return false end
    local building = Leave.buildingOf(shell)
    if building == nil then return false end
    local target = policy.doorStep(building, shell)
    if target == nil then return false end
    local state = decisions.startMovement(record, shell, target, "leave_home", { pace = pace, timeoutMs = 20000, tolerance = 1.2 })
    if state == nil then return false end
    if type(decisions.adoptState) == "function" then decisions.adoptState(record.uid, shell, state) end
    Leave.metrics.walked = Leave.metrics.walked + 1
    return true
end

function Leave.order(player, listener)
    local record = type(listener) == "table" and listener.record or nil
    local shell = type(listener) == "table" and listener.shell or nil
    if not Leave.offerable(record, shell, player) then
        Leave.metrics.refusedOrders = Leave.metrics.refusedOrders + 1
        return false, "leave_unavailable"
    end
    local box = Leave.boxOf(Leave.buildingOf(shell))
    if box == nil then
        Leave.metrics.refusedOrders = Leave.metrics.refusedOrders + 1
        return false, "leave_unavailable"
    end
    local now = Leave.nowMs()
    local order = { owner = Leave.keyOf(player), x1 = box.x1, y1 = box.y1, x2 = box.x2, y2 = box.y2, atMs = now,
        untilHours = Leave.hours() + Leave.settings.orderHours }
    if Leave.orders[record.uid] == nil then Leave.live = (Leave.live or 0) + 1 end
    Leave.orders[record.uid] = order
    Leave.hush[record.uid] = { untilMs = now + Leave.settings.orderHushMs }
    local talk, speech = ProjectALife.Talk, ProjectALife.Speech
    if talk ~= nil and type(talk.releaseHold) == "function" and speech ~= nil and type(speech.playerKey) == "function" then
        talk.releaseHold(record.uid, speech.playerKey(player))
    end
    Leave.walk(record, shell, order, "walk")
    local text = Leave.line("order")
    Leave.say(shell, text, player)
    Leave.metrics.orders = Leave.metrics.orders + 1
    Leave.log("order", "leave order uid=" .. tostring(record.uid) .. " box=" .. box.x1 .. "," .. box.y1 .. "-" .. box.x2 .. ","
        .. box.y2 .. " orders=" .. Leave.metrics.orders)
    return true, text
end

function Leave.shellOf(uid)
    if type(Leave.adapters.shellOf) == "function" then return Leave.adapters.shellOf(uid) end
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.shellFor) ~= "function" then return nil end
    return talk.shellFor(uid)
end

function Leave.retire(uid)
    local service = ProjectALife.SpawnService
    if service == nil or type(service.retire) ~= "function" then return false end
    local ok, done = pcall(service.retire, uid, "evicted")
    return ok and done ~= false
end

function Leave.stepOrder(uid, order, now, hours)
    if hours > order.untilHours or not Leave.on("visitleave_order") then return false end
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and type(registry.read) == "function" and registry.read(uid) or nil
    if record == nil or record.lifecycle == "dead" then return false end
    if order.done == true then return true end
    local shell = Leave.shellOf(uid)
    if shell == nil then return true end
    local inside = Leave.buildingOf(shell) ~= nil and Leave.inBox(order, Leave.ask(shell, "getX"), Leave.ask(shell, "getY"))
    if not inside then
        order.done = true
        Leave.metrics.left = Leave.metrics.left + 1
        Leave.log("left", "ordered npc left the house uid=" .. tostring(uid) .. " left=" .. Leave.metrics.left)
        return true
    end
    local age = now - order.atMs
    if age >= Leave.settings.vanishMs then
        order.done = true
        if Leave.retire(uid) then
            Leave.metrics.forced = Leave.metrics.forced + 1
            Leave.log("forced", "ordered npc could not walk out and was removed uid=" .. tostring(uid) .. " forced=" .. Leave.metrics.forced)
        end
        return true
    end
    if order.lastWalkMs == nil or now < order.lastWalkMs or now - order.lastWalkMs >= Leave.settings.retryMs then
        local pace = "walk"
        if age >= Leave.settings.forceMs then pace = "run" end
        Leave.walk(record, shell, order, pace)
    end
    return true
end

function Leave.step(now)
    now = tonumber(now) or Leave.nowMs()
    local hours, drop = Leave.hours(), {}
    for uid, order in pairs(Leave.orders) do
        if not Leave.stepOrder(uid, order, now, hours) then drop[#drop + 1] = uid end
    end
    for _, uid in ipairs(drop) do Leave.orders[uid] = nil end
    Leave.live = math.max(0, (Leave.live or 0) - #drop)
    local quiet = {}
    for uid, row in pairs(Leave.hush) do
        if now >= row.untilMs then quiet[#quiet + 1] = uid end
    end
    for _, uid in ipairs(quiet) do Leave.hush[uid] = nil end
    return #drop
end

function Leave.onTick()
    local now = Leave.nowMs()
    local last = Leave.tickAtMs
    if last ~= nil and now >= last and now - last < Leave.settings.scanMs then return end
    Leave.tickAtMs = now
    Leave.step(now)
end

function Leave.pendingOf(uid)
    local visit = ProjectALife.SafehouseVisit
    if visit == nil or type(visit.live) ~= "function" or type(uid) ~= "string" then return nil end
    local ok, pending, house = pcall(visit.live, uid)
    if ok and type(pending) == "table" then return pending, house end
    return nil
end

function Leave.visitorOffered(env)
    if not Leave.on("visitleave_order") or type(env) ~= "table" or type(env.record) ~= "table" then return false end
    local pending = Leave.pendingOf(env.record.uid)
    return pending ~= nil and (pending.state == "inside" or pending.state == "invited")
end

function Leave.visitorLeave(player, uid, record)
    if not Leave.on("visitleave_order") then return false, "unknown_question", {} end
    local pending = Leave.pendingOf(uid)
    local visit, director = ProjectALife.SafehouseVisit, ProjectALife.SafehouseDirector
    if pending == nil or visit == nil or director == nil or type(visit.guestEnd) ~= "function"
            or (pending.state ~= "inside" and pending.state ~= "invited") then
        return false, "visitor_row_stale", {}
    end
    local talk = ProjectALife.VisitorTalk
    if talk ~= nil and type(talk.gate) == "function" and type(talk.shellOf) == "function" and type(talk.nowMs) == "function" then
        local allowed, reason = talk.gate(player, record, talk.shellOf(uid), talk.nowMs())
        if not allowed and reason ~= "hurt" then return false, reason, {} end
    end
    local outcome = "asked_to_leave"
    if pending.squatting == true then outcome = "squatter_left" end
    visit.guestEnd(pending, outcome, director.playerKey(player), director.hours())
    local text = Leave.line("guest")
    Leave.say(Leave.shellOf(uid), text, player)
    Leave.metrics.visitorLeave = Leave.metrics.visitorLeave + 1
    Leave.log("guest", "visitor asked to leave uid=" .. tostring(uid) .. " outcome=" .. outcome .. " total=" .. Leave.metrics.visitorLeave)
    return true, text, { ok = true, id = Leave.question.id, kind = "leave", words = text }
end

function Leave.overstayed(pending, now)
    if not Leave.on("visitleave_stay") or type(pending) ~= "table" or pending.state ~= "inside" then return false end
    local since = tonumber(pending.insideAt)
    if since == nil or tonumber(now) == nil or now - since < Leave.settings.maxGuestHours then return false end
    local visit = ProjectALife.SafehouseVisit
    if visit ~= nil and type(visit.sessionOpen) == "function" and visit.sessionOpen(pending) then return false end
    Leave.metrics.guestCapped = Leave.metrics.guestCapped + 1
    Leave.log("stay", "guest stay cap reached pending=" .. tostring(pending.id) .. " capped=" .. Leave.metrics.guestCapped)
    return true
end

function Leave.corpseHeld(container)
    local parent = Leave.ask(container, "getParent")
    return parent ~= nil and type(instanceof) == "function" and instanceof(parent, "IsoDeadBody") == true
end

function Leave.containerXY(container)
    local parent = Leave.ask(container, "getParent")
    local square = Leave.ask(parent, "getSquare")
    return tonumber(Leave.ask(square, "getX")), tonumber(Leave.ask(square, "getY"))
end

function Leave.lootRefused(shell, target)
    if not Leave.on("visitleave_noloot") or type(target) ~= "table" or target.container == nil then return false end
    if Leave.corpseHeld(target.container) then return false end
    local x, y = tonumber(target.x), tonumber(target.y)
    if x == nil or y == nil then x, y = Leave.containerXY(target.container) end
    if x == nil or y == nil then return false end
    local home = Leave.homeAt(x, y, 0)
    if home == nil then return false end
    local policy = ProjectALife.DoorPolicy
    local actor = policy ~= nil and type(policy.actorOf) == "function" and policy.actorOf(shell) or nil
    if actor == nil or Leave.crew(actor) then return false end
    if Leave.stance(actor, Leave.ownerPlayer(home.owner) or home.owner) == "hostile" then return false end
    Leave.metrics.lootRefused = Leave.metrics.lootRefused + 1
    Leave.log("loot", "non-hostile npc kept off a player home container uid=" .. tostring(actor.uid) .. " refused="
        .. Leave.metrics.lootRefused)
    return true
end

function Leave.qaLine()
    local m = Leave.metrics
    return string.format("[ALIFE-QA] VisitLeave: homes=%d spawnRefused=%d entryRefused=%d orders=%d refused=%d walked=%d left=%d forced=%d"
        .. " lootRefused=%d hushed=%d guestCapped=%d visitorLeave=%d offered=%d", m.homesListed, m.spawnRefused, m.entryRefused,
        m.orders, m.refusedOrders, m.walked, m.left, m.forced, m.lootRefused, m.hushed, m.guestCapped, m.visitorLeave, m.offered)
end

function Leave.reset()
    Leave.orders, Leave.hush, Leave.logAt, Leave.cache, Leave.tickAtMs, Leave.live = {}, {}, {}, nil, nil, 0
    for key in pairs(Leave.metrics) do Leave.metrics[key] = 0 end
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil and type(ProjectALife.Handlers.add) == "function" then
        ProjectALife.Handlers.add("OnTick", "ALifeVisitLeave", Leave.onTick, { every = 30 })
    else
        Events.OnTick.Add(Leave.onTick)
    end
end

return Leave
