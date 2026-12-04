-- Regression test: one Registry.list() snapshot is reused by proposal cap/compound helpers.
-- Run from repository root: lua5.1 tests/lua/test_alife_outpost_proposal_snapshot.lua

local listCalls, countCalls = 0, 0
local sites = {
    { id = "site:1", state = "built", presetId = "camp" },
    { id = "site:2", state = "expired", presetId = "camp" },
    { id = "site:3", state = "proposed", presetId = "building" },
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
            return sites
        end,
        count = function()
            countCalls = countCalls + 1
            return 2
        end,
    },
    OutpostBuilder = { streamGuard = {} },
    Telemetry = {},
    Interop = {},
}
local ok, Director = pcall(dofile,
    "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostDirector.lua")
require = originalRequire
if not ok then error(Director) end

local snapshot, active = Director.proposalSitesSnapshot()
assert(#snapshot == 3, "snapshot must retain every registry row")
assert(active == 2, "active count must exclude expired sites")
assert(listCalls == 1, "snapshot must read Registry.list exactly once")

-- All helpers accept and reuse the same snapshot. None may silently deep-copy
-- the registry again or call Registry.count when the active count is supplied.
assert(Director.capSites(nil, snapshot) == snapshot, "capSites must reuse the supplied snapshot")
assert(Director.siteCapped(nil, snapshot, active) == false, "site cap result must use supplied active count")
local compounds = Director.compounds(nil, nil, snapshot)
assert(compounds == 0, "no compound sites in fixture")
local outdoor = Director.countOutdoor(Director.capSites(nil, snapshot), function() return nil end)
assert(outdoor == 2, "outdoor count must exclude expired sites")
assert(listCalls == 1, "proposal helpers must not re-read Registry.list")
assert(countCalls == 0, "proposal helpers must not call Registry.count when count is supplied")

print("ALifeOutpost proposal snapshot tests passed; Registry.list calls=" .. tostring(listCalls))
