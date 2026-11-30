require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeNpcLifeData"

ProjectALife = ProjectALife or {}

local Purpose = ProjectALife.NpcPurpose
if Purpose == nil then return nil end

local Kinds = Purpose.kinds
Kinds.travel = {}
Kinds.scavenge = {}
Kinds.rest = {}
Kinds.guard = {}
Kinds.patrol = {}

function Purpose.loaded(x, y, z)
    if type(Purpose.adapters.loaded) == "function" then return Purpose.adapters.loaded(x, y, z) == true end
    local programs = ProjectALife.Programs
    if programs ~= nil and type(programs.loadedAt) == "function" then return programs.loadedAt(x, y, z) == true end
    return true
end

function Purpose.poiSearch(here, radius, wanted, now)
    local timing = Purpose.data().timing
    local cell = math.floor(here.x / timing.poiCellTiles) .. "," .. math.floor(here.y / timing.poiCellTiles)
    local cached = Purpose.poiCache[cell]
    if cached ~= nil and now - cached.atMs < timing.poiCacheMs then return cached.rows end
    local rows = nil
    if type(Purpose.adapters.poi) == "function" then
        rows = Purpose.adapters.poi(here, radius, wanted)
    else
        local poi = ProjectALife.POI
        if poi == nil or type(poi.search) ~= "function" then return nil end
        local ok, found = pcall(poi.search, here.x, here.y, radius, wanted)
        if ok and type(found) == "table" then rows = found end
    end
    if rows == nil then return nil end
    local count = 0
    for _ in pairs(Purpose.poiCache) do count = count + 1 end
    if count >= timing.poiCacheCells then Purpose.poiCache = {} end
    Purpose.poiCache[cell] = { atMs = now, rows = rows }
    return rows
end

function Purpose.markVisited(shared, key, cap)
    local count = 0
    for _ in pairs(shared.visited) do count = count + 1 end
    if count >= cap then shared.visited = {} end
    shared.visited[key] = true
end

function Purpose.poiKey(row)
    return tostring(row.name) .. "@" .. tostring(math.floor(row.x)) .. "," .. tostring(math.floor(row.y))
end

