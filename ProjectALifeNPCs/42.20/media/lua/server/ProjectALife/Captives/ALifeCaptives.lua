require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Captives/ALifeCaptivesData"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalkOrders"

ProjectALife = ProjectALife or {}

if ProjectALife.Captives ~= nil then return ProjectALife.Captives end

local D = ProjectALife.CaptivesData
local Orders = ProjectALife.TalkOrders

local C = {
    live = {}, dirty = {}, syncedAt = {}, scanned = false, nextTickAtMs = 0,
    metrics = { taken = 0, released = 0, refused = 0, died = 0, escaped = 0, ticks = 0, syncs = 0, scans = 0 },
}
ProjectALife.Captives = C

function C.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function C.enabled()
    return C.on("hostage_core")
end

function C.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function C.hours()
    if type(getGameTime) == "function" then
        local clock = getGameTime()
        if clock ~= nil then return tonumber(clock:getWorldAgeHours()) or 0 end
    end
    return 0
end

function C.roll(percent)
    if type(ZombRand) ~= "function" then return false end
    return ZombRand(100) < percent
end

function C.keyOf(player)
    local speech = ProjectALife.Speech
    if player == nil or speech == nil or type(speech.playerKey) ~= "function" then return nil end
    return speech.playerKey(player)
end

function C.entryOf(record)
    local memory = type(record) == "table" and record.memory or nil
    local cap = type(memory) == "table" and memory.captive or nil
    if type(cap) == "table" then return cap end
    return nil
end

function C.holds(record)
    return C.enabled() and C.entryOf(record) ~= nil
end

function C.heldUid(uid)
    return uid ~= nil and C.live[tostring(uid)] ~= nil and C.enabled()
end

function C.heldData(data)
    return type(data) == "table" and C.heldUid(data.ProjectALifeUID)
end

function C.playerStance(actor)
    if C.holds(actor) then return "careful" end
    return nil
end

function C.ownedBy(cap, player)
    local key = C.keyOf(player)
    return key ~= nil and type(cap) == "table" and cap.owner == key
end

function C.groupOf(record)
    local talk = ProjectALife.FactionTalk
    if talk == nil or type(talk.info) ~= "function" then return D.groupOfFallback end
    local info = talk.info(record)
    return type(info) == "table" and info.group or D.groupOfFallback
end

function C.countFor(key)
    local count = 0
    for _, held in pairs(C.live) do
        if held.owner == key then count = count + 1 end
    end
    return count
end

function C.uidsFor(key)
    local list = {}
    for uid, held in pairs(C.live) do
        if held.owner == key then list[#list + 1] = uid end
    end
    table.sort(list)
    return list
end

function C.raidHeld(factionId)
    if factionId == nil or not C.on("hostage_raids") or not C.enabled() then return false end
    for _, held in pairs(C.live) do
        if held.faction == factionId then return true end
    end
    return false
end

function C.joinReady(cap)
    return type(cap) == "table" and (tonumber(cap.mood) or 0) >= D.mood.joinMin
end

function C.officersNear(player)
    local talk, info = ProjectALife.Talk, ProjectALife.FactionTalk
    if player == nil or talk == nil or info == nil or type(talk.listeners) ~= "function" then return nil end
    for _, listener in ipairs(talk.listeners(player, D.hand.reach)) do
        local record = listener.record
        if C.entryOf(record) == nil and D.hand.groups[info.info(record).group] == true
                and talk.stance(record, player) ~= "hostile" then
            return listener
        end
    end
    return nil
end

function C.send(player, command, payload)
    if player == nil then return false end
    if type(isServer) == "function" and isServer() == true then
        if type(sendServerCommand) == "function" then pcall(sendServerCommand, player, "ProjectALife", command, payload) end
        return true
    end
    local client = ProjectALife.CaptivesClient
    if client ~= nil and type(client.receive) == "function" then
        client.receive(command, payload)
        return true
    end
    return false
end

function C.reply(player, act, uid, ok, reason, extra)
    C.metrics.refused = C.metrics.refused + (ok and 0 or 1)
    local payload = { act = act, uid = uid, ok = ok == true, reason = reason }
    if type(extra) == "table" then
        for key, value in pairs(extra) do payload[key] = value end
    end
    return C.send(player, "captiveResult", payload)
end

function C.write(uid, mutate)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.writeMemory) ~= "function" then return false end
    return talk.writeMemory(uid, mutate)
end

function C.refresh(uid)
    local brain = ProjectALife.DecisionLoop
    if brain ~= nil and type(brain.refreshDirective) == "function" then pcall(brain.refreshDirective, uid) end
