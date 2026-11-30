require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.SoundBudget ~= nil then return ProjectALife.SoundBudget end

local Budget = {
    n = {
        perSecond = 8,
        nearReserve = 4,
        nearTiles = 12,
        concurrent = 12,
        cooldownMs = 120,
        holdMs = 1500,
        bedEveryMs = 4000,
        bedDrops = 3,
        pruneMs = 30000,
        bedName = "PALWorldShootout",
    },
    window = { at = 0, count = 0, near = 0, drops = 0 },
    active = {},
    last = {},
    pruneAt = 0,
    bedAt = 0,
    metrics = { played = 0, peak = 0, bed = 0, dropped = { rate = 0, cooldown = 0, concurrent = 0 } },
}
ProjectALife.SoundBudget = Budget

function Budget.reset()
    Budget.window = { at = 0, count = 0, near = 0, drops = 0 }
    Budget.active, Budget.last, Budget.pruneAt, Budget.bedAt = {}, {}, 0, 0
    Budget.metrics = { played = 0, peak = 0, bed = 0, dropped = { rate = 0, cooldown = 0, concurrent = 0 } }
end

function Budget.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("fiesta_soundcap") == true
end

function Budget.nearHeadroom()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("audiofix_budget_near") == true
end

function Budget.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Budget.live(now)
    local active = Budget.active
    local keep = 0
    for index = 1, #active do
        if active[index] > now then
            keep = keep + 1
            active[keep] = active[index]
        end
    end
    for index = #active, keep + 1, -1 do active[index] = nil end
    return keep
end

function Budget.drop(reason)
    local dropped = Budget.metrics.dropped
    dropped[reason] = dropped[reason] + 1
    return false, reason
end

function Budget.allow(key, distance, now)
    now = now or Budget.nowMs()
    local n = Budget.n
    if now >= Budget.pruneAt then
        Budget.pruneAt = now + n.pruneMs
        Budget.last = {}
    end
    if not Budget.on() then
        Budget.metrics.played = Budget.metrics.played + 1
        return true
    end
    local before = Budget.last[key]
    if before ~= nil and now - before < n.cooldownMs then return Budget.drop("cooldown") end
    local limit = n.concurrent
    if Budget.nearHeadroom() and distance ~= nil and distance <= n.nearTiles then limit = limit + n.nearReserve end
    if Budget.live(now) >= limit then return Budget.drop("concurrent") end
    local window = Budget.window
    if now - window.at >= 1000 or now < window.at then
        window.at, window.count, window.near, window.drops = now, 0, 0, 0
    end
    if window.count >= n.perSecond then
        local near = distance ~= nil and distance <= n.nearTiles
        if near and window.near < n.nearReserve then
            window.near = window.near + 1
        else
            window.drops = window.drops + 1
            return Budget.drop("rate")
        end
    end
    window.count = window.count + 1
    Budget.last[key] = now
    Budget.active[#Budget.active + 1] = now + n.holdMs
    local metrics = Budget.metrics
    metrics.played = metrics.played + 1
    if #Budget.active > metrics.peak then metrics.peak = #Budget.active end
    return true
end

function Budget.bedDue(now)
    now = now or Budget.nowMs()
    local n = Budget.n
    if not Budget.on() or Budget.window.drops < n.bedDrops or now < Budget.bedAt then return nil end
    Budget.bedAt = now + n.bedEveryMs
    Budget.metrics.bed = Budget.metrics.bed + 1
    return n.bedName
end

function Budget.listenerDistance(x, y)
    local best
    local locator = ProjectALife.PlayerLocator
    local list = locator ~= nil and type(locator.list) == "function" and locator.list() or nil
    if type(list) ~= "table" or list[1] == nil then
        list = type(getSpecificPlayer) == "function" and { getSpecificPlayer(0) } or {}
    end
    for index = 1, #list do
        local player = list[index]
        if player ~= nil then
            local okx, px = pcall(player.getX, player)
            local oky, py = pcall(player.getY, player)
            if okx and oky and tonumber(px) ~= nil and tonumber(py) ~= nil then
                local dx, dy = px - x, py - y
                local d = math.sqrt(dx * dx + dy * dy)
                if best == nil or d < best then best = d end
            end
        end
    end
    return best
end

function Budget.allowShell(shell, now)
    if not Budget.on() then return true end
    local okx, x = pcall(shell.getX, shell)
    local oky, y = pcall(shell.getY, shell)
    local distance
    if okx and oky and tonumber(x) ~= nil and tonumber(y) ~= nil then distance = Budget.listenerDistance(x, y) end
    return (Budget.allow(shell, distance, now))
end

function Budget.line()
    local m = Budget.metrics
    local d = m.dropped
    return "sound played=" .. tostring(m.played) .. " dropped=" .. tostring(d.rate + d.cooldown + d.concurrent)
        .. " rate=" .. tostring(d.rate) .. " cooldown=" .. tostring(d.cooldown) .. " concurrent=" .. tostring(d.concurrent)
        .. " peakConcurrent=" .. tostring(m.peak) .. " bed=" .. tostring(m.bed) .. " cap=" .. (Budget.on() and "on" or "off")
end

return Budget
