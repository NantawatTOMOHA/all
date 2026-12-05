-- Build the per-base resident lists from one ActorRegistry traversal.
-- R.residents(baseId) is intentionally kept for other callers; A.tick needs every
-- active base, so calling it once per base would traverse the entire registry B times.
local ResidentLists = {}
ProjectALifeJimmy = ProjectALifeJimmy or {}
ProjectALifeJimmy.ResidentLists = ResidentLists

function ResidentLists.byBase(bases, registry, residentOf, fallbackList)
    local lists, active = {}, {}
    for _, base in pairs(type(bases) == "table" and bases or {}) do
        if type(base) == "table" and base.siteId ~= nil then
            lists[base.id] = {}
            active[base.id] = true
        end
    end

    if next(active) == nil then return lists end

    if type(registry) == "table" and type(registry.each) == "function"
            and type(residentOf) == "function" then
        local ok = pcall(registry.each, function(record)
            local resident = residentOf(record)
            if resident ~= nil and active[resident.baseId] == true and record.lifecycle ~= "dead" then
                local list = lists[resident.baseId]
                list[#list + 1] = record
            end
        end)
        if ok then
            -- Match R.residents(baseId)'s ordering exactly for every base.
            for _, list in pairs(lists) do
                table.sort(list, function(a, b)
                    return (tonumber(residentOf(a).index) or 0)
                        < (tonumber(residentOf(b).index) or 0)
                end)
            end
            return lists
        end
    end

    -- Preserve the legacy behavior if the shared registry traversal is unavailable
    -- or throws: use the existing per-base reader as a compatibility fallback.
    if type(fallbackList) == "function" then
        for baseId in pairs(active) do
            lists[baseId] = fallbackList(baseId) or {}
        end
    end
    return lists
end

return ResidentLists
