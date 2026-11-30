require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/World/ALifeRoadGraph"
require "ProjectALife/Offline/ALifeSquadLedger"
require "ProjectALife/Offline/ALifeOfflineDirector"

ProjectALife = ProjectALife or {}
if ProjectALife.WorldLife then return ProjectALife.WorldLife end

local Graph = ProjectALife.RoadGraph
local Ledger = ProjectALife.SquadLedger
local Offline = ProjectALife.OfflineDirector

local WL = {
    adapters = {},
    data = {
        loot = { radius = 3200, penaltyTiles = 600, minTiles = 150, floor = 0.2, deplete = 0.4, regrowDays = 6, recentHours = 30, recentKeep = 3,
            contest = 1.3, scaleMin = 0.35, share = 0.75, heat = 6, distanceScale = 700, noise = 0.8 },
        caps = { daily = 60, perFaction = 8, boardDaily = 4, boardPending = 2 },
        board = { chance = 0.5, otherChance = 0.3, minTiles = 700, playerTiles = 140, gapHours = 3, carCap = 10, carShare = 0.25, stopRadius = 400 },
        store = { cap = 400 },
    },
    state = { dayIndex = nil, dayTotal = 0, dayBoards = 0, dayByFaction = {}, pending = {}, lastBoardHours = -1e9 },
    metrics = { picks = 0, noTarget = 0, capped = 0, skipped = 0, loots = 0, items = 0, boards = 0, boardRefused = 0,
        carStops = 0, carLoots = 0, carHomes = 0, tasks = { loot = 0, travel = 0, hold = 0 }, refusedBy = {}, boardNo = {} },
}
ProjectALife.WorldLife = WL

local travelKinds = { travel = true, ["return"] = true, reinforce = true, drift = true, withdraw = true, car_trip = true }
local lootKinds = { scavenge = true }

function WL.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function WL.penaltyTiles(len)
    if not WL.on("worldlife_loot") then return len end
    return math.min(tonumber(len) or 0, WL.data.loot.penaltyTiles)
end

function WL.roll()
    if type(WL.adapters.roll) == "function" then return WL.adapters.roll() end
    if type(Offline.adapters.roll) == "function" then return Offline.adapters.roll() end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0.5
end

function WL.skip()
    local gov = ProjectALife.LoadGovernor
    if gov == nil or type(gov.shouldSkipOptional) ~= "function" then return false end
    local ok, skipped = pcall(gov.shouldSkipOptional, "worldlife")
    return ok and skipped == true
end

function WL.refuse(why)
    local m = WL.metrics
    m.refusedBy[why] = (m.refusedBy[why] or 0) + 1
    return nil, why
end

function WL.store()
    if type(WL.adapters.store) == "function" then return WL.adapters.store() end
    local result
    if ModData ~= nil and type(ModData.getOrCreate) == "function" then
        result = ModData.getOrCreate("ProjectALife.WorldLife.v1")
    end
    if type(result) ~= "table" then return nil end
    if type(result.nodes) ~= "table" then result.nodes = {} end
    return result
end

function WL.weightOf(id, hours)
    local store = WL.store()
    local row = store ~= nil and store.nodes[id] or nil
    if row == nil then return 1 end
    local days = math.max(0, (tonumber(hours) or 0) - (tonumber(row.at) or 0)) / 24
    return math.min(1, (tonumber(row.w) or 1) + days / WL.data.loot.regrowDays)
end

function WL.scaleOf(weight)
    local floor = WL.data.loot.scaleMin
    return floor + (1 - floor) * math.max(0, math.min(1, weight))
end

function WL.prune(store, hours)
    local count = 0
    for _ in pairs(store.nodes) do count = count + 1 end
    if count < WL.data.store.cap then return end
    for id in pairs(store.nodes) do
        if WL.weightOf(id, hours) >= 1 then store.nodes[id] = nil end
    end
end

function WL.deplete(id, hours)
    local store = WL.store()
    if store == nil then return nil end
    local weight = WL.weightOf(id, hours)
    local row = store.nodes[id]
    if row == nil then
        WL.prune(store, hours)
        row = {}
        store.nodes[id] = row
    end
    row.w = math.max(0, weight - WL.data.loot.deplete)
    row.at = hours
    row.n = (tonumber(row.n) or 0) + 1
    return weight
end

function WL.dayState(hours)
    local state = WL.state
    local day = math.floor((tonumber(hours) or 0) / 24)
    if state.dayIndex ~= day then
        state.dayIndex, state.dayTotal, state.dayBoards, state.dayByFaction = day, 0, 0, {}
    end
    return state
end

function WL.capOpen(factionId, hours)
    local state, caps = WL.dayState(hours), WL.data.caps
    if state.dayTotal >= caps.daily then return false, "daily_cap" end
    if (state.dayByFaction[factionId] or 0) >= caps.perFaction then return false, "faction_cap" end
    return true
