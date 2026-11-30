require "ProjectALife/Activities/ALifeActivityCatalog"
require "ProjectALife/Activities/ALifeActivityPlanner"

ProjectALife = ProjectALife or {}

local Catalog = ProjectALife.ActivityCatalog
local Planner = ProjectALife.ActivityPlanner

local Switch = {
    rules = {
        broken_car = { scene = "brokenCar", to = "scavenge" },
        car_crash = { scene = "carCrash", to = "scavenge" },
    },
    reach = 6,
    metrics = { due = 0, switched = 0, carsRemoved = 0 },
}
ProjectALife.ActivitySwitch = Switch

function Switch.hours()
    return tonumber(Catalog.setting("SwitchHours", 10)) or 10
end

function Switch.clearTiles()
    return tonumber(Catalog.setting("SwitchClearTiles", 60)) or 60
end

function Switch.playerNear(point, tiles)
    local kit = ProjectALife.SceneKit
    if kit == nil or type(kit.playerPositions) ~= "function" or type(point) ~= "table" then return true end
    for _, at in ipairs(kit.playerPositions()) do
        local dx, dy = at.x - (tonumber(point.x) or 0), at.y - (tonumber(point.y) or 0)
        if dx * dx + dy * dy <= tiles * tiles then return true end
    end
    return false
end

function Switch.ruleFor(members)
    local leader = members[1]
    local memory = leader ~= nil and leader.memory or nil
    return type(memory) == "table" and Switch.rules[memory.encounterKind] or nil, memory
end

function Switch.holdSince(members, hours)
    local record = members[1]
    local hold = record ~= nil and record.memory.activityHold or nil
    if type(hold) ~= "table" or tonumber(hold.since) == nil then return nil end
    return hours - hold.since
end

function Switch.due(id, members, hours)
    local rule = Switch.ruleFor(members)
    if rule == nil then return false end
    local held = Switch.holdSince(members, hours)
    if held == nil or held < Switch.hours() then return false end
    if Switch.playerNear(members[1].worldPosition, Switch.clearTiles()) then return false end
    local chance = tonumber(Catalog.setting("SwitchChance", 70)) or 70
    Switch.metrics.due = Switch.metrics.due + 1
    return Planner.stableRoll(tostring(id) .. ":abandon:" .. math.floor(hours)) * 100 < chance
end

function Switch.plan(members)
    local rule, memory = Switch.ruleFor(members)
    if rule == nil then return nil end
    local anchor = memory.stanceAnchor
    if type(anchor) ~= "table" then anchor = memory.spawnOrigin end
    if type(anchor) == "table" then anchor = { x = tonumber(anchor.x), y = tonumber(anchor.y) } end
    return { to = rule.to, after = function()
        local kit = ProjectALife.SceneKit
        if kit == nil or type(kit.sceneNear) ~= "function" or type(kit.remove) ~= "function" then return end
        if type(anchor) ~= "table" or anchor.x == nil or anchor.y == nil then return end
        local key = kit.sceneNear(rule.scene, anchor.x, anchor.y, Switch.reach)
        if key ~= nil and kit.remove(key) then Switch.metrics.carsRemoved = Switch.metrics.carsRemoved + 1 end
        Switch.metrics.switched = Switch.metrics.switched + 1
    end }
end

Switch.crew = { alertMs = 90000, crewDwellMs = 20000, jitterHours = 0.3, cap = 512 }
Switch.alerts = {}
Switch.last = {}
Switch.metrics.crew = { evaluated = 0, switched = 0, held = 0, alerts = 0, frozen = 0, task = 0, byAct = {} }

Switch.acts = {
    guard = { role = "guard", priority = 50 }, sniper = { role = "sniper", priority = 50 },
    patrol = { role = "patrol", priority = 50 },
    radio = { role = "radio", spot = true, priority = 40 }, cook = { role = "cook", spot = true, priority = 40 },
    work = { role = "work", spot = true, priority = 40 }, farm = { role = "farm", spot = true, priority = 40 },
    mess = { role = "eat", spot = true, priority = 35 }, rest = { role = "sit", spot = true, priority = 30 },
    sleep = { role = "sleep", spot = true, priority = 20 },
    task = { role = "guard", spot = true, priority = 80, slot = true },
    man_building = { role = "guard", spot = true, priority = 80, slot = true },
}

Switch.awarenessOf = { sleep = "asleep", rest = "resting", mess = "resting" }

Switch.busyActs = { sleep = true, mess = true, rest = true, cook = true, work = true, farm = true }

function Switch.register(id, def)
    if type(id) ~= "string" or type(def) ~= "table" or type(def.role) ~= "string" then return false end
    Switch.acts[id] = def
    return true
end

function Switch.hourNow()
    local hour = 12
    pcall(function()
        local time = getGameTime()
        if time.getTimeOfDay ~= nil then hour = time:getTimeOfDay() else hour = time:getHour() end
    end)
    return tonumber(hour) or 12
end

function Switch.worldHours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function Switch.hashOf(text)
    local seed = 7
    text = tostring(text or "")
    for index = 1, #text do seed = (seed * 33 + string.byte(text, index)) % 2147483647 end
    return seed
end

function Switch.lagOf(uid)
    return (Switch.hashOf(uid) % 1000) / 1000 * Switch.crew.jitterHours
end

Switch.dutyActs = { guard = true, sniper = true, patrol = true }

function Switch.rowAt(shifts, hour, lag)
    local row = Switch.windowAt(shifts, hour)
    if row ~= nil and Switch.dutyActs[row.act] ~= true and lag > 0 then
        local held = Switch.windowAt(shifts, (hour - lag) % 24)
        if held ~= nil and Switch.dutyActs[held.act] == true then return held end
    end
    return row
end