end

function C.shellOf(uid)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.shellFor) ~= "function" then return nil end
    return talk.shellFor(uid)
end

function C.alive(shell)
    local speech = ProjectALife.Speech
    return shell ~= nil and speech ~= nil and speech.alive(shell) == true
end

function C.playerByKey(key)
    if type(Orders.playerByKey) ~= "function" then return nil end
    return Orders.playerByKey(key)
end

function C.healthRatio(shell)
    local sim = ProjectALife.ShellSimulation
    if sim == nil then return nil end
    local maximum = tonumber(sim.maximumFor(shell)) or 0
    if maximum <= 0 then return nil end
    return (tonumber(sim.trueHealth(shell)) or 0) / maximum
end

function C.weak(record, shell)
    local uid = record.uid
    local memory = type(record.memory) == "table" and record.memory or {}
    if Orders.states[uid] ~= nil then return true, "surrendered" end
    local ordered = memory.orderedTo
    if type(ordered) == "table" and ordered.kind == "surrender" then return true, "surrendered" end
    if memory.surrender ~= nil then return true, "surrendered" end
    local data = shell:getModData()
    local health = ProjectALife.Health
    if type(data) == "table" then
        if health ~= nil and type(health.wounded) == "function" and health.wounded(data) then return true, "wounded" end
        if data.ProjectALifeDownedUntilMs ~= nil then return true, "downed" end
    end
    local ratio = C.healthRatio(shell)
    if ratio ~= nil and ratio <= D.capture.hpBelow then return true, "hurt" end
    return false, "not_weak"
end

function C.reach(player, shell, limit)
    local speech = ProjectALife.Speech
    local px, py, pz = speech.pointOf(player)
    local sx, sy, sz = speech.pointOf(shell)
    if px == nil or sx == nil then return false end
    if math.floor(pz) ~= math.floor(sz) then return false end
    return (px - sx) ^ 2 + (py - sy) ^ 2 <= limit ^ 2
end

function C.eligible(player, uid)
    local key = C.keyOf(player)
    if key == nil or uid == nil then return nil, nil, "no_player" end
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and registry.peek(uid) or nil
    if type(record) ~= "table" or record.lifecycle ~= "active" then return nil, nil, "unavailable" end
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.captive ~= nil then return nil, nil, "already" end
    local companion = memory.companion
    if type(companion) == "table" and companion.owner ~= nil and companion.owner ~= "" then return nil, nil, "companion" end
    if memory.visit ~= nil or memory.guest ~= nil then return nil, nil, "guest" end
    local shell = C.shellOf(uid)
    if not C.alive(shell) then return nil, nil, "unavailable" end
    if not C.reach(player, shell, D.limits.takeReach) then return nil, nil, "too_far" end
    if C.countFor(key) >= D.limits.maxPerPlayer then return nil, nil, "full" end
    local relations = ProjectALife.Relations
    if relations ~= nil and type(relations.playerStance) == "function" then
        local ok, stance = pcall(relations.playerStance, record, player)
        if ok and stance == "friendly" then return nil, nil, "friendly" end
    end
    local weak = C.weak(record, shell)
    if not weak then return nil, nil, "not_weak" end
    return record, shell, nil
end

function C.take(player, uid)
    if not C.enabled() then return false, "off" end
    local speech = ProjectALife.Speech
    if not speech.authoritative() then return false, "server_authority_required" end
    local record, shell, why = C.eligible(player, uid)
    if record == nil then return false, why end
    local key = C.keyOf(player)
    local now = C.nowMs()
    local group = C.groupOf(record)
    local entry = { owner = key, since = C.hours(), fed = 0, missed = 0, mood = D.mood.start[group] or D.mood.start.civ,
        factionId = record.factionId, group = group, chatDay = -1, intelDay = -1, intel = false, tries = 0 }
    if Orders.states[uid] ~= nil then Orders.release(uid, "captive", true) end
    local wrote = C.write(uid, function(memory)
        memory.captive = entry
        memory.orderedTo = { kind = "surrender", playerKey = key, untilMs = now + D.limits.holdMs, captive = true }
    end)
    if not wrote then return false, "write_failed" end
    C.live[uid] = { owner = key, faction = record.factionId }
    C.metrics.taken = C.metrics.taken + 1
    if type(Orders.frisk) == "function" then pcall(Orders.frisk, record, shell, player, "weapons", D.limits.disarmCount) end
    pcall(Orders.pose, shell)
    C.refresh(uid)
    C.dirty[key] = true
    return true, nil
