require "ProjectALife/World/ALifeRoadGraph"
require "ProjectALife/Offline/ALifeSquadLedger"
require "ProjectALife/Core/ALifeTelemetry"
require "ProjectALife/World/ALifeWorldPressure"
require "ProjectALife/World/ALifeEncounters"
require "ProjectALife/Records/ALifeFactionSpawnRules"
require "ProjectALife/Outposts/ALifeOutpostRegistry"

ProjectALife = ProjectALife or {}

local Graph = ProjectALife.RoadGraph
local Ledger = ProjectALife.SquadLedger
local Telemetry = ProjectALife.Telemetry

local Assassins = {
    adapters = {},
    settings = {
        gapHours = 0,
        minDay = 7,
        firstHours = 6,
        retryHours = 0.5,
        huntHours = 6,
        intelHours = 12,
        refreshHours = 24,
        siteBudget = 32,
        squadBudget = 500,
        dispatchBatch = 4,
        observationMs = 30000,
        probeEveryMs = 5000,
        probeQueries = 4,
        probePairs = 32,
        observeTiles = 60,
        moveTiles = 40,
        busyTiles = 250,
        maxMembers = 4,
        maxReaims = 1,
        maxPlayers = 4,
        pool = 3,
    },
    state = { retry = {}, why = {}, probeAtMs = -math.huge, probeCursor = 1, siteCursor = 1 },
    metrics = { ticks = 0, dispatched = 0, arrived = 0, reaimed = 0, dropped = 0, forced = 0, refreshes = 0,
        refreshMisses = 0, siteChecks = 0, siteCooldowns = 0, droppedBy = {}, refusedBy = {} },
}
ProjectALife.Assassins = Assassins

local function director()
    return ProjectALife.OfflineDirector
end

local function emit(category, fields)
    if Telemetry ~= nil and type(Telemetry.emit) == "function" then
        pcall(Telemetry.emit, category, fields)
    end
end

local function hourOfDay()
    local offline = director()
    if offline ~= nil and type(offline.adapters) == "table" and type(offline.adapters.hourOfDay) == "function" then
        return offline.adapters.hourOfDay()
    end
    if type(getGameTime) ~= "function" then return 12 end
    local time = getGameTime()
    if time == nil or type(time.getHour) ~= "function" then return 12 end
    return tonumber(time:getHour()) or 12
end

local function roll()
    local offline = director()
    if offline ~= nil and type(offline.adapters) == "table" and type(offline.adapters.roll) == "function" then
        return offline.adapters.roll()
    end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    if type(ZombRand) == "function" then return ZombRand(1000000) / 1000000 end
    return 1
end

local function distance(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function Assassins.configure(adapters)
    Assassins.adapters = type(adapters) == "table" and adapters or {}
    local gap = tonumber(Assassins.adapters.gapHours)
    if gap == nil or gap ~= gap then gap = 0 end
    Assassins.settings.gapHours = math.max(0, math.min(168, math.floor(gap)))
    Assassins.state = { retry = {}, why = {}, probeAtMs = -math.huge, probeCursor = 1, siteCursor = 1 }
    Assassins.fallback = nil
    return true
end

function Assassins.reset()
    Assassins.state = { retry = {}, why = {}, probeAtMs = -math.huge, probeCursor = 1, siteCursor = 1 }
    Assassins.metrics = { ticks = 0, dispatched = 0, arrived = 0, reaimed = 0, dropped = 0, forced = 0, refreshes = 0,
        refreshMisses = 0, siteChecks = 0, siteCooldowns = 0, droppedBy = {}, refusedBy = {} }
    return true
end

function Assassins.bucket()
    if type(Assassins.adapters.store) == "function" then
        local supplied = Assassins.adapters.store()
        if type(supplied) == "table" then
            if type(supplied.last) ~= "table" then supplied.last = {} end
            if type(supplied.sites) ~= "table" then supplied.sites = {} end
            return supplied
        end
    end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.bucket) == "function" then
        local value = persistence.bucket("assassins", { last = {} })
        if type(value) == "table" then
            if type(value.last) ~= "table" then value.last = {} end
            if type(value.sites) ~= "table" then value.sites = {} end
            return value
        end
    end
    if Assassins.fallback == nil then Assassins.fallback = { last = {}, sites = {} } end
    return Assassins.fallback
end

function Assassins.touch()
    if type(Assassins.adapters.touch) == "function" then
        Assassins.adapters.touch()
        return
    end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function Assassins.darkAt(hour)
    local encounters = ProjectALife.Encounters
    local definition = encounters ~= nil and type(encounters.get) == "function" and encounters.get("assassination") or nil
    if definition == nil then return false end
    return encounters.timeAllowed(definition, hour) == true
end

function Assassins.note(why)
    local refused = Assassins.metrics.refusedBy
    refused[why] = (refused[why] or 0) + 1
end

function Assassins.siteReady(row, hours)
    local ready = tonumber(row.readyHours) or math.huge
    if tonumber(row.lastHours) ~= nil then ready = row.lastHours + Assassins.settings.gapHours end
    return hours >= ready
