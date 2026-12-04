-- Collect the per-tick subsystem timings already measured by Runtime.runSubsystem.
-- Called only when a tick overruns, so normal ticks allocate no attribution rows.
ProjectALife = ProjectALife or {}

local Attribution = {}

function Attribution.collect(subsystems, tickStartedAtMs, totalElapsedMs, limit)
    local rows = {}
    local measuredMs = 0
    local calls = 0
    for name, timing in pairs(type(subsystems) == "table" and subsystems or {}) do
        local startedAt = tonumber(timing.tickStartedAtMs)
        local elapsed = tonumber(timing.tickTotalMs)
        local phaseCalls = math.max(0, math.floor(tonumber(timing.tickCalls) or 0))
        if startedAt == tickStartedAtMs and elapsed ~= nil and elapsed >= 0 and phaseCalls > 0 then
            rows[#rows + 1] = { name = tostring(name), elapsed = elapsed, calls = phaseCalls }
            measuredMs = measuredMs + elapsed
            calls = calls + phaseCalls
        end
    end

    table.sort(rows, function(a, b)
        if a.elapsed ~= b.elapsed then return a.elapsed > b.elapsed end
        return a.name < b.name
    end)

    local parts = {}
    local maximum = math.max(0, math.floor(tonumber(limit) or 6))
    for index = 1, math.min(maximum, #rows) do
        local row = rows[index]
        parts[#parts + 1] = row.name .. ":" .. tostring(math.floor(row.elapsed)) .. "msx" .. tostring(row.calls)
    end

    local total = math.max(0, tonumber(totalElapsedMs) or 0)
    return table.concat(parts, ","), measuredMs, #rows, math.max(0, total - measuredMs), calls
end

ProjectALife.TickAttribution = Attribution
return Attribution
