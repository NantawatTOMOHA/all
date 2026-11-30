require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Missions/ALifeTaskRules"
require "ProjectALife/Activities/ALifeActivitySwitch"
require "ProjectALife/Missions/ALifeTaskDirector"

ProjectALife = ProjectALife or {}

local Life = {
    lastTickMs = 0,
    order = {},
    orderAtMs = 0,
    cursor = 1,
    metrics = { evaluated = 0, started = 0, expired = 0, holding = 0, byAct = {}, interrupted = {}, refused = {} },
}
ProjectALife.ActivityLife = Life

Life.data = {
    tickMs = 6000,
    perTick = 4,
    orderMs = 30000,
    margin = 10,
    cooldownHours = 0.5,
    windows = {
        { id = "noon", from = 12, to = 14, act = "rest", share = 0.25, hours = 1.0 },
        { id = "meal", from = 18, to = 20, act = "mess", share = 0.30, hours = 0.75 },
        { id = "dusk", from = 20, to = 23, act = "rest", share = 0.30, hours = 1.5 },
    },
}

function Life.on()
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return true end
    return experiments.enabled("ownerlist_life") == true
end

function Life.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Life.refuse(reason)
    local refused = Life.metrics.refused
    refused[reason] = (refused[reason] or 0) + 1
    return nil, reason
end

function Life.reset()
    Life.lastTickMs, Life.order, Life.orderAtMs, Life.cursor = 0, {}, 0, 1
    Life.metrics = { evaluated = 0, started = 0, expired = 0, holding = 0, byAct = {}, interrupted = {}, refused = {} }
end

function Life.priorityOf(act)
    local def = ProjectALife.ActivitySwitch.acts[act]
    return def ~= nil and tonumber(def.priority) or 0
end

function Life.canPreempt(memory, act, hours)
    local slot = type(memory) == "table" and memory.taskActivity or nil
    if type(slot) ~= "table" then return true end
    hours = tonumber(hours) or ProjectALife.ActivitySwitch.worldHours()
    if slot.untilHours ~= nil and hours >= (tonumber(slot.untilHours) or 0) then return true end
    if ProjectALife.ActivitySwitch.acts[act] == nil then return false end
    return Life.priorityOf(act) - Life.priorityOf(slot.act) >= Life.data.margin
end

function Life.windowAt(hour)
    for _, window in ipairs(Life.data.windows) do
        if ProjectALife.ActivitySwitch.inWindow(window, hour) then return window end
    end
    return nil
end

function Life.write(uid, mutate)
    local actors = ProjectALife.ActorRegistry
    if actors == nil or type(actors.read) ~= "function" or type(actors.update) ~= "function" then return nil, "no_registry" end
    local record = actors.read(uid)
    if type(record) ~= "table" then return nil, "no_actor" end
    return actors.update(uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        mutate(r.memory)
    end)
end

function Life.interrupt(actor, reason)
    local memory = type(actor) == "table" and actor.memory or nil
    local slot = type(memory) == "table" and memory.taskActivity or nil
    if type(slot) ~= "table" or slot.life ~= true then return false end
    local hours = ProjectALife.ActivitySwitch.worldHours()
    local done = Life.write(actor.uid, function(m)
        if type(m.taskActivity) == "table" and m.taskActivity.life == true then
            m.taskActivity = nil
            m.lifeNext = hours + Life.data.cooldownHours
        end
    end)
    if done == nil then return false end
    Life.metrics.interrupted[reason] = (Life.metrics.interrupted[reason] or 0) + 1
    return true
end

function Life.spotOf(shell)
    local spot
    pcall(function()
        spot = { x = math.floor(shell:getX()) + 0.5, y = math.floor(shell:getY()) + 0.5, z = math.floor(shell:getZ()) }
    end)
    return spot
end

function Life.start(record, shell, window, hours)
    local switch = ProjectALife.ActivitySwitch
    local spot = Life.spotOf(shell)
    if spot == nil then return Life.refuse("no_spot") end
    local slot, why = switch.taskFor(window.act, spot, hours + window.hours)
    if slot == nil then return Life.refuse(why or "task_refused") end
    slot.life = true
    local done = Life.write(record.uid, function(m)
        m.taskActivity = slot
        m.lifeNext = hours + window.hours + Life.data.cooldownHours
    end)
    if done == nil then return Life.refuse("write_failed") end
    Life.metrics.started = Life.metrics.started + 1
    Life.metrics.byAct[window.act] = (Life.metrics.byAct[window.act] or 0) + 1
    return true
