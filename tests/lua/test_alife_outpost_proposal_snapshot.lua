-- Regression test: proposal checks use one compact registry snapshot, not deep light copies.
local listCalls, proposalListCalls, countCalls = 0, 0, 0
local sites = {
    { id = "site:1", state = "built", presetId = "camp", factionId = "f1", x = 10, y = 20,
        bounds = { x1 = 1, y1 = 2, x2 = 3, y2 = 4, z = 0 }, props = { { x = 1, y = 2 } } },
    { id = "site:2", state = "expired", presetId = "camp", factionId = "f2", x = 30, y = 40,
        bounds = { x1 = 5, y1 = 6, x2 = 7, y2 = 8, z = 0 }, props = { { x = 5, y = 6 } } },
    { id = "site:3", state = "proposed", presetId = "building", factionId = "f1", x = 50, y = 60,
        bounds = { x1 = 9, y1 = 10, x2 = 11, y2 = 12, z = 0 }, props = { { x = 9, y = 10 } } },
}

local originalRequire = require
require = function() return true end
ProjectALife = {
    OutpostPresets = {
        list = {},
        get = function() return { kit = {} } end,
        rotationOk = function() return true end,
    },
    OutpostRegistry = {
        list = function()
            listCalls = listCalls + 1
            error("proposal path must not call deep-copy Registry.list")
        end,
        proposalList = function()
            proposalListCalls = proposalListCalls + 1
            local result = {}
            for _, site in ipairs(sites) do
                result[#result + 1] = {
                    id = site.id, state = site.state, presetId = site.presetId,
                    factionId = site.factionId, x = site.x, y = site.y,
                    bounds = type(site.bounds) == "table" and {
                        x1 = site.bounds.x1, y1 = site.bounds.y1,
                        x2 = site.bounds.x2, y2 = site.bounds.y2, z = site.bounds.z,
                    } or nil,
                }
            end
            return result
        end,
        count = function()
            countCalls = countCalls + 1
            return 2
        end,
    },
    OutpostBuilder = { streamGuard = {} },
    Telemetry = {},
    Runtime = {
        details = {},
        noteDetail = function(name, elapsed)
            ProjectALife.Runtime.details[name] = elapsed
        end,
    },
    Interop = {},
}
local ok, Director = pcall(dofile,
    "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostDirector.lua")
require = originalRequire
if not ok then error(Director) end

