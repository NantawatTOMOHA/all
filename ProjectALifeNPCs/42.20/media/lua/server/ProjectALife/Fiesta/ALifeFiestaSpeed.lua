require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Fiesta/ALifeFiestaData"
require "ProjectALife/Fiesta/ALifeFiestaRules"
require "ProjectALife/Outposts/ALifeOutpostDirector"
require "ProjectALife/Outposts/ALifeOutpostBuilder"
require "ProjectALife/Outposts/ALifeBuildSpeed"
require "ProjectALife/Admin/ALifeGmData"

ProjectALife = ProjectALife or {}

local Speed = { applied = {}, wrapped = false, nextMs = 0, metrics = { refreshes = 0, changed = 0, restored = 0 } }
ProjectALife.FiestaSpeed = Speed

local function directorSettings()
    local director = ProjectALife.OutpostDirector
    return director ~= nil and director.settings or nil
end

local function builder()
    return ProjectALife.OutpostBuilder
end

local function streamGuard()
    local b = ProjectALife.OutpostBuilder
    return b ~= nil and b.streamGuard or nil
end

local function gmTiming()
    local data = ProjectALife.GmData
    return data ~= nil and data.timing or nil
end

local function gmCaps()
    local data = ProjectALife.GmData
    return data ~= nil and data.caps or nil
end

Speed.targets = {
    { path = "outposts.intervalMinutes", owner = directorSettings, key = "intervalMinutes", mode = "div", floor = 2 },
    { path = "outposts.chancePercent", owner = directorSettings, key = "chancePercent", mode = "mul", cap = 100 },
    { path = "outposts.buildBudget", owner = directorSettings, key = "buildBudget", mode = "mul", cap = 2000, whole = true },
    { path = "outposts.garrisonWave", owner = directorSettings, key = "garrisonWave", mode = "mul", cap = 24, whole = true },
    { path = "outposts.scanBudgetMs", owner = directorSettings, key = "scanBudgetMs", mode = "mul", cap = 15 },
    { path = "outposts.scanBackoffHours", owner = directorSettings, key = "scanBackoffHours", mode = "div", floor = 0.25 },
    { path = "builder.executionSliceMs", owner = builder, key = "executionSliceMs", mode = "mul", cap = 15, capKey = "sliceCapMs" },
    { path = "builder.stillMs", owner = streamGuard, key = "stillMs", mode = "div", floor = 1500 },
    { path = "builder.joinMs", owner = streamGuard, key = "joinMs", mode = "div", floor = 8000 },
    { path = "gm.placeCadenceMs", owner = gmTiming, key = "placeCadenceMs", mode = "div", floor = 150 },
    { path = "gm.propsPerRun", owner = gmCaps, key = "propsPerRun", mode = "mul", cap = 16, whole = true },
}

function Speed.reset()
    Speed.applied, Speed.nextMs = {}, 0
    Speed.metrics = { refreshes = 0, changed = 0, restored = 0 }
end

function Speed.factor()
    return ProjectALife.BuildSpeed.factor()
end

function Speed.scale(base, entry, factor)
    local value
    if entry.mode == "div" then
        value = base / factor
        if value < entry.floor then value = math.min(base, entry.floor) end
    else
        value = base * factor
        local cap = entry.cap
        if entry.capKey ~= nil and ProjectALife.BuildSpeed.active() then
            cap = ProjectALife.BuildSpeed.defaults[entry.capKey] or cap
        end
        if cap ~= nil and value > cap then value = math.max(base, cap) end
    end
    if entry.whole == true then value = math.floor(value + 0.5) end
    return value
end

function Speed.refresh()
    local factor = Speed.factor()
    local changed = 0
    Speed.metrics.refreshes = Speed.metrics.refreshes + 1
    for _, entry in ipairs(Speed.targets) do
        local owner = entry.owner()
        local current = owner ~= nil and tonumber(owner[entry.key]) or nil
        if current ~= nil then
            local record = Speed.applied[entry.path]
            if record ~= nil and current ~= record.scaled then record = nil end
            local base = record ~= nil and record.base or current
            local target = base
            if factor ~= 1 then target = Speed.scale(base, entry, factor) end
            if target ~= current then
                owner[entry.key] = target
                changed = changed + 1
                if factor == 1 then Speed.metrics.restored = Speed.metrics.restored + 1 end
            end
            Speed.applied[entry.path] = factor ~= 1 and { base = base, scaled = target } or nil
        end
    end
    Speed.metrics.changed = Speed.metrics.changed + changed
    return changed
end

function Speed.wrap()
    local director = ProjectALife.OutpostDirector
    if Speed.wrapped or director == nil or type(director.configure) ~= "function" then return false end
    local original = director.configure
    director.configure = function(adapters)
        local result = original(adapters)
        Speed.refresh()
        return result
    end
    Speed.wrapped = true
    return true
end

function Speed.tick(now)
    if now < Speed.nextMs then return 0 end
    Speed.nextMs = now + 5000
    return Speed.refresh()
end

function Speed.qaLine()
    local count = 0
    for _ in pairs(Speed.applied) do count = count + 1 end
    return "buildspeed factor=" .. tostring(Speed.factor()) .. " applied=" .. count .. " refreshes=" .. Speed.metrics.refreshes
        .. " | " .. ProjectALife.BuildSpeed.qaLine()
end

Speed.wrap()

return Speed
