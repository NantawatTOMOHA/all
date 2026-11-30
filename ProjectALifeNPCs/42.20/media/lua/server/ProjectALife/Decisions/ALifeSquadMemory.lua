require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeFireAvoidData"

ProjectALife = ProjectALife or {}

local Mem = {
    data = ProjectALife.FireAvoidData,
    restored = {},
    sig = {},
    crew = {},
    orders = {},
    ordersCount = 0,
    checkAt = {},
    busy = false,
    minutes = 0,
    metrics = { saved = 0, cleared = 0, restored = 0, grudges = 0, sightings = 0, alerted = 0, held = 0, hidden = 0 },
}
ProjectALife.SquadMemory = Mem

function Mem.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Mem.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Mem.hours()
    if type(getGameTime) ~= "function" then return 0 end
    local time = getGameTime()
    return time ~= nil and tonumber(time:getWorldAgeHours()) or 0
end

function Mem.keyOf(player)
    local knowledge = ProjectALife.Knowledge
    if knowledge == nil or player == nil then return nil end
    local key = knowledge.keyOf(player)
    return key ~= nil and tostring(key) or nil
end

function Mem.playerFor(key)
    local locator = ProjectALife.PlayerLocator
    if key == nil or locator == nil then return nil end
    local list = locator.list()
    for index = 1, #list do
        if Mem.keyOf(list[index]) == key then return list[index] end
    end
    return nil
end

function Mem.snapshot(uid, now)
    local perception = ProjectALife.Perception
    if perception == nil then return nil end
    local d = Mem.data.memory
    local row
    local lk = perception.lastKnown[uid]
    if type(lk) == "table" and lk.kind == "player" and tonumber(lk.x) ~= nil and tonumber(lk.y) ~= nil then
        local age = now - (tonumber(lk.atMs) or now)
        local key = Mem.keyOf(lk.target)
        if age >= 0 and age < d.maxAgeMs and key ~= nil then
            row = { lk = { x = lk.x, y = lk.y, z = lk.z or 0, age = age, key = key } }
        end
    end
    local held = perception.attackers[uid]
    if type(held) == "table" and held.kind == "player" then
        local remain = (tonumber(held.untilMs) or 0) - now
        local key = Mem.keyOf(held.attacker)
        if remain > 0 and remain < math.huge and key ~= nil then
            row = row or {}
            row.gr = { key = key, remain = math.min(remain, d.grudgeMaxMs) }
        end
    end
    return row
end

function Mem.signature(row)
    if row == nil then return nil end
    local text = ""
    if row.lk ~= nil then text = text .. math.floor(row.lk.x) .. "," .. math.floor(row.lk.y) .. "," .. row.lk.key end
    if row.gr ~= nil then text = text .. "|" .. row.gr.key end
    return text
end

function Mem.flush(uid, now)
    if not Mem.on("fireavoid_memory") or type(uid) ~= "string" then return false end
    local registry, knowledge = ProjectALife.ActorRegistry, ProjectALife.Knowledge
    if registry == nil or knowledge == nil then return false end
    now = tonumber(now) or Mem.nowMs()
    local row = Mem.snapshot(uid, now)
    local signature = Mem.signature(row)
    Mem.restored[uid] = nil
    if signature == Mem.sig[uid] then return false end
    local record = registry.peek(uid)
    if record == nil then return false end
    if row ~= nil then row.hours = Mem.hours() end
    knowledge.persist(record, "squadMem", row)
    Mem.sig[uid] = signature
    if row ~= nil then Mem.metrics.saved = Mem.metrics.saved + 1 else Mem.metrics.cleared = Mem.metrics.cleared + 1 end
    return true
end

