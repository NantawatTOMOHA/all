require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/World/ALifeWorldData"
require "ProjectALife/World/ALifeRoadGraph"
require "ProjectALife/Offline/ALifeSquadLedger"

ProjectALife = ProjectALife or {}

local Data = ProjectALife.WorldData
local Graph = ProjectALife.RoadGraph
local Ledger = ProjectALife.SquadLedger

local Drift = {
    adapters = {},
    metrics = { passes = 0, scanned = 0, ordered = 0, kept = 0, noDonor = 0, noNode = 0, noRoute = 0, inFlight = 0,
        conflicts = 0 },
}
ProjectALife.WorldDrift = Drift

local safeKinds = { idle = true, patrol = true, rest = true, scavenge = true, travel = true, fortify = true,
    ["return"] = true }

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function Drift.reset()
    Drift.metrics = { passes = 0, scanned = 0, ordered = 0, kept = 0, noDonor = 0, noNode = 0, noRoute = 0,
        inFlight = 0, conflicts = 0 }
end

function Drift.roll()
    if type(Drift.adapters.roll) == "function" then return Drift.adapters.roll() end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0
end

function Drift.hostile(factionId)
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    return type(faction) == "table" and rules ~= nil and type(rules.hostile) == "function" and rules.hostile(faction) == true
end

function Drift.eligible(q, hours)
    local offline = ProjectALife.OfflineDirector
    if q.state ~= "offline" or q.nodeId == nil or Graph.nodes[q.nodeId] == nil then return false end
    if q.expedition ~= nil or q.expeditionReservedFor ~= nil or q.revenge ~= nil or q.homeOutpostId ~= nil
            or q.plan ~= nil or q.stagePending ~= nil or q.releasePending ~= nil then return false end
    if type(q.members) ~= "table" or #q.members < 1 then return false end
    local kind = type(q.task) == "table" and q.task.kind or "idle"
    if safeKinds[kind] ~= true then return false end
    if type(q.route) == "table" and #q.route > 0 and kind ~= "travel" then return false end
    if hours - (tonumber(q.worldDriftHours) or -1e9) < (tonumber(Data.data.drift.cooldownHours) or 24) then return false end
    if offline ~= nil and type(offline.activityOwned) == "function" and offline.activityOwned(q) then return false end
    local locks = ProjectALife.RegionLocks
    if locks ~= nil and type(locks.locked) == "function" and locks.locked(q.x, q.y) then return false end
    if not Data.data.drift.hostile and Drift.hostile(q.factionId) then return false end
    return true
end

function Drift.node(player, keepTiles, hours)
    local row = Data.data.drift
    local offline = ProjectALife.OfflineDirector
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local best, bestScore
    for _, id in ipairs(Graph.towns or {}) do
        local node = Graph.nodes[id]
        if node ~= nil and node.seeded ~= true then
            local d = dist(node.x, node.y, player.x, player.y)
            local locked = false
            local locks = ProjectALife.RegionLocks
            if locks ~= nil and type(locks.refuse) == "function" then locked = locks.refuse(node.x, node.y) == true end
            if d >= (tonumber(row.minArriveTiles) or 260) and d <= keepTiles and not locked
                    and not (offline ~= nil and type(offline.nodeOccupied) == "function" and offline.nodeOccupied(node, now)) then
                local score = d + Drift.roll() * 40
                if best == nil or score < bestScore then best, bestScore = id, score end
            end
        end
    end
    return best
end

function Drift.order(player, hours)
    local row = Data.data.drift
    local offline = ProjectALife.OfflineDirector
    local keepTiles, farTiles = Data.tiles(row.keepCells), Data.tiles(row.farCells)
    local near, flying, checked = 0, 0, 0
    local donors = {}
    Ledger.eachLive(function(q)
        checked = checked + 1
        local d = dist(tonumber(q.x) or 0, tonumber(q.y) or 0, player.x, player.y)
        local task = q.task
        if type(task) == "table" and task.worldDrift == player.key then flying = flying + 1 end
        if d <= keepTiles then
            near = near + 1
        elseif d <= farTiles and Drift.eligible(q, hours) then
            donors[#donors + 1] = { id = q.id, d = d }
        end
        if checked >= (tonumber(row.scan) or 300) then return false end
    end)
    Drift.metrics.scanned = Drift.metrics.scanned + checked
    if near >= (tonumber(row.wantNear) or 4) then
        Drift.metrics.kept = Drift.metrics.kept + 1
        return false
    end
    if flying >= (tonumber(row.maxInFlight) or 2) then
        Drift.metrics.inFlight = Drift.metrics.inFlight + 1
        return false
    end
    if #donors == 0 then
        Drift.metrics.noDonor = Drift.metrics.noDonor + 1
        return false
    end
    table.sort(donors, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local pool = math.min(3, #donors)
    local picked = donors[1 + math.floor(Drift.roll() * pool) % pool]
    local fresh = Ledger.peek(picked.id)
    if fresh == nil then return false end
    local dest = Drift.node(player, keepTiles, hours)
    if dest == nil then
        Drift.metrics.noNode = Drift.metrics.noNode + 1
        return false
    end
    local here = fresh.nodeId
    local route = Graph.route(here, dest)
    if type(route) ~= "table" or #route < 2 then
        Drift.metrics.noRoute = Drift.metrics.noRoute + 1
        return false
    end
    local label = "drift toward " .. tostring(player.key)
    local updated = Ledger.update(fresh.id, fresh.revision, function(q)
        offline.applyTask(q, { kind = "travel", label = label, dest = dest, worldDrift = player.key }, route, hours)
        q.worldDriftHours = hours
    end)
    if updated == nil then
        Drift.metrics.conflicts = Drift.metrics.conflicts + 1
        return false
    end
    Drift.metrics.ordered = Drift.metrics.ordered + 1
    local world = ProjectALife.WorldDirector
    if world ~= nil then world.metrics.drift = world.metrics.drift + 1 end
    return true
end

function Drift.pass(hours, players)
    if type(players) ~= "table" or #players == 0 then return 0 end
    Drift.metrics.passes = Drift.metrics.passes + 1
    local work = 0
    for index = 1, math.min(#players, tonumber(Data.data.drift.players) or 4) do
        local player = players[index]
        if type(player) == "table" and tonumber(player.x) ~= nil and tonumber(player.y) ~= nil then
            if Drift.order({ x = tonumber(player.x), y = tonumber(player.y), key = tostring(player.key or ("player" .. index)) },
                    hours) then
                work = work + 1
                break
            end
        end
    end
    return work
end

return Drift
