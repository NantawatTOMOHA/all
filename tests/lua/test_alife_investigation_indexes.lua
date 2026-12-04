-- Standalone Lua 5.1 regression tests for ALifeInvestigation's mark indexes.
-- Run from repository root: lua5.1 tests/lua/test_alife_investigation_indexes.lua

local clock = 1000
getTimestampMs = function() return clock end

ProjectALife = {
    FeatureGate = {
        flag = function(_, default) return default end,
        number = function(_, default) return default end,
    },
}

local dependencies = {
    "ProjectALife/Core/ALifeSafeCall",
    "ProjectALife/Driving/ALifeCarGuard",
    "ProjectALife/Compat/ALifeFeatureGate",
    "ProjectALife/Senses/ALifeSight",
    "ProjectALife/Core/ALifeActorRegistry",
}
for _, name in ipairs(dependencies) do
    package.preload[name] = function() return true end
end

local Investigation = dofile("ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifeInvestigation.lua")

local function assertEqual(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

local function hasSequence(seq)
    for index = 1, #Investigation.marks do
        if Investigation.marks[index].seq == seq then return true end
    end
    return false
end

-- Exact-coordinate coalescing retains inherited group/source/history/consumption.
Investigation.reset()
clock = 1000
assertEqual(Investigation.note(10, 10, 0, 20, 10000, "group-a", "noise", nil, "source-a"), true, "first noise")
local first = Investigation.marks[1]
first.consumed.reader = true
first.consumedGroups["group-b"] = true
clock = 1100
assertEqual(Investigation.note(10, 10, 0, 25, 10000, nil, "noise", nil, nil), true, "coalesced noise")
assertEqual(#Investigation.marks, 1, "coalesced mark count")
local merged = Investigation.marks[1]
assertEqual(merged.group, "group-a", "inherited group")
assertEqual(merged.source, "source-a", "inherited source")
assertEqual(merged.firstAtMs, 1000, "inherited first timestamp")
assertEqual(merged.consumed.reader, true, "inherited consumed actor")
assertEqual(merged.consumedGroups["group-b"], true, "inherited consumed group")

-- Contact and shout marks coexist with coordinate-coalesced noise marks.
assertEqual(Investigation.note(10, 10, 0, 20, 10000, "group-a", "contact", { id = 1 }), true, "contact coexistence")
assertEqual(Investigation.note(10, 10, 0, 20, 10000, nil, "shout"), true, "shout coexistence")
assertEqual(Investigation.note(10, 10, 0, 20, 10000, nil, "noise"), true, "noise after contact/shout")
assertEqual(#Investigation.marks, 3, "contact/shout/noise count")

-- The source-less 500 ms duplicate test uses the indexed group-attributed mark.
Investigation.reset()
clock = 2000
Investigation.note(20, 30, 0, 20, 10000, "group-a", "noise")
assertEqual(Investigation.onWorldSound(20, 30, 0, 20, 10, nil), false, "indexed world-sound duplicate")

-- Region cap: preserve 12 active marks and evict the oldest insertion on mark 13.
Investigation.reset()
clock = 3000
for x = 0, 11 do
    assertEqual(Investigation.note(x, 0, 0, 20, 10000, nil, "noise"), true, "region mark " .. x)
end
assertEqual(#Investigation.marks, 12, "region cap before overflow")
local oldestRegionSeq = Investigation.marks[1].seq
Investigation.note(12, 0, 0, 20, 10000, nil, "noise")
assertEqual(#Investigation.marks, 12, "region cap after overflow")
assertEqual(hasSequence(oldestRegionSeq), false, "oldest region mark evicted")

-- At the region threshold, only that region is swept for expired entries.
Investigation.reset()
clock = 4000
for x = 0, 10 do
    Investigation.note(x, 0, 0, 20, -1, nil, "noise")
end
Investigation.note(11, 0, 0, 20, 10000, nil, "noise")
assertEqual(#Investigation.marks, 12, "region with expired entries before cleanup")
Investigation.note(12, 0, 0, 20, 10000, nil, "noise")
assertEqual(#Investigation.marks, 2, "region expiry cleanup retains only active marks")
assertEqual(Investigation.marks[1].x == 11 or Investigation.marks[2].x == 11, true, "active region mark retained")

-- Global 768-mark sweep happens only at capacity and removes expired marks before insertion.
Investigation.reset()
clock = 5000
for index = 1, 768 do
    local region = math.floor((index - 1) / 12)
    local within = (index - 1) % 12
    local hold = index == 1 and -1 or 10000
    Investigation.note(region * 100 + within, 0, 0, 20, hold, nil, "noise")
end
assertEqual(#Investigation.marks, 768, "global capacity reached")
local expiredGlobalSeq = Investigation.marks[1].seq
Investigation.note(6400, 0, 0, 20, 10000, nil, "noise")
assertEqual(#Investigation.marks, 768, "global capacity after expiry sweep")
assertEqual(hasSequence(expiredGlobalSeq), false, "expired global mark removed")

-- Swap-removal must not change tie-breaking: newest wins destination distance ties;
-- oldest wins equal-expiry facing ties.
Investigation.reset()
clock = 6000
Investigation.note(999, 999, 0, 20, -1, nil, "noise") -- expires at array index 1
Investigation.note(10, 0, 0, 20, 10000, nil, "noise")
local olderTieSeq = Investigation.marks[#Investigation.marks].seq
Investigation.note(-10, 0, 0, 20, 10000, nil, "noise")
local newerTieSeq = Investigation.marks[#Investigation.marks].seq
local shell = {
    getX = function() return 0 end,
    getY = function() return 0 end,
    getZ = function() return 0 end,
}
local actor = { uid = "test-actor", memory = {} }
local destination = Investigation.destinationFor(actor, shell, clock)
assertEqual(destination.mark.seq, newerTieSeq, "newest destination tie winner")
assertEqual(#Investigation.marks, 2, "expired destination mark removed")
local facing = Investigation.facingFor(0, 0, clock)
assertEqual(facing.seq, olderTieSeq, "oldest facing tie winner")
local facingLean = Investigation.facingLean(0, 0, clock)
assertEqual(facingLean.seq, olderTieSeq, "oldest lean-facing tie winner")

print("PASS: ALifeInvestigation mark-index regression tests")
