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

return ResidentLists
