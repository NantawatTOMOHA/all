ProjectALife = ProjectALife or {}

if ProjectALife.LogGate ~= nil then return ProjectALife.LogGate end

local Gate = {
    keys = {},
    keyCount = 0,
    secStart = 0,
    secCount = 0,
    minuteStart = nil,
    quietUntil = nil,
    quietSaved = nil,
    settings = { globalPerSec = 40, minuteMs = 60000, maxKeys = 256, defaultIntervalMs = 1000, quietHoldMs = 3000, topKeys = 3 },
    metrics = { passed = 0, suppressed = 0, summaries = 0, quietEnters = 0, quietRestores = 0 },
    minuteSuppressed = 0,
}
ProjectALife.LogGate = Gate

function Gate.clock()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Gate.enabled()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("perfheavy_logthrottle") == true
end

function Gate.quietEnabled()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("perfheavy_engine_quiet") == true
end

function Gate.shape(text)
    return (string.gsub(string.sub(tostring(text), 1, 48), "%d+", "#"))
end

function Gate.summary(now)
    local settings = Gate.settings
    local top, topCount = {}, settings.topKeys
    if Gate.minuteSuppressed > 0 then
        for key, row in pairs(Gate.keys) do
            if row.dropped > 0 then top[#top + 1] = { key = key, count = row.dropped } end
        end
        table.sort(top, function(a, b) return a.count > b.count end)
        local parts = {}
        for index = 1, math.min(topCount, #top) do parts[index] = top[index].key .. " x" .. tostring(top[index].count) end
        Gate.metrics.summaries = Gate.metrics.summaries + 1
        print("[ALIFE-LOG] suppressed " .. tostring(Gate.minuteSuppressed) .. " lines in the last minute: " .. table.concat(parts, " | "))
    end
    for _, row in pairs(Gate.keys) do row.dropped = 0 end
    Gate.minuteSuppressed = 0
    Gate.minuteStart = now
end

function Gate.admit(key, intervalMs, important)
    if important == true or not Gate.enabled() then return true end
    local now = Gate.clock()
    if Gate.minuteStart == nil then Gate.minuteStart = now
    elseif now - Gate.minuteStart >= Gate.settings.minuteMs then Gate.summary(now) end
    local row = Gate.keys[key]
    if row == nil then
        if Gate.keyCount >= Gate.settings.maxKeys then
            Gate.keys, Gate.keyCount = {}, 0
        end
        row = { at = nil, dropped = 0 }
        Gate.keys[key] = row
        Gate.keyCount = Gate.keyCount + 1
    end
    local gap = tonumber(intervalMs) or Gate.settings.defaultIntervalMs
    if row.at ~= nil and now - row.at < gap then
        row.dropped = row.dropped + 1
        Gate.minuteSuppressed = Gate.minuteSuppressed + 1
        Gate.metrics.suppressed = Gate.metrics.suppressed + 1
        return false
    end
    if now - Gate.secStart >= 1000 then Gate.secStart, Gate.secCount = now, 0 end
    if Gate.secCount >= Gate.settings.globalPerSec then
        row.dropped = row.dropped + 1
        Gate.minuteSuppressed = Gate.minuteSuppressed + 1
        Gate.metrics.suppressed = Gate.metrics.suppressed + 1
        return false
    end
    Gate.secCount = Gate.secCount + 1
    row.at = now
    Gate.metrics.passed = Gate.metrics.passed + 1
    return true
end

function Gate.limited(key, intervalSec, text, sink)
    if Gate.admit(key, (tonumber(intervalSec) or 1) * 1000) then
        (sink or print)(text)
        return true
    end
    return false
end

function Gate.line(text, intervalSec, sink)
    return Gate.limited(Gate.shape(text), intervalSec, text, sink)
end

function Gate.engineQuiet()
    if not Gate.quietEnabled() then return false end
    local now = Gate.clock()
    Gate.quietUntil = now + Gate.settings.quietHoldMs
    if Gate.quietSaved ~= nil then return true end
    if DebugType == nil or LogSeverity == nil or DebugType.General == nil or LogSeverity.Warning == nil then return false end
    local channel = DebugType.General
    if type(channel.setLogSeverity) ~= "function" or type(channel.getLogSeverity) ~= "function" then return false end
    Gate.quietSaved = channel:getLogSeverity()
    channel:setLogSeverity(LogSeverity.Warning)
    Gate.metrics.quietEnters = Gate.metrics.quietEnters + 1
    return true
end

function Gate.engineRestore(force)
    if Gate.quietSaved == nil then return false end
    if force ~= true and Gate.quietUntil ~= nil and Gate.clock() < Gate.quietUntil then return false end
    DebugType.General:setLogSeverity(Gate.quietSaved)
    Gate.quietSaved, Gate.quietUntil = nil, nil
    Gate.metrics.quietRestores = Gate.metrics.quietRestores + 1
    return true
end

function Gate.onTick()
    if Gate.quietSaved ~= nil then Gate.engineRestore(false) end
end

if Events ~= nil and Events.OnTickEvenPaused ~= nil and Events.OnTickEvenPaused.Add ~= nil then
    Events.OnTickEvenPaused.Add(Gate.onTick)
end

return Gate