local snapshot, active = Director.proposalSitesSnapshot()
assert(#snapshot == 3, "snapshot must retain every registry row")
assert(active == 2, "active count must exclude expired sites")
assert(proposalListCalls == 1, "proposal snapshot must be read exactly once")
assert(listCalls == 0, "proposal snapshot must avoid deep-copy Registry.list")
assert(snapshot[1].factionId == "f1" and snapshot[1].x == 10 and snapshot[1].y == 20,
    "compact snapshot must preserve faction and position fields")
assert(snapshot[1].bounds.x1 == 1 and snapshot[1].bounds.y2 == 4,
    "compact snapshot must include only the bounds needed by ground ownership checks")
assert(snapshot[1].props == nil,
    "compact snapshot must not copy prop metadata")

-- Faction-cap checks must consume the same proposal snapshot. Registry.list()
-- deliberately errors above, so this catches a hidden recursive-copy fallback.
local factionCounts = Director.factionCounts(snapshot)
assert(factionCounts.f1 == 2 and factionCounts.f2 == 1,
    "faction counts must preserve existing counts, including expired registry rows")
assert(listCalls == 0, "faction counts must not fall back to deep-copy Registry.list")

-- All helpers accept and reuse the same compact snapshot. None may re-read the
-- registry or call Registry.count when the active count is supplied.
assert(Director.capSites(nil, snapshot) == snapshot, "capSites must reuse the supplied snapshot")
assert(Director.siteCapped(nil, snapshot, active) == false, "site cap result must use supplied active count")
local compounds = Director.compounds(nil, nil, snapshot)
assert(compounds == 0, "no compound sites in fixture")
local outdoor = Director.countOutdoor(Director.capSites(nil, snapshot), function() return nil end)
assert(outdoor == 2, "outdoor count must exclude expired sites")
assert(proposalListCalls == 1, "proposal helpers must not re-read Registry.proposalList")
assert(listCalls == 0, "proposal helpers must not call Registry.list")
assert(countCalls == 0, "proposal helpers must not call Registry.count when count is supplied")

-- The incremental holder warm-up runs before proposeOpen and must use the same
-- compact snapshot. Otherwise its first cache miss still deep-copies Registry.list.
ProjectALife.Experiments = {
    enabled = function(name) return name == "outposts2_rotation" end,
}
ProjectALife.Catalog = { current = {} }
ProjectALife.FactionSpawnRules = {
    anyPick = function(_, _, _, _, _, _, filter) return filter({ id = "f3" }) end,
    holdsGround = function() return true end,
    seatAllows = function() return true end,
}
ProjectALife.OutpostPresets.list = {
    { id = "preset_a", kit = {} },
    { id = "preset_b", kit = {} },
}
Director.settings.perFaction = 2
Director.holderCache = nil
Director.holderWarmActive = nil
Director.holderWarmHour = nil
Director.holderWarmReadyHour = nil
local ready = Director.warmHolderCache(12, 1)
assert(ready == false, "holder warm-up should process only its configured one-preset budget")
assert(proposalListCalls == 2, "holder warm-up should take exactly one compact snapshot")
assert(listCalls == 0, "holder warm-up must not call deep-copy Registry.list")
ready = Director.warmHolderCache(12, 1)
assert(ready == true, "holder warm-up should finish after the second preset")
assert(proposalListCalls == 2, "holder warm-up must reuse its snapshot across ticks")
assert(listCalls == 0, "holder warm-up must not fall back to deep-copy Registry.list")

-- Expensive scan stages must be visible in the regular ALIFE-PERF detail output.
local originalStamp = Director.stamp
Director.stamp = function() return 100 end
Director.noteStage("ground", 0)
Director.noteCheck("campInTown", 0)
Director.stamp = originalStamp
assert(ProjectALife.Runtime.details["outposts:stage:ground"] == 100,
    "scan stage timing must be exported to runtime hitch telemetry")
assert(ProjectALife.Runtime.details["outposts:groundCheck:campInTown"] == 100,
    "synchronous ground predicates must expose their individual runtime cost")

-- campInTown must resolve Java world/grid/cell handles once per candidate.
local worldCalls, gridCalls, cellCalls = 0, 0, 0
local emptyZones = { size = function() return 0 end }
local grid = { getZonesAt = function() return emptyZones end }
local world = { getMetaGrid = function()
    gridCalls = gridCalls + 1
    return grid
end }
local cell = { getGridSquare = function() return nil end }
getWorld = function() worldCalls = worldCalls + 1; return world end
getCell = function() cellCalls = cellCalls + 1; return cell end
ProjectALife.Experiments.enabled = function(name) return name == "camp_outside_town" end
Director.settings.campTownMargin = 12
Director.settings.campZoneStep = 16
Director.settings.campBuildingRing = 10
Director.settings.campBuildingStep = 3
Director.settings.campBuildingMax = 2
assert(Director.campInTown({ x1 = 100, y1 = 100, x2 = 110, y2 = 110 }) == false,
    "empty sampled area must remain eligible")
assert(worldCalls == 1 and gridCalls == 1 and cellCalls == 1,
    "campInTown must cache world/grid/cell handles for all probes")
getWorld, getCell = nil, nil


-- Ground predicates are resumable: one expensive predicate per scan iteration.
-- The candidate coordinates are rolled once and retained while the checks pause.
local originalHomeFirst = Director.homeFirst
local originalHomeWhy = Director.homeWhy
local originalCampInTownBegin, originalCampInTownStep = Director.campInTownBegin, Director.campInTownStep
local originalCompoundSpace = Director.compoundSpace
local originalRoadOkBegin, originalRoadOkStep = Director.roadOkBegin, Director.roadOkStep
local originalNoteCheck = Director.noteCheck
local originalStamp2 = Director.stamp
local order, checkOrder, townCalls = {}, {}, 0
Director.homeFirst = function() return false end
Director.homeWhy = function() order[#order + 1] = "home"; return nil end
Director.campInTownBegin = function() return {} end
Director.campInTownStep = function() order[#order + 1] = "campInTown"; return true, false end
Director.compoundSpace = function() order[#order + 1] = "compoundSpace"; return true end
Director.roadOkBegin = function() return {} end
Director.roadOkStep = function() order[#order + 1] = "roadOk"; return true, true end
Director.noteCheck = function(name) checkOrder[#checkOrder + 1] = name end
Director.stamp = function() return 100 end
ProjectALife.TownRegions = { distanceToTown = function()
    townCalls = townCalls + 1
    return nil
end }
local groundJob = {
    preset = { ring = { min = 40, max = 40 }, footprint = { w = 10, h = 10 } },
    picked = { x = 1000, y = 1000 }, w = 10, h = 10, proposalSites = {},
}
Director.groundBegin(groundJob)
local rolledBounds, rolledX, rolledY = groundJob.groundCheck.bounds,
    groundJob.groundCheck.cx, groundJob.groundCheck.cy
assert(groundJob.groundCheck.index == 1, "ground check must start at first predicate")
assert(groundJob.groundCheck.checks == nil, "ground checks must not allocate per-candidate closures")
local stepResult = Director.groundStep(groundJob)
assert(stepResult == nil and groundJob.groundCheck.index == 2,
    "first predicate must advance exactly one step and yield")
assert(groundJob.groundCheck.bounds == rolledBounds and groundJob.groundCheck.cx == rolledX
    and groundJob.groundCheck.cy == rolledY, "candidate coordinates must persist across yields")
stepResult = Director.groundStep(groundJob)
assert(stepResult == nil and groundJob.groundCheck.index == 3,
    "second predicate must advance exactly one step and yield")
stepResult = Director.groundStep(groundJob)
assert(stepResult == nil and groundJob.groundCheck.index == 4,
    "third predicate must advance exactly one step and yield")
stepResult = Director.groundStep(groundJob)
assert(stepResult == nil and groundJob.groundCheck.index == 5,
    "fourth predicate must advance exactly one step and yield")
stepResult = Director.groundStep(groundJob)
assert(stepResult == nil and groundJob.groundCheck.index == 6,
    "fifth predicate must advance exactly one step and yield")
stepResult = Director.groundStep(groundJob)
assert(stepResult == true and groundJob.groundCheck == nil,
    "final predicate must complete the candidate")
assert(groundJob.bounds == rolledBounds and groundJob.cx == rolledX and groundJob.cy == rolledY,
    "accepted candidate must use the original rolled coordinates")
assert(townCalls == 1, "town predicate must execute once across resumptions")
local expectedOrder = { "town", "campInTown", "compoundSpace", "ownedGround", "roadOk", "home" }
assert(#checkOrder == #expectedOrder, "each ground predicate must be recorded exactly once")
for i = 1, #expectedOrder do
    assert(checkOrder[i] == expectedOrder[i], "ground predicate order changed at index " .. tostring(i))
end
Director.homeFirst, Director.homeWhy = originalHomeFirst, originalHomeWhy
Director.campInTownBegin, Director.campInTownStep = originalCampInTownBegin, originalCampInTownStep
Director.compoundSpace = originalCompoundSpace
Director.roadOkBegin, Director.roadOkStep, Director.noteCheck = originalRoadOkBegin, originalRoadOkStep, originalNoteCheck
Director.stamp = originalStamp2
ProjectALife.TownRegions = nil


-- Exercise the real scanRun -> stageGround -> groundStep path with a clocked
-- map-sample adapter. The configured 6 ms budget must be checked between samples;
-- one in-flight sample may overrun the budget but must not trigger a second one.
do
    local originalStamp, originalNoteStage = Director.stamp, Director.noteStage
    local originalNoteCheck, originalCampStep = Director.noteCheck, Director.campInTownStep
    local function runSlice(sampleCost)
        local clock, samples = 0, 0
        Director.stamp = function() return clock end
        Director.noteStage = function() end
        Director.noteCheck = function() end
        Director.campInTownStep = function()
            samples = samples + 1
            clock = clock + sampleCost
            return false
        end
        local job = {
            stage = "ground", attempt = 1, attempts = 100,
            preset = { footprint = { w = 10, h = 10 } },
            picked = { x = 1000, y = 1000 }, w = 10, h = 10,
            proposalSites = {},
            groundCheck = {
                bounds = { x1 = 995, y1 = 995, x2 = 1005, y2 = 1005, z = 0 },
                cx = 1000, cy = 1000, index = 2, homeFirst = false,
                campTown = { phase = "zones" },
            },
        }
        local done = Director.scanRun(job, 24, 6)
        assert(done == false, "scanRun must yield while the map predicate is incomplete")
        assert(job.stage == "ground" and job.groundCheck ~= nil
            and job.groundCheck.campTown ~= nil,
            "scanRun must retain the exact in-progress candidate between slices")
        return samples, clock
    end

    local samples, elapsed = runSlice(2)
    assert(samples == 3 and elapsed == 6,
        "6 ms scan budget must process exactly three 2 ms samples before yielding")
    samples, elapsed = runSlice(8)
    assert(samples == 1 and elapsed == 8,
        "one in-flight 8 ms API sample may overrun 6 ms, but no second sample may start")
    Director.stamp, Director.noteStage = originalStamp, originalNoteStage
    Director.noteCheck, Director.campInTownStep = originalNoteCheck, originalCampStep
end

-- Large camp-town searches must yield after one sampled coordinate, not scan the
-- entire town-zone/building ring inside one ground predicate.
do
    local calls = 0
    local oldTownAdapter, oldBuildingAdapter = Director.adapters.townZoneAt, Director.adapters.buildingAt
    local oldExperiments = ProjectALife.Experiments
    Director.adapters.townZoneAt = function() calls = calls + 1; return false end
    Director.adapters.buildingAt = function() calls = calls + 1; return nil end
    ProjectALife.Experiments = { enabled = function(name) return name == "camp_outside_town" end }
    Director.settings.campTownMargin = 12
    Director.settings.campZoneStep = 4
    Director.settings.campBuildingRing = 10
    Director.settings.campBuildingStep = 3
    Director.settings.campBuildingMax = 2
    local state = Director.campInTownBegin({ x1 = 100, y1 = 100, x2 = 140, y2 = 140 })
    local iterations = 0
    while not state.done do
        local before = calls
        Director.campInTownStep(state)
        assert(calls - before <= 1, "campInTown step must sample at most one coordinate")
        iterations = iterations + 1
        assert(iterations < 1000, "campInTown incremental scan failed to terminate")
    end
    assert(state.blocked == false, "empty town/building samples must remain eligible")
    assert(iterations == 373,
        "camp-town scan must preserve all 289 zone + 84 building-edge samples, one per step")
    Director.adapters.townZoneAt, Director.adapters.buildingAt = oldTownAdapter, oldBuildingAdapter
    ProjectALife.Experiments = oldExperiments
end

-- Compare the incremental camp-town state machine with the pre-patch synchronous
-- algorithm for zone hits, building-count hits, and fully clear candidates.
do
    local originalAdapters, originalExperiments = Director.adapters, ProjectALife.Experiments
    local originalMargin, originalZoneStep = Director.settings.campTownMargin, Director.settings.campZoneStep
    local originalRing, originalGap = Director.settings.campBuildingRing, Director.settings.campBuildingStep
    local originalAllowed = Director.settings.campBuildingMax
    Director.settings.campTownMargin, Director.settings.campZoneStep = 8, 8
    Director.settings.campBuildingRing, Director.settings.campBuildingStep = 6, 3
    Director.settings.campBuildingMax = 2
    ProjectALife.Experiments = { enabled = function(name) return name == "camp_outside_town" end }
    local bounds = { x1 = 100, y1 = 100, x2 = 112, y2 = 112 }

    local function run(useIncremental, zoneHit, buildingHits)
        local trace, buildings = {}, {}
        local adapters = {
            townZoneAt = function(x, y)
                trace[#trace + 1] = "z:" .. x .. ":" .. y
                return zoneHit ~= nil and x == zoneHit.x and y == zoneHit.y
            end,
            buildingAt = function(x, y)
                trace[#trace + 1] = "b:" .. x .. ":" .. y
                local key = tostring(x) .. ":" .. tostring(y)
                if buildingHits[key] == nil then return nil end
                if buildings[key] == nil then buildings[key] = {} end
                return buildings[key]
            end,
        }
        Director.adapters = adapters
        if useIncremental then
            local result, why = Director.campInTown(bounds)
            return result, why, trace
        end

        -- Exact legacy loop/order from the pre-incremental campInTown implementation.
        local margin = math.max(0, math.floor(tonumber(Director.settings.campTownMargin) or 12))
        local step = math.max(4, math.floor(tonumber(Director.settings.campZoneStep) or 16))
        local x1, y1 = bounds.x1 - margin, bounds.y1 - margin
        local x2, y2 = bounds.x2 + margin, bounds.y2 + margin
        local x = x1
        while true do
            local y = y1
            while true do
                if Director.townPointAt(x, y) then return true, "zone", trace end
                if y >= y2 then break end
                y = math.min(y2, y + step)
            end
            if x >= x2 then break end
            x = math.min(x2, x + step)
        end
        local ring = math.max(0, math.floor(tonumber(Director.settings.campBuildingRing) or 10))
        local gap = math.max(1, math.floor(tonumber(Director.settings.campBuildingStep) or 3))
        local allowed = math.max(0, math.floor(tonumber(Director.settings.campBuildingMax) or 2))
        if ring <= 0 then return false, nil, trace end
        local rx1, ry1, rx2, ry2 = bounds.x1 - ring, bounds.y1 - ring, bounds.x2 + ring, bounds.y2 + ring
        local seen, found = {}, 0
        local function probe(px, py)
            local building = Director.buildingAt(px, py)
            if building ~= nil and not seen[building] then
                seen[building] = true
                found = found + 1
            end
            return found > allowed
        end
        local px = rx1
        while true do
            if probe(px, ry1) or probe(px, ry2) then return true, "buildings", trace end
            if px >= rx2 then break end
            px = math.min(rx2, px + gap)
        end
        local py = ry1
        while true do
            if probe(rx1, py) or probe(rx2, py) then return true, "buildings", trace end
            if py >= ry2 then break end
            py = math.min(ry2, py + gap)
        end
        return false, nil, trace
    end

    local cases = {
        { name = "zone hit", zone = { x = 100, y = 100 }, buildings = {} },
        { name = "building threshold", zone = nil,
            buildings = { ["94:94"] = true, ["97:94"] = true, ["100:94"] = true } },
        { name = "clear", zone = nil, buildings = {} },
    }
    for _, case in ipairs(cases) do
        local expected, expectedWhy, expectedTrace = run(false, case.zone, case.buildings)
        local actual, actualWhy, actualTrace = run(true, case.zone, case.buildings)
        assert(actual == expected and actualWhy == expectedWhy,
            "incremental camp-town result differs from legacy algorithm: " .. case.name)
        assert(table.concat(actualTrace, "|") == table.concat(expectedTrace, "|"),
            "incremental camp-town probe order/count differs from legacy algorithm: " .. case.name)
    end

    Director.adapters, ProjectALife.Experiments = originalAdapters, originalExperiments
    Director.settings.campTownMargin, Director.settings.campZoneStep = originalMargin, originalZoneStep
    Director.settings.campBuildingRing, Director.settings.campBuildingStep = originalRing, originalGap
    Director.settings.campBuildingMax = originalAllowed
end

-- Road-edge scans must likewise perform no more than one grid-square lookup per
-- step and preserve the legacy no-loaded-square acceptance result.
do
    local calls = 0
    local oldGetCell, oldRoad = getCell, ProjectALife.Road
    getCell = function()
        return { getGridSquare = function()
            calls = calls + 1
            return nil
        end }
    end
    ProjectALife.Road = { isRoadSquare = function() return false end }
    local state = Director.roadOkBegin({ siting = { road = "near", padding = 10 } },
        { x1 = 10, y1 = 10, x2 = 20, y2 = 20 })
    local iterations = 0
    while not state.done do
        local before = calls
        Director.roadOkStep(state)
        assert(calls - before <= 1, "roadOk step must query at most one grid square")
        iterations = iterations + 1
        assert(iterations < 1000, "roadOk incremental scan failed to terminate")
    end
    assert(state.result == true, "no loaded road squares must preserve legacy roadOk acceptance")
    assert(iterations == 121 and calls == 112,
        "road scan must preserve 121 grid positions and 112 edge-square lookups, one lookup per step")
    getCell, ProjectALife.Road = oldGetCell, oldRoad
end

-- The incremental camp-town hot path runs once per sampled map coordinate.
-- Keep helper closures module-scoped; allocating local functions on every step
-- would turn a bounded map scan into repeated closure/GC work.
do
    local directorPath = "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostDirector.lua"
    local file = assert(io.open(directorPath, "r"))
    local source = file:read("*a")
    file:close()
    local first = assert(source:find("function Director.campInTownStep(state)", 1, true),
        "production campInTownStep missing")
    local last = assert(source:find("\nend\n\n-- Synchronous compatibility wrapper", first, true),
        "production campInTownStep terminator missing")
    local body = source:sub(first, last)
    assert(not body:find("local function", 1, true),
        "campInTownStep must not allocate helper closures per map sample")
    assert(body:find("campTownAt(state", 1, true)
        and body:find("campBuildingProbe(state", 1, true)
        and body:find("campTownFinish(state", 1, true),
        "campInTownStep must use the module-scoped helpers")
end

print("ALifeOutpost compact proposal snapshot tests passed; proposalList calls=" .. tostring(proposalListCalls))


-- Exercise the production scheduled proposal-open entry point, not only helpers.
-- This proves the real path takes exactly one compact snapshot and never falls
-- back to Registry.list()/Registry.count() while selecting a preset and applying caps.
do
    local originalAdapters = Director.adapters
    local originalState = Director.state
    local originalExperiments = ProjectALife.Experiments
    local originalPresetList = ProjectALife.OutpostPresets.list
    local originalNoteSlow, originalStamp = Director.noteSlow, Director.stamp
    local originalMaxSites, originalMaxOutside = Director.settings.maxSites, Director.settings.maxOutsideCity
    local originalMaxCompounds, originalPerFaction = Director.settings.maxCompounds, Director.settings.perFaction
    local beforeProposalReads, beforeListReads, beforeCountReads =
        proposalListCalls, listCalls, countCalls

    ProjectALife.Experiments = { enabled = function() return false end }
    ProjectALife.OutpostPresets.list = {
        { id = "fixture_ground", class = "camp", minDay = 0, weight = 1,
            kit = {}, footprint = { w = 10, h = 10 } },
    }
    Director.adapters = {
        players = function() return { { x = 1000, y = 1000, player = {} } } end,
        roll = function() return 0.5 end,
        worldHours = function() return 24 end,
        nowMs = function() return 1234 end,
    }
    Director.state = { scanSkip = {} }
    Director.settings.maxSites = 6
    Director.settings.maxOutsideCity = 10
    Director.settings.maxCompounds = 1
    Director.settings.perFaction = 0
    Director.noteSlow = function() end
    Director.stamp = function() return 100 end

    local job, why = Director.proposeOpen(24)
    assert(job ~= nil, "scheduled proposeOpen should produce a ground scan job; got " .. tostring(why))
    assert(job.stage == "ground", "fixture preset must enter the scheduled ground scan path")
    assert(type(job.proposalSites) == "table", "scheduled job must retain the proposal snapshot for scan steps")
    assert(proposalListCalls == beforeProposalReads + 1,
        "production proposeOpen must take exactly one compact proposal snapshot")
    assert(listCalls == beforeListReads,
        "production proposeOpen must not call recursive Registry.list")
    assert(countCalls == beforeCountReads,
        "production proposeOpen must use the snapshot active count instead of Registry.count")

    Director.adapters, Director.state = originalAdapters, originalState
    ProjectALife.Experiments = originalExperiments
    ProjectALife.OutpostPresets.list = originalPresetList
    Director.noteSlow, Director.stamp = originalNoteSlow, originalStamp
    Director.settings.maxSites, Director.settings.maxOutsideCity = originalMaxSites, originalMaxOutside
    Director.settings.maxCompounds, Director.settings.perFaction = originalMaxCompounds, originalPerFaction
end


-- The outpost scan budget must remain enforceable without getTimestampMs.
do
    local savedTimestamp = getTimestampMs
    getTimestampMs = nil
    local stamp = Director.stamp()
    assert(type(stamp) == "number" and stamp > 0,
        "Director.stamp must use a high-resolution fallback instead of returning zero")
    getTimestampMs = savedTimestamp
end
