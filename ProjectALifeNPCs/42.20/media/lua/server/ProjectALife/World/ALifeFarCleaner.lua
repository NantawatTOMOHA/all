require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.FarCleaner ~= nil then return ProjectALife.FarCleaner end

local Cleaner = {
    adapters = {},
    settings = {
        radius = 150,
        dwellMs = 60000,
        scanEveryMs = 1000,
        scanBatch = 40,
        stowPerSecond = 6,
        gateEveryMs = 5000,
        sayEveryMs = 30000,
        queueMax = 64,
        releaseMargin = 20,
        protectedKeys = { "companion", "companionKept", "companionCandidate", "captive", "hostage", "vehicleCrew", "vehicle",
            "fiesta", "towerWar", "scripted", "ending", "endingRole", "mission", "missionId", "quest", "visitor",
            "playerBase", "baseId", "safehouse", "outpostId", "outpostSquadId", "squadId", "garrisonPost", "holdPost",
            "adminAnchor", "admin", "scene", "sceneId" },
    },
    state = { cursor = 1, cycle = nil, farSince = {}, queue = {}, windowAt = -1e9, windowCount = 0,
        runAt = -1e9, gateAt = -1e9, gateOn = false, sayAt = {}, lastReason = "none" },
    metrics = { passes = 0, scanned = 0, groups = 0, stowedGroups = 0, stowedActors = 0, busy = 0, noops = 0,
        tooBig = 0, refused = 0, protectedActors = 0 },
    refusedBy = {},
    protectedBy = {},
}
ProjectALife.FarCleaner = Cleaner

function Cleaner.reset()
    Cleaner.state = { cursor = 1, cycle = nil, farSince = {}, queue = {}, windowAt = -1e9, windowCount = 0,
        runAt = -1e9, gateAt = -1e9, gateOn = false, sayAt = {}, lastReason = "none" }
    Cleaner.metrics = { passes = 0, scanned = 0, groups = 0, stowedGroups = 0, stowedActors = 0, busy = 0, noops = 0,
        tooBig = 0, refused = 0, protectedActors = 0 }
    Cleaner.refusedBy, Cleaner.protectedBy = {}, {}
end

function Cleaner.clock()
    if type(Cleaner.adapters.nowMs) == "function" then return Cleaner.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Cleaner.say(kind, text)
    local st = Cleaner.state
    local now = Cleaner.clock()
    if now - (st.sayAt[kind] or -1e12) < Cleaner.settings.sayEveryMs then return end
    st.sayAt[kind] = now
    print("[ALIFE-FARCLEAN] " .. tostring(text))
end

function Cleaner.allowed(now)
    local st = Cleaner.state
    if now - st.gateAt < Cleaner.settings.gateEveryMs then return st.gateOn end
    st.gateAt = now
    local map = ProjectALife.MapCompat
    st.gateOn = map ~= nil and type(map.cleanerOn) == "function" and map.cleanerOn() == true
    return st.gateOn
end

function Cleaner.players()
    if type(Cleaner.adapters.players) == "function" then return Cleaner.adapters.players() or {} end
    local populate = ProjectALife.PopulateDirector
    if populate ~= nil and type(populate.playerPoints) == "function" then return populate.playerPoints() end
    return {}
end

function Cleaner.registry()
    return Cleaner.adapters.registry or ProjectALife.ActorRegistry
end

function Cleaner.order()
    if type(Cleaner.adapters.order) == "function" then return Cleaner.adapters.order() or {} end
    local population = ProjectALife.Population
    return population ~= nil and type(population.order) == "table" and population.order or {}
end

function Cleaner.radius()
    local render = ProjectALife.RenderProtocol
    local floor = 0
    if render ~= nil and type(render.releaseRadius) == "function" then
        local ok, value = pcall(render.releaseRadius)
        if ok then floor = (tonumber(value) or 0) + Cleaner.settings.releaseMargin end
    end
    return math.max(Cleaner.settings.radius, floor)
end

function Cleaner.farFrom(position, list, radius)
    local px, py = tonumber(position.x), tonumber(position.y)
    if px == nil or py == nil then return false end
    local limit = radius * radius
    for _, p in ipairs(list) do
        local dx, dy = (tonumber(p.x) or 0) - px, (tonumber(p.y) or 0) - py
        if dx * dx + dy * dy < limit then return false end
    end
    return true
end

function Cleaner.engaged(actor)
    local population = ProjectALife.Population
    if population ~= nil and type(population.engaged) == "function" then return population.engaged(actor) == true end
    return actor.activity == "combat"
end

function Cleaner.protectedWhy(actor, memory, now)
    if actor.lifecycle ~= "active" and actor.lifecycle ~= "dormant" then return "lifecycle" end
    local edge = ProjectALife.TowerWarEdge
    if edge ~= nil and edge.towerId(actor.factionId) and edge.on("towerwar_allfloors") then return "towerWar" end
    for _, key in ipairs(Cleaner.settings.protectedKeys) do
        local value = memory[key]
        if value ~= nil and value ~= false then return key end
    end
    if Cleaner.questKept(memory) then return "quest_giver" end
    if Cleaner.recruitKept(actor) then return "recruit" end
    if (tonumber(memory.talkHoldUntilMs) or 0) >= now then return "talking" end
    if Cleaner.engaged(actor) then return "combat" end
    return nil