function Mem.flushAll(now, limit)
    local perception = ProjectALife.Perception
    if perception == nil or not Mem.on("fireavoid_memory") then return 0 end
    now = tonumber(now) or Mem.nowMs()
    limit = tonumber(limit) or Mem.data.memory.maxWrites
    local written, seen = 0, {}
    for uid in pairs(perception.lastKnown) do
        seen[uid] = true
        if written < limit and Mem.flush(uid, now) then written = written + 1 end
    end
    for uid in pairs(perception.attackers) do
        if not seen[uid] and written < limit and Mem.flush(uid, now) then written = written + 1 end
    end
    for uid in pairs(Mem.sig) do
        if not seen[uid] and perception.attackers[uid] == nil and written < limit and Mem.flush(uid, now) then
            written = written + 1
        end
    end
    return written
end

function Mem.restore(uid)
    if type(uid) ~= "string" or Mem.restored[uid] == true or not Mem.on("fireavoid_memory") then return nil end
    Mem.restored[uid] = true
    local registry, knowledge, perception = ProjectALife.ActorRegistry, ProjectALife.Knowledge, ProjectALife.Perception
    if registry == nil or knowledge == nil or perception == nil then return nil end
    local record = registry.peek(uid)
    local memory = record ~= nil and type(record.memory) == "table" and record.memory or nil
    local row = memory ~= nil and memory.squadMem or nil
    if type(row) ~= "table" then return nil end
    knowledge.persist(record, "squadMem", nil)
    Mem.sig[uid] = nil
    local d = Mem.data.memory
    local elapsed = Mem.hours() - (tonumber(row.hours) or -1e9)
    if elapsed < 0 or elapsed > d.staleGameHours then return nil end
    local now, shift = Mem.nowMs(), elapsed * d.msPerGameHour
    local entry
    if type(row.lk) == "table" then
        local age = (tonumber(row.lk.age) or 0) + shift
        local player = Mem.playerFor(row.lk.key)
        if age < d.maxAgeMs and player ~= nil and perception.lastKnown[uid] == nil
                and tonumber(row.lk.x) ~= nil and tonumber(row.lk.y) ~= nil then
            entry = { x = row.lk.x, y = row.lk.y, z = row.lk.z or 0, kind = "player", target = player,
                atMs = now - age, source = "restored" }
            perception.lastKnown[uid] = entry
            Mem.metrics.restored = Mem.metrics.restored + 1
        end
    end
    if type(row.gr) == "table" then
        local remain = (tonumber(row.gr.remain) or 0) - shift
        local player = Mem.playerFor(row.gr.key)
        if remain > 1000 and player ~= nil and perception.attackers[uid] == nil then
            perception.noteAttacker(uid, player, remain, "player")
            Mem.metrics.grudges = Mem.metrics.grudges + 1
        end
    end
    return entry
end

function Mem.minute()
    Mem.minutes = Mem.minutes + 1
    if Mem.minutes % 5 == 0 then Mem.flushAll(Mem.nowMs(), Mem.data.memory.maxWrites) end
end

function Mem.onSave()
    Mem.flushAll(Mem.nowMs(), 1000000)
end

function Mem.forget(uid)
    Mem.restored[uid], Mem.sig[uid], Mem.orders[uid], Mem.checkAt[uid] = nil, nil, nil, nil
end

function Mem.sweepOrders(now)
    local stale, live = Mem.data.tactical.staleMs, 0
    for uid, order in pairs(Mem.orders) do
        if now < order.at or now - order.at > stale then
            Mem.orders[uid] = nil
        else
            live = live + 1
        end
    end
    Mem.ordersCount = live
end

function Mem.mateDue(uid, px, py, now)
    local d = Mem.data.tactical
    local order = Mem.orders[uid]
    if order == nil then return true end
    if now < order.at or now - order.at >= d.holdMs then return true end
    return (px - order.x) ^ 2 + (py - order.y) ^ 2 >= d.moveTiles ^ 2
end

function Mem.crewKey(memory)
    if memory.groupId ~= nil then return "g" .. tostring(memory.groupId) end
    if memory.outpostId ~= nil then return "o" .. tostring(memory.outpostId) end
    return nil
