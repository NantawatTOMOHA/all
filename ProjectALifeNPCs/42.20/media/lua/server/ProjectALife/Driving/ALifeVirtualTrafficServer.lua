require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Driving/ALifeCarsStart"
require "ProjectALife/Driving/ALifeVirtualTraffic"
require "ProjectALife/Offline/ALifeSquadLedger"
require "ProjectALife/Offline/ALifeOfflineDirector"

local VT = ProjectALife.VirtualTraffic
local W = VT.world

function W.nowMs()
    return getTimestampMs()
end

function W.hours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return hours
end

function W.roll()
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return ZombRand(1000000) / 1000000
end

function W.players()
    return ProjectALife.CarsStart.world.players()
end

function W.ledger()
    return ProjectALife.SquadLedger
end

function W.store()
    local result
    pcall(function()
        if ModData ~= nil and type(ModData.getOrCreate) == "function" then result = ModData.getOrCreate(VT.settings.storeKey) end
    end)
    return type(result) == "table" and result or nil
end

function W.calm(factionId)
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    local late = ProjectALife.LateFactions
    if late ~= nil and type(late.raidOnly) == "function" and late.raidOnly(factionId) == true then return false end
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    if faction == nil or rules == nil or type(rules.hostile) ~= "function" then return false end
    return rules.hostile(faction) ~= true
end

function W.pickFaction(police, x, y)
    local rosters = ProjectALife.OfflineDirector.rostersNow()
    local match = ProjectALife.CarCrewMatch
    local CS = ProjectALife.CarsStart
    local keys = {}
    for factionId, roster in pairs(rosters or {}) do
        if type(roster) == "table" and #roster > 0 and W.calm(factionId) then
            local law = match ~= nil and type(match.blocOfFaction) == "function" and match.blocOfFaction(factionId) == "law"
            if law == (police == true) then keys[#keys + 1] = factionId end
        end
    end
    if #keys == 0 then return nil end
    table.sort(keys)
    local list = {}
    for _, factionId in ipairs(keys) do
        local share = CS.share(factionId)
        list[#list + 1] = { id = factionId, weight = share > 0 and share or VT.settings.otherWeight }
    end
    return CS.pickWeighted(list, W.roll).id
end

function W.vehicle(factionId)
    return ProjectALife.CarsStart.pickVehicle(W.roll, factionId)
end

function W.found(rec, plan, hours)
    local CS = ProjectALife.CarsStart
    local ledger = W.ledger()
    local q, why = CS.found(rec.faction, plan, hours, VT.settings.tag)
    if q == nil then return nil, why end
    local updated = ledger.update(q.id, q.revision, function(r)
        if type(rec.vehicle) == "table" and rec.vehicle.script ~= nil then r.vehicle = rec.vehicle end
        r.cs.vt, r.cs.police, r.cs.crewBorn = rec.id, rec.police == true, type(r.crew) == "table" and #r.crew or 0
    end)
    return updated or q
end

function W.fold(q)
    local ledger, registry = W.ledger(), ProjectALife.ActorRegistry
    if ledger == nil or registry == nil then return false, "service" end
    local fresh = ledger.read(q.id)
    if fresh == nil or type(fresh.lock) ~= "table" or fresh.lock.state ~= "offline" or fresh.stage ~= nil then return false, "not_offline" end
    local uids = {}
    for _, spec in ipairs(fresh.crew or {}) do
        local actor = registry.read(spec.uid)
        if actor == nil or actor.lifecycle == "dead" then return false, "crew_changed" end
        uids[#uids + 1] = spec.uid
    end
    if #uids ~= ((type(fresh.cs) == "table" and tonumber(fresh.cs.crewBorn)) or #uids) then return false, "crew_changed" end
    if not ledger.remove(fresh.id, fresh.revision, "vtraffic_fold") then return false, "ledger" end
    for _, uid in ipairs(uids) do
        local actor = registry.read(uid)
        if actor ~= nil then registry.remove(uid, actor.revision, "vtraffic_fold") end
    end
    return true
end

function VT.installMap()
    local service = ProjectALife.DebugService
    if VT.state.mapHooked == true or service == nil or type(service.appendOfflineRows) ~= "function" then return VT.state.mapHooked == true end
    local original = service.appendOfflineRows
    service.appendOfflineRows = function(rows, ...)
        local out = original(rows, ...)
        if VT.mapOn() then
            local ok = pcall(VT.appendMap, out, service.factionLabel)
            if not ok then VT.count("mapErrors") end
        end
        return out
    end
    VT.state.mapHooked = true
    return true
end

function VT.gateIdle()
    if VT.state.burst ~= nil then return false end
    if VT.state.mapHooked ~= true then return false end
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perf14_tick_gates") ~= true then return false end
    return getTimestampMs() < (tonumber(VT.state.nextTickMs) or 0)
end

function VT.serverTick()
    if VT.gateIdle() then return end
    if ProjectALife.MpGate.clientStops() then return end
    VT.installMap()
    local ok, err = pcall(VT.tick, getTimestampMs())
    if not ok and VT.state.lastError ~= tostring(err) then
        VT.state.lastError = tostring(err)
        print("[ALIFE-CARS] virtual traffic tick error " .. VT.state.lastError)
    end
end

if ProjectALife.Handlers ~= nil then
    ProjectALife.Handlers.add("OnTick", "ALifeVirtualTrafficServer", VT.serverTick, { safe = true })
else
    Events.OnTick.Add(VT.serverTick)
end
