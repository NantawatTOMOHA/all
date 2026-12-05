-- Build the per-base resident lists from one ActorRegistry traversal.
-- R.residents(baseId) scans the complete ActorRegistry. A.tick needs every
-- active base, so build all lists in one pass instead of repeating that scan.
local ResidentLists = {}
ProjectALifeJimmy = ProjectALifeJimmy or {}
ProjectALifeJimmy.ResidentLists = ResidentLists

function ResidentLists.byBase(bases, registry, residentOf, fallbackList, collectStats)
    local lists = {}
    collectStats = collectStats == true
    local stats = {
        activeBases = 0,
        usedFallback = false,
        fallbackCalls = 0,
    }
    -- Per-record counters are opt-in: the production A.tick path must not pay
    -- instrumentation overhead or publish zeroes as if they were measurements.
    if collectStats then
        stats.registryRecordsVisited = 0
        stats.residentOfCalls = 0
        stats.sortComparisons = 0
    end
    for _, base in pairs(type(bases) == "table" and bases or {}) do
        if type(base) == "table" and base.siteId ~= nil then
            lists[base.id] = {}
            stats.activeBases = stats.activeBases + 1
        end
    end

    if next(lists) == nil then return lists, stats end

    local function addRecord(record)
        local resident = residentOf(record)
        local list = resident ~= nil and lists[resident.baseId] or nil
        if list ~= nil and record.lifecycle ~= "dead" then list[#list + 1] = record end
    end
    local function addMeasuredRecord(record)
        stats.registryRecordsVisited = stats.registryRecordsVisited + 1
        stats.residentOfCalls = stats.residentOfCalls + 1
        addRecord(record)
    end

    if type(registry) == "table" and type(registry.each) == "function"
            and type(residentOf) == "function" then
        local callback = collectStats and addMeasuredRecord or addRecord
        local ok = pcall(registry.each, callback)
        if ok then
            -- Match R.residents(baseId)'s ordering exactly for every base.
            local function less(a, b)
                return (tonumber(residentOf(a).index) or 0) < (tonumber(residentOf(b).index) or 0)
            end
            local function measuredLess(a, b)
                stats.sortComparisons = stats.sortComparisons + 1
                stats.residentOfCalls = stats.residentOfCalls + 2
                return less(a, b)
            end
            local comparator = collectStats and measuredLess or less
            for _, list in pairs(lists) do table.sort(list, comparator) end
            if collectStats then
                stats.legacyEquivalentRecordVisits = stats.activeBases * stats.registryRecordsVisited
                stats.recordVisitsSaved = stats.legacyEquivalentRecordVisits - stats.registryRecordsVisited
                stats.legacyEquivalentResidentOfCalls = stats.legacyEquivalentRecordVisits + 2 * stats.sortComparisons
                stats.residentOfCallsSaved = stats.legacyEquivalentResidentOfCalls - stats.residentOfCalls
                stats.recordVisitReductionPercent = stats.legacyEquivalentRecordVisits > 0
                    and (100 * stats.recordVisitsSaved / stats.legacyEquivalentRecordVisits) or 0
            end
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

return ResidentLists
