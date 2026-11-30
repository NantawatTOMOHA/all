require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.HostileFloor then return ProjectALife.HostileFloor end

local HF = {
    adapters = {},
    data = { floor = 0.25, catchUp = 0.5, minSpawns = 3, weekHours = 168, keep = 6, offlineFloor = 0.2 },
    state = { week = nil, hostile = 0, other = 0, history = {} },
    metrics = { boosted = 0, catchUps = 0, offlineBoosted = 0, pityMixed = 0, hostileSpawns = 0, otherSpawns = 0, picks = 0, noHostileRows = 0 },
}
ProjectALife.HostileFloor = HF

function HF.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name or "hostile_share_floor") == true
end

function HF.hours()
    if type(HF.adapters.hours) == "function" then return HF.adapters.hours() end
    local hours = 0
    if type(getGameTime) == "function" then
        local time = getGameTime()
        if time ~= nil and type(time.getWorldAgeHours) == "function" then hours = tonumber(time:getWorldAgeHours()) or 0 end
    end
    return hours
end

function HF.hostile(faction)
    local rules = ProjectALife.FactionSpawnRules
    return type(faction) == "table" and rules ~= nil and type(rules.hostile) == "function" and rules.hostile(faction) == true
end

function HF.rollWeek(hours)
    local state = HF.state
    local week = math.floor((tonumber(hours) or 0) / HF.data.weekHours)
    if state.week == week then return state end
    if state.week ~= nil and state.hostile + state.other > 0 then
        local history = state.history
        history[#history + 1] = { week = state.week, hostile = state.hostile, other = state.other }
        while #history > HF.data.keep do table.remove(history, 1) end
    end
    state.week, state.hostile, state.other = week, 0, 0
    return state
end

function HF.target(hours)
    local state, data = HF.rollWeek(hours), HF.data
    local total = state.hostile + state.other
    if total >= data.minSpawns and state.hostile < data.floor * total then return data.catchUp, true end
    return data.floor, false
end

function HF.apply(rows, hours)
    if not HF.on() or type(rows) ~= "table" then return 0 end
    local hostile, other = 0, 0
    for _, row in ipairs(rows) do
        if HF.hostile(row.faction) then hostile = hostile + row.weight else other = other + row.weight end
    end
    if hostile <= 0 or other <= 0 then return 0 end
    local total = hostile + other
    local target, catchUp = HF.target(hours)
    if hostile / total >= target then return 0 end
    local up, down = target * total / hostile, (1 - target) * total / other
    for _, row in ipairs(rows) do
        row.weight = row.weight * (HF.hostile(row.faction) and up or down)
    end
    HF.metrics.boosted = HF.metrics.boosted + 1
    if catchUp then HF.metrics.catchUps = HF.metrics.catchUps + 1 end
    return 1
end

function HF.regional(rows, position, hours)
    if not HF.on() or type(rows) ~= "table" then return rows end
    local regions = ProjectALife.SpawnRegions
    local kept, hostile = {}, 0
    for _, row in ipairs(rows) do
        if position == nil or regions == nil or regions.allows(position, row.faction.spawn) then
            kept[#kept + 1] = { faction = row.faction, weight = row.weight }
            if HF.hostile(row.faction) then hostile = hostile + 1 end
        end
    end
    HF.metrics.picks = HF.metrics.picks + 1
    if hostile == 0 then HF.metrics.noHostileRows = HF.metrics.noHostileRows + 1 end
    HF.apply(kept, hours)
    return kept
end

function HF.balanceMap(ids, weights, factionOf)
    if not HF.on() or type(ids) ~= "table" then return false end
    local hostile, other = 0, 0
    for _, id in ipairs(ids) do
        if HF.hostile(factionOf(id)) then hostile = hostile + weights[id] else other = other + weights[id] end
    end
    if hostile <= 0 or other <= 0 then return false end
    local total = hostile + other
    local target = HF.data.offlineFloor
    if hostile / total >= target then return false end
    local up, down = target * total / hostile, (1 - target) * total / other
    for _, id in ipairs(ids) do
        weights[id] = weights[id] * (HF.hostile(factionOf(id)) and up or down)
    end
    HF.metrics.offlineBoosted = HF.metrics.offlineBoosted + 1
    return true
end

function HF.pityMixed()
    if not HF.on("hostile_share_pity") then return false end
    HF.metrics.pityMixed = HF.metrics.pityMixed + 1
    return true
end

function HF.noteSpawn(faction, hours)
    if type(faction) ~= "table" then return end
    local state = HF.rollWeek(hours or HF.hours())
    if HF.hostile(faction) then
        state.hostile = state.hostile + 1
        HF.metrics.hostileSpawns = HF.metrics.hostileSpawns + 1
    else
        state.other = state.other + 1
        HF.metrics.otherSpawns = HF.metrics.otherSpawns + 1
    end
end

function HF.weeksText()
    local parts = {}
    for _, row in ipairs(HF.state.history) do parts[#parts + 1] = "w" .. row.week .. ":" .. row.hostile .. "/" .. row.other end
    return table.concat(parts, ",")
end

function HF.qaLine()
    local state, m = HF.rollWeek(HF.hours()), HF.metrics
    return "HostileShare: floor=" .. math.floor(HF.data.floor * 100) .. "% on=" .. tostring(HF.on())
        .. " week=" .. tostring(state.week) .. " spawned hostile/other=" .. state.hostile .. "/" .. state.other
        .. " total hostile/other=" .. m.hostileSpawns .. "/" .. m.otherSpawns
        .. " picks=" .. m.picks .. " noHostileRows=" .. m.noHostileRows .. " boosted=" .. m.boosted .. " catchUps=" .. m.catchUps .. " offlineBoosted=" .. m.offlineBoosted
        .. " pityMixed=" .. m.pityMixed .. " weeks=[" .. HF.weeksText() .. "]"
end

function HF.statusText()
    local state = HF.rollWeek(HF.hours())
    return "natural hostile " .. state.hostile .. " / other " .. state.other .. " this week"
end

function HF.reset()
    HF.state = { week = nil, hostile = 0, other = 0, history = {} }
    HF.metrics = { boosted = 0, catchUps = 0, offlineBoosted = 0, pityMixed = 0, hostileSpawns = 0, otherSpawns = 0, picks = 0, noHostileRows = 0 }
end

return HF
