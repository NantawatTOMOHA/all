require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/TowerWar/ALifeTowerWarData"
require "ProjectALife/TowerWar/ALifeTowerWarPlan"
require "ProjectALife/TowerWar/ALifeTowerWarRules"
require "ProjectALife/TowerWar/ALifeTowerWarFactions"
require "ProjectALife/TowerWar/ALifeTowerWarWorld"
require "ProjectALife/TowerWar/ALifeTowerWarBuild"
require "ProjectALife/TowerWar/ALifeTowerWarEdge"
require "ProjectALife/TowerWar/ALifeTowerWarStairs"

ProjectALife = ProjectALife or {}

local Director = {
    overrides = {}, adapters = nil, state = nil, seq = 0,
    sweep = { cursor = 0, passes = 0, doneAt = 0 }, retireQueue = nil, jobs = {}, cuts = {},
    next = { sweep = 0, street = 0, floor = 0, build = 0, census = 0, intruders = 0 },
    lastCensus = nil, lastFloor = 0, lastDistance = -1, recent = {}, floorTries = {},
    metrics = { ticks = 0, started = 0, cleared = 0, retired = 0, streets = 0, floorsSpawned = 0, squads = 0, refused = 0,
        built = 0, retiredFloors = 0, last = "none" },
}
ProjectALife.TowerWar = Director

function Director.reset()
    Director.state, Director.adapters, Director.overrides, Director.seq = nil, nil, {}, 0
    Director.sweep = { cursor = 0, passes = 0, doneAt = 0 }
    Director.retireQueue, Director.jobs, Director.cuts = nil, {}, {}
    Director.next = { sweep = 0, street = 0, floor = 0, build = 0, census = 0, intruders = 0 }
    Director.lastCensus, Director.lastFloor, Director.lastDistance = nil, 0, -1
    Director.recent, Director.floorTries = {}, {}
    Director.metrics = { ticks = 0, started = 0, cleared = 0, retired = 0, streets = 0, floorsSpawned = 0, squads = 0, refused = 0,
        built = 0, retiredFloors = 0, last = "none" }
end

function Director.configure(options)
    options = type(options) == "table" and options or {}
    Director.overrides = type(options.adapters) == "table" and options.adapters or {}
    Director.adapters = nil
    return true
end

function Director.api()
    if Director.adapters == nil then
        local merged = {}
        for key, value in pairs(ProjectALife.TowerWarWorld) do
            if type(value) == "function" then merged[key] = value end
        end
        merged.build = ProjectALife.TowerWarBuild.adapters()
        merged.stairs = ProjectALife.TowerWarStairs.adapters()
        local ending = ProjectALife.EndingWorld
        if ending ~= nil and type(ending.placePlayer) == "function" then merged.placePlayer = ending.placePlayer end
        for key, value in pairs(Director.overrides) do merged[key] = value end
        Director.adapters = merged
    end
    return Director.adapters
end

function Director.on(name) return ProjectALife.TowerWarRules.on(name) end
function Director.n() return ProjectALife.TowerWarData.n end

function Director.out(text)
    local api = Director.api()
    if type(api.log) == "function" then api.log(text) end
end

function Director.load()
    if Director.state ~= nil then return Director.state end
    local saved = Director.api().load()
    local state = type(saved) == "table" and saved or {}
    if type(state.phase) ~= "string" then state.phase = "idle" end
    state.streetDone = type(state.streetDone) == "table" and state.streetDone or {}
    state.streetTries = type(state.streetTries) == "table" and state.streetTries or {}
    state.floors = type(state.floors) == "table" and state.floors or {}
    state.built = type(state.built) == "table" and state.built or {}
    state.retired = type(state.retired) == "table" and state.retired or {}
    state.squads = type(state.squads) == "table" and state.squads or {}
    state.cut = type(state.cut) == "table" and state.cut or {}
    Director.state = state
    return state
end

function Director.save()
    local api = Director.api()
    if type(api.save) ~= "function" then return false end
    return api.save(Director.load()) == true