end

function Life.consider(uid, binding, window, hours, now, player)
    local actors = ProjectALife.ActorRegistry
    local record = actors.read(uid)
    local memory = type(record) == "table" and record.memory or nil
    if type(memory) ~= "table" then return end
    local slot = memory.taskActivity
    if type(slot) == "table" and slot.life == true then
        if hours >= (tonumber(slot.untilHours) or 0) then
            Life.write(uid, function(m) if type(m.taskActivity) == "table" and m.taskActivity.life == true then m.taskActivity = nil end end)
            Life.metrics.expired = Life.metrics.expired + 1
        else
            Life.metrics.holding = Life.metrics.holding + 1
        end
        return
    end
    if window == nil then return end
    Life.metrics.evaluated = Life.metrics.evaluated + 1
    if (tonumber(memory.lifeNext) or 0) > hours then return end
    if (tonumber(memory.talkHoldUntilMs) or 0) > now then return end
    local rules = ProjectALife.TaskRules
    local day = math.floor(hours / 24)
    if rules.stableRoll("life:" .. tostring(uid) .. ":" .. day .. ":" .. window.id) >= window.share then return end
    local director = ProjectALife.TaskDirector
    local ok, why = director.eligible(record, binding.shell, player, true)
    if not ok then return Life.refuse(why) end
    if memory.taskRoll ~= nil and type(memory.taskRoll) == "table" and memory.taskRoll.has == true and memory.taskRoll.done ~= true then
        return Life.refuse("task_pending")
    end
    return Life.start(record, binding.shell, window, hours)
end

function Life.rebuild(now)
    local watchdog = ProjectALife.Watchdog
    local order = {}
    if watchdog ~= nil and type(watchdog.bindings) == "table" then
        for uid in pairs(watchdog.bindings) do order[#order + 1] = uid end
    end
    Life.order, Life.orderAtMs, Life.cursor = order, now, 1
end

function Life.tick(now)
    now = tonumber(now) or Life.nowMs()
    local data = Life.data
    if now - Life.lastTickMs < data.tickMs and now >= Life.lastTickMs then return end
    Life.lastTickMs = now
    if not Life.on() then return end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.authoritative) == "function" and not speech.authoritative() then return end
    local watchdog, actors = ProjectALife.Watchdog, ProjectALife.ActorRegistry
    if watchdog == nil or type(watchdog.bindings) ~= "table" or actors == nil then return end
    local count = #Life.order
    if count == 0 or now < Life.orderAtMs or (Life.cursor > count and now - Life.orderAtMs >= data.orderMs) then
        Life.rebuild(now)
        count = #Life.order
    end
    if count == 0 then return end
    local switch, director = ProjectALife.ActivitySwitch, ProjectALife.TaskDirector
    local hours, window = switch.worldHours(), Life.windowAt(switch.hourNow() % 24)
    local steps = math.min(data.perTick, count)
    local pointer = director.pointOf
    for _ = 1, steps do
        if Life.cursor > count then Life.cursor = 1 end
        local uid = Life.order[Life.cursor]
        Life.cursor = Life.cursor + 1
        local binding = watchdog.bindings[uid]
        if type(binding) == "table" and director.alive(binding.shell) then
            local player = director.nearestPlayer(pointer(binding.shell))
            if player ~= nil then Life.consider(uid, binding, window, hours, now, player) end
        end
    end
end

if type(Events) == "table" and Events.OnTick ~= nil then
    local lifeTick = function()
        local ok, err = pcall(Life.tick)
        if not ok then
            Life.faults = (Life.faults or 0) + 1
            if Life.faults <= 3 then print("[ALIFE] activity life tick failed: " .. string.sub(tostring(err), 1, 160)) end
        end
    end
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeActivityLife", lifeTick, ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_ticks") == true and { every = 30 } or nil)
    else Events.OnTick.Add(lifeTick) end
end

return Life
