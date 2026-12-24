-- Regression coverage for bounded, fair ALifeTickSlice overload deferral.
-- Run from repository root: lua5.1 tests/lua/test_alife_tick_slice_defer.lua

local originalRequire = require
require = function() return true end
ProjectALife = {}
local clock = 0
getTimestampMs = function() return clock end

local Slice = dofile("ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Core/ALifeTickSlice.lua")
require = originalRequire

assert(Slice.settings.maxDefer == 30, "production scheduler must allow 30 deferred attempts")
assert(Slice.settings.maxForcedPerTick == 1,
    "only one starvation-forced background job may run per overloaded tick")
Slice.adapters.nowMs = function() return clock end
Slice.budgetMs = function() return 8 end

-- Queue two background jobs in a stable order and keep every tick over budget.
-- Both should defer for 30 attempts without being forced after only three.
Slice.more("backgroundB")
for attempt = 1, 30 do
    local tick = 9 + attempt
    clock = 0
    Slice.beginTick(clock)
    clock = 8
    assert(Slice.due("backgroundA", 0, tick) == false,
        "background A must defer on overloaded attempt " .. attempt)
    assert(Slice.due("backgroundB", 1, tick) == false,
        "background B must defer on overloaded attempt " .. attempt)
    assert(Slice.wanted.backgroundA == true and Slice.wanted.backgroundB == true,
        "both deferred jobs must remain queued")
end
assert(Slice.deferred.backgroundA == 30 and Slice.deferred.backgroundB == 30,
    "scheduler must record 30 deferrals for each job")

-- The oldest carried job gets the first forced slot; the second must wait until
-- the next tick instead of bursting both jobs into one already-overloaded tick.
clock = 0
Slice.beginTick(clock)
clock = 8
assert(Slice.due("backgroundA", 0, 40) == true,
    "oldest carried job must execute after its finite deferral limit")
assert(Slice.due("backgroundB", 1, 40) == false,
    "second carried job must not exceed the one-forced-job-per-tick cap")
assert(Slice.wanted.backgroundB == true and Slice.wanted.backgroundA == nil,
    "the waiting job must remain carried")

clock = 0
Slice.beginTick(clock)
clock = 8
assert(Slice.due("backgroundA", 0, 41) == false, "completed A must not run again")
assert(Slice.due("backgroundB", 1, 41) == true,
    "next queued job must receive the next tick's forced slot")
assert(Slice.wanted.backgroundB == nil and Slice.deferred.backgroundB == nil,
    "successful execution must clear carry and deferral state")

-- Under budget, due work must still run immediately.
Slice.reset()
clock = 0
Slice.beginTick(clock)
clock = 1
assert(Slice.due("quiet", 0, 10) == true, "quiet-tick work must not be delayed")

-- Repeated defer/quiet-execute cycles must not leave an unbounded trail of stale names.
Slice.reset()
local tick = 100
for _ = 1, 1000 do
    Slice.more("repeating")
    clock = 0
    Slice.beginTick(clock)
    clock = 8
    assert(Slice.due("repeating", 0, tick) == false, "overloaded cycle should defer")
    tick = tick + 1
    clock = 0
    Slice.beginTick(clock)
    clock = 0
    assert(Slice.due("repeating", 0, tick) == true, "quiet cycle should execute carried work")
    tick = tick + 1
end
assert(#Slice.forceQueue <= 32, "stale FIFO entries must be compacted in long-running saves")

print("PASS: TickSlice bounded deferral, FIFO fairness, per-tick force cap, quiet-tick execution, and queue compaction")
