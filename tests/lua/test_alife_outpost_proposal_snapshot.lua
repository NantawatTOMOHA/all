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
Director.stamp = originalStamp
assert(ProjectALife.Runtime.details["outposts:stage:ground"] == 100,
    "scan stage timing must be exported to runtime hitch telemetry")



-- The legacy public propose() entry point must never bypass scanBudgetMs.
-- An unfinished scan is handed to the normal tick/resume state machine.
do
    local originalOpen, originalRun = Director.proposeOpen, Director.scanRun
    local originalState, originalBudget = Director.state, Director.settings.scanBudgetMs
    local originalSliced = Director.metrics.scanSliced
    local pendingJob = { ticks = 0 }
    Director.state = { scan = nil }
    Director.settings.scanBudgetMs = 6
    Director.proposeOpen = function() return pendingJob end
    local observedBudget
    Director.scanRun = function(job, hours, budget)
        assert(job == pendingJob and hours == 24, "propose must pass its original job and world hour")
        observedBudget = budget
        return false
    end
    local site, why = Director.propose(24)
    assert(site == nil and why == "scan_pending", "budget exhaustion must report a resumable pending scan")
    assert(observedBudget == 6, "legacy propose must pass the configured finite scan budget")
    assert(Director.state.scan == pendingJob, "budget-exhausted scan must be retained for Director.tick")
    assert(pendingJob.ticks == 1, "initial bounded scan must count as the first scan tick")
    local busySite, busyWhy = Director.propose(24)
    assert(busySite == nil and busyWhy == "scan_busy", "a second proposal must not overwrite a pending scan")

    Director.proposeOpen, Director.scanRun = originalOpen, originalRun
    Director.state, Director.settings.scanBudgetMs = originalState, originalBudget
    Director.metrics.scanSliced = originalSliced
end

print("ALifeOutpost compact proposal snapshot tests passed; proposalList calls=" .. tostring(proposalListCalls))