end

function Mem.onSighting(actor, target, now)
    if Mem.busy or target == nil or type(actor) ~= "table" or type(actor.uid) ~= "string"
            or not Mem.on("fireavoid_tactical") then return 0 end
    local memory = type(actor.memory) == "table" and actor.memory or nil
    local crew = memory ~= nil and Mem.crewKey(memory) or nil
    if crew == nil or memory.companion ~= nil then return 0 end
    local act, qa3, perception = ProjectALife.HostileAct, ProjectALife.CombatQa3, ProjectALife.Perception
    if act == nil or qa3 == nil or perception == nil then return 0 end
    now = tonumber(now) or Mem.nowMs()
    local due = Mem.checkAt[actor.uid]
    if due ~= nil and now < due and now >= due - 500 then return 0 end
    Mem.checkAt[actor.uid] = now + 500
    local px, py, pz = act.xy(target)
    if px == nil then return 0 end
    local d = Mem.data.tactical
    local last = Mem.crew[crew]
    if last ~= nil and now >= last.at and now - last.at < d.gapMs
            and (px - last.x) ^ 2 + (py - last.y) ^ 2 < d.moveTiles ^ 2 then
        Mem.metrics.held = Mem.metrics.held + 1
        return 0
    end
    local shell = act.shellFor(actor.uid)
    if shell == nil or not act.alive(shell) or perception.visible(shell, target) ~= true then
        Mem.metrics.hidden = Mem.metrics.hidden + 1
        return 0
    end
    Mem.metrics.sightings = Mem.metrics.sightings + 1
    if last == nil then
        last = {}
        Mem.crew[crew] = last
    end
    last.at, last.x, last.y = now, px, py
    local mates = qa3.crewOf(actor, shell, target)
    local batch = {}
    local reach = d.radius * d.radius
    for index = 1, #mates do
        local mate = mates[index]
        local mx, my = act.xy(mate.shell)
        local mrecord = mate.record
        local mmemory = type(mrecord.memory) == "table" and mrecord.memory or {}
        if #batch < d.maxMates and mx ~= nil and mmemory.companion == nil
                and (mx - px) ^ 2 + (my - py) ^ 2 <= reach
                and (mx - px) ^ 2 + (my - py) ^ 2 > d.arriveTiles ^ 2
                and perception.engagements[mrecord.uid] == nil
                and Mem.mateDue(mrecord.uid, px, py, now) then
            batch[#batch + 1] = mate
        end
    end
    if #batch == 0 then return 0 end
    Mem.busy = true
    for index = 1, #batch do
        local uid = batch[index].record.uid
        perception.sharedLead(batch[index].record, target, "player", { position = { x = px, y = py, z = pz }, atMs = now })
        local order = Mem.orders[uid]
        if order == nil then
            order = {}
            Mem.orders[uid] = order
            Mem.ordersCount = Mem.ordersCount + 1
        end
        order.at, order.x, order.y = now, px, py
    end
    pcall(act.engage, batch, target, now)
    Mem.busy = false
    if Mem.ordersCount > d.sweepAt then Mem.sweepOrders(now) end
    Mem.metrics.alerted = Mem.metrics.alerted + #batch
    return #batch
end

function Mem.qaLine()
    local m = Mem.metrics
    return "SquadMemory: saved=" .. m.saved .. " cleared=" .. m.cleared .. " restored=" .. m.restored
        .. " grudges=" .. m.grudges .. " sightings=" .. m.sightings .. " alerted=" .. m.alerted
        .. " held=" .. m.held .. " hidden=" .. m.hidden
end

if Events ~= nil then
    if Events.EveryOneMinute ~= nil then Events.EveryOneMinute.Add(Mem.minute) end
    if Events.OnSave ~= nil then Events.OnSave.Add(Mem.onSave) end
end

return Mem
