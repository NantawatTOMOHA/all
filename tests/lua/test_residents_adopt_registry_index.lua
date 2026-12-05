-- Compare the shared one-pass index with the legacy per-base R.residents algorithm.
-- Load the real shared Residents module so the test uses its actual R.residentOf implementation.
local originalRequire = require
require = function() return true end
ProjectALifeJimmy = { feature = function() end }
dofile("ProjectALifeJimmy/42/media/lua/shared/ProjectALifeJimmy/Features/Residents/Residents.lua")
require = originalRequire

local residentOf = ProjectALifeJimmy.Residents.residentOf
assert(type(residentOf) == "function", "the real Residents.residentOf implementation must load")
-- Count calls through the real production helper, including calls made by each sort comparator.
local residentOfCalls = 0
local function trackedResidentOf(record)
    residentOfCalls = residentOfCalls + 1
    return residentOf(record)
end

local ResidentLists = dofile(
    "ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/ResidentLists.lua")

local bases = {
    { id = "base-a", siteId = "site-a" },
    { id = "base-b", siteId = "site-b" },
    { id = "base-empty", siteId = "site-empty" },
    { id = "not-a-site" },
}
local records = {
    { uid = "a-2", lifecycle = "active", memory = { jimmyResident = { baseId = "base-a", index = 2 } } },
    { uid = "b-1", lifecycle = "active", memory = { jimmyResident = { baseId = "base-b", index = 1 } } },
    { uid = "a-1-first", lifecycle = "active", memory = { jimmyResident = { baseId = "base-a", index = 1 } } },
    { uid = "dead", lifecycle = "dead", memory = { jimmyResident = { baseId = "base-a", index = 0 } } },
    { uid = "other", lifecycle = "active", memory = { jimmyResident = { baseId = "unowned", index = 1 } } },
    { uid = "not-resident", lifecycle = "active", memory = {} },
    { uid = "invalid-resident", lifecycle = "active", memory = { jimmyResident = false } },
    { uid = "a-1-second", lifecycle = "active", memory = { jimmyResident = { baseId = "base-a", index = 1 } } },
    { uid = "not-a-record", lifecycle = "active" },
}

local scans, recordVisits = 0, 0
local registry = {
    each = function(callback)
        scans = scans + 1
        for _, record in ipairs(records) do
            recordVisits = recordVisits + 1
            callback(record)
        end
    end,
}

-- Load the actual R.residents(baseId) function body from the production Server.lua.
-- This avoids a copied test oracle drifting away from the implementation being replaced.
local serverPath = "ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Server.lua"
local serverFile = assert(io.open(serverPath, "r"))
local serverSource = serverFile:read("*a")
serverFile:close()

local functionStart = assert(serverSource:find("function R.residents(baseId)", 1, true),
    "production Server.lua must contain R.residents(baseId)")
local functionEnd = assert(serverSource:find("\n\n-- The base's crew", functionStart, true),
    "could not locate the end of production R.residents(baseId)")
local productionFunction = serverSource:sub(functionStart, functionEnd - 1)

ProjectALife = { ActorRegistry = registry }
R = { residentOf = trackedResidentOf }
local legacyChunk, legacyLoadError = loadstring(
    "local function actors() return ProjectALife and ProjectALife.ActorRegistry end\n"
        .. productionFunction .. "\nreturn R.residents",
    "@production-R.residents")
assert(legacyChunk ~= nil, "production R.residents must compile: " .. tostring(legacyLoadError))
local legacyResidents = legacyChunk()
assert(type(legacyResidents) == "function", "production R.residents must load as a function")

local expected = {}
residentOfCalls = 0
for _, base in pairs(bases) do
    if base.siteId ~= nil then expected[base.id] = legacyResidents(base.id) end
end
local legacyScans, legacyVisits = scans, recordVisits
local legacyResidentOfCalls = residentOfCalls
assert(legacyScans == 3, "legacy behavior must traverse the registry once per active base")
assert(legacyVisits == 3 * #records,
    "legacy behavior must visit every registry record once per active base")

scans, recordVisits, residentOfCalls = 0, 0, 0
local lists, stats = ResidentLists.byBase(bases, registry, trackedResidentOf, function()
    error("fallback must not run on a successful registry traversal")
end, true)
local optimizedResidentOfCalls = residentOfCalls
assert(scans == 1, "all base resident lists must be built from exactly one ActorRegistry traversal")
assert(recordVisits == #records,
    "optimized behavior must visit each ActorRegistry record exactly once")
assert(legacyVisits - recordVisits == (3 - 1) * #records,
    "record-visit reduction must equal (active bases - 1) times registry size")
assert(legacyResidentOfCalls - optimizedResidentOfCalls == (3 - 1) * #records,
    "residentOf calls, including sort-comparator calls, must fall by exactly the removed registry visits")
assert(stats.activeBases == 3 and stats.registryRecordsVisited == #records,
    "runtime stats must report the exact active-base and registry visit counts")
assert(stats.legacyEquivalentRecordVisits == 3 * #records and stats.recordVisitsSaved == 2 * #records,
    "runtime stats must report the exact legacy-equivalent visits and visits saved")
assert(stats.residentOfCalls == optimizedResidentOfCalls
        and stats.legacyEquivalentResidentOfCalls == legacyResidentOfCalls
        and stats.residentOfCallsSaved == (3 - 1) * #records,
    "runtime stats must include residentOf calls from both traversal and sorting")
