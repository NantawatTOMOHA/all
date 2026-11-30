require "ProjectALife/Core/ALifeExperiments"
ProjectALife = ProjectALife or {}

if ProjectALife.PerfBudget ~= nil then return ProjectALife.PerfBudget end

local Budget = {
    defaultLevel = 2,
    values = {
        decisionCap = { 8, 24, 28 },
        decisionMs = { 6, 9, 10 },
        populationItems = { 3, 5, 6 },
        populationMs = { 5, 8, 10 },
        populationBodies = { 1, 1, 1 },
        renderMs = { 3, 6, 8 },
        serviceMs = { 2, 3, 4 },
    },
    metrics = { decisionCuts = 0, populationCuts = 0, bodyCuts = 0, renderCuts = 0, slowDrops = 0 },
    adapters = {},
}
ProjectALife.PerfBudget = Budget

function Budget.enabled()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf_spike_budget") == true
end

function Budget.nowMs()
    if type(Budget.adapters.nowMs) == "function" then return Budget.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

Budget.tierLevels = { 3, 3, 2, 1, 1 }

function Budget.pinnedTier()
    local perf = ProjectALife.Perf
    if perf ~= nil and type(perf.pinnedIndex) == "function" then return perf.pinnedIndex() end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = nil
    if type(vars) == "table" then value = tonumber(vars.Perf_Tier) end
    if value == nil then return nil end
    value = math.floor(value)
    if value <= 1 or value > 6 then return nil end
    return value - 1
end

function Budget.level()
    local tier = Budget.pinnedTier()
    if tier == nil then return Budget.defaultLevel end
    return Budget.tierLevels[tier] or Budget.defaultLevel
end

function Budget.effectiveLevel()
    local level = Budget.level()
    local governor = ProjectALife.LoadGovernor
    if level > 1 and governor ~= nil and governor.slow == true
            and type(governor.enabled) == "function" and governor.enabled() then
        level = level - 1
    end
    return level
end

function Budget.get(name)
    if not Budget.enabled() then return nil end
    local row = Budget.values[name]
    if row == nil then return nil end
    return row[Budget.effectiveLevel()]
end

function Budget.capped(name, value)
    local cap = Budget.get(name)
    if cap == nil then return value end
    if value == nil or value > cap then return cap end
    return value
end

function Budget.over(name, startedMs, currentMs)
    local limit = Budget.get(name)
    if limit == nil or startedMs == nil then return false end
    local now = tonumber(currentMs)
    if now == nil then now = Budget.nowMs() end
    return now - startedMs >= limit
end

function Budget.note(name)
    Budget.metrics[name] = (Budget.metrics[name] or 0) + 1
end

function Budget.describe()
    local m = Budget.metrics
    return "perfbudget level=" .. tostring(Budget.level()) .. " eff=" .. tostring(Budget.effectiveLevel())
        .. " on=" .. tostring(Budget.enabled()) .. " decisionCuts=" .. tostring(m.decisionCuts)
        .. " populationCuts=" .. tostring(m.populationCuts) .. " bodyCuts=" .. tostring(m.bodyCuts)
        .. " renderCuts=" .. tostring(m.renderCuts)
end

return Budget
