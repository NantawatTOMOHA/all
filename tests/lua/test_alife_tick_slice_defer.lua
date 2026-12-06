-- Regression coverage for ALifeTickSlice overload deferral.
-- Run from repository root: lua5.1 tests/lua/test_alife_tick_slice_defer.lua

local originalRequire = require
require = function() return true end
ProjectALife = {}
local clock = 0
getTimestampMs = function() return clock end

local Slice = dofile("ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Core/ALifeTickSlice.lua")
require = originalRequire

assert(Slice.settings.maxDefer == 30, "production scheduler must allow 30 deferred attempts")
Slice.adapters.nowMs = function() return clock end
Slice.budgetMs = function() return 8 end

-- A job due in an over-budget tick must be carried rather than forced after only 3 attempts.
for attempt = 1, 30 do
    clock = 0
    Slice.beginTick(clock)
    clock = 8
    local ran = Slice.due("background", 0, 10 + attempt - 1)
    assert(ran == false, "background job must defer on overloaded attempt " .. attempt)
    assert(Slice.wanted.background == true, "deferred work must remain queued")
end
assert(Slice.deferred.background == 30, "scheduler must record all 30 deferrals")

-- The finite starvation escape hatch must still execute the carried job on attempt 31.
clock = 0
Slice.beginTick(clock)
clock = 8
assert(Slice.due("background", 0, 40) == true, "carried work must eventually execute")
assert(Slice.wanted.background == nil and Slice.deferred.background == nil,
    "successful execution must clear carry and deferral state")

-- Under budget, due work must still run immediately.
Slice.reset()
clock = 0
Slice.beginTick(clock)
clock = 1
assert(Slice.due("quiet", 0, 10) == true, "quiet-tick work must not be delayed")

print("PASS: TickSlice overload deferral, finite starvation escape, and quiet-tick execution")
