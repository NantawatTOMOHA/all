ProjectALife = ProjectALife or {}

if ProjectALife.LoadGovernor ~= nil then return ProjectALife.LoadGovernor end

local Gov = {
    ema = 16,
    slow = false,
    last = nil,
    skips = {},
    settings = { alpha = 0.1, enterMs = 45, exitMs = 30, clampMs = 1500, maxConsecutive = 4 },
    optional = { chatter = true, rumors = true, party = true, populate_scan = true, worldlife = true },
    metrics = { skipped = 0, ran = 0, enters = 0, exits = 0 },
}
ProjectALife.LoadGovernor = Gov

function Gov.enabled()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("perfheavy_loadgov") == true
end

function Gov.observe(gapMs)
    local gap = tonumber(gapMs)
    if gap == nil or gap < 0 then return Gov.ema end
    local settings = Gov.settings
    if gap > settings.clampMs then gap = settings.clampMs end
    Gov.ema = Gov.ema + settings.alpha * (gap - Gov.ema)
    if Gov.slow then
        if Gov.ema <= settings.exitMs then
            Gov.slow = false
            Gov.metrics.exits = Gov.metrics.exits + 1
        end
    elseif Gov.ema >= settings.enterMs then
        Gov.slow = true
        Gov.metrics.enters = Gov.metrics.enters + 1
    end
    return Gov.ema
end

function Gov.onTick()
    if type(getTimestampMs) ~= "function" then return end
    local now = getTimestampMs()
    local last = Gov.last
    Gov.last = now
    if last ~= nil then Gov.observe(now - last) end
end

function Gov.shouldSkipOptional(name)
    local perf = ProjectALife.Perf
    if perf ~= nil and (perf.level or 0) > 0 and perf.pause(name) then
        Gov.metrics.skipped = Gov.metrics.skipped + 1
        return true
    end
    if Gov.optional[name] ~= true or not Gov.slow or not Gov.enabled() then
        Gov.skips[name] = nil
        return false
    end
    local count = (Gov.skips[name] or 0) + 1
    if count > Gov.settings.maxConsecutive then
        Gov.skips[name] = nil
        Gov.metrics.ran = Gov.metrics.ran + 1
        return false
    end
    Gov.skips[name] = count
    Gov.metrics.skipped = Gov.metrics.skipped + 1
    return true
end

function Gov.describe()
    return "loadgov ema=" .. string.format("%.1f", Gov.ema) .. " slow=" .. tostring(Gov.slow)
        .. " skipped=" .. tostring(Gov.metrics.skipped) .. " ran=" .. tostring(Gov.metrics.ran)
end

if Events ~= nil and Events.OnTick ~= nil and Events.OnTick.Add ~= nil then
    Events.OnTick.Add(Gov.onTick)
end

return Gov