end

function Director.phase(name)
    local state = Director.load()
    state.phase = name
    Director.save()
    Director.out("phase " .. name)
end

function Director.stop(reason)
    local state = Director.load()
    if state.stopped ~= nil then return end
    state.stopped = reason
    Director.save()
    Director.out("stopped " .. tostring(reason))
end

function Director.begin(hours, how)
    local state = Director.load()
    local api, n = Director.api(), Director.n()
    local tower = ProjectALife.TowerWarData.tower
    state.startedAt, state.how = hours, how
    Director.retireQueue = api.areaNpcs(tower.x, tower.y, n.clearRadius)
    Director.sweep = { cursor = 0, passes = 0, doneAt = 0 }
    Director.metrics.started = Director.metrics.started + 1
    Director.phase("clear")
    Director.out("start " .. tostring(how) .. " npcs=" .. #Director.retireQueue)
end

function Director.clearStep(now)
    local api, n = Director.api(), Director.n()
    local tower = ProjectALife.TowerWarData.tower
    local queue = Director.retireQueue or {}
    local budget = n.npcRetirePerTick
    while budget > 0 and #queue > 0 do
        local uid = table.remove(queue)
        if api.retire(uid, "towerwar") then Director.metrics.retired = Director.metrics.retired + 1 end
        budget = budget - 1
    end
    local out = api.sweepZombies(Director.sweep, tower.x, tower.y, n.clearRadius, n.sweepSlice, n.sweepRemovePerTick)
    Director.metrics.cleared = Director.metrics.cleared + (out.removed or 0)
    if out.done then Director.sweep.passes = Director.sweep.passes + 1 end
    if #queue == 0 and Director.sweep.passes >= 1 then
        Director.retireQueue = nil
        Director.phase("war")
    end
end

function Director.keepClear(now)
    if now < Director.next.sweep then return end
    local api, n = Director.api(), Director.n()
    local tower = ProjectALife.TowerWarData.tower
    local out = api.sweepZombies(Director.sweep, tower.x, tower.y, n.keepClearRadius, n.sweepSlice, n.sweepRemovePerTick)
    Director.metrics.cleared = Director.metrics.cleared + (out.removed or 0)
    Director.next.sweep = now + (out.done and n.sweepEveryMs or 250)
end

function Director.zombieStep(now)
    local api, n = Director.api(), Director.n()
    local tower = ProjectALife.TowerWarData.tower
    local out = api.sweepZombies(Director.sweep, tower.x, tower.y, n.clearRadius, n.sweepSlice, n.sweepRemovePerTick)
    Director.metrics.cleared = Director.metrics.cleared + (out.removed or 0)
    if out.done then Director.sweep.passes = Director.sweep.passes + 1 end
    if Director.sweep.passes >= 1 then Director.phase("war") end
end

function Director.clearFloor(f)
    local api = Director.api()
    if type(api.sweepFloor) ~= "function" then return 0 end
    local removed = tonumber(api.sweepFloor(f, ProjectALife.TowerWarData.war.floorSweepCap)) or 0
    Director.metrics.cleared = Director.metrics.cleared + removed
    Director.metrics.floorSweeps = (Director.metrics.floorSweeps or 0) + 1
    return removed
end

function Director.intruderStep(now)
    if now < Director.next.intruders then return 0 end
    local war = ProjectALife.TowerWarData.war
    Director.next.intruders = now + war.intruderEveryMs
    local api = Director.api()
    if type(api.intruders) ~= "function" then return 0 end
    local gone = 0
    for _, uid in ipairs(api.intruders(war.intruderPerStep)) do
        if api.retire(uid, "towerwar_exclusive") then gone = gone + 1 end
    end
    Director.metrics.intruders = (Director.metrics.intruders or 0) + gone
    return gone
end

function Director.liveCap()
    if Director.on("towerwar_allfloors") then return ProjectALife.TowerWarData.war.liveCap end
    return Director.n().liveCap
end

function Director.cutStep(f, pos)
    local stairs = ProjectALife.TowerWarStairs
    local state = Director.load()
    local fk = Director.fk(f)
    local job = Director.cuts[fk]
    if job == nil then
        job = stairs.job(f)
        Director.cuts[fk] = job
    end
    local ran, done = stairs.run(job, Director.api().stairs, pos)
    if done then
        state.cut[fk] = true
        Director.cuts[fk] = nil
        Director.metrics.cut = (Director.metrics.cut or 0) + job.cut
        Director.save()
        Director.out("stairs floor " .. f .. " cut=" .. job.cut .. " patched=" .. job.patched .. " " .. tostring(job.why))
    end
    return ran
end

function Director.fk(f) return tostring(f) end

function Director.census(now, force)
    if not force and Director.lastCensus ~= nil and now < Director.next.census then return Director.lastCensus end
    Director.lastCensus = Director.api().census()
    Director.next.census = now + 1500
    return Director.lastCensus
end

function Director.issue(now, kind, floor, count, id)
    local list = Director.recent
    list[#list + 1] = { at = now, kind = kind, floor = floor, count = count, id = id }
end

function Director.settle(id)
    local keep = {}
    for _, row in ipairs(Director.recent) do
        if row.id ~= id then keep[#keep + 1] = row end
    end
    Director.recent = keep
end

function Director.counts(now)
    local base = Director.census(now, true)
    local out = { total = base.total, street = base.street, floors = {} }
    for f, count in pairs(base.floors) do out.floors[f] = count end
    local keep = {}
    for _, row in ipairs(Director.recent) do
        if now - row.at < Director.n().recentMs then
            keep[#keep + 1] = row
            out.total = out.total + row.count
            if row.kind == "street" then out.street = out.street + row.count end
            if row.floor ~= nil then out.floors[row.floor] = (out.floors[row.floor] or 0) + row.count end
        end
    end
    Director.recent = keep
    return out
end

function Director.nextId(prefix)
    Director.seq = Director.seq + 1
    return "tw:" .. prefix .. ":" .. tostring(Director.seq)
end

function Director.slots(x, y, z, count)
    local offsets = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 }, { 1, -1 } }
    local out = {}
    for index = 1, count do
        local offset = offsets[index]
        out[index] = { x = x + offset[1] + 0.5, y = y + offset[2] + 0.5, z = z }
    end
    return out
end

function Director.floorRequest(f, item, anchorIndex)
    local rules, plan = ProjectALife.TowerWarRules, ProjectALife.TowerWarPlan
    local row = plan.floors[f]
    if row == nil or row.zone == nil or #row.anchors == 0 then return nil, "no_anchor" end
    local squads = rules.squadsOn()
    local slot = ((anchorIndex - 1) % #row.anchors) + 1
    if squads and anchorIndex == 2 then slot = #row.anchors end
    local anchor = row.anchors[slot]
    local ids = rules.profileIds(item.faction, item.count)
    if #ids == 0 then return nil, "no_profiles" end
    local zone = row.zone
    local mode, stance = "guard", "garrison"
    if Director.on("towerwar_allfloors") then mode = rules.floorMode(anchorIndex) end
    if mode ~= "guard" then stance = nil end
    return {
        args = {
            requestId = Director.nextId("f" .. f .. item.faction), count = #ids, profileIds = ids,
            x = anchor[1], y = anchor[2], z = row.z, distance = 0, separation = 1, radius = 6,
            mode = mode, stance = stance, slots = Director.slots(anchor[1], anchor[2], row.z, #ids), animation = "normal",
            startGroup = true, hostileOverride = true, playerStance = "hostile", playerKeepOut = 0, adminPick = true,
            encounterPersistent = true, encounterId = "towerwar", conducts = rules.conducts(item.faction, #ids),
            atomicGroup = squads or nil,
            garrisonBounds = { x1 = zone.x1, y1 = zone.y1, x2 = zone.x2, y2 = zone.y2, z = row.z },
        },
        tag = { floor = f, faction = item.faction },
        onDone = function(id) Director.settle(id) end,
    }
end

function Director.streetRequest(entry)
    local rules = ProjectALife.TowerWarRules
    local ids = rules.profileIds(entry.faction, entry.count)
    if #ids == 0 then return nil, "no_profiles" end
    local house = entry.kind == "house"
    local args = {
        requestId = Director.nextId("s" .. entry.id), count = #ids, profileIds = ids,
        x = entry.x, y = entry.y, z = entry.z, distance = 0, separation = 2, radius = entry.radius,
        mode = house and "guard" or "assault", stance = "guard", slots = Director.slots(entry.x, entry.y, entry.z, #ids),
        animation = "normal", startGroup = true, hostileOverride = true, playerStance = "hostile", playerKeepOut = 0,
        adminPick = true, encounterPersistent = true, encounterId = "towerwar", conducts = rules.conducts(entry.faction, #ids),
        holdPost = house or nil,
    }
    if house then
        args.garrisonBounds = { x1 = entry.x - 12, y1 = entry.y - 12, x2 = entry.x + 12, y2 = entry.y + 12, z = entry.z }
    end
    return { args = args, tag = { street = entry.id, faction = entry.faction }, onDone = function(id) Director.settle(id) end }
end

function Director.streetStep(player, pos, now, force)
    local state, api, n = Director.load(), Director.api(), Director.n()
    local rules = ProjectALife.TowerWarRules
    if not force and now < Director.next.street then return 0 end
    Director.next.street = now + n.streetEveryMs
    local pending = false
    for _, entry in ipairs(ProjectALife.TowerWarData.street) do
        if rules.streetDue(entry, state, now) then pending = true break end
    end
    if not pending then return 0 end
    local counts = Director.counts(now)
    for _, entry in ipairs(ProjectALife.TowerWarData.street) do
        if rules.streetDue(entry, state, now) then
            local near = force or rules.distance(pos.x, pos.y, entry.x, entry.y) <= n.streetSpawnRange
            local room = math.min(rules.room(counts.street, n.streetCap, entry.count), rules.room(counts.total, n.liveCap, entry.count))
            if near and room >= entry.count and api.queueRoom() >= entry.count + n.streetQueueRoom then
                local request = Director.streetRequest(entry)
                local ok, why = false, "no_request"
                if request ~= nil then
                    Director.issue(now, "street", nil, entry.count, request.args.requestId)
                    ok, why = api.spawn(player, request)
                    if not ok then Director.settle(request.args.requestId) end
                end
                if ok then
                    state.streetDone[entry.id] = true
                    Director.metrics.streets = Director.metrics.streets + 1
                    Director.metrics.squads = Director.metrics.squads + 1
                    Director.out("street " .. entry.id .. " " .. entry.faction .. " x" .. entry.count)
                else
                    state.streetTries[entry.id] = (state.streetTries[entry.id] or 0) + 1
                    Director.metrics.refused = Director.metrics.refused + 1
                    Director.metrics.last = tostring(why)
                end
                Director.save()
                return ok and 1 or 0
            end
        end
    end
    return 0
end

function Director.spawnFloor(player, f, now, ignoreCaps)
    local state, api, n = Director.load(), Director.api(), Director.n()
    local rules = ProjectALife.TowerWarRules
    local fk = Director.fk(f)
    if state.floors[fk] == true or state.retired[fk] == true then return 0, "done" end
    local counts = Director.counts(now)
    local roster = rules.floorRoster(f)
    local made, failed = 0, nil
    if Director.on("towerwar_clearzombies") then Director.clearFloor(f) end
    for index, item in ipairs(roster) do
        local squadKey = fk .. ":" .. item.faction
        if state.squads[squadKey] ~= true then
            local room = rules.room(counts.floors[f] or 0, n.floorCap, item.count)
            local total = rules.room(counts.total, Director.liveCap(), item.count)
            if not ignoreCaps and (room < item.count or total < item.count) then return made, "cap" end
            if api.queueRoom() < item.count + 2 then return made, "queue" end
            local request, why = Director.floorRequest(f, item, index)
            local ok, reason = false, why
            if request ~= nil then
                Director.issue(now, "floor", f, item.count, request.args.requestId)
                ok, reason = api.spawn(player, request)
                if not ok then Director.settle(request.args.requestId) end
            end
            if not ok then
                failed = tostring(reason)
                Director.metrics.refused = Director.metrics.refused + 1
                Director.metrics.last = failed
                break
            end
            made = made + 1
            state.squads[squadKey] = true
            counts.total = counts.total + item.count
            counts.floors[f] = (counts.floors[f] or 0) + item.count
            Director.metrics.squads = Director.metrics.squads + 1
        end
    end
    if failed ~= nil then
        Director.floorTries[fk] = (Director.floorTries[fk] or 0) + 1
        if Director.floorTries[fk] >= n.giveUpTries then
            state.retired[fk] = true
            Director.out("floor " .. f .. " given up " .. failed)
        end
        Director.save()
        return made, failed
    end
    state.floors[fk] = true
    Director.metrics.floorsSpawned = Director.metrics.floorsSpawned + 1
    Director.save()
    Director.out("floor " .. f .. " squads=" .. made)
    return made, "ok"
end

function Director.retireBehind(playerFloor, census)
    local state, api = Director.load(), Director.api()
    local rules = ProjectALife.TowerWarRules
    local old = rules.floorsToRetire(playerFloor, state.floors)
    if #old == 0 then return 0 end
    local limit = playerFloor - Director.n().floorBehind
    local done = 0
    for _, row in ipairs(census.uids or {}) do
        if row.floor ~= nil and row.floor < limit and api.retire(row.uid, "towerwar_behind") then done = done + 1 end
    end
    for _, f in ipairs(old) do
        local fk = Director.fk(f)
        state.floors[fk] = nil
        state.retired[fk] = true
    end
    Director.metrics.retiredFloors = Director.metrics.retiredFloors + #old
    Director.save()
    return done
end

function Director.floorStep(player, pos, now)
    if now < Director.next.floor then return end
    local api, n = Director.api(), Director.n()
    local rules = ProjectALife.TowerWarRules
    Director.next.floor = now + n.floorEveryMs
    local d = rules.towerDistance(pos.x, pos.y)
    local inside = rules.inFoot(pos.x, pos.y, n.insideMargin) and api.inside(pos.x, pos.y, pos.z)
    local floor = rules.floorOf(pos.z)
    Director.lastFloor = floor
    local wanted = {}
    if Director.on("towerwar_allfloors") then
        if inside or d <= n.groundRange then wanted = rules.floorsAhead(floor, inside) end
    elseif inside then wanted = rules.floorsWanted(floor)
    elseif d <= n.groundRange then wanted = { 1 } end
    for _, f in ipairs(wanted) do
        local made, why = Director.spawnFloor(player, f, now, false)
        if made > 0 or why == "cap" or why == "queue" then break end
    end
    if inside then Director.retireBehind(floor, Director.census(now, false)) end
    if inside then Director.streetStandDown(floor, Director.census(now, false)) end
end

function Director.streetStandDown(playerFloor, census)
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("helisq_tower_streets") ~= true then return 0 end
    local war = ProjectALife.TowerWarData.war
    if playerFloor < (tonumber(war.streetRetireFloor) or 4) then return 0 end
    local state, api = Director.load(), Director.api()
    for _, entry in ipairs(ProjectALife.TowerWarData.street) do state.streetDone[entry.id] = true end
    local done, budget = 0, tonumber(war.streetRetirePerStep) or 6
    for _, row in ipairs(census.uids or {}) do
        if done >= budget then break end
        if row.street ~= nil and api.retire(row.uid, "towerwar_street_down") then done = done + 1 end
    end
    if done > 0 then
        Director.metrics.streetDown = (Director.metrics.streetDown or 0) + done
        Director.lastCensus = nil
        Director.save()
    end
    return done
end

function Director.buildStep(player, pos, now, force)
    if not Director.on("towerwar_build") then return end
    if not force and now < Director.next.build then return end
    local api, n = Director.api(), Director.n()
    local rules = ProjectALife.TowerWarRules
    Director.next.build = now + n.buildEveryMs
    if rules.towerDistance(pos.x, pos.y) > n.triggerRange then return end
    local state = Director.load()
    local floor = rules.floorOf(pos.z)
    for f = floor, math.min(ProjectALife.TowerWarData.tower.topFloor, floor + n.buildAheadFloors) do
        local fk = Director.fk(f)
        if state.built[fk] ~= true then
            local job = Director.jobs[fk]
            if job == nil then
                job = ProjectALife.TowerWarBuild.job(f)
                Director.jobs[fk] = job
            end
            local ran, done = ProjectALife.TowerWarBuild.run(job, api.build, n.buildOpsPerTick, n.buildBudgetMs)
            if done then
                state.built[fk] = true
                Director.jobs[fk] = nil
                Director.metrics.built = Director.metrics.built + 1
                Director.save()
                Director.out("built floor " .. f .. " failed=" .. job.failed)
            end
            if ran > 0 then return end
        elseif Director.on("towerwar_stairs") and state.cut[fk] ~= true then
            if Director.cutStep(f, pos) > 0 then return end
        end
    end
end

function Director.step(now, hours)
    local api, n = Director.api(), Director.n()
    local rules = ProjectALife.TowerWarRules
    local player = api.player()
    if player == nil or api.alive(player) ~= true then return end
    local pos = api.position(player)
    if pos == nil then return end
    local state = Director.load()
    local active, why = rules.active(state, api.ending(), hours)
    local d = rules.towerDistance(pos.x, pos.y)
    Director.lastDistance = d
    if state.phase == "idle" then
        if not active then return end
        if state.forced ~= true and d > n.triggerRange then return end
        if state.forced == true and d > n.resumeRange then return end
        Director.begin(hours, why)
        return
    end
    if state.phase == "done" then return end
    if state.stopped ~= nil then return end
    if state.forced ~= true and not active then
        Director.stop("window_closed")
        return
    end
    if d > n.resumeRange then return end
    Director.metrics.ticks = Director.metrics.ticks + 1
    if Director.on("towerwar_exclusive") then Director.intruderStep(now) end
    if state.phase == "clear" then
        if Director.on("towerwar_clear") then Director.clearStep(now)
        elseif Director.on("towerwar_clearzombies") then Director.zombieStep(now)
        else Director.phase("war") end
        return
    end
    if Director.on("towerwar_clear") then Director.keepClear(now) end
    if not Director.on("towerwar_clear") and Director.on("towerwar_clearzombies") then Director.keepClear(now) end
    if Director.on("towerwar_street") then Director.streetStep(player, pos, now, false) end
    if Director.on("towerwar_floors") then Director.floorStep(player, pos, now) end
    Director.buildStep(player, pos, now, false)
    if pos.z >= ProjectALife.TowerWarData.tower.roofZ - 0.5 and rules.inFoot(pos.x, pos.y, 1) then Director.stop("roof") end
end

function Director.tick()
    if not ProjectALife.TowerWarRules.on("towerwar_master") then return end
    local compat = ProjectALife.MapCompat
    if compat ~= nil and compat.blocks("towerwar") then return end
    local rules = ProjectALife.TowerWarRules
    if not rules.allowed(rules.environment()) then return end
    local api = Director.api()
    Director.step(api.nowMs(), api.hours())
end

function Director.qaLine()
    local state = Director.load()
    local m = Director.metrics
    local floors, built = 0, 0
    for _ in pairs(state.floors) do floors = floors + 1 end
    for _ in pairs(state.built) do built = built + 1 end
    local census = Director.lastCensus or { total = 0, street = 0 }
    local streets = 0
    for _ in pairs(state.streetDone) do streets = streets + 1 end
    return string.format("TowerWar phase=%s forced=%s stopped=%s dist=%d floor=%d live=%d street=%d/%d floors=%d built=%d cleared=%d retired=%d refused=%d last=%s",
        tostring(state.phase), tostring(state.forced == true), tostring(state.stopped), math.floor(Director.lastDistance), Director.lastFloor,
        census.total, streets, #ProjectALife.TowerWarData.street, floors, built, m.cleared, m.retired, m.refused, tostring(m.last))
        .. " cut=" .. tostring(m.cut or 0) .. " intruders=" .. tostring(m.intruders or 0) .. " floorSweeps=" .. tostring(m.floorSweeps or 0)
        .. " " .. ProjectALife.TowerWarEdge.line()
end

function Director.admin(player, action)
    local api = Director.api()
    local rules = ProjectALife.TowerWarRules
    if not Director.on("towerwar_admin") then return { ok = false, text = "Tower war admin rows are off" } end
    local state = Director.load()
    local now, hours = api.nowMs(), api.hours()
    local pos = api.position(player) or { x = 0, y = 0, z = 0 }
    local data = ProjectALife.TowerWarData
    if action == "towerwar_qa" then return { ok = true, text = Director.qaLine() }
    elseif action == "towerwar_force" then
        state.forced, state.stopped = true, nil
        if state.phase == "done" then state.phase = "idle" end
        Director.save()
        return { ok = true, text = "Tower war forced, it starts when you are within " .. data.n.resumeRange .. " tiles of the tower" }
    elseif action == "towerwar_goto" then
        if type(api.placePlayer) == "function" then api.placePlayer(player, data.tower.plaza.x, data.tower.plaza.y, 0) end
        return { ok = true, text = "Moved to the tower plaza" }
    elseif action == "towerwar_next" then
        state.stopped = nil
        for f = 1, data.tower.topFloor do
            if state.floors[Director.fk(f)] ~= true and state.retired[Director.fk(f)] ~= true then
                local made, why = Director.spawnFloor(player, f, now, true)
                return { ok = made > 0, text = "Floor " .. f .. " squads " .. made .. " " .. tostring(why) }
            end
        end
        return { ok = false, text = "Every floor is spawned" }
    elseif action == "towerwar_street" then
        state.stopped = nil
        local count = 0
        for _ = 1, #data.street do count = count + Director.streetStep(player, pos, now, true) end
        return { ok = count > 0, text = "Street squads spawned: " .. count }
    elseif action == "towerwar_build" then
        local floor = rules.floorOf(pos.z)
        state.built[Director.fk(floor)] = nil
        Director.jobs[Director.fk(floor)] = nil
        local job = ProjectALife.TowerWarBuild.job(floor)
        Director.jobs[Director.fk(floor)] = job
        Director.buildStep(player, pos, now, true)
        return { ok = true, text = "Floor " .. floor .. " build started, " .. #job.ops .. " steps, " .. data.n.buildOpsPerTick .. " per tick" }
    elseif action == "towerwar_clear" then
        local census = Director.census(now, true)
        local gone = 0
        for _, row in ipairs(census.uids) do
            if api.retire(row.uid, "towerwar_admin") then gone = gone + 1 end
        end
        local out = api.sweepZombies({ cursor = 0 }, data.tower.x, data.tower.y, data.n.clearRadius, 4000, 4000)
        return { ok = true, text = "Tower actors removed " .. gone .. ", zombies removed " .. (out.removed or 0) }
    elseif action == "towerwar_stop" then
        Director.stop("admin")
        return { ok = true, text = "Tower war stopped, nothing spawns until reset or force" }
    elseif action == "towerwar_reset" then
        for key in pairs(state) do state[key] = nil end
        state.phase = "idle"
        Director.state, Director.jobs, Director.retireQueue = nil, {}, nil
        api.save(state)
        Director.state = nil
        Director.load()
        return { ok = true, text = "Tower war reset to idle, built floors forgotten, the world keeps what was built" }
    end
    return { ok = false, text = "Unknown tower war action" }
end

return Director