function Switch.inWindow(row, hour)
    local from, to = tonumber(row.from), tonumber(row.to)
    if from == nil or to == nil then return false end
    local length = (to - from) % 24
    if length == 0 then return true end
    return (hour - from) % 24 < length
end

function Switch.windowAt(shifts, hour)
    if type(shifts) ~= "table" then return nil end
    for _, row in ipairs(shifts) do
        if Switch.inWindow(row, hour) then return row end
    end
    return nil
end

function Switch.prune(now)
    if ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_prune") == true then
        for uid, untilMs in pairs(Switch.alerts) do
            if untilMs < now then Switch.alerts[uid] = nil end
        end
    end
    local count = 0
    for _ in pairs(Switch.last) do count = count + 1 end
    if count <= Switch.crew.cap then return end
    for uid, entry in pairs(Switch.last) do
        if now - (entry.at or 0) > 600000 then Switch.last[uid] = nil end
    end
    for uid, untilMs in pairs(Switch.alerts) do
        if untilMs < now then Switch.alerts[uid] = nil end
    end
end

function Switch.taskOf(memory, hours)
    local task = memory.taskActivity
    if type(task) ~= "table" then return nil end
    if task.untilHours ~= nil and hours >= tonumber(task.untilHours) then return nil end
    local def = Switch.acts[task.act]
    if def == nil or def.stub == true then return nil end
    return def, task
end

function Switch.crewAct(actor, memory, ctx)
    local shifts = type(memory) == "table" and memory.stanceShifts or nil
    local metrics = Switch.metrics.crew
    local uid = tostring(actor ~= nil and actor.uid or "")
    local now = tonumber(ctx ~= nil and ctx.now) or 0
    if type(shifts) ~= "table" or uid == "" then return nil end
    metrics.evaluated = metrics.evaluated + 1
    if ctx ~= nil and ctx.threat ~= nil then
        Switch.alerts[uid] = now + Switch.crew.alertMs
        metrics.alerts = metrics.alerts + 1
        return nil
    end
    if (Switch.alerts[uid] or 0) > now then return nil end
    local held = tonumber(memory.talkHoldUntilMs)
    local previous = Switch.last[uid]
    if held ~= nil and held > now and previous ~= nil then
        metrics.frozen = metrics.frozen + 1
        return previous.role, previous.spot, previous.act
    end
    local hours = Switch.worldHours()
    local def, task = Switch.taskOf(memory, hours)
    local act, role, spot, hour
    if def ~= nil then
        act, role = task.act, def.role
        spot = def.spot == true and type(task.spot) == "table" and task.spot or nil
        metrics.task = metrics.task + 1
    else
        hour = Switch.hourNow() % 24
        local row = Switch.rowAt(shifts, hour, Switch.lagOf(uid))
        if row == nil then return nil end
        def = Switch.acts[row.act]
        if def == nil then return nil end
        act, role = row.act, def.role
        spot = def.spot == true and type(row.at) == "table" and row.at or nil
    end
    if previous ~= nil and previous.act ~= act and now - previous.at < Switch.crew.crewDwellMs then
        metrics.held = metrics.held + 1
        return previous.role, previous.spot, previous.act
    end
    if previous == nil or previous.act ~= act then
        metrics.switched = metrics.switched + 1
        metrics.byAct[act] = (metrics.byAct[act] or 0) + 1
        Switch.last[uid] = { act = act, role = role, spot = spot, at = now }
        Switch.prune(now)
    end
    return role, spot, act
end

function Switch.awarenessKind(act)
    return Switch.awarenessOf[act] or "watch"
end

function Switch.taskFor(act, spot, untilHours)
    local def = Switch.acts[act]
    if def == nil then return nil, "unknown_act" end
    if def.stub == true then return nil, "not_built" end
    if def.spot == true and def.slot == true and type(spot) ~= "table" then return nil, "no_spot" end
    return { act = act, spot = type(spot) == "table" and { x = spot.x, y = spot.y, z = spot.z or 0 } or nil,
        untilHours = untilHours }
end

function Switch.postKey(post)
    return tostring(math.floor(post.x)) .. "," .. tostring(math.floor(post.y)) .. "," .. tostring(math.floor(post.z or 0))
end

function Switch.manBuilding(actor, building, opts)
    opts = type(opts) == "table" and opts or {}
    local stances = ProjectALife.ModuleStances
    if stances == nil or type(stances.postsOf) ~= "function" then return nil, "no_stances" end
    if building == nil then return nil, "no_building" end
    local posts = stances.postsOf(building, opts.upper == true)
    if #posts == 0 then return nil, "no_window" end
    local from, taken = opts.from, type(opts.taken) == "table" and opts.taken or {}
    local ranked = {}
    for _, post in ipairs(posts) do
        if taken[Switch.postKey(post)] ~= true then
            local dx, dy = from ~= nil and post.x - from.x or 0, from ~= nil and post.y - from.y or 0
            ranked[#ranked + 1] = { post = post, d = dx * dx + dy * dy }
        end
    end
    if #ranked == 0 then return nil, "posts_taken" end
    table.sort(ranked, function(a, b) return a.d < b.d end)
    local refusal = "post_refused"
    for _, row in ipairs(ranked) do
        local ok, why = true, nil
        if type(opts.accept) == "function" then ok, why = opts.accept(row.post) end
        if ok == true then return { x = row.post.x, y = row.post.y, z = row.post.z or 0 }, #posts end
        refusal = why or refusal
    end
    return nil, refusal
end

function Switch.reset()
    Switch.alerts = {}
    Switch.last = {}
    Switch.metrics.crew = { evaluated = 0, switched = 0, held = 0, alerts = 0, frozen = 0, task = 0, byAct = {} }
end

return Switch