end

function WL.closed(id)
    local node = Graph.nodes[id]
    if node == nil or node.seeded == true then return true end
    local locks = ProjectALife.RegionLocks
    return locks ~= nil and type(locks.refuse) == "function" and locks.refuse(node.x, node.y) == true
end

function WL.recent(squad, id, hours)
    local list = type(squad.wlRecent) == "table" and squad.wlRecent or nil
    if list == nil then return false end
    for index = 1, #list do
        local row = list[index]
        if row.id == id and hours - (tonumber(row.at) or -1e9) < WL.data.loot.recentHours then return true end
    end
    return false
end

function WL.noteRecent(q, id, hours)
    local list = type(q.wlRecent) == "table" and q.wlRecent or {}
    list[#list + 1] = { id = id, at = hours }
    while #list > WL.data.loot.recentKeep do table.remove(list, 1) end
    q.wlRecent = list
end

function WL.pickTarget(squad, here, tree, hours)
    local data = WL.data.loot
    local best, bestScore, bestLen
    for _, id in ipairs(Graph.towns) do
        local len = tree.distances[id]
        if id ~= here and len ~= nil and len < math.huge and len >= data.minTiles and len <= data.radius
                and not WL.closed(id) and not WL.recent(squad, id, hours) then
            local weight = WL.weightOf(id, hours)
            if weight >= data.floor then
                local score = weight * ((1 - data.noise / 2) + data.noise * WL.roll()) / (1 + len / data.distanceScale)
                if Offline.nodeOccupied(Graph.nodes[id]) then score = score * data.contest end
                if bestScore == nil or score > bestScore then best, bestScore, bestLen = id, score, len end
            end
        end
    end
    return best, bestLen
end

function WL.lootRun(squad, here, hours)
    if not WL.on("worldlife_loot") or type(squad) ~= "table" or here == nil or Graph.nodes[here] == nil then return nil end
    if WL.skip() then
        WL.metrics.skipped = WL.metrics.skipped + 1
        return nil
    end
    local open, why = WL.capOpen(squad.factionId, hours)
    if not open then
        WL.metrics.capped = WL.metrics.capped + 1
        return WL.refuse(why)
    end
    if WL.roll() >= WL.data.loot.share then return nil end
    local tree = Offline.routeTree(here)
    if tree == nil or type(tree.distances) ~= "table" then return WL.refuse("no_tree") end
    local target, length = WL.pickTarget(squad, here, tree, hours)
    if target == nil then
        WL.metrics.noTarget = WL.metrics.noTarget + 1
        return nil
    end
    local route = Graph.route(here, target, tree)
    if route == nil or #route < 2 then return WL.refuse("no_route") end
    local state = WL.dayState(hours)
    state.dayTotal = state.dayTotal + 1
    state.dayByFaction[squad.factionId] = (state.dayByFaction[squad.factionId] or 0) + 1
    WL.metrics.picks = WL.metrics.picks + 1
    if WL.wantsCar(squad, here, target, length, hours) then
        local held = { kind = "rest", label = Offline.labelFor("rest", here), dest = here, carRun = target }
        return held, { here }
    end
    return { kind = "scavenge", label = Offline.labelFor("scavenge", target), dest = target, lootRun = true, lootFrom = here }, route
end

function WL.travelRun(squad, here, target, tree, hours)
    if not WL.on("worldlife_board") or type(squad) ~= "table" or target == nil or type(tree) ~= "table" then return nil end
    if WL.skip() then return nil end
    local length = type(tree.distances) == "table" and tree.distances[target] or nil
    if length == nil or length == math.huge then return nil end
    if WL.wantsCar(squad, here, target, length, hours) then
        return { kind = "rest", label = Offline.labelFor("rest", here), dest = here, carRun = target }, { here }
    end
    return nil
end

function WL.arrive(q, task, hours)
    if not WL.on("worldlife_loot") or type(task) ~= "table" then return end
    local id = task.dest
    if id == nil or Graph.nodes[id] == nil then id = q.nodeId end
    if id == nil or Graph.nodes[id] == nil then return end
    local weight = WL.deplete(id, hours)
    if weight == nil then return end
    task.lootScale = WL.scaleOf(weight)
    WL.noteRecent(q, id, hours)
    q.wlRuns = (tonumber(q.wlRuns) or 0) + 1
    WL.metrics.loots = WL.metrics.loots + 1
    WL.evidence(q, id)
end

function WL.evidence(q, id)
    if not WL.on("worldlife_evidence") then return false end
    local picked = ProjectALife.PickedOver
    local node = Graph.nodes[id]
    if picked == nil or type(picked.addHeat) ~= "function" or node == nil then return false end
    return pcall(picked.addHeat, tostring(id), node.x, node.y, q.factionId, WL.data.loot.heat)
end

function WL.trim(task, types)
    local scale = type(task) == "table" and tonumber(task.lootScale) or nil
    if scale == nil or scale >= 1 or type(types) ~= "table" then return types end
    local keep = math.max(1, math.floor(#types * scale + 0.5))
    while #types > keep do table.remove(types) end
    return types
end

function WL.noteTask(task)
    if type(task) ~= "table" then return end
    local tasks = WL.metrics.tasks
    if lootKinds[task.kind] then tasks.loot = tasks.loot + 1
    elseif travelKinds[task.kind] then tasks.travel = tasks.travel + 1
    else tasks.hold = tasks.hold + 1 end
end

function WL.cars()
    return ProjectALife.CarsStart
end

function WL.carCap()
    if not WL.on("worldlife_board") then return nil end
    return WL.data.board.carCap
end

function WL.carShare()
    if not WL.on("worldlife_board") then return nil end
    return WL.data.board.carShare
end

function WL.noBoard(why)
    local counts = WL.metrics.boardNo
    counts[why] = (counts[why] or 0) + 1
    return false
end

function WL.wantsCar(squad, here, target, length, hours)
    if not WL.on("worldlife_board") then return false end
    local cs = WL.cars()
    local board = WL.data.board
    if cs == nil or type(cs.travelOn) ~= "function" or not cs.travelOn() then return WL.noBoard("cars_off") end
    if (tonumber(length) or 0) < board.minTiles then return WL.noBoard("short") end
    if #WL.state.pending >= WL.data.caps.boardPending then return WL.noBoard("pending") end
    if WL.dayState(hours).dayBoards >= WL.data.caps.boardDaily then return WL.noBoard("day") end
    if hours - WL.state.lastBoardHours < board.gapHours then return WL.noBoard("gap") end
    if cs.squadCount() >= board.carCap then return WL.noBoard("car_cap") end
    local chance = board.chance
    if not cs.eligible(squad.factionId) then chance = chance * board.otherChance end
    if WL.roll() >= chance then return WL.noBoard("chance") end
    local pending = WL.state.pending
    pending[#pending + 1] = { faction = squad.factionId, from = here, to = target, at = hours, squad = squad.id }
    WL.state.lastBoardHours = hours
    WL.dayState(hours).dayBoards = WL.dayState(hours).dayBoards + 1
    return true
end

function WL.players()
    local cs = WL.cars()
    if cs ~= nil and type(cs.world.players) == "function" then return cs.world.players() end
    return {}
end

function WL.buildPlan(from, to)
    local cs = WL.cars()
    local a, b = Graph.nodes[from], Graph.nodes[to]
    if a == nil or b == nil then return nil, "node" end
    local trip, why = cs.planTrip(a.x, a.y, b.x, b.y)
    if trip == nil then return nil, why or "trip" end
    local x, y, heading = ProjectALife.CarOffline.at(trip, 0)
    local snapped = Graph.snapToRoad(x, y, cs.data.hydrate.snapRadius)
    if snapped == nil then return nil, "no_road" end
    if cs.lockedAt(snapped.x, snapped.y) then return nil, "locked" end
    if cs.nearestPlayer(snapped.x, snapped.y, WL.players()) < WL.data.board.playerTiles then return nil, "player_near" end
    trip.heading = heading
    return { trip = trip, x = snapped.x, y = snapped.y, heading = heading, startId = from, destId = to }
end

function WL.launch(entry, hours)
    local cs = WL.cars()
    if cs == nil or cs.squadCount() >= WL.data.board.carCap then return WL.refuse("car_cap") end
    local ledger = cs.world.ledger()
    if ledger == nil or (ledger.count() >= ledger.settings.maximum - cs.data.share.ledgerReserve
            and not (type(ledger.carRoomOpen) == "function" and ledger.carRoomOpen() == true)) then return WL.refuse("ledger_full") end
    local plan, why = WL.buildPlan(entry.from, entry.to)
    if plan == nil then return WL.refuse(why) end
    local made, failure = cs.found(entry.faction, plan, hours, "board")
    if made == nil then return WL.refuse(failure or "found") end
    ledger.update(made.id, made.revision, function(q)
        q.homeNodeId = entry.from
        q.cs.wl = { home = entry.from, dest = entry.to, stage = "out" }
    end, true)
    WL.metrics.boards = WL.metrics.boards + 1
    return made
end

function WL.pump(hours)
    local pending = WL.state.pending
    if #pending == 0 then return 0 end
    if not WL.on("worldlife_board") then
        WL.state.pending = {}
        return 0
    end
    if WL.skip() then
        WL.metrics.skipped = WL.metrics.skipped + 1
        return 0
    end
    local entry = table.remove(pending, 1)
    if hours - (tonumber(entry.at) or hours) > 6 then return WL.refuse("stale") and 0 or 0 end
    local made = WL.launch(entry, hours)
    if made == nil then
        WL.metrics.boardRefused = WL.metrics.boardRefused + 1
        return 0
    end
    return 1
end

function WL.nearTown(q)
    local id, distance = Graph.nearest(q.x, q.y, "town")
    if id == nil or distance > WL.data.board.stopRadius then return nil end
    return id
end

function WL.carStop(q, hours)
    if not WL.on("worldlife_carstops") or type(q.cs) ~= "table" then return end
    WL.metrics.carStops = WL.metrics.carStops + 1
    local id = WL.nearTown(q)
    if id == nil or WL.closed(id) then return end
    local weight = WL.deplete(id, hours)
    if weight == nil then return end
    local gained = math.max(1, math.floor(WL.scaleOf(weight) * 4 + 0.5))
    q.cs.loot = (tonumber(q.cs.loot) or 0) + gained
    q.lootGathered = (tonumber(q.lootGathered) or 0) + gained
    WL.noteRecent(q, id, hours)
    WL.metrics.carLoots = WL.metrics.carLoots + 1
    WL.metrics.loots = WL.metrics.loots + 1
    WL.evidence(q, id)
    local plan = q.cs.wl
    if type(plan) == "table" and plan.stage == "out" and id == plan.dest then plan.stage = "back" end
end

function WL.carNext(q, here, hours)
    if not WL.on("worldlife_carstops") or type(q.cs) ~= "table" then return nil end
    local plan = q.cs.wl
    if type(plan) == "table" and plan.stage == "back" and plan.home ~= nil and plan.home ~= here and Graph.nodes[plan.home] ~= nil then
        plan.stage = "home"
        WL.metrics.carHomes = WL.metrics.carHomes + 1
        return plan.home
    end
    return nil
end

function WL.fightCount()
    local combat = ProjectALife.OfflineCombat
    return combat ~= nil and combat.metrics.fights or 0
end

function WL.carLegs()
    local cs = WL.cars()
    return cs ~= nil and tonumber(cs.metrics.legs) or 0
end

function WL.qaLine()
    if not WL.on("worldlife_report") then return "WorldLife: report off" end
    local m, o, tasks = WL.metrics, Offline.metrics, WL.metrics.tasks
    local reasons = {}
    for why, count in pairs(m.refusedBy) do reasons[#reasons + 1] = why .. "=" .. count end
    table.sort(reasons)
    return "WorldLife: squads=" .. tostring(Ledger.count()) .. " tasks=" .. tasks.loot .. "/" .. tasks.travel .. "/" .. tasks.hold
        .. " legs=" .. tostring(o.legs) .. " arrivals=" .. tostring(o.arrivals) .. " loots=" .. m.loots
        .. " drives=" .. (WL.carLegs() + m.carStops) .. " fights=" .. WL.fightCount()
        .. " picks=" .. m.picks .. " boards=" .. m.boards .. "/" .. m.boardRefused .. " carLoots=" .. m.carLoots
        .. " capped=" .. m.capped .. " skipped=" .. m.skipped .. " noTarget=" .. m.noTarget
        .. (#reasons > 0 and (" refused{" .. table.concat(reasons, ",") .. "}") or "")
end

function WL.statusText()
    if not WL.on("worldlife_report") then return nil end
    local m, tasks = WL.metrics, WL.metrics.tasks
    local mix = ProjectALife.HostileFloor
    local tail = mix ~= nil and mix.on("hostile_share_report") and (", " .. mix.statusText()) or ""
    return "World life: " .. tostring(Ledger.count()) .. " squads, tasks loot/travel/hold " .. tasks.loot .. "/" .. tasks.travel .. "/" .. tasks.hold
        .. ", legs " .. tostring(Offline.metrics.legs) .. ", arrivals " .. tostring(Offline.metrics.arrivals)
        .. ", loot runs " .. m.loots .. ", car legs " .. (WL.carLegs() + m.carStops) .. ", fights " .. WL.fightCount() .. tail
end

function WL.reset()
    WL.state = { dayIndex = nil, dayTotal = 0, dayBoards = 0, dayByFaction = {}, pending = {}, lastBoardHours = -1e9 }
    WL.metrics = { picks = 0, noTarget = 0, capped = 0, skipped = 0, loots = 0, items = 0, boards = 0, boardRefused = 0,
        carStops = 0, carLoots = 0, carHomes = 0, tasks = { loot = 0, travel = 0, hold = 0 }, refusedBy = {}, boardNo = {} }
end

Offline.arrivals.scavenge = WL.arrive

return WL
