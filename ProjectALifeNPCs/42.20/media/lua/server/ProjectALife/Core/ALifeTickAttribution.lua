-- Collect the per-tick subsystem timings already measured by Runtime.runSubsystem.
-- Called only when a tick overruns, so normal ticks allocate no attribution rows.
ProjectALife = ProjectALife or {}

local Attribution = {}

function Attribution.collect(subsystems, tickStartedAtMs, totalElapsedMs, limit)
    local rows = {}
    local measuredMs = 0
    for name, timing in pairs(type(subsystems) == "table" and subsystems or {}) do
        local startedAt = tonumber(timing.lastAtMs)
        local elapsed = tonumber(timing.lastMs)
        if startedAt ~= nil and startedAt >= tickStartedAtMs and elapsed ~= nil and elapsed >= 0 then
            rows[#rows + 1] = { name = tostring(name), elapsed = elapsed }
            measuredMs = measuredMs + elapsed
        end
    end

    table.sort(rows, function(a, b)
        if a.elapsed ~= b.elapsed then return a.elapsed > b.elapsed end
        return a.name < b.name
    end)

    local parts = {}
    local maximum = math.max(0, math.floor(tonumber(limit) or 6))
    for index = 1, math.min(maximum, #rows) do
        parts[#parts + 1] = rows[index].name .. ":" .. tostring(math.floor(rows[index].elapsed))
    end

    local total = math.max(0, tonumber(totalElapsedMs) or 0)
    return table.concat(parts, ","), measuredMs, #rows, math.max(0, total - measuredMs)
end

ProjectALife.TickAttribution = Attribution
return Attribution
