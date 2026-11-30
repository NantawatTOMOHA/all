require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/Driving/ALifeCarAction"

ProjectALife = ProjectALife or {}

local Car = ProjectALife.CarAction

local Reinforce = {
    incidents = {},
    areaCalls = {},
    adapters = {},
    nextTickMs = 0,
    settings = {
        areaCell = 150,
        scanMs = 2000,
        backoffMs = 60000,
        lifeMs = 1800000,
        holdReach = 60,
        incidentCap = 12,
        carSlots = 8,
        planSlots = 4,
        waveEncounters = { raid = true, fullscale_raid = true },
    },
    metrics = { watched = 0, tries = 0, calls = 0, refused = 0, refusedBy = {}, arrived = 0, dropped = 0, expired = 0 },
}
ProjectALife.CarReinforceServer = Reinforce

function Reinforce.reset()
    Reinforce.incidents = {}
    Reinforce.areaCalls = {}
    Reinforce.nextTickMs = 0
    Reinforce.metrics = { watched = 0, tries = 0, calls = 0, refused = 0, refusedBy = {}, arrived = 0, dropped = 0, expired = 0 }
end

function Reinforce.now()
    if type(Reinforce.adapters.now) == "function" then return Reinforce.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Reinforce.hours()
    if type(Reinforce.adapters.hours) == "function" then return Reinforce.adapters.hours() end
    local hours = 0
    if type(getGameTime) == "function" then
        pcall(function() hours = getGameTime():getWorldAgeHours() end)
    end
    return hours
end

function Reinforce.log(line)
    if type(Reinforce.adapters.log) == "function" then return Reinforce.adapters.log(line) end
    print("[ALIFE-CAR] " .. tostring(line))
end

function Reinforce.refuse(reason)
    Reinforce.metrics.refused = Reinforce.metrics.refused + 1
    local by = Reinforce.metrics.refusedBy
    by[reason] = (by[reason] or 0) + 1
end

function Reinforce.actorFor(uid)
    if type(Reinforce.adapters.actorFor) == "function" then return Reinforce.adapters.actorFor(uid) end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    local actor
    pcall(function() actor = registry.read(uid) end)
    return actor
end

function Reinforce.shellFor(uid, generation)
    if type(Reinforce.adapters.shellFor) == "function" then return Reinforce.adapters.shellFor(uid, generation) end
    local demo = ProjectALife.DrivingDemo
    if demo == nil or type(demo.findNpc) ~= "function" then return nil end
    local shell
    pcall(function() shell = demo.findNpc(uid, generation) end)
    return shell
end

function Reinforce.support()
    if Reinforce.adapters.support ~= nil then return Reinforce.adapters.support end
    return ProjectALife.Support
end

function Reinforce.service()
    if Reinforce.adapters.service ~= nil then return Reinforce.adapters.service end
    return ProjectALife.DebugService
end

function Reinforce.switches()
    if type(Reinforce.adapters.switches) == "function" then return Reinforce.adapters.switches() end
    local server = ProjectALife.CarActionServer
    if server ~= nil and type(server.switches) == "function" then return server.switches() end
    return {}
end

function Reinforce.areaKey(x, y)
    local cell = Reinforce.settings.areaCell
    return tostring(math.floor((tonumber(x) or 0) / cell)) .. ":" .. tostring(math.floor((tonumber(y) or 0) / cell))
end

function Reinforce.slots()
    if type(Reinforce.adapters.slots) == "function" then return Reinforce.adapters.slots() end
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals == nil then return 0 end
    local plans, cars = 0, 0
    for _, plan in pairs(arrivals.plans or {}) do
        plans = plans + 1
        cars = cars + #plan.cars
    end
    for _ in pairs(arrivals.active or {}) do cars = cars + 1 end
    if plans >= Reinforce.settings.planSlots then return 0 end
    return Reinforce.settings.carSlots - cars
end

function Reinforce.roadReaches(incident, target)
    if type(Reinforce.adapters.roadReaches) == "function" then return Reinforce.adapters.roadReaches(incident, target) end
    local sites = ProjectALife.VehicleArrivalSites
    if sites == nil or type(sites.context) ~= "function" or type(sites.find) ~= "function" then return true end
    local found = false
    pcall(function()
        local scene = sites.context(incident.player)
        found = sites.find(scene, target) ~= nil
    end)
    return found
end

function Reinforce.target(incident)
    local player = incident.player
    local x, y, dead
    if player ~= nil then
        pcall(function()
            dead = type(player.isDead) == "function" and player:isDead() == true
            x, y = player:getX(), player:getY()
        end)
    end
    if x ~= nil and dead ~= true then return { x = x, y = y }, true end
    return incident.target, false
end

