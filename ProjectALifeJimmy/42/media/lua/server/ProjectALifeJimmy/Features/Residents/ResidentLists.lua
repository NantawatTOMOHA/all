-- Build the per-base resident lists from one ActorRegistry traversal.
-- R.residents(baseId) scans the complete ActorRegistry. A.tick needs every
-- active base, so build all lists in one pass instead of repeating that scan.
local ResidentLists = {}
ProjectALifeJimmy = ProjectALifeJimmy or {}
ProjectALifeJimmy.ResidentLists = ResidentLists

function ResidentLists.byBase(bases, registry, residentOf, fallbackList)
    local lists = {}
    local stats = {
        activeBases = 0,
        registryRecordsVisited = 0,
        residentOfCalls = 0,
        sortComparisons = 0,
        usedFallback = false,
        fallbackCalls = 0,
    }
    for _, base in pairs(type(bases) == "table" and bases or {}) do
        if type(base) == "table" and base.siteId ~= nil then
            lists[base.id] = {}
            stats.activeBases = stats.activeBases + 1
        end
    end

    if next(lists) == nil then return lists, stats end

    local function readResident(record)
        stats.residentOfCalls = stats.residentOfCalls + 1
        return residentOf(record)
    end

    if type(registry) == "table" and type(registry.each) == "function"
            and type(residentOf) == "function" then
        local ok = pcall(registry.each, function(record)
            stats.registryRecordsVisited = stats.registryRecordsVisited + 1
            local resident = readResident(record)
            local list = resident ~= nil and lists[resident.baseId] or nil
            if list ~= nil and record.lifecycle ~= "dead" then
                list[#list + 1] = record
            end
        end)
        if ok then
            -- Match R.residents(baseId)'s ordering exactly for every base.
            for _, list in pairs(lists) do
                table.sort(list, function(a, b)
                    stats.sortComparisons = stats.sortComparisons + 1
                    return (tonumber(readResident(a).index) or 0)
                        < (tonumber(readResident(b).index) or 0)
                end)
            end
            stats.legacyEquivalentRecordVisits = stats.activeBases * stats.registryRecordsVisited
            stats.recordVisitsSaved = stats.legacyEquivalentRecordVisits - stats.registryRecordsVisited
            stats.legacyEquivalentResidentOfCalls = stats.legacyEquivalentRecordVisits + 2 * stats.sortComparisons
            stats.residentOfCallsSaved = stats.legacyEquivalentResidentOfCalls - stats.residentOfCalls
            stats.recordVisitReductionPercent = stats.legacyEquivalentRecordVisits > 0
                and (100 * stats.recordVisitsSaved / stats.legacyEquivalentRecordVisits) or 0
            return lists, stats
        end
    end

    -- Keep the existing per-base reader as a compatibility fallback.
    stats.usedFallback = true
    if type(fallbackList) == "function" then
        for baseId in pairs(lists) do
            stats.fallbackCalls = stats.fallbackCalls + 1
            lists[baseId] = fallbackList(baseId) or {}
        end
    end
    return lists, stats
end

-- Re-read a previously ordered resident list after Registry.update replaces its records.
-- This visits only the base's known resident UIDs; it does not traverse ActorRegistry.each again.
-- Returns nil when the registry cannot support safe UID reads, so callers can use the legacy reader.
function ResidentLists.currentByBase(baseId, snapshot, registry, residentOf)
    if type(snapshot) ~= "table" or type(registry) ~= "table"
            or type(registry.read) ~= "function" or type(residentOf) ~= "function" then return nil end
    local out = {}
    local ok = pcall(function()
        for _, entry in ipairs(snapshot) do
            local uid = type(entry) == "table" and entry.uid or entry
            if uid ~= nil then
                local record = registry.read(uid)
                local resident = residentOf(record)
                if type(record) == "table" and resident ~= nil and resident.baseId == baseId
                        and record.lifecycle ~= "dead" then
                    -- R.residents sorts the fresh registry traversal by current index. We only
                    -- have the old sorted snapshot's order, not raw registry order. If any
                    -- surviving resident's index changed, that order is no longer a safe oracle:
                    -- ask the caller to use the legacy full traversal rather than guess tie order.
                    local previous = residentOf(entry)
                    if previous == nil or tonumber(previous.index) ~= tonumber(resident.index) then
                        error("resident index changed during management pass")
                    end
                    out[#out + 1] = record
                end
            end
        end
    end)
    if not ok then return nil end
    -- If membership changed, Lua table.sort's tie ordering on a fresh registry array cannot
    -- be reconstructed from this already-sorted snapshot. Fall back rather than guess.
    if #out ~= #snapshot then return nil end
    -- With unchanged membership and indices, preserve the original legacy order.
    return out
end

-- Match R.atHome(baseId): apply current mission and companion-away checks to current records.
function ResidentLists.currentAtHome(baseId, snapshot, registry, residentOf, companionAway)
    if type(companionAway) ~= "function" then return nil end
    local residents = ResidentLists.currentByBase(baseId, snapshot, registry, residentOf)
    if residents == nil then return nil end
    local home = {}
    for _, record in ipairs(residents) do
        local memory = type(record.memory) == "table" and record.memory or nil
        if memory ~= nil and memory.jimmyMission == nil and not companionAway(record) then
            home[#home + 1] = record
        end
    end
    return home
end

return ResidentLists