function Kinds.travel.pickGoal(actor, shell, shared, here, T, now)
    local memory = Purpose.memoryOf(actor)
    local home = memory.home
    if type(home) == "table" and tonumber(home.x) ~= nil and tonumber(home.y) ~= nil then
        local gap = Purpose.flat(here, { x = tonumber(home.x), y = tonumber(home.y) })
        local forced = shared.goHome == true
        shared.goHome = nil
        if (forced and gap > T.arriveTiles) or (gap > T.homeReturnTiles and Purpose.roll(shared, "home") < 0.5) then
            return { x = tonumber(home.x), y = tonumber(home.y), z = tonumber(home.z) or here.z, name = "camp", cat = "camp" }, "return_camp"
        end
    end
    local wanted = {}
    for name in pairs(T.categories) do wanted[#wanted + 1] = name end
    table.sort(wanted)
    local rows = Purpose.poiSearch(here, T.poiRadius, wanted, now)
    if rows == nil then return nil end
    local best, bestScore = nil, -1
    for index = 1, math.min(#rows, 60) do
        local row = rows[index]
        local gap = Purpose.flat(here, row)
        local weight = T.categories[tostring(row.category)] or 0
        if gap >= T.minTiles and weight > 0 and shared.visited[Purpose.poiKey(row)] ~= true then
            local score = weight / (1 + gap / 60) * (0.7 + 0.6 * Purpose.roll(shared, "poi"))
            if score > bestScore then best, bestScore = row, score end
        end
    end
    if best == nil then return nil end
    return { x = best.x, y = best.y, z = tonumber(best.z) or here.z, name = tostring(best.name), cat = tostring(best.category) },
        "poi_" .. tostring(best.category)
end

function Kinds.travel.start(actor, shell, context, shared, profile, mode, now)
    local T = Purpose.data().purposes.travel
    local here = Purpose.pos(shell)
    if here == nil then return nil end
    local goal, reason = Kinds.travel.pickGoal(actor, shell, shared, here, T, now)
    if goal == nil then return nil end
    local dist = Purpose.flat(here, goal)
    local leg = (T.legTiles + T.legSpread * Purpose.roll(shared, "leg")) * profile.stageScale
    local stages = math.max(1, math.ceil(dist / leg))
    Purpose.metrics.trips = Purpose.metrics.trips + 1
    return {
        kind = "travel", goal = goal, from = here, leg = leg, stages = stages, stage = 1, stagesDone = 0,
        reason = reason, why = "travel:" .. goal.name .. " stage 1/" .. stages,
        untilMs = now + math.max(T.stepMs * 2, dist * T.msPerTile)
            + math.floor(stages / T.longRestEvery) * (Purpose.data().purposes.rest.ms[2] + Purpose.data().purposes.rest.walkMs),
    }
end

function Kinds.travel.subTarget(here, goal, T, shared, shrink)
    local dx, dy = goal.x - here.x, goal.y - here.y
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < 0.5 then return nil end
    local length = math.min(dist, T.subLeg[1] + (T.subLeg[2] - T.subLeg[1]) * Purpose.roll(shared, "sub"))
    for _ = 1, T.loadedTries do
        local x, y = here.x + dx / dist * length, here.y + dy / dist * length
        if Purpose.loaded(x, y, here.z) then return { x = x, y = y, z = here.z } end
        length = length * 0.7
    end
    return nil
end

function Kinds.travel.step(actor, shell, context, shared, purpose, rec, profile, mode, now)
    local T = Purpose.data().purposes.travel
    local here = Purpose.pos(shell)
    if here == nil then return nil, "no_position" end
    local goal = purpose.goal
    local dist = Purpose.flat(here, goal)
    if dist <= T.arriveTiles then
        Purpose.markVisited(shared, Purpose.poiKey({ name = goal.name, x = goal.x, y = goal.y }), T.visitedCap)
        Purpose.metrics.arrived = Purpose.metrics.arrived + 1
        local queue = goal.cat == "camp" and T.afterCamp or T.afterArrival
        shared.queue = {}
        for index = 1, #queue do shared.queue[index] = queue[index] end
        return nil, "done"
    end
    if now >= purpose.untilMs then return nil, "timeout" end
    local sub = rec.subTarget
    if sub ~= nil and sub.purpose == purpose then
        if Purpose.flat(here, sub) <= 4 then
            rec.stageWalked = (rec.stageWalked or 0) + sub.length
            rec.subTarget = nil
            if rec.stageWalked >= purpose.leg then
                rec.stageWalked = 0
                purpose.stagesDone = purpose.stagesDone + 1
                purpose.stage = math.min(purpose.stages, purpose.stagesDone + 1)
                Purpose.metrics.stages = Purpose.metrics.stages + 1
                purpose.why = "travel:" .. goal.name .. " stage " .. purpose.stage .. "/" .. purpose.stages
                local restMs = Purpose.between(shared, T.restMs, "rest")
                if purpose.stagesDone % T.longRestEvery == 0 and Purpose.on("idle") and Kinds.rest.start ~= nil then
                    local resting = Kinds.rest.start(actor, shell, context, shared, profile, mode, now)
                    if resting ~= nil then
                        resting.resume = purpose
                        resting.reason = "stage_rest"
                        Purpose.begin(actor, shared, resting, now)
                        return Kinds.rest.step(actor, shell, context, shared, resting, rec, profile, mode, now)
                    end
                end
                if Purpose.on("idle") then
                    return Purpose.beginDwell(actor, shell, context, shared, rec, profile, now, { ms = restMs, restOnly = true })
                end
            end
        elseif now < sub.untilMs then
            return nil
        else
            rec.subTarget = nil
        end
    end
    local target = Kinds.travel.subTarget(here, goal, T, shared)
    if target == nil then return nil, "unloaded" end
    local state = Purpose.startMove(actor, shell, context, target, "npclife_travel",
        { pace = "walk", timeoutMs = T.stepMs, activity = "travel_leg" })
    if state == nil then return nil, "no_path" end
    rec.subTarget = { x = target.x, y = target.y, z = target.z, length = Purpose.flat(here, target), untilMs = now + T.stepMs, purpose = purpose }
    purpose.why = "travel:" .. goal.name .. " stage " .. purpose.stage .. "/" .. purpose.stages .. " " .. math.floor(dist) .. "t"
    shared.why = purpose.why
    return state
end

function Kinds.scavenge.start(actor, shell, context, shared, profile, mode, now)
    local S = Purpose.data().purposes.scavenge
    if not Purpose.on("search") then return nil end
    local registry = ProjectALife.ModuleRegistry
    if registry == nil or type(registry.evaluate) ~= "function" then return nil end
    if type(registry.allows) == "function" and not registry.allows(actor, "scavenge") then return nil end
    local cap = math.floor(Purpose.between(shared, { profile.buildings[1], profile.buildings[2] + 0.99 }, "buildings"))
    return {
        kind = "scavenge", cap = math.max(1, cap), buildings = 0, rooms = 0, bodySteps = 0,
        lastBuilding = Purpose.memoryOf(actor).lootBuilding,
        sortieUntilMs = profile.card.sortieMs ~= nil and now + Purpose.between(shared, profile.card.sortieMs, "sortie") or nil,
        reason = "search_routine", why = "scavenge:approach", untilMs = now + S.sessionMaxMs,
    }
end

function Kinds.scavenge.bodies(actor, shell, context, purpose, now)
    local S = Purpose.data().purposes.scavenge
    local loot = ProjectALife.BodyLoot
    if loot == nil or type(loot.step) ~= "function" or purpose.bodySteps >= S.bodyStepsMax then return nil end
    purpose.bodySteps = purpose.bodySteps + 1
    local ok, state = pcall(loot.step, actor, shell, context, now)
    if ok and state ~= nil then
        Purpose.metrics.bodies = Purpose.metrics.bodies + 1
        purpose.why = "scavenge:bodies"
        return state
    end
    return nil
end

function Kinds.scavenge.step(actor, shell, context, shared, purpose, rec, profile, mode, now)
    if now >= purpose.untilMs then return nil, "timeout" end
    local memory = Purpose.memoryOf(actor)
    local id = memory.lootBuilding
    if id ~= nil and id ~= purpose.lastBuilding then
        purpose.lastBuilding = id
        purpose.buildings = purpose.buildings + 1
        purpose.rooms = 0
        local visit = Purpose.data().purposes.scavenge.visit
        purpose.visitUntilMs = now + Purpose.skewed(shared, visit.median, visit.p90, visit.minMs, visit.maxMs)
        Purpose.metrics.buildings = Purpose.metrics.buildings + 1
    end
    local phase = memory.lootPhase
    if phase == "work" and purpose.visitUntilMs ~= nil and now >= purpose.visitUntilMs then
        purpose.visitUntilMs = nil
        Purpose.metrics.visitCut = Purpose.metrics.visitCut + 1
        if type(context.persistMemory) == "function" then context.persistMemory(actor, "lootPhase", "leave") end
        phase = "leave"
    end
    if phase == nil and purpose.sortieUntilMs ~= nil and now >= purpose.sortieUntilMs then
        if type(memory.home) == "table" then shared.queue = { "home" } end
        return nil, "done"
    end
    if phase == nil and purpose.buildings >= purpose.cap then
        local bodies = Kinds.scavenge.bodies(actor, shell, context, purpose, now)
        if bodies ~= nil then return bodies end
        return nil, "done"
    end
    local state = nil
    local registry = ProjectALife.ModuleRegistry
    if registry ~= nil and type(registry.evaluate) == "function" then
        local view = setmetatable({ mode = "scavenge" }, { __index = context })
        state = registry.evaluate("decision", actor, shell, view, "scavenge")
    end
    if state ~= nil then
        memory = Purpose.memoryOf(actor)
        phase = memory.lootPhase
        local rooms = type(memory.lootRooms) == "table" and #memory.lootRooms or 0
        local index = tonumber(memory.lootRoomIndex) or 0
        if phase == "work" and index > purpose.rooms then
            Purpose.metrics.rooms = Purpose.metrics.rooms + (index - purpose.rooms)
            purpose.rooms = index
        end
        local label = tostring(phase or "next")
        if phase == "work" then label = "room " .. index .. "/" .. rooms end
        purpose.why = "scavenge:" .. tostring(memory.lootBuilding or "none") .. " " .. label
        shared.why = purpose.why
        return state
    end
    if Purpose.memoryOf(actor).lootPhase == nil then
        local bodies = Kinds.scavenge.bodies(actor, shell, context, purpose, now)
        if bodies ~= nil then return bodies end
        return nil, purpose.buildings > 0 and "done" or "no_building"
    end
    return nil
end

function Kinds.rest.spotOf(shell, radius, shared)
    if type(Purpose.adapters.restSpot) == "function" then return Purpose.adapters.restSpot(shell, radius) end
    local life = ProjectALife.ModuleIdleLife
    local clues = ProjectALife.Clues
    if life == nil or clues == nil or type(life.pickBuilding) ~= "function" or type(clues.roomsToSearch) ~= "function" then
        return nil
    end
    local ok, id, square = pcall(life.pickBuilding, shell, radius)
    if not ok or id == nil or square == nil then return nil end
    local rooms = clues.roomsToSearch(square, 6)
    if type(rooms) ~= "table" or #rooms == 0 then return nil end
    return rooms[1 + math.floor(Purpose.roll(shared, "room") * #rooms) % #rooms], id
end

function Kinds.rest.start(actor, shell, context, shared, profile, mode, now)
    local R = Purpose.data().purposes.rest
    local spot, building = Kinds.rest.spotOf(shell, R.indoorsRadius, shared)
    local indoors = spot ~= nil
    local restMs = Purpose.between(shared, indoors and R.ms or R.outdoorMs, "restms")
    if indoors and profile.card.longRestMs ~= nil and Purpose.roll(shared, "longrest") < R.longChance then
        restMs = Purpose.between(shared, profile.card.longRestMs, "longrestms")
    end
    return {
        kind = "rest", spot = spot, building = building, tries = 0, started = false, restMs = restMs,
        reason = indoors and "rest_indoors" or "rest_outside", why = indoors and "rest:indoors" or "rest:outside",
        untilMs = now + restMs + R.walkMs,
    }
end

function Kinds.rest.step(actor, shell, context, shared, purpose, rec, profile, mode, now)
    if purpose.started then return nil, "done" end
    local here = Purpose.pos(shell)
    if here == nil then return nil, "no_position" end
    if purpose.spot ~= nil and Purpose.flat(here, purpose.spot) > 2.5 then
        if purpose.tries < 3 then
            purpose.tries = purpose.tries + 1
            local state = Purpose.startMove(actor, shell, context, purpose.spot, "npclife_rest",
                { pace = "walk", timeoutMs = 20000, doorsOnly = true, activity = "rest_walk" })
            if state ~= nil then return state end
        end
        purpose.spot, purpose.why = nil, "rest:outside"
        shared.why = purpose.why
    end
    purpose.started = true
    return Purpose.beginDwell(actor, shell, context, shared, rec, profile, now,
        { ms = purpose.restMs, restOnly = true, kind = "sit" })
end

function Kinds.guard.start(actor, shell, context, shared, profile, mode, now)
    local G = Purpose.data().purposes.guard
    local memory = Purpose.memoryOf(actor)
    local here = Purpose.pos(shell)
    local anchor = type(memory.home) == "table" and memory.home or type(memory.spawnOrigin) == "table" and memory.spawnOrigin or here
    if anchor == nil or tonumber(anchor.x) == nil or tonumber(anchor.y) == nil then return nil end
    return {
        kind = "guard", anchor = { x = tonumber(anchor.x), y = tonumber(anchor.y), z = tonumber(anchor.z) or 0 }, tries = 0,
        reason = "hold_post", why = "guard:post", untilMs = now + Purpose.between(shared, G.ms, "guard"),
    }
end

function Kinds.guard.step(actor, shell, context, shared, purpose, rec, profile, mode, now)
    local here = Purpose.pos(shell)
    if here == nil then return nil, "no_position" end
    if Purpose.flat(here, purpose.anchor) > 5 and purpose.tries < 3 then
        purpose.tries = purpose.tries + 1
        local state = Purpose.startMove(actor, shell, context, purpose.anchor, "npclife_guard_post",
            { pace = "walk", timeoutMs = 30000, activity = "guard_walk" })
        if state ~= nil then return state end
    end
    return Purpose.beginDwell(actor, shell, context, shared, rec, profile, now,
        { guard = Purpose.data().idleGuard, ms = Purpose.between(shared, { 4000, 10000 }, "guardms") })
end

function Kinds.patrol.start(actor, shell, context, shared, profile, mode, now)
    if mode ~= "patrol" then return nil end
    local P = Purpose.data().purposes.patrol
    return {
        kind = "patrol", reason = "patrol_route", why = "patrol:route",
        untilMs = now + Purpose.between(shared, P.ms, "patrol"),
    }
end

function Kinds.patrol.step()
    return nil
end

return Kinds
