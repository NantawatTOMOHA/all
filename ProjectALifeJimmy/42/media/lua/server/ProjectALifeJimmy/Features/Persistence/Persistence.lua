-- v0.1 #3: save individual NPCs across restarts.
-- A-Life's Persistence.forSave drops every record whose group is not an
-- offline squad or one of the first N outpost/persistent groups. We call the
-- original, then add back records A-Life dropped:
--   Persist_Mode 1 = A-Life default (keep nothing extra)
--   Persist_Mode 2 = records flagged memory.jimmyPersistent (promoted crews)
--   Persist_Mode 3 = every living NPC (except A-Life's sessionOnly ones)
-- capped at Persist_Cap extra records. Restored records come back dormant, and
-- A-Life's Population respawns them when a player comes near - but never on a
-- square inside a player base (+8) or near what players built: residents stored
-- at home wake through Residents' restore-in-place answer (R.wakesAtHome), and
-- ex-residents stored in a base are moved outside it (Residents/Server.lua).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Persist = { metrics = { lastAdded = 0, lastSkippedByCap = 0 } }
J.Persist = Persist

local function eligible(record, mode)
    if type(record) ~= "table" or record.lifecycle == "dead" then return false end
    local memory = type(record.memory) == "table" and record.memory or {}
    if mode == 2 then return memory.jimmyPersistent == true end
    if mode == 3 then return memory.sessionOnly ~= true end
    return false
end

J.feature{
    id = "persistence", option = "Persist_Mode", default = 2, offValue = 1,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { saved_extra = Persist.metrics.lastAdded, saved_extra_skipped = Persist.metrics.lastSkippedByCap }
    end,
    install = function()
        J.wrap("persistence", "ProjectALife.Persistence", "forSave", function(original)
            return function(snapshot, ...)
                local result = original(snapshot, ...)
                local mode = tonumber(J.opt("Persist_Mode", 2)) or 2
                if mode <= 1 or type(result) ~= "table" or type(snapshot) ~= "table"
                        or type(result.records) ~= "table" then
                    return result
                end
                local kept = {}
                for _, record in ipairs(result.records) do
                    if type(record) == "table" and record.uid ~= nil then kept[record.uid] = true end
                end
                local cap = math.max(0, tonumber(J.opt("Persist_Cap", 150)) or 150)
                local added, skipped = 0, 0
                for _, record in ipairs(snapshot.records or {}) do
                    if record.uid ~= nil and not kept[record.uid] and eligible(record, mode) then
                        if added < cap then
                            result.records[#result.records + 1] = record
                            kept[record.uid] = true
                            added = added + 1
                        else
                            skipped = skipped + 1
                        end
                    end
                end
                if added > 0 then
                    -- a copy: 1.4.2 hands back its cached operations table, which must not collect ours
                    local ops = {}
                    for id, operation in pairs(type(result.operations) == "table" and result.operations or {}) do ops[id] = operation end
                    result.operations = ops
                    for id, operation in pairs(snapshot.operations or {}) do
                        if type(operation) == "table" and kept[operation.uid] then result.operations[id] = operation end
                    end
                    local order = {}
                    for _, id in ipairs(snapshot.operationOrder or {}) do
                        if result.operations[id] ~= nil then order[#order + 1] = id end
                    end
                    result.operationOrder = order
                end
                Persist.metrics.lastAdded, Persist.metrics.lastSkippedByCap = added, skipped
                return result
            end
        end)
    end,
}

return Persist