assert(stats.sortComparisons > 0 and stats.usedFallback == false and stats.fallbackCalls == 0,
    "successful runtime stats must report sorting and no fallback")
assert(math.abs(stats.recordVisitReductionPercent - (200 / 3)) < 0.000001,
    "runtime stats must report the exact percentage reduction for three active bases")

-- The uninstrumented production mode must not report zero-valued counters as measurements.
local _, uninstrumentedStats = ResidentLists.byBase(bases, registry, trackedResidentOf, nil, false)
assert(uninstrumentedStats.activeBases == 3 and uninstrumentedStats.usedFallback == false,
    "uninstrumented mode must retain structural and fallback status")
assert(uninstrumentedStats.registryRecordsVisited == nil
        and uninstrumentedStats.residentOfCalls == nil
        and uninstrumentedStats.sortComparisons == nil,
    "uninstrumented mode must omit counters it deliberately does not collect")

for baseId, oldList in pairs(expected) do
    local newList = lists[baseId]
    assert(type(newList) == "table" and #newList == #oldList,
        "new list membership/count must match the legacy reader for " .. baseId)
    for i, oldRecord in ipairs(oldList) do
        assert(newList[i] == oldRecord,
            "new list order must match the legacy reader for " .. baseId .. " at index " .. i)
    end
end
assert(#lists["base-a"] == 3, "base A must include living residents and exclude dead residents")
assert(#lists["base-b"] == 1 and lists["base-b"][1].uid == "b-1",
    "residents must be assigned only to their own base")
assert(#lists["base-empty"] == 0, "active bases without residents must receive an empty list")
assert(lists["not-a-site"] == nil, "bases without a site must not be indexed")

local emptyScans = 0
local empty = ResidentLists.byBase({}, { each = function() emptyScans = emptyScans + 1 end }, residentOf)
assert(next(empty) == nil and emptyScans == 0,
    "an empty base set must not scan the ActorRegistry")

-- Make the shared pass fail once, then let the production legacy reader work.
-- This verifies the actual fallback path rather than a stubbed fallback function.
local fallbackPasses = 0
local fallbackRegistry = {
    each = function(callback)
        fallbackPasses = fallbackPasses + 1
        if fallbackPasses == 1 then error("simulated transient shared traversal failure") end
        for _, record in ipairs(records) do callback(record) end
    end,
}
ProjectALife.ActorRegistry = fallbackRegistry
local fallback, fallbackStats = ResidentLists.byBase(bases, fallbackRegistry, residentOf, legacyResidents, true)
assert(fallbackStats.usedFallback == true and fallbackStats.fallbackCalls == 3,
    "runtime stats must identify fallback mode and count its per-base calls")
assert(fallbackPasses == 4,
    "one failed shared traversal must be followed by one production legacy traversal per active base")
for baseId, oldList in pairs(expected) do
    local fallbackList = fallback[baseId]
    assert(type(fallbackList) == "table" and #fallbackList == #oldList,
        "fallback membership/count must match production R.residents for " .. baseId)
    for i, oldRecord in ipairs(oldList) do
        assert(fallbackList[i].uid == oldRecord.uid,
            "fallback order must match production R.residents for " .. baseId .. " at index " .. i)
    end
end


-- Integration guard: A.tick must use the shared one-pass builder and expose its runtime counters.
local adoptFile = assert(io.open(
    "ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Adopt.lua", "r"))
local adoptSource = adoptFile:read("*a")
adoptFile:close()
assert(adoptSource:find("ResidentLists.byBase(bases, registryForLists, R.residentOf, R.residents, false)", 1, true),
    "A.tick must build all base lists through the shared one-pass registry traversal")
assert(adoptSource:find("A.lastResidentListStats = listStats", 1, true)
        and adoptSource:find("listStats.elapsedMs =", 1, true)
        and adoptSource:find("listStats.measuredAtMs =", 1, true),
    "A.tick must expose list-build timing and timestamp without enabling per-record counters")

assert(adoptSource:find("ResidentLists.byBase(bases, registry, R.residentOf, R.residents, false)", 1, true),
    "the timed benchmark must use the uninstrumented production path")

assert(adoptSource:find("function A.benchmarkResidentListBuild(rounds)", 1, true),
    "Adopt.lua must expose an on-demand A/B benchmark for the live registry")
assert(adoptSource:find("local function legacyBuild()", 1, true)
        and adoptSource:find("local function onePassBuild()", 1, true),
    "the A/B benchmark must compare the legacy production reader and shared builder")
assert(adoptSource:find("if oldRecord ~= newList[index] then", 1, true),
    "the live A/B benchmark must compare record identity, not only possibly duplicated UIDs")
assert(adoptSource:find("if not usedFallback and parity and activeBases > 0 then", 1, true),
    "the live A/B benchmark must only report speedup and visit savings for successful parity runs")
assert(adoptSource:find("parity, mismatch = sameLists(legacyReference, optimizedReference)", 1, true)
        and adoptSource:find("while parity and completedRounds < rounds do", 1, true),
    "the A/B benchmark must gate timed batches on exact ordered-membership parity")

print("Residents registry traversal and production integration regression passed")
