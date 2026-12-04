-- Standalone Lua 5.1 tests for production Runtime slow-tick attribution.
-- Run from repository root: lua5.1 tests/lua/test_runtime_tick_attribution.lua

ProjectALife = {}
local Attribution = dofile("ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Core/ALifeTickAttribution.lua")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

local timings = {
    residents = { tickStartedAtMs = 1000, tickTotalMs = 125, tickCalls = 1 },
    adopt = { tickStartedAtMs = 1000, tickTotalMs = 113, tickCalls = 1 },
    manage = { tickStartedAtMs = 1000, tickTotalMs = 105, tickCalls = 1 },
    stale = { tickStartedAtMs = 999, tickTotalMs = 900, tickCalls = 1 },
    zero = { tickStartedAtMs = 1000, tickTotalMs = 0, tickCalls = 1 },
    multi = { tickStartedAtMs = 1000, tickTotalMs = 10, tickCalls = 4 },
}
local text, measured, count, unaccounted, calls = Attribution.collect(timings, 1000, 400, 6)
equal(text, "residents:125msx1,adopt:113msx1,manage:105msx1,multi:10msx4,zero:0msx1", "ordered current-tick phases")
equal(measured, 353, "sum of current-tick measured phases")
equal(count, 5, "current-tick phase count")
equal(unaccounted, 47, "unattributed tick cost")
equal(calls, 8, "current-tick invocation count")

-- Stable tie order and top-N truncation; aggregate totals still include hidden rows.
local tied = {
    zeta = { tickStartedAtMs = 2000, tickTotalMs = 20, tickCalls = 2 },
    alpha = { tickStartedAtMs = 2000, tickTotalMs = 20, tickCalls = 1 },
    beta = { tickStartedAtMs = 2000, tickTotalMs = 10, tickCalls = 3 },
}
local tieText, tieMeasured, tieCount, tieUnattributed, tieCalls = Attribution.collect(tied, 2000, 60, 2)
equal(tieText, "alpha:20msx1,zeta:20msx2", "deterministic tie order")
equal(tieMeasured, 50, "all phases included in measured total")
equal(tieCount, 3, "count includes phases beyond display limit")
equal(tieUnattributed, 10, "unattributed cost excludes display truncation")
equal(tieCalls, 6, "calls include phases beyond display limit")

-- A fully accounted tick reports zero unaccounted time; overlapping timings
-- never produce a negative remainder.
local _, _, _, full = Attribution.collect({
    one = { tickStartedAtMs = 3000, tickTotalMs = 40, tickCalls = 1 },
}, 3000, 40, 6)
equal(full, 0, "fully accounted tick")
local _, _, _, overlap = Attribution.collect({
    one = { tickStartedAtMs = 4000, tickTotalMs = 80, tickCalls = 1 },
}, 4000, 40, 6)
equal(overlap, 0, "overlap clamps unaccounted cost")

-- No subsystem from an earlier tick may leak into this tick's breakdown.
local staleText, staleMeasured, staleCount = Attribution.collect({
    old = { tickStartedAtMs = 4999, tickTotalMs = 500, tickCalls = 1 },
}, 5000, 10, 6)
equal(staleText, "", "stale phase omitted")
equal(staleMeasured, 0, "stale phase not counted")
equal(staleCount, 0, "stale phase count")

print("PASS: Runtime slow-tick attribution tests")