function Reinforce.watch(vehicleId, crew, plan)
    if type(crew) ~= "table" or #crew == 0 then return nil end
    local settings = Reinforce.settings
    local count = 0
    for _ in pairs(Reinforce.incidents) do count = count + 1 end
    if count >= settings.incidentCap then
        local oldestId, oldest
        for id, other in pairs(Reinforce.incidents) do
            if oldest == nil or other.startedAtMs < oldest then oldestId, oldest = id, other.startedAtMs end
        end
        if oldestId ~= nil then
            Reinforce.incidents[oldestId] = nil
            Reinforce.metrics.dropped = Reinforce.metrics.dropped + 1
        end
    end
    local specs = {}
    for _, spec in ipairs(crew) do
        specs[#specs + 1] = { uid = spec.uid, generation = spec.generation, seat = tonumber(spec.seat) or 0 }
    end
    table.sort(specs, function(a, b) return a.seat < b.seat end)
    local target = plan ~= nil and plan.target or nil
    local incident = {
        id = vehicleId,
        crew = specs,
        player = plan ~= nil and plan.player or nil,
        target = target ~= nil and { x = target.x, y = target.y } or nil,
        encounterId = plan ~= nil and plan.encounterId or nil,
        startedAtMs = Reinforce.now(),
        nextTryMs = 0,
        callsMade = 0,
        pending = false,
        arrived = false,
    }
    Reinforce.incidents[vehicleId] = incident
    Reinforce.metrics.watched = Reinforce.metrics.watched + 1
    return incident
end

function Reinforce.survivors(incident)
    local alive, dead = {}, 0
    for _, spec in ipairs(incident.crew) do
        local actor = Reinforce.actorFor(spec.uid)
        if actor == nil or actor.lifecycle == "dead" then
            dead = dead + 1
        else
            alive[#alive + 1] = { spec = spec, actor = actor }
        end
    end
    return alive, dead
end

function Reinforce.canCall(actor)
    local support = Reinforce.support()
    if support == nil or type(support.request) ~= "function" then return false end
    if support.enabled == false then return false end
    if type(support.doctrineFor) ~= "function" then return true end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local catalog = ProjectALife.Catalog
    local faction, profile
    if catalog ~= nil then
        pcall(function()
            faction = catalog.faction(actor.factionId)
            profile = catalog.npc(actor.profileId)
        end)
    end
    local doctrine
    pcall(function() doctrine = support.doctrineFor(memory, faction, profile) end)
    if type(doctrine) ~= "table" or doctrine.policy == "disabled" then return false end
    if doctrine.policy == "radio" then
        return type(support.mayCallRadio) == "function" and support.mayCallRadio(actor) == true
    end
    return true
end

function Reinforce.leaderDown(incident)
    local first = incident.crew[1]
    if first == nil then return false end
    local actor = Reinforce.actorFor(first.uid)
    return actor == nil or actor.lifecycle == "dead"
end

function Reinforce.facts(incident, now, alive, dead, leaderDown)
    local total = #incident.crew
    local target, targetLive = Reinforce.target(incident)
    local caller
    local holding = false
    local reach = Reinforce.settings.holdReach
    for _, member in ipairs(alive) do
        local shell = Reinforce.shellFor(member.spec.uid, member.spec.generation)
        member.shell = shell
        if shell ~= nil and target ~= nil then
            local x, y
            pcall(function() x, y = shell:getX(), shell:getY() end)
            if x ~= nil then
                local dx, dy = x - target.x, y - target.y
                if dx * dx + dy * dy <= reach * reach then holding = true end
                if caller == nil and Reinforce.canCall(member.actor) then caller = member end
            end
        end
    end
    local key = target ~= nil and Reinforce.areaKey(target.x, target.y) or nil
    local last = key ~= nil and Reinforce.areaCalls[key] or nil
    local active = 0
    for _, other in pairs(Reinforce.incidents) do
        if other.record ~= nil then active = active + 1 end
    end
    local waves = Reinforce.settings.waveEncounters[tostring(incident.encounterId)] == true
    local facts = {
        switches = Reinforce.switches(),
        moduleAllows = true,
        liveRecords = active,
        hasRecord = incident.record ~= nil,
        crewSize = #alive,
        hasRadio = caller ~= nil,
        raidWaves = waves,
        callPending = incident.pending == true,
        callsMade = incident.callsMade,
        hoursSinceCall = last ~= nil and (Reinforce.hours() - last) or 1e9,
        worldSlots = Reinforce.slots(),
        lostShare = total > 0 and dead / total or 0,
        leaderDown = leaderDown,
        holdingField = holding and targetLive,
        groupId = "car:" .. tostring(incident.id),
    }
    return facts, caller, target, key
end

function Reinforce.contact(incident, target)
    local support = Reinforce.support()
    local contact
    if incident.player ~= nil and support ~= nil and type(support.contactFromTarget) == "function" then
        contact = support.contactFromTarget(incident.player)
    end
    if contact == nil and target ~= nil then contact = { x = target.x, y = target.y, z = 0 } end
    return contact
end

function Reinforce.watchOutcome(incident, supportId)
    local service = Reinforce.service()
    if type(supportId) ~= "string" or service == nil or type(service.watchGroup) ~= "function" then return false end
    service.watchGroup(supportId, function(outcome)
        incident.pending = false
        if type(outcome) == "table" and outcome.ok == true then
            incident.arrived = true
            Reinforce.metrics.arrived = Reinforce.metrics.arrived + 1
            Reinforce.log("reinforcement arrived: car=" .. tostring(incident.id) .. " support=" .. tostring(supportId))
        end
    end)
    return true
end

function Reinforce.call(incident, record, caller, target, key, now)
    local support = Reinforce.support()
    local contact = Reinforce.contact(incident, target)
    if contact == nil then return false, "no_contact" end
    if caller == nil or caller.shell == nil then return false, "caller_not_loaded" end
    local ok, detail = support.request(caller.actor, caller.shell, contact, now)
    if ok ~= true then return false, tostring(detail or "support_refused") end
    incident.callsMade = incident.callsMade + 1
    incident.pending = true
    incident.arrived = false
    incident.supportId = detail
    incident.record = record
    Reinforce.areaCalls[key] = Reinforce.hours()
    Reinforce.metrics.calls = Reinforce.metrics.calls + 1
    Reinforce.watchOutcome(incident, detail)
    return true, detail
end

function Reinforce.finishRecord(incident, reason)
    incident.record = nil
    incident.pending = false
    Reinforce.log("reinforcement over: car=" .. tostring(incident.id) .. " reason=" .. tostring(reason))
end

function Reinforce.advance(incident, now)
    local phase, reason = Car.advance(incident.record, { backupArrived = incident.arrived == true }, now)
    if phase == "done" then Reinforce.finishRecord(incident, reason) end
    return phase, reason
end

function Reinforce.step(incident, now)
    if now - incident.startedAtMs > Reinforce.settings.lifeMs then
        Reinforce.metrics.expired = Reinforce.metrics.expired + 1
        return "expired"
    end
    if incident.record ~= nil then return Reinforce.advance(incident, now) end
    if now < incident.nextTryMs then return "waiting" end
    incident.nextTryMs = now + Reinforce.settings.scanMs
    local alive, dead = Reinforce.survivors(incident)
    if #alive == 0 then return "wiped" end
    local leaderDown = Reinforce.leaderDown(incident)
    if dead / #incident.crew < Car.settings.lossShare and not leaderDown then return "quiet" end
    local facts, caller, target, key = Reinforce.facts(incident, now, alive, dead, leaderDown)
    Reinforce.metrics.tries = Reinforce.metrics.tries + 1
    local record, why = Car.begin("reinforce", facts, now)
    if record == nil then
        Reinforce.refuse(why)
        return "refused", why
    end
    if Reinforce.roadReaches(incident, target) ~= true then
        Reinforce.refuse("no_road_to_scene")
        incident.nextTryMs = now + Reinforce.settings.backoffMs
        return "refused", "no_road_to_scene"
    end
    local called, detail = Reinforce.call(incident, record, caller, target, key, now)
    if not called then
        Reinforce.refuse(detail)
        incident.nextTryMs = now + Reinforce.settings.backoffMs
        Reinforce.log("reinforcement refused: car=" .. tostring(incident.id) .. " why=" .. tostring(detail))
        return "refused", detail
    end
    Reinforce.log("reinforcement called: car=" .. tostring(incident.id) .. " lost=" .. string.format("%.2f", facts.lostShare)
        .. " support=" .. tostring(detail))
    Reinforce.advance(incident, now)
    return "called", detail
end

function Reinforce.tick()
    local probe = ProjectALife.Profiler
    local mark = probe ~= nil and probe.on and probe.nowMs() or nil
    local result = Reinforce.tickBody()
    if mark ~= nil then probe.tickSpan("car", "reinforce", mark) end
    return result
end

function Reinforce.tickBody()
    if type(isClient) == "function" and isClient() and not ProjectALife.MpGate.hostRuns() then return end
    local now = Reinforce.now()
    if now < Reinforce.nextTickMs then return end
    Reinforce.nextTickMs = now + Car.settings.beatMs
    local gone
    for id, incident in pairs(Reinforce.incidents) do
        local phase = Reinforce.step(incident, now)
        if phase == "expired" or phase == "wiped" and incident.record == nil and incident.pending ~= true then
            gone = gone or {}
            gone[#gone + 1] = id
        end
    end
    if gone ~= nil then
        for _, id in ipairs(gone) do Reinforce.incidents[id] = nil end
    end
end

if Events ~= nil and Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeCarReinforceServer", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeCarReinforceServer", Reinforce.tick) or Reinforce.tick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:Reinforce.tick", Reinforce.tick) or Reinforce.tick) end end

return Reinforce