end

function C.clearPose(shell)
    local animations = ProjectALife.Animations
    if shell == nil or animations == nil or type(animations.current) ~= "table" then return end
    if animations.current[shell] == D.pose and type(animations.clear) == "function" then pcall(animations.clear, shell) end
end

function C.release(uid, reason, leave)
    local held = C.live[uid]
    local key = held ~= nil and held.owner or nil
    local now = C.nowMs()
    C.write(uid, function(memory)
        memory.captive = nil
        memory.orderedTo = nil
        if type(leave) == "table" and tonumber(leave.x) ~= nil and tonumber(leave.y) ~= nil then
            memory.orderedTo = { kind = "leave", playerKey = key, x = leave.x, y = leave.y, untilMs = now + 45000 }
        end
    end)
    C.live[uid] = nil
    C.clearPose(C.shellOf(uid))
    C.refresh(uid)
    if key ~= nil then C.dirty[key] = true end
    C.metrics.released = C.metrics.released + 1
    if reason == "escaped" then C.metrics.escaped = C.metrics.escaped + 1 end
    return true
end

function C.drop(uid, reason)
    local held = C.live[uid]
    C.live[uid] = nil
    if held == nil then return end
    C.dirty[held.owner] = true
    if reason == "died" then C.metrics.died = C.metrics.died + 1 end
    local player = C.playerByKey(held.owner)
    if player ~= nil then C.send(player, "captiveResult", { act = "drop", uid = uid, ok = true, reason = reason }) end
end

function C.scan()
    C.scanned = true
    C.metrics.scans = C.metrics.scans + 1
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.each) ~= "function" then return 0 end
    local found = 0
    registry.each(function(record)
        local memory = record.memory
        local cap = type(memory) == "table" and memory.captive or nil
        if type(cap) == "table" and record.lifecycle == "active" then
            C.live[record.uid] = { owner = cap.owner, faction = record.factionId }
            found = found + 1
        end
    end)
    return found
end

function C.keep(uid, record, shell, now)
    local memory = record.memory
    local ordered = type(memory) == "table" and memory.orderedTo or nil
    local alive = type(ordered) == "table" and ordered.captive == true
        and (tonumber(ordered.untilMs) or 0) - now > D.limits.holdMs / 2
    if alive then return false end
    local key = C.live[uid].owner
    C.write(uid, function(m)
        m.orderedTo = { kind = "surrender", playerKey = key, untilMs = now + D.limits.holdMs, captive = true }
    end)
    return true
end

C.migrateEveryMs = 300000

function C.staleOf(record)
    local memory = type(record) == "table" and record.memory or nil
    if type(memory) ~= "table" then return false end
    if memory.captive ~= nil then return true end
    local ordered = memory.orderedTo
    return type(ordered) == "table" and ordered.captive == true
end

function C.free(uid, shell)
    if uid == nil then return false end
    C.write(uid, function(memory)
        memory.captive = nil
        local ordered = memory.orderedTo
        if type(ordered) == "table" and ordered.captive == true then memory.orderedTo = nil end
    end)
    C.live[uid] = nil
    C.clearPose(shell or C.shellOf(uid))
    C.refresh(uid)
    C.metrics.migrated = (C.metrics.migrated or 0) + 1
    return true
end