end

function Assassins.sameFaction(site, q)
    return site.factionId == q.factionId
end

function Assassins.sitesFor(hours)
    local registry = ProjectALife.OutpostRegistry
    local world = registry.storageForProps()
    if type(world) ~= "table" then return {} end
    local store, settings = Assassins.bucket(), Assassins.settings
    if store.siteMigrated ~= true then
        local untilHours, count = hours, 0
        for _, stamp in pairs(store.last) do
            count = count + 1
            local at = tonumber(stamp)
            if at ~= nil and at == at then
                if at > hours then at = hours end
                untilHours = math.max(untilHours, at + settings.gapHours)
            end
            if count >= settings.siteBudget then untilHours = math.max(untilHours, hours + settings.gapHours); break end
        end
        store.legacyUntilHours, store.siteMigrated = untilHours, true
        Assassins.touch()
    end
    local order, result = world.order, {}
    local total, cursor = #order, Assassins.state.siteCursor
    if total == 0 then return result end
    cursor = math.max(1, math.min(total, tonumber(cursor) or 1))
    for _ = 1, math.min(total, settings.siteBudget) do
        local site = world.sites[order[cursor]]
        cursor = cursor % total + 1
        Assassins.metrics.siteChecks = Assassins.metrics.siteChecks + 1
        if type(site) == "table" and (site.state == "built" or site.state == "garrisoned")
                and type(site.id) == "string" and type(site.factionId) == "string" then
            local own = store.sites[site.id]
            if type(own) ~= "table" then own = {}; store.sites[site.id] = own end
            local row = own[site.factionId]
            if type(row) ~= "table" then
                local ready = math.max(hours + math.min(settings.firstHours, settings.gapHours), tonumber(store.legacyUntilHours) or hours)
                for _, previous in pairs(own) do
                    if type(previous) == "table" then
                        ready = math.max(ready, tonumber(previous.readyHours) or hours,
                            (tonumber(previous.lastHours) or (hours - settings.gapHours)) + settings.gapHours)
                    end
                end
                row = { readyHours = ready }; own[site.factionId] = row
                Assassins.touch()
            end
            local last = tonumber(row.lastHours)
            local ready = tonumber(row.readyHours) or (hours + settings.gapHours)
            if last ~= nil then ready = last + settings.gapHours end
            if ready ~= ready or math.abs(ready) == math.huge or (last ~= nil and (last ~= last or last > hours)) then
                row.lastHours, row.readyHours, ready = nil, hours + settings.gapHours, hours + settings.gapHours
                Assassins.touch()
            end
            if Assassins.siteReady(row, hours) then
                result[#result + 1] = { id = site.id, factionId = site.factionId, x = site.x, y = site.y, ready = true }
            else
                result[#result + 1] = { id = site.id, factionId = site.factionId, x = site.x, y = site.y, ready = false }
                Assassins.metrics.siteCooldowns = Assassins.metrics.siteCooldowns + 1
            end
        end
    end
    Assassins.state.siteCursor = cursor
    return result
end

function Assassins.siteFor(q, sites)
    local picked, best, known = nil, math.huge, false
    for _, site in ipairs(sites) do
        if site.factionId == q.factionId then known = true end
        if Assassins.sameFaction(site, q) and site.ready == true then
            local dx, dy = q.x - (tonumber(site.x) or 0), q.y - (tonumber(site.y) or 0)
            local d = dx * dx + dy * dy
            if d < best or (d == best and (picked == nil or site.id < picked.id)) then picked, best = site, d end
        end
    end
    return picked, known
end

function Assassins.refresh(q, hours)
    local task = q.task
    if type(task) ~= "table" or task.kind ~= "assassin" or task.forced == true then return false end
    local at = tonumber(task.refreshHours)
    if at == nil then return false end
    if hours < at then task.refreshHours = hours; return false end
    if hours - at < Assassins.settings.refreshHours then return false end
    task.refreshHours = hours
    local lead = Assassins.intelFor(task.playerKey, task.sourceFactionId, hours)
    local newer = lead ~= nil and ((tonumber(lead.hours) or -math.huge) > (tonumber(task.intelHours) or math.huge)
        or (lead.hours == task.intelHours and (tonumber(lead.stampMs) or -math.huge) > (tonumber(task.intelStampMs) or math.huge)))
    if lead == nil or not newer then
        Assassins.metrics.refreshMisses = Assassins.metrics.refreshMisses + 1
        return false
    end
    task.intelHours, task.intelStampMs = lead.hours, lead.stampMs
    task.targetX, task.targetY, task.targetZ = lead.x, lead.y, tonumber(lead.z) or 0
    if task.phase == "travel" then
        local offline = director()
        local speed = math.max(1, tonumber(offline.settings.travelTilesPerHour) or 150)
        task.fromX, task.fromY, task.assignedHours = q.x, q.y, hours
        task.untilHours = hours + math.max(offline.settings.approachMinHours, distance(q.x, q.y, lead.x, lead.y) / speed)
        task.intelUntilHours = lead.hours + Assassins.settings.intelHours
    else
        task.fix = { x = lead.x, y = lead.y, z = tonumber(lead.z) or 0, key = task.knowledgeKey or task.playerKey,
            source = "last_seen", searches = 0 }
    end
    Assassins.metrics.refreshes = Assassins.metrics.refreshes + 1
    return true
end

function Assassins.refreshRendered(q)
    local registry, knowledge = ProjectALife.ActorRegistry, ProjectALife.Knowledge
    if registry ~= nil and type(registry.read) == "function" and knowledge ~= nil
            and type(knowledge.crewKey) == "function" and type(knowledge.fixes) == "table" then
        for index = 1, math.min(#(q.renderedUids or {}), Assassins.settings.maxMembers) do
            local record = registry.read(q.renderedUids[index])
            if record ~= nil then knowledge.fixes[knowledge.crewKey(record)] = nil end
        end
    end
    local render = ProjectALife.RenderProtocol
    if render ~= nil and type(render.refreshTask) == "function" then render.refreshTask(q) end
end

function Assassins.refreshHunts(hours)
    local checked = 0
    Ledger.eachLive(function(q)
        checked = checked + 1
        local task = q.task
        if type(task) == "table" and task.kind == "assassin" and task.phase == "hunt"
                and task.forced ~= true and hours < (tonumber(task.untilHours) or 0)
                and (tonumber(task.refreshHours) == nil or hours < task.refreshHours
                    or hours - task.refreshHours >= Assassins.settings.refreshHours) then
            local changed = false
            local updated = Ledger.update(q.id, q.revision, function(fresh) changed = Assassins.refresh(fresh, hours) end)
            if changed and updated ~= nil and updated.state == "rendered" then Assassins.refreshRendered(updated) end
        end
        if checked >= Assassins.settings.squadBudget then return false end
    end)
end

function Assassins.qa()
    local store, sites = Assassins.bucket(), {}
    local count = 0
    for id, factions in pairs(store.sites) do
        for factionId, row in pairs(factions) do
            if type(row) == "table" then
                sites[#sites + 1] = { siteId = id, factionId = factionId, lastHours = row.lastHours, readyHours = row.readyHours }
                count = count + 1
                if count >= Assassins.settings.siteBudget then return { metrics = Assassins.metrics, sites = sites } end
            end
        end
    end
    return { metrics = Assassins.metrics, sites = sites }
end

function Assassins.intelFor(key, factionId, hours)
    local store = Assassins.bucket()
    local own = type(store.intel) == "table" and store.intel[key] or nil
    local lead = type(own) == "table" and own[factionId] or nil
    if type(lead) ~= "table" then return nil end
    local at = tonumber(lead.hours)
    local x, y = tonumber(lead.x), tonumber(lead.y)
    local window = Assassins.settings.intelHours
    local hunt = ProjectALife.WorldHunt
    if hunt ~= nil then window = hunt.intelHours(window) end
    if at == nil or at ~= at or hours < at or hours - at > window
            or x == nil or x ~= x or math.abs(x) == math.huge
            or y == nil or y ~= y or math.abs(y) == math.huge then return nil end
    return lead
end

function Assassins.boundObserver(record, now)
    local watchdog = ProjectALife.Watchdog
    local bindings = watchdog ~= nil and watchdog.bindings or nil
    local binding = type(bindings) == "table" and bindings[record.uid] or nil
    if type(binding) ~= "table" or record.generation == nil or binding.generation ~= record.generation then return nil end
    local shell = binding.shell
    if shell == nil or type(shell.isDead) ~= "function" or shell:isDead()
            or type(shell.hasModData) ~= "function" or not shell:hasModData()
            or type(shell.getModData) ~= "function" or type(shell.CanSee) ~= "function"
            or type(shell.getForwardDirection) ~= "function" then return nil end
    local data = shell:getModData()
    if type(data) ~= "table" or data.ProjectALifeUID ~= record.uid
            or tonumber(data.ProjectALifeGeneration) ~= record.generation then return nil end
    if type(isServer) == "function" and isServer() == true then
        local executor = ProjectALife.Executor
        local reports = executor ~= nil and executor.lastReportAtMs or nil
        local at = type(reports) == "table" and tonumber(reports[record.uid]) or nil
        if type(shell.getOwnerPlayer) ~= "function" or binding.reportOwner == nil
                or shell:getOwnerPlayer() ~= binding.reportOwner or at == nil or now < at
                or now - at > Assassins.settings.probeEveryMs * 2 then return nil end
    end
    return shell
end

function Assassins.observedPoint(record, shell, target)
    local perception = ProjectALife.Perception
    if perception == nil or type(perception.inView) ~= "function"
            or type(perception.actorAwarenessOk) ~= "function" or type(perception.playerInSightRange) ~= "function"
            or type(shell.getX) ~= "function" or type(shell.getY) ~= "function" or type(shell.getZ) ~= "function"
            or type(target.getX) ~= "function" or type(target.getY) ~= "function" or type(target.getZ) ~= "function" then return nil end
    local x, y, z = tonumber(target:getX()), tonumber(target:getY()), tonumber(target:getZ())
    local sx, sy, sz = tonumber(shell:getX()), tonumber(shell:getY()), tonumber(shell:getZ())
    if x == nil or y == nil or z == nil or sx == nil or sy == nil or sz == nil
            or x ~= x or y ~= y or z ~= z or sx ~= sx or sy ~= sy or sz ~= sz
            or math.floor(z) ~= math.floor(sz) then return nil end
    local flat = (x - sx) ^ 2 + (y - sy) ^ 2
    if flat > Assassins.settings.observeTiles ^ 2 then return nil end
    local forward = shell:getForwardDirection()
    if forward == nil or type(forward.getX) ~= "function" or type(forward.getY) ~= "function" then return nil end
    local fx, fy = tonumber(forward:getX()), tonumber(forward:getY())
    if fx == nil or fy == nil or fx ~= fx or fy ~= fy or fx * fx + fy * fy < 0.001 then return nil end
    if not perception.inView(shell, target, 180) or not perception.actorAwarenessOk(record, shell, target, flat)
            or not perception.playerInSightRange(record, target, math.sqrt(flat)) then return nil end
    return { x = x, y = y, z = z }
end

function Assassins.probeIntel(hours, records, online, store, now)
    if type(isClient) == "function" and isClient() == true
            and not (type(isServer) == "function" and isServer() == true) then return false end
    local state, settings = Assassins.state, Assassins.settings
    if now >= state.probeAtMs and now - state.probeAtMs < settings.probeEveryMs then return false end
    state.probeAtMs = now
    local locator, perception = ProjectALife.PlayerLocator, ProjectALife.Perception
    if #records == 0 or locator == nil or type(locator.list) ~= "function" or perception == nil
            or type(perception.visible) ~= "function" or type(instanceof) ~= "function" then return false end
    local bodies = {}
    for _, target in ipairs(locator.list()) do
        if #bodies >= settings.maxPlayers then break end
        if target ~= nil and instanceof(target, "IsoPlayer") and type(target.getUsername) == "function" then
            local key = tostring(target:getUsername())
            if online[key] then bodies[#bodies + 1] = { body = target, key = key } end
        end
    end
    if #bodies == 0 then return false end
    local total, queries, changed = #records * #bodies, 0, false
    local cursor = math.max(1, tonumber(state.probeCursor) or 1)
    for _ = 1, math.min(total, settings.probePairs) do
        local index = (cursor - 1) % total
        local record, target = records[1 + math.floor(index / #bodies)], bodies[1 + index % #bodies]
        cursor = 1 + (index + 1) % total
        local bound, shell = pcall(Assassins.boundObserver, record, now)
        if bound and shell ~= nil then
            local prepared, point = pcall(Assassins.observedPoint, record, shell, target.body)
            if prepared and point ~= nil then
                queries = queries + 1
                local ok, seen = pcall(perception.visible, shell, target.body)
                if ok and seen == true and now >= (tonumber(perception.sightFaultUntilMs) or -math.huge) then
                    local own = store.intel[target.key]
                    if type(own) ~= "table" then own = {}; store.intel[target.key] = own end
                    own[record.factionId] = { x = point.x, y = point.y, z = point.z,
                        hours = hours, stampMs = now, source = "last_seen" }
                    changed = true
                end
                if queries >= settings.probeQueries then break end
            end
        end
    end
    state.probeCursor = cursor
    return changed
end

function Assassins.refreshIntel(hours, players)
    local registry, perception, tactics = ProjectALife.ActorRegistry, ProjectALife.Perception, ProjectALife.SquadTactics
    if registry == nil or type(registry.each) ~= "function" or type(getTimestampMs) ~= "function" then return end
    local now, online = getTimestampMs(), {}
    for index = 1, math.min(#players, Assassins.settings.maxPlayers) do
        local key = players[index].key
        if type(key) == "string" and key ~= "" then online[key] = true end
    end
    local store, changed, records = Assassins.bucket(), false, {}
    if type(store.intel) ~= "table" then store.intel = {} end
    for key, own in pairs(store.intel) do
        if type(own) == "table" then
            local kept = false
            for factionId in pairs(own) do
                if not online[key] and Assassins.intelFor(key, factionId, hours) == nil then own[factionId] = nil; changed = true end
                if own[factionId] ~= nil then kept = true end
            end
            if not kept then store.intel[key] = nil; changed = true end
        else store.intel[key] = nil; changed = true end
    end
    registry.each(function(record)
        if record.lifecycle ~= "active" or record.uid == nil or record.factionId == nil then return end
        records[#records + 1] = record
        local contacts = {
            perception ~= nil and type(perception.engagements) == "table" and perception.engagements[record.uid] or false,
            perception ~= nil and type(perception.lastKnown) == "table" and perception.lastKnown[record.uid] or false,
            tactics ~= nil and type(tactics.assists) == "table" and tactics.assists[record.uid] or false,
        }
        for _, contact in ipairs(contacts) do
            local target = type(contact) == "table" and contact.target or nil
            local stamp = type(contact) == "table" and tonumber(contact.atMs) or nil
            if target ~= nil and contact.kind == "player" and type(target.getUsername) == "function"
                    and type(instanceof) == "function" and instanceof(target, "IsoPlayer") == true
                    and (contact.factionId == nil or contact.factionId == record.factionId)
                    and stamp ~= nil and stamp == stamp and now >= stamp and now - stamp <= Assassins.settings.observationMs then
                local key = tostring(target:getUsername())
                local point = type(contact.position) == "table" and contact.position or contact
                local x, y = tonumber(point.x), tonumber(point.y)
                if online[key] and x ~= nil and x == x and math.abs(x) < math.huge
                        and y ~= nil and y == y and math.abs(y) < math.huge then
                    local own = store.intel[key]
                    if type(own) ~= "table" then own = {}; store.intel[key] = own end
                    local prior = own[record.factionId]
                    if type(prior) ~= "table" or stamp > (tonumber(prior.stampMs) or -math.huge) then
                        own[record.factionId] = { x = x, y = y, z = tonumber(point.z) or 0,
                            hours = hours, stampMs = stamp, source = "last_seen" }
                        changed = true
                    end
                end
            end
        end
    end)
    if Assassins.probeIntel(hours, records, online, store, now) then changed = true end
    if changed then Assassins.touch() end
end

function Assassins.hostileTo(key, factionId, faction)
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.statusFor) == "function" then
        local ok, status = pcall(reputation.statusFor, key, factionId)
        if ok and type(status) == "string" then return status == "hostile" end
    end
    return ProjectALife.FactionSpawnRules.hostile(faction) == true
end

function Assassins.eligible(q, hours, key, forced, standingKey)
    local offline = director()
    if q.expedition ~= nil or q.expeditionReservedFor ~= nil then return false end
    if q.state ~= "offline" or q.revenge ~= nil or q.homeOutpostId ~= nil or q.plan ~= nil
            or q.stagePending ~= nil or q.releasePending ~= nil then return false end
    local count = type(q.members) == "table" and #q.members or 0
    if count < 1 or (not forced and count > Assassins.settings.maxMembers) then return false end
    local kind = type(q.task) == "table" and q.task.kind or nil
    if kind == "revenge" or kind == "reinforce" or kind == "withdraw" or kind == "drift" or kind == "assassin" then
        return false
    end
    if offline.activityOwned(q) then return false end
    local locks = ProjectALife.RegionLocks
    if locks ~= nil and type(locks.locked) == "function" and locks.locked(q.x, q.y) then return false end
    if forced then return true end
    if type(Ledger.raidOnly) == "function" and Ledger.raidOnly(q.factionId) then return false end
    local rules, catalog = ProjectALife.FactionSpawnRules, ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(q.factionId) or nil
    if type(faction) ~= "table" or type(faction.spawn) ~= "table" or not rules.hostileAllowed() then return false end
    local allowed = rules.encounters(faction.spawn, hours / 24)
    if not (allowed.roamer or allowed.scavenger_crew or allowed.assassination) then return false end
    return Assassins.hostileTo(standingKey or key, q.factionId, faction)
end

function Assassins.busy(key, px, py, hours)
    local found = false
    Ledger.eachLive(function(q)
        local task = q.task
        if type(task) ~= "table" or task.playerKey ~= key then return end
        if task.kind == "revenge" then
            found = true
        elseif task.kind == "assassin" then
            found = task.phase ~= "hunt" or q.state ~= "offline" or hours < (tonumber(task.untilHours) or 0)
        end
        if found then return false end
    end)
    if found then return true end
    local raid = ProjectALife.RaidDirector
    local active = raid ~= nil and raid.state or nil
    if type(active) == "table" and (active.targetUsername == nil or tostring(active.targetUsername) == key) then
        return true
    end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.each) ~= "function" then return false end
    local reach = Assassins.settings.busyTiles
    registry.each(function(record)
        if found or record.lifecycle == "dead" then return end
        local memory = record.memory
        if type(memory) ~= "table" then return end
        local kind = tostring(memory.encounterKind or "")
        if kind ~= "assassination" and kind ~= "raid" and kind ~= "fullscale_raid" then return end
        local named = memory.targetUsername
        if named ~= nil then
            found = tostring(named) == key
            return
        end
        local at = record.worldPosition
        if type(at) == "table" and distance(tonumber(at.x) or 0, tonumber(at.y) or 0, px, py) <= reach then
            found = true
        end
    end)
    return found
end

function Assassins.order(player, key, hours, forced, sites, candidates)
    local offline = director()
    local settings = Assassins.settings
    if not forced and (type(player.key) ~= "string" or player.key == "" or player.key ~= key) then return false, "no_identity" end
    local px, py = tonumber(player.x), tonumber(player.y)
    if px == nil or py == nil then return false, "no_position" end
    if not forced then
        local pressure = ProjectALife.WorldPressure
        if pressure ~= nil and type(pressure.hostileSaturated) == "function" and pressure.hostileSaturated() then
            return false, "saturated"
        end
        if Assassins.busy(key, px, py, hours) then return false, "busy" end
    end
    local reach = offline.approachReach()
    local speed = math.max(1, tonumber(offline.settings.travelTilesPerHour) or 150)
    local floor = forced and 0 or offline.settings.approachMinTiles
    local now = hourOfDay()
    if not forced then sites = sites or Assassins.sitesFor(hours) end
    local found, known, crowded, siteKnown, checks = {}, false, false, false, 0
    local wctx = {}
    local function visit(q)
        checks = checks + 1
        if checks > settings.squadBudget then return false end
        local lead
        if forced then lead = { x = px, y = py, z = tonumber(player.z) or 0 }
        else lead = Assassins.intelFor(key, q.factionId, hours) end
        if lead == nil then return end
        known = true
        local site, sameFaction
        if not forced then site, sameFaction = Assassins.siteFor(q, sites); siteKnown = siteKnown or sameFaction end
        if not forced and site == nil then return end
        local pressure = ProjectALife.WorldPressure
        if not forced and pressure ~= nil and type(pressure.crowded) == "function" and pressure.crowded(lead.x, lead.y, hours) then
            crowded = true
            return
        end
        local d = distance(tonumber(q.x) or 0, tonumber(q.y) or 0, lead.x, lead.y)
        if d >= floor and d <= reach and Assassins.eligible(q, hours, key, forced, player.repKey) then
            local travel = math.max(offline.settings.approachMinHours, d / speed)
            local band
            local hunt = ProjectALife.WorldHunt
            local gated = hunt ~= nil and not forced and hunt.active()
            if gated then
                band = hunt.gate(wctx, player, key, q.factionId, site, lead, hours)
                if band == "lone" and #q.members > ProjectALife.WorldData.data.lone.maxMembers then
                    band = nil
                    wctx.loneSkips = (wctx.loneSkips or 0) + 1
                end
            end
            if forced or ((not gated or band ~= nil) and Assassins.darkAt((now + travel) % 24)) then
                found[#found + 1] = { id = q.id, d = d, travel = travel, lead = lead, site = site, band = band }
            end
        end
    end
    if type(candidates) == "table" and not forced then
        for _, id in ipairs(candidates) do
            local q = Ledger.peek(id)
            if q ~= nil and q.state ~= "wiped" then visit(q) end
        end
    else Ledger.eachLive(visit) end
    if #found == 0 then
        if wctx.reason ~= nil then
            ProjectALife.WorldHunt.refused(wctx.reason)
            return false, wctx.reason
        end
        if (wctx.leashSkips or 0) > 0 then
            ProjectALife.WorldHunt.refused("outside_leash")
            return false, "outside_leash"
        end
        if (wctx.loneSkips or 0) > 0 then
            ProjectALife.WorldHunt.refused("no_lone")
            return false, "no_lone"
        end
        if not known and not forced then return false, "no_intel" end
        if crowded then return false, "crowded" end
        if not forced then
            local anyReady = false
            for _, site in ipairs(sites) do if site.ready then anyReady = true; break end end
            if not siteKnown then return false, "no_site" end
            if not anyReady then return false, "site_cooldown" end
        end
        return false, "no_squad"
    end
    table.sort(found, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local pool = math.min(settings.pool, #found)
    local picked = found[1 + math.floor(roll() * pool) % pool]
    local fresh = Ledger.peek(picked.id)
    if fresh == nil then return false, "no_squad" end
    if not forced then
        local source = ProjectALife.OutpostRegistry.read(picked.site.id)
        if source == nil or not Assassins.sameFaction(source, fresh)
                or (source.state ~= "built" and source.state ~= "garrisoned") then return false, "no_site" end
        local own = Assassins.bucket().sites[picked.site.id]
        local row = type(own) == "table" and own[fresh.factionId] or nil
        if type(row) ~= "table" or not Assassins.siteReady(row, hours) then return false, "site_cooldown" end
    end
    local lead = picked.lead
    local z = tonumber(lead.z) or 0
    local updated = Ledger.update(fresh.id, fresh.revision, function(q)
        q.task = { kind = "assassin", phase = "travel", label = "assassins for " .. tostring(key), playerKey = key,
            assignedHours = hours, untilHours = hours + picked.travel, fromX = q.x, fromY = q.y,
            targetX = lead.x, targetY = lead.y, targetZ = z, reaims = 0, stationary = false,
            forced = forced == true, knowledgeKey = player.repKey or key,
            intelUntilHours = not forced and (lead.hours + settings.intelHours) or nil,
            sourceSiteId = picked.site and picked.site.id, sourceFactionId = q.factionId,
            refreshHours = hours, intelHours = lead.hours, intelStampMs = lead.stampMs }
        q.route = {}
        q.legFrom, q.legHours, q.legStartedHours = nil, nil, nil
        q.decisionDueHours = hours + 1e6
        if picked.band ~= nil and picked.site ~= nil then
            ProjectALife.WorldHunt.decorate(q, lead, picked.site, hours, picked.band)
        end
    end)
    if updated == nil then return false, "ledger_conflict" end
    if picked.band ~= nil then ProjectALife.WorldHunt.sent(updated, key, player, hours) end
    if not forced then
        local row = Assassins.bucket().sites[picked.site.id][updated.factionId]
        row.lastHours, row.readyHours = hours, hours + settings.gapHours
        for _, site in ipairs(sites) do if site.id == picked.site.id then site.ready = false end end
        Assassins.touch()
    end
    Assassins.metrics.dispatched = Assassins.metrics.dispatched + 1
    if forced then Assassins.metrics.forced = Assassins.metrics.forced + 1 end
    emit("assassin_dispatched", { squad = updated.id, player = key, distance = math.floor(picked.d),
        hours = math.floor(picked.travel * 10) / 10, forced = forced == true })
    return true, updated.id
end

function Assassins.advance(hours)
    local state, settings = Assassins.state, Assassins.settings
    local job = state.dispatch
    if job == nil then return 0 end
    if settings.gapHours <= 0 or hours < job.hours or hours >= job.expires
            or hours < settings.minDay * 24 or not Assassins.darkAt(hourOfDay()) then
        state.dispatch = nil
        return 0
    end
    local store = Ledger.storage
    if type(store) ~= "table" or type(store.order) ~= "table" then state.dispatch = nil; return 0 end
    local budget, work = settings.dispatchBatch, 0
    while budget > 0 and job.index <= #job.players do
        local player = job.players[job.index]
        local key, candidates = player.key, {}
        while job.cursor <= #store.order and #candidates < budget do
            candidates[#candidates + 1] = store.order[job.cursor]
            job.cursor = job.cursor + 1
        end
        budget = budget - math.max(1, #candidates)
        local ok, why = Assassins.order(player, key, hours, false, job.sites, candidates)
        local done = ok or job.cursor > #store.order or why == "busy" or why == "saturated"
            or why == "no_identity" or why == "no_position"
        if done then
            if ok then
                state.why[key] = nil
                Assassins.touch()
                work = work + 1
            else
                state.retry[key] = hours + settings.retryHours
                Assassins.note(tostring(why))
                if state.why[key] ~= why then
                    state.why[key] = why
                    emit("assassin_refused", { player = key, reason = tostring(why) })
                end
            end
            job.index, job.cursor = job.index + 1, 1
        end
    end
    if job.index > #job.players then state.dispatch = nil end
    return work
end

function Assassins.tick(hours, players)
    local settings = Assassins.settings
    if (tonumber(settings.gapHours) or 0) <= 0 or type(players) ~= "table" or #players == 0 then return 0 end
    Assassins.metrics.ticks = (Assassins.metrics.ticks or 0) + 1
    Assassins.refreshIntel(hours, players)
    Assassins.refreshHunts(hours)
    local sites = Assassins.sitesFor(hours)
    if hours < settings.minDay * 24 or not Assassins.darkAt(hourOfDay()) then return 0 end
    local state = Assassins.state
    if state.dispatch ~= nil then return Assassins.advance(hours) end
    local pending = {}
    for index = 1, math.min(#players, settings.maxPlayers) do
        local player = players[index]
        local key = tostring(player.key or ("player" .. index))
        if hours >= (tonumber(state.retry[key]) or 0) then
            pending[#pending + 1] = { key = key, repKey = player.repKey, x = player.x, y = player.y, z = player.z }
        end
    end
    if #pending > 0 then
        state.dispatch = { players = pending, index = 1, cursor = 1, sites = sites,
            hours = hours, expires = hours + math.max(2, settings.retryHours) }
    end
    return Assassins.advance(hours)
end

function Assassins.force(player)
    local offline = director()
    if offline == nil or type(offline.playerList) ~= "function" then return false, "no_director" end
    local name
    if type(player) == "table" and type(player.key) == "string" then
        name = player.key
    elseif player ~= nil and type(player.getUsername) == "function" then
        name = player:getUsername()
    end
    local entry
    for _, position in ipairs(offline.playerList()) do
        if name == nil or tostring(position.key) == tostring(name) then
            entry = position
            break
        end
    end
    if entry == nil then return false, "no_player" end
    return Assassins.order(entry, tostring(entry.key or "player0"), offline.nowHours(), true)
end

function Assassins.liveOf(key)
    local offline = director()
    for _, position in ipairs(offline.playerList()) do
        if tostring(position.key or "") == key then return position end
    end
    return nil
end

function Assassins.drop(q, hours, why)
    q.nodeId = Graph.nearest(q.x, q.y)
    q.route = {}
    q.legFrom, q.legHours, q.legStartedHours = nil, nil, nil
    q.task = { kind = "idle", label = "idle" }
    q.decisionDueHours = hours
    local metrics = Assassins.metrics
    metrics.dropped = metrics.dropped + 1
    metrics.droppedBy[why] = (metrics.droppedBy[why] or 0) + 1
    emit("assassin_dropped", { squad = q.id, reason = why })
end

function Assassins.land(q, hours, tx, ty, ux, uy)
    local offline = director()
    local task = q.task
    local stop = offline.settings.approachStopTiles
    q.x, q.y = tx - ux * stop, ty - uy * stop
    q.nodeId = Graph.nearest(q.x, q.y)
    q.route = {}
    q.legFrom, q.legHours, q.legStartedHours = nil, nil, nil
    local huntHours = Assassins.settings.huntHours
    if ProjectALife.WorldHunt ~= nil then huntHours = ProjectALife.WorldHunt.huntHours(task, huntHours) end
    local untilHours = hours + huntHours
    q.task = { kind = "assassin", phase = "hunt", label = "assassins hunting " .. tostring(task.playerKey),
        playerKey = task.playerKey, dest = q.nodeId, stationary = true, assignedHours = hours, untilHours = untilHours,
        forced = task.forced == true, intelUntilHours = untilHours,
        sourceSiteId = task.sourceSiteId, sourceFactionId = task.sourceFactionId,
        refreshHours = task.refreshHours, intelHours = task.intelHours, intelStampMs = task.intelStampMs,
        knowledgeKey = task.knowledgeKey,
        fix = { x = tx, y = ty, z = tonumber(task.targetZ) or 0, key = task.knowledgeKey or task.playerKey,
            source = task.forced == true and "dispatch" or "last_seen", searches = 0 } }
    q.decisionDueHours = untilHours
    Assassins.metrics.arrived = Assassins.metrics.arrived + 1
    emit("assassin_arrived", { squad = q.id, player = tostring(task.playerKey), reaims = tonumber(task.reaims) or 0 })
    if ProjectALife.Cars3Server ~= nil then pcall(ProjectALife.Cars3Server.hunterLanded, q, task, tx, ty) end
end

function Assassins.step(q, hours, elapsed)
    local offline, settings, task = director(), Assassins.settings, q.task
    if task.forced ~= true and tonumber(task.refreshHours) == nil then
        Assassins.drop(q, hours, "stale_intel")
        return
    end
    if task.forced ~= true and task.sourceFactionId ~= q.factionId then
        Assassins.drop(q, hours, "faction_changed")
        return
    end
    Assassins.refresh(q, hours)
    local hunt = ProjectALife.WorldHunt
    if hunt ~= nil and task.world ~= nil and hunt.step(q, hours, Assassins) then return end
    local fromX, fromY = tonumber(task.fromX), tonumber(task.fromY)
    local tx, ty = tonumber(task.targetX), tonumber(task.targetY)
    if fromX == nil or fromY == nil or tx == nil or ty == nil then
        Assassins.drop(q, hours, "bad_task")
        return
    end
    local dx, dy = tx - fromX, ty - fromY
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.001 then dx, dy, length = 1, 0, 1 end
    local ux, uy = dx / length, dy / length
    local first, last = tonumber(task.assignedHours) or hours, tonumber(task.untilHours) or hours
    local run = math.max(0, length - offline.settings.approachNearTiles)
    if hours < last then
        local share = math.max(0, math.min(1, (hours - first) / math.max(0.01, last - first)))
        q.x, q.y = fromX + ux * run * share, fromY + uy * run * share
        q.nodeId = nil
        return
    end
    if task.forced ~= true then
        if not Assassins.darkAt(hourOfDay()) then task.untilHours = hours + 1; return end
        return Assassins.land(q, hours, tx, ty, ux, uy)
    end
    local live = Assassins.liveOf(tostring(task.playerKey or ""))
    local lx, ly = live and tonumber(live.x), live and tonumber(live.y)
    if lx == nil or ly == nil then
        Assassins.drop(q, hours, "player_gone")
        return
    end
    if distance(lx, ly, tx, ty) <= settings.moveTiles then
        Assassins.land(q, hours, tx, ty, ux, uy)
        return
    end
    local reaims = tonumber(task.reaims) or 0
    if reaims >= settings.maxReaims then
        Assassins.drop(q, hours, "moved")
        return
    end
    local hx, hy = fromX + ux * run, fromY + uy * run
    local rest = distance(hx, hy, lx, ly)
    if rest > offline.approachReach() * offline.settings.approachSlack then
        Assassins.drop(q, hours, "outrun")
        return
    end
    local speed = math.max(1, tonumber(offline.settings.travelTilesPerHour) or 150)
    q.x, q.y = hx, hy
    q.nodeId = nil
    task.fromX, task.fromY, task.targetX, task.targetY = hx, hy, lx, ly
    task.targetZ = tonumber(live.z) or 0
    task.assignedHours, task.untilHours = hours, hours + math.max(offline.settings.approachMinHours, rest / speed)
    task.reaims = reaims + 1
    Assassins.metrics.reaimed = Assassins.metrics.reaimed + 1
    emit("assassin_reaimed", { squad = q.id, player = tostring(task.playerKey), distance = math.floor(rest) })
end

function Assassins.conductFor(index)
    local encounters = ProjectALife.Encounters
    local definition = encounters ~= nil and type(encounters.get) == "function" and encounters.get("assassination") or nil
    local list = definition ~= nil and definition.conducts or nil
    if type(list) ~= "table" then return nil end
    return list[index]
end

return Assassins
