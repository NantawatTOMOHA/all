-- v0.1 #2: pathfinding and ownership-handoff timings (sandbox, defaults = A-Life's own).
-- DecisionLoop reads BehaviorSettings.movement live on every move, and
-- Executor reads settings.ownershipLossReads live. Runs on every side: in MP the NPC AI runs on clients.
-- Combat's path timings are left alone: raising them (2000 / 5000 ms) held attackers still for seconds
-- before A-Life unstuck them - "they come to attack and just stop" (0.4.1, docs/tuning.md "Standoffs").

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Tuning = { applied = false, originals = nil }
J.Tuning = Tuning

local function set(tbl, key, value, originals, prefix)
    if type(tbl) ~= "table" or value == nil then return end
    if originals[prefix .. key] == nil then originals[prefix .. key] = tbl[key] end
    tbl[key] = value
end

function Tuning.apply()
    if not J.enabled("tuning") then return false end
    local behavior = ProjectALife and ProjectALife.BehaviorSettings
    local executor = ProjectALife and ProjectALife.Executor
    if type(behavior) ~= "table" or type(behavior.movement) ~= "table" then
        J.status.tuning = "missing ProjectALife.BehaviorSettings.movement"
        return false
    end
    local originals = Tuning.originals or {}
    local stallMs = J.opt("Tuning_StallMs", 800)
    local graceMs = J.opt("Tuning_StartupGraceMs", 1600)
    local stalls = J.opt("Tuning_MaxStalls", 3)

    local m = behavior.movement
    set(m, "stallMs", stallMs, originals, "movement.")
    set(m, "pathStartupGraceMs", math.max(graceMs, stallMs), originals, "movement.")
    set(m, "maximumRepathMs", math.max(m.maximumRepathMs or 3000, stallMs * 2), originals, "movement.")
    set(m, "maximumConsecutiveStalls", stalls, originals, "movement.")

    if type(executor) == "table" and type(executor.settings) == "table" then
        set(executor.settings, "ownershipLossReads", J.opt("Tuning_OwnershipLossReads", 8), originals, "executor.")
    end

    Tuning.originals = originals
    Tuning.applied = true
    J.log(string.format("tuning: stallMs=%s grace=%s maxStalls=%s ownershipLossReads=%s",
        tostring(m.stallMs), tostring(m.pathStartupGraceMs), tostring(m.maximumConsecutiveStalls),
        tostring(executor and executor.settings and executor.settings.ownershipLossReads)))
    return true
end

-- Sandbox values are only readable once the world is loaded.
if Events ~= nil then
    if Events.OnGameStart then Events.OnGameStart.Add(function() pcall(Tuning.apply) end) end
    if Events.OnServerStarted then Events.OnServerStarted.Add(function() pcall(Tuning.apply) end) end
end

J.feature{
    id = "tuning", option = "Tuning_Enabled",
    install = function()
        if ProjectALife.BehaviorSettings == nil then
            J.status.tuning = "missing ProjectALife.BehaviorSettings"
        end
    end,
}

return Tuning
