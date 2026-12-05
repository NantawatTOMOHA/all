-- Regression tests for BodyLoot's idle scan cooldown.
-- Run from repository root: lua5.1 tests/lua/test_alife_bodyloot_cooldown.lua

local originalRequire = require
require = function() return true end

local fearCalls = 0
local fearNearest = nil
local talkFighting = false
ProjectALife = {
    Talk = { inFight = function() return talkFighting end },
    Speech = { quietReason = function() return nil end },
    ModuleFear = {
        scan = function()
            fearCalls = fearCalls + 1
            return { nearest = fearNearest }
        end,
        actors = {},
    },
}
local Loot = dofile("ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Loot/ALifeBodyLoot.lua")
require = originalRequire

local actor = { uid = "bodyloot-test-actor", memory = {} }
local shell = {}
local context = {
    startMovement = function() return nil end,
    setActivity = function() end,
}

-- No active loot state + cooldown: skip the expensive fear scan entirely.
Loot.nextAt[actor.uid] = 10000
assert(Loot.step(actor, shell, context, 9999) == nil, "cooldown call should do no work")
assert(fearCalls == 0, "idle cooldown must not call Fear.scan")

-- When the scan is due, threat checks still run before attempting a new body scan.
Loot.nextAt[actor.uid] = 0
Loot.windowOpen = function() return false end
assert(Loot.step(actor, shell, context, 10000) == nil, "due scan with closed loot window should return")
assert(fearCalls == 1, "due body-loot scan must still check local crowd threats")
assert(Loot.nextAt[actor.uid] > 10000, "due check must retain the existing randomized cooldown")

-- An active looting action must continue checking danger even while nextAt is in the future.
local released = false
local releasedKeys = {}
Loot.states[actor.uid] = { key = "corpse:1", phase = "go" }
Loot.nextAt[actor.uid] = 50000
Loot.release = function(who, body, state)
    assert(who == actor and body == shell and type(state) == "table", "release receives active loot state")
    released = true
    releasedKeys[#releasedKeys + 1] = state.key
    Loot.states[actor.uid] = nil
end
fearNearest = 2
local before = fearCalls
assert(Loot.step(actor, shell, context, 11000) == nil, "nearby hostile must abort active looting")
assert(fearCalls == before + 1, "active looting must continue checking Fear.scan")
assert(released and Loot.metrics.aborted == 1, "hostile scan must release and count the active loot state")

-- Talk combat remains an immediate veto for active looting as well.
Loot.states[actor.uid] = { key = "corpse:2", phase = "go" }
fearNearest = nil
talkFighting = true
released = false
before = fearCalls
assert(Loot.step(actor, shell, context, 12000) == nil, "talk combat must abort active looting")
assert(fearCalls == before, "talk combat veto must short-circuit the fear scan")
assert(released and Loot.metrics.aborted == 2, "talk combat must release the active loot state")
assert(releasedKeys[1] == "corpse:1" and releasedKeys[2] == "corpse:2",
    "both active loot states must be released")

print("PASS: BodyLoot cooldown skips idle fear scans and preserves active threat aborts")