end

function Cleaner.questKept(memory)
    local board = ProjectALife.TaskBoard
    local world = board ~= nil and board.world or nil
    return world ~= nil and type(world.kept) == "function" and world.kept(memory) == true
end

function Cleaner.recruitKept(actor)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("recruit_keep") ~= true then return false end
    local registry = Cleaner.registry()
    return registry ~= nil and type(registry.residentLike) == "function" and registry.residentLike(actor) ~= nil
end

function Cleaner.scan(now, list)
    local st, s = Cleaner.state, Cleaner.settings
    local registry, order = Cleaner.registry(), Cleaner.order()
    if registry == nil then return end
    if st.cycle == nil then st.cycle = { groups = {}, list = {}, seen = {} } end
    local cycle, radius = st.cycle, Cleaner.radius()
    local last = math.min(#order, st.cursor + s.scanBatch - 1)
    for index = st.cursor, last do
        local uid = order[index]
        local actor = registry.peek(uid)
        if actor ~= nil and actor.lifecycle ~= "dead" then
            Cleaner.metrics.scanned = Cleaner.metrics.scanned + 1
            local memory = type(actor.memory) == "table" and actor.memory or {}
            local gid = memory.groupId ~= nil and tostring(memory.groupId) or ("solo:" .. tostring(uid))
            local group = cycle.groups[gid]
            if group == nil then
                group = { id = gid, uids = {}, ok = true }
                cycle.groups[gid] = group
                cycle.list[#cycle.list + 1] = group
            end
            group.uids[#group.uids + 1] = uid
            cycle.seen[uid] = true
            local why = Cleaner.protectedWhy(actor, memory, now)
            if why ~= nil then
                Cleaner.protectedBy[why] = (Cleaner.protectedBy[why] or 0) + 1
                Cleaner.metrics.protectedActors = Cleaner.metrics.protectedActors + 1
                group.ok = false
                st.farSince[uid] = nil
            elseif type(actor.worldPosition) ~= "table" or not Cleaner.farFrom(actor.worldPosition, list, radius) then
                group.ok = false
                st.farSince[uid] = nil
            else
                if st.farSince[uid] == nil then st.farSince[uid] = now end
                if now - st.farSince[uid] < s.dwellMs then group.ok = false end
            end
        end
    end
    st.cursor = last + 1
    if st.cursor > #order then Cleaner.finishCycle() end
end

function Cleaner.finishCycle()
    local st = Cleaner.state
    local cycle = st.cycle
    if cycle ~= nil then
        for uid in pairs(st.farSince) do
            if cycle.seen[uid] ~= true then st.farSince[uid] = nil end
        end
        local limit = ProjectALife.SquadLedger ~= nil and ProjectALife.SquadLedger.settings.membersMaximum or 6
        for _, group in ipairs(cycle.list) do
            Cleaner.metrics.groups = Cleaner.metrics.groups + 1
            if group.ok then
                if #group.uids > limit then
                    Cleaner.metrics.tooBig = Cleaner.metrics.tooBig + 1
                elseif #st.queue < Cleaner.settings.queueMax then
                    st.queue[#st.queue + 1] = group
                end
            end
        end
    end
    st.cycle, st.cursor = nil, 1
    Cleaner.metrics.passes = Cleaner.metrics.passes + 1
end

function Cleaner.copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, inner in pairs(value) do out[key] = Cleaner.copy(inner) end
    return out
end

function Cleaner.memberRow(index, actor, gid)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local state = type(memory.shellState) == "table" and Cleaner.copy(memory.shellState) or nil
    local health = 100
    if state ~= nil and tonumber(state.health) ~= nil then
        health = tonumber(state.health) * 100 / math.max(1, tonumber(state.maximumHealth) or 100)
    end
    return { profileId = tostring(actor.profileId or "?"), health = health,
        identitySeed = memory.identitySeed or actor.uid or (gid .. ":member:" .. index),
        shellState = state, name = memory.name }
end

function Cleaner.stow(group, now, hours)
    local ledger, registry = ProjectALife.SquadLedger, Cleaner.registry()
    if ledger == nil or registry == nil then return nil, "no_ledger" end
    local list, radius = Cleaner.players(), Cleaner.radius()
    if #list == 0 then return nil, "no_players" end
    local rows, uids, leader = {}, {}, nil
    local sx, sy = 0, 0
    for index, uid in ipairs(group.uids) do
        local actor = registry.peek(uid)
        if actor == nil then return nil, "member_gone" end
        local memory = type(actor.memory) == "table" and actor.memory or {}
        local why = Cleaner.protectedWhy(actor, memory, now)
        if why ~= nil then return nil, "protected_" .. why end
        local position = actor.worldPosition
        if type(position) ~= "table" or not Cleaner.farFrom(position, list, radius) then return nil, "player_near" end
        rows[index], uids[index] = Cleaner.memberRow(index, actor, group.id), uid
        sx, sy = sx + (tonumber(position.x) or 0), sy + (tonumber(position.y) or 0)
        leader = leader or actor
    end
    local count = #rows
    if count == 0 then return nil, "empty" end
    local x, y = sx / count, sy / count
    local graph, node = ProjectALife.RoadGraph, nil
    if graph ~= nil and graph.built == true and type(graph.nearest) == "function" then node = graph.nearest(x, y) end
    local catalog = ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(leader.factionId) or nil
    local name = type(faction) == "table" and type(faction.general) == "table" and faction.general.name or tostring(leader.factionId or "Crew")
    local squad, reason = ledger.adopt({
        name = name .. " " .. (type(ledger.nextSuffix) == "function" and ledger.nextSuffix() or "S"),
        factionId = leader.factionId, x = x, y = y, nodeId = node, homeNodeId = node, members = rows,
        task = { kind = "rest", label = "resting", dest = node, assignedHours = hours, untilHours = hours + 6, stationary = true },
        foundedHours = hours, decisionDueHours = hours + 6, adoptedGroupId = group.id, lastSimulatedHours = hours,
    }, uids)
    if squad == nil then return nil, tostring(reason) end
    return squad, #rows
end

function Cleaner.stowSlice(now, hours)
    local st, s = Cleaner.state, Cleaner.settings
    if now - st.windowAt >= 1000 then st.windowAt, st.windowCount = now, 0 end
    local group = st.queue[1]
    if group == nil then return 0 end
    if st.windowCount > 0 and st.windowCount + #group.uids > s.stowPerSecond then return 0 end
    table.remove(st.queue, 1)
    local squad, detail = Cleaner.stow(group, now, hours)
    if squad == nil then
        Cleaner.metrics.refused = Cleaner.metrics.refused + 1
        Cleaner.refusedBy[detail] = (Cleaner.refusedBy[detail] or 0) + 1
        st.lastReason = tostring(detail)
        return 0
    end
    st.windowCount = st.windowCount + detail
    Cleaner.metrics.stowedGroups = Cleaner.metrics.stowedGroups + 1
    Cleaner.metrics.stowedActors = Cleaner.metrics.stowedActors + detail
    for _, uid in ipairs(group.uids) do st.farSince[uid] = nil end
    st.lastReason = "stowed"
    Cleaner.say("stow", "stowed " .. tostring(detail) .. " far from every player into " .. tostring(squad.id)
        .. " (" .. tostring(Cleaner.metrics.stowedActors) .. " so far)")
    return detail
end

function Cleaner.busy()
    if type(Cleaner.adapters.busy) == "function" then return Cleaner.adapters.busy() == true end
    local slice = ProjectALife.TickSlice
    return slice ~= nil and type(slice.spent) == "function" and slice.spent() >= slice.sliceMs()
end

function Cleaner.tick(now, hours)
    now = tonumber(now) or Cleaner.clock()
    if not Cleaner.allowed(now) then
        Cleaner.metrics.noops = Cleaner.metrics.noops + 1
        return 0
    end
    local st = Cleaner.state
    if now - st.runAt < Cleaner.settings.scanEveryMs then return 0 end
    st.runAt = now
    if Cleaner.busy() then
        Cleaner.metrics.busy = Cleaner.metrics.busy + 1
        return 0
    end
    local list = Cleaner.players()
    if #list == 0 then return 0 end
    if #st.queue > 0 then return Cleaner.stowSlice(now, tonumber(hours) or 0) end
    Cleaner.scan(now, list)
    return 0
end

function Cleaner.counts(map)
    local parts = {}
    for key, value in pairs(map) do parts[#parts + 1] = tostring(key) .. ":" .. tostring(value) end
    table.sort(parts)
    return #parts > 0 and table.concat(parts, ";") or "-"
end

function Cleaner.qaLine()
    local m, st = Cleaner.metrics, Cleaner.state
    local map = ProjectALife.MapCompat
    local profile = map ~= nil and type(map.profile) == "function" and map.profile() or nil
    return "FarCleaner on=" .. tostring(st.gateOn) .. " profile=" .. tostring(profile ~= nil and profile.id or "none")
        .. " passes=" .. m.passes .. " scanned=" .. m.scanned .. " groups=" .. m.groups .. " queued=" .. #st.queue
        .. " stowedGroups=" .. m.stowedGroups .. " stowedActors=" .. m.stowedActors .. " refused=" .. m.refused
        .. " busy=" .. m.busy .. " tooBig=" .. m.tooBig .. " noops=" .. m.noops
        .. " last=" .. tostring(st.lastReason) .. " refusedBy{" .. Cleaner.counts(Cleaner.refusedBy)
        .. "} protectedBy{" .. Cleaner.counts(Cleaner.protectedBy) .. "}"
end

function Cleaner.summary()
    local map = ProjectALife.MapCompat
    local profile = map ~= nil and type(map.profile) == "function" and map.profile() or nil
    return { on = Cleaner.state.gateOn == true, profile = profile ~= nil and profile.id or "none",
        groups = Cleaner.metrics.stowedGroups, actors = Cleaner.metrics.stowedActors }
end

return Cleaner