function C.migrate(now)
    if C.enabled() then return 0 end
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.authoritative) ~= "function" or not speech.authoritative() then return 0 end
    now = tonumber(now) or C.nowMs()
    if now < (tonumber(C.migrateAtMs) or 0) then return 0 end
    C.migrateAtMs = now + C.migrateEveryMs
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.each) ~= "function" then return 0 end
    local stale = {}
    registry.each(function(record)
        if C.staleOf(record) then stale[#stale + 1] = record.uid end
    end)
    for index = 1, #stale do C.free(stale[index]) end
    for uid in pairs(C.live) do C.live[uid] = nil end
    return #stale
end

function C.hold(actor, shell, context, now)
    if type(actor) ~= "table" then return nil end
    if not C.enabled() then
        if C.staleOf(actor) then
            local speech = ProjectALife.Speech
            if speech ~= nil and type(speech.authoritative) == "function" and speech.authoritative() then
                pcall(C.free, actor.uid, shell)
            end
            local memory = actor.memory
            memory.captive = nil
            if type(memory.orderedTo) == "table" and memory.orderedTo.captive == true then memory.orderedTo = nil end
        end
        return nil
    end
    local cap = C.entryOf(actor)
    if cap == nil then return nil end
    local owner = C.playerByKey(cap.owner)
    if owner ~= nil and type(ProjectALife.Speech.face) == "function" then ProjectALife.Speech.face(shell, owner) end
    pcall(Orders.pose, shell)
    return { kind = "idle", intent = "captive_hold", cooldownUntilMs = now + 500 }
end

function C.payloadFor(key)
    local registry = ProjectALife.ActorRegistry
    local list = {}
    for _, uid in ipairs(C.uidsFor(key)) do
        local record = registry ~= nil and registry.peek(uid) or nil
        local cap = C.entryOf(record)
        if cap ~= nil then
            local shell = C.shellOf(uid)
            local ratio = shell ~= nil and C.healthRatio(shell) or nil
            list[#list + 1] = { uid = uid, fed = tonumber(cap.fed) or 0, missed = tonumber(cap.missed) or 0,
                mood = math.floor(tonumber(cap.mood) or 0), lastFed = cap.lastFed, hp = ratio ~= nil and math.floor(ratio * 100 + 0.5) or nil,
                intel = cap.intel == true, group = cap.group }
        end
    end
    return { list = list, max = D.limits.maxPerPlayer }
end

function C.syncTo(key, now)
    local player = C.playerByKey(key)
    if player == nil then return false end
    C.dirty[key] = nil
    C.syncedAt[key] = now
    C.metrics.syncs = C.metrics.syncs + 1
    return C.send(player, "captiveSync", C.payloadFor(key))
end

function C.syncDue(now)
    for key in pairs(C.dirty) do C.syncTo(key, now) end
    local owners
    for _, held in pairs(C.live) do
        if now - (C.syncedAt[held.owner] or 0) >= D.limits.syncMs then
            owners = owners or {}
            owners[held.owner] = true
        end
    end
    if owners ~= nil then
        for key in pairs(owners) do C.syncTo(key, now) end
    end
end

function C.tick(now)
    if not C.enabled() then return 0 end
    local speech = ProjectALife.Speech
    if not speech.authoritative() then return 0 end
    now = tonumber(now) or C.nowMs()
    if now < C.nextTickAtMs then return 0 end
    C.nextTickAtMs = now + D.limits.tickMs
    if not C.scanned then C.scan() end
    local registry = ProjectALife.ActorRegistry
    if registry == nil then return 0 end
    C.metrics.ticks = C.metrics.ticks + 1
    local gone, work = nil, 0
    for uid in pairs(C.live) do
        local record = registry.peek(uid)
        if record == nil or record.lifecycle ~= "active" or C.entryOf(record) == nil then
            gone = gone or {}
            gone[#gone + 1] = { uid, "gone" }
        else
            local shell = C.shellOf(uid)
            if shell ~= nil then
                if not C.alive(shell) then
                    gone = gone or {}
                    gone[#gone + 1] = { uid, "died" }
                else
                    work = work + 1
                    C.keep(uid, record, shell, now)
                    local care = ProjectALife.CaptiveCare
                    if care ~= nil then care.step(uid, record, shell, now) end
                end
            end
        end
    end
    if gone ~= nil then
        for index = 1, #gone do C.drop(gone[index][1], gone[index][2]) end
    end
    C.syncDue(now)
    return work
end

function C.act(player, args)
    local act = type(args) == "table" and tostring(args.act or "") or ""
    local uid = type(args) == "table" and tostring(args.uid or "") or ""
    if uid == "" or #uid > 64 then return C.reply(player, act, uid, false, "unavailable") end
    if act == "take" then
        local ok, why = C.take(player, uid)
        return C.reply(player, act, uid, ok, why)
    end
    local care = ProjectALife.CaptiveCare
    if act == "feed" and care ~= nil then
        local ok, why = care.feed(player, uid)
        return C.reply(player, act, uid, ok, why)
    end
    return C.reply(player, act, uid, false, "unknown")
end

function C.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "captiveAct" then return end
    local ok = pcall(C.act, player, args)
    if not ok then C.metrics.faults = (C.metrics.faults or 0) + 1 end
end

if type(Events) == "table" and Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then
    Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:C.onClientCommand", C.onClientCommand) or C.onClientCommand)
end

local previousStep = Orders.memberStep
function Orders.memberStep(actor, shell, context, now)
    local held = C.hold(actor, shell, context, now)
    if held ~= nil then return held end
    return previousStep(actor, shell, context, now)
end

local previousTick = Orders.tick
function Orders.tick(now)
    local result = previousTick(now)
    pcall(C.tick, now)
    pcall(C.migrate, now)
    return result
end

return C
