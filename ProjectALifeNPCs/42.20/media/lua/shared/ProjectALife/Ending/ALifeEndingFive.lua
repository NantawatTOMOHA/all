require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingFive ~= nil then return ProjectALife.EndingFive end

local Five = {
    metrics = { walks = 0, arrived = 0, timeouts = 0, handoffs = 0, symptoms = 0, tasks = 0, tracked = 0, syncs = 0, last = "none", symptom = "none" },
    fire = {},
}
ProjectALife.EndingFive = Five

function Five.n5() return ProjectALife.EndingData.n5 end

function Five.on(name) return ProjectALife.EndingRules.on(name) end

function Five.doorPoint(flight)
    local n5 = Five.n5()
    local heading = tonumber(flight.heading) or 0
    local cosH, sinH = math.cos(heading), math.sin(heading)
    local x = flight.x + n5.door.z * cosH + n5.door.x * sinH
    local y = flight.y + n5.door.z * sinH - n5.door.x * cosH
    return x, y
end

function Five.whenWord(hours, landAt)
    local days = math.floor((tonumber(landAt) or 0) / 24) - math.floor((tonumber(hours) or 0) / 24)
    if days <= 0 then return "today" end
    if days == 1 then return "tomorrow" end
    return "in " .. tostring(days) .. " days"
end

function Five.taskAt(info)
    local n5 = Five.n5()
    local stage = info.stage
    if stage == "broadcast" then return info.asked == true and 2 or 1 end
    if stage == "extraction" then
        local onRoof = (tonumber(info.z) or 0) >= (tonumber(info.padZ) or 0) - 0.5
        if onRoof and info.dist <= info.boardRadius + 8 then return 5 end
        if info.dist <= n5.climbTiles then return 4 end
        return 3
    end
    return 5
end

function Five.vars(info)
    local rules = ProjectALife.EndingRules
    local pad = rules.pad()
    local landAt = tonumber(info.landAt) or 0
    local closeAt = tonumber(info.leaveAt) or tonumber(info.closeAt) or landAt
    return { place = pad.label, time = rules.clock(landAt % 24), ["until"] = rules.clock(closeAt % 24),
        when = Five.whenWord(info.hours, landAt), n = math.max(0, math.floor((tonumber(info.dist) or 0) + 0.5)) }
end

function Five.task(info)
    local data, rules = ProjectALife.EndingData, ProjectALife.EndingRules
    local d = data.task5
    local pad = rules.pad()
    local finished = info.stage == "ending" or info.stage == "done"
    local at = finished and #d.stages or Five.taskAt(info)
    local vars = Five.vars(info)
    local early = info.landAt == nil and not finished
    local stages = {}
    for index, text in ipairs(d.stages) do
        if early and index == #d.stages then text = d.early.last end
        stages[index] = { text = rules.fill(text, vars), detail = "", done = finished or index < at, current = not finished and index == at }
        if not finished and index == at then stages[index].detail = rules.fill(d.details[index], vars) end
    end
    local summary = early and d.early.summary or rules.fill(d.summary, vars)
    local mission = { id = Five.n5().trackId, title = d.title, subtitle = d.subtitle, summary = summary, state = finished and "done" or "active",
        stage = at, stages = stages }
    if info.stage ~= "broadcast" then mission.target = { x = pad.x, y = pad.y } end
    if finished then mission.log = { d.done } end
    Five.metrics.tasks = Five.metrics.tasks + 1
    return mission, at
end

function Five.fireFx(base, fps)
    local n5 = Five.n5()
    if base ~= ProjectALife.EndingData.fxFive then return base end
    local tier = "full"
    local rate = tonumber(fps)
    if rate ~= nil and rate < n5.fpsLow then tier = "low" elseif rate ~= nil and rate < n5.fpsSlow then tier = "slow" end
    local cached = Five.fire[tier]
    if cached == nil then
        cached = {}
        for key, value in pairs(base) do cached[key] = value end
        if tier == "slow" then cached.perTick = n5.fire.slowPerTick elseif tier == "low" then cached.perTick = n5.fire.lowPerTick end
        Five.fire[tier] = cached
    end
    Five.metrics.fireTier = tier
    return cached
end

function Five.glowNow(fx, lit)
    local every = tonumber(fx.glowEvery) or 1
    if every <= 1 then return true end
    return (tonumber(lit) or 0) % every == 0
end

function Five.symptom(state, pose, flight, n5)
    if type(pose) ~= "table" or type(flight) ~= "table" then return nil end
    local floors = (tonumber(flight.heightM) or 0) / 2.44949
    local dz = floors - (tonumber(pose.z) or 0)
    local dxy = math.sqrt((pose.x - flight.x) ^ 2 + (pose.y - flight.y) ^ 2)
    local last = state.lastPose
    state.lastPose = { px = pose.x, py = pose.y, fx = flight.x, fy = flight.y }
    if dz > n5.symptomZFloors then return "z_gap", dz, dxy end
    if dxy > n5.symptomJumpTiles then return "xy_gap", dz, dxy end
    if last ~= nil then
        local own = math.sqrt((pose.x - last.px) ^ 2 + (pose.y - last.py) ^ 2)
        local ride = math.sqrt((flight.x - last.fx) ^ 2 + (flight.y - last.fy) ^ 2)
        if math.abs(own - ride) > n5.symptomJumpTiles then return "jitter", dz, dxy end
    end
    return nil, dz, dxy
end

function Five.stillOk(placedX, placedY, foundX, foundY, n5)
    return math.sqrt((placedX - foundX) ^ 2 + (placedY - foundY) ^ 2) <= n5.stillDriftTiles
end

function Five.qa()
    local m = Five.metrics
    return string.format(" five=walk%d/%d/%d hand%d sym%d:%s task%d trk%d sync%d fire=%s", m.walks, m.arrived, m.timeouts, m.handoffs, m.symptoms,
        tostring(m.symptom), m.tasks, m.tracked, m.syncs, tostring(m.fireTier or "none"))
end

return Five
