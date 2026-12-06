-- Regression tests for incremental shelter-building probes.
-- Run from repository root: lua5.1 tests/lua/test_alife_idle_life_shelter_probe.lua

local originalRequire = require
require = function() return true end

local clock = 1000
getTimestampMs = function() return clock end
local registered = nil
local probe = {
    windows = function() return {} end,
    doors = function() return {} end,
}
local bounds = { x1 = 10, y1 = 20, x2 = 30, y2 = 40, z = 0 }
local beginCalls, stepCalls, resultCalls, syncCalls = 0, 0, 0, 0
local Builder = {
    probeBegin = function(building)
        beginCalls = beginCalls + 1
        return { building = building, steps = 0 }
    end,
    probeStep = function(job, budgetMs, clockFn)
        assert(budgetMs == 2, "shelter probe must use a small per-decision budget")
        assert(type(clockFn) == "function", "shelter probe must use the monotonic game clock")
        stepCalls = stepCalls + 1
        job.steps = job.steps + 1
        return job.steps >= 3
    end,
    probeResult = function(job)
        resultCalls = resultCalls + 1
        assert(job.steps == 3, "result must be read only after the sliced job completes")
        return probe, bounds
    end,
    probeBuilding = function()
        syncCalls = syncCalls + 1
        return probe, bounds
    end,
    closeSheet = function() return true, false end,
}
ProjectALife = {
    ModuleRegistry = { register = function(definition) registered = definition end },
    ActorRegistry = {},
    OutpostBuilder = Builder,
}
local Life = dofile("ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Behaviours/ALifeModuleIdleLife.lua")
require = originalRequire

assert(type(registered) == "table" and registered.id == "idleLife",
    "the production idleLife module must still register")
local actor, building = { uid = "shelter-test-actor" }, {}
local p, b, ready = Life.shelterProbeFor(actor, "building-a", building)
assert(p == nil and b == nil and ready == false, "first slice must yield")
assert(beginCalls == 1 and stepCalls == 1 and syncCalls == 0, "first slice must not call synchronous probe")
p, b, ready = Life.shelterProbeFor(actor, "building-a", building)
assert(p == nil and b == nil and ready == false, "second slice must still yield")
assert(stepCalls == 2 and syncCalls == 0, "second slice must remain incremental")
p, b, ready = Life.shelterProbeFor(actor, "building-a", building)
assert(p == probe and b == bounds and ready == true, "third slice must return the completed probe")
assert(beginCalls == 1 and stepCalls == 3 and resultCalls == 1 and syncCalls == 0,
    "one building must be probed once, in three slices")
p, b, ready = Life.shelterProbeFor(actor, "building-a", building)
assert(p == probe and b == bounds and ready == true, "completed probe must be cached")
assert(beginCalls == 1 and stepCalls == 3 and resultCalls == 1,
    "cached probe must not advance or rebuild")

local ranked = Life.openingsToSecure(building, { shelterFrom = { x = 11, y = 21 } },
    { x = 12, y = 22 }, p, b)
assert(type(ranked) == "table" and #ranked == 0, "cached probe should produce an empty opening plan")
assert(Life.dressWindows(building, {}, { x = 11, y = 21 }, p, b) == 0,
    "cached probe should support the dressing phase")
assert(syncCalls == 0, "planning and dressing must reuse the completed probe")
assert(Life.openingAt(building, { x = 1, y = 2, z = 0, side = "N" }, false) == nil,
    "failed probe sentinel must not trigger a synchronous rescan")
assert(syncCalls == 0, "failed probe sentinel must not call probeBuilding")

local windowObject = {}
local windowProbe = {
    windows = function()
        return { { x = 4, y = 5, z = 0, side = "N", object = windowObject } }
    end,
    doors = function() return {} end,
}
assert(Life.openingAt(building, { x = 4, y = 5, z = 0, side = "N" }, windowProbe) == windowObject,
    "boarding lookup must use the cached probe's opening objects")
assert(syncCalls == 0, "opening lookup with a cached probe must not rescan the building")

-- The production shelter state machine must pass the sliced result through all
-- three building consumers and must not call the synchronous probe itself.
local sourceFile = assert(io.open(
    "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Behaviours/ALifeModuleIdleLife.lua", "r"))
local source = sourceFile:read("*a")
sourceFile:close()
local shelterStart = assert(source:find("local function shelter(actor, shell, context, now)", 1, true))
local shelterEnd = assert(source:find("\nLife.nightActivityPercent", shelterStart, true))
local shelterBody = source:sub(shelterStart, shelterEnd)
assert(shelterBody:find("Life.shelterProbeFor(actor, id, building)", 1, true),
    "shelter must use the incremental probe")
assert(shelterBody:find("Life.openingsToSecure(building, memory, here, probe, bounds)", 1, true),
    "shelter planning must reuse the incremental probe")
assert(shelterBody:find("openingAt(building, at, probe)", 1, true),
    "window lookup must reuse the incremental probe")
assert(shelterBody:find("Life.dressWindows, building, shell, memory.shelterFrom, probe, bounds", 1, true),
    "window dressing must reuse the incremental probe")
assert(not shelterBody:find("probeBuilding", 1, true),
    "shelter must not invoke the synchronous whole-building probe")

-- A new building invalidates the old per-actor probe and starts a fresh sliced job.
local buildingB = {}
p, b, ready = Life.shelterProbeFor(actor, "building-b", buildingB)
assert(p == nil and ready == false and beginCalls == 2,
    "changing building identity must start a new probe")
Life.clearShelterProbe(actor)
assert(Life.shelterProbes[actor.uid] == nil, "clearing shelter state must release the cached Java probe")

-- Older Builder versions retain the synchronous compatibility path.
ProjectALife.OutpostBuilder = {
    probeBuilding = function()
        syncCalls = syncCalls + 1
        return probe, bounds
    end,
}
p, b, ready = Life.shelterProbeFor(actor, "legacy-building", {})
assert(p == probe and b == bounds and ready == true and syncCalls == 1,
    "legacy builder must use the compatibility probe once")

-- If the game millisecond API is absent, the probe must still receive a
-- high-resolution monotonic fallback; os.time() is too coarse for a 2 ms slice.
local savedTimestamp = getTimestampMs
getTimestampMs = nil
local fallbackActor = { uid = "shelter-fallback-clock" }
local fallbackBuilding = {}
-- Restore the incremental Builder fixture after the legacy compatibility case.
ProjectALife.OutpostBuilder = Builder
local fallbackClock
Builder.probeStep = function(job, budgetMs, clockFn)
    fallbackClock = clockFn
    job.steps = 3
    return true
end
Life.shelterProbeFor(fallbackActor, "fallback-building", fallbackBuilding)
assert(type(fallbackClock) == "function", "fallback probe clock must be supplied")
local fallbackNow = fallbackClock()
assert(type(fallbackNow) == "number" and fallbackNow > 0,
    "fallback probe clock must return high-resolution elapsed milliseconds")
getTimestampMs = savedTimestamp

print("PASS: IdleLife shelter building probes are sliced, cached and reused")
