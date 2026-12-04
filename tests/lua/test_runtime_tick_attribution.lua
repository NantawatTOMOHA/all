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
    residents = { lastAtMs = 1000, lastMs = 125 },
    adopt = { lastAtMs = 1001, lastMs = 113 },
    manage = { lastAtMs = 1002, lastMs = 105 },
    stale = { lastAtMs = 999, lastMs = 900 },
    zero = { lastAtMs = 1003, lastMs = 0 },
}
local text, measured, count, unaccounted = Attribution.collect(timings, 1000, 400, 6)
equal(text, "residents:125,adopt:113,manage:105,zero:0", "ordered current-tick phases")
equal(measured, 343, "sum of current-tick measured phases")
equal(count, 4, "current-tick phase count")
equal(unaccounted, 57, "unattributed tick cost")
 
-- Stable tie order and top-N truncation.
local tied = {
    zeta = { lastAtMs = 2000, lastMs = 20 },
    alpha = { lastAtMs = 2000, lastMs = 20 },
    beta = { lastAtMs = 2000, lastMs = 10 },
}
local tieText, tieMeasured, tieCount, tieUnattributed = Attribution.collect(tied, 2000, 60, 2)
equal(tieText, "alpha:20,zeta:20", "deterministic tie order")
equal(tieMeasured, 50, "all phases included in measured total")
equal(tieCount, 3, "count includes phases beyond display limit")
equal(tieUnattributed, 10, "unattributed cost excludes displayed truncation")

-- A fully accounted tick reports zero unaccounted time; nested/overlapping timings
-- never produce a negative remainder.
local _, _, _, full = Attribution.collect({
    one = { lastAtMs = 3000, lastMs = 40 },
}, 3000, 40, 6)
equal(full, 0, "fully accounted tick")
local _, _, _, overlap = Attribution.collect({
    one = { lastAtMs = 4000, lastMs = 80 },
}, 4000, 40, 6)
equal(overlap, 0, "overlap clamps unaccounted cost")

-- No subsystem from an earlier tick may leak into this tick's breakdown.
local staleText, staleMeasured, staleCount = Attribution.collect({
    old = { lastAtMs = 4999, lastMs = 500 },
}, 5000, 10, 6)
equal(staleText, "", "stale phase omitted")
equal(staleMeasured, 0, "stale phase not counted")
equal(staleCount, 0, "stale phase count")

print("PASS: Runtime slow-tick attribution tests")
