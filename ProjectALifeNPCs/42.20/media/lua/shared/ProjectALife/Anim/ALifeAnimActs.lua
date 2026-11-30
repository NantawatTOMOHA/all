require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"

ProjectALife = ProjectALife or {}

local Animations = ProjectALife.Animations
local Experiments = ProjectALife.Experiments

local Acts = {
    state = setmetatable({}, { __mode = "k" }),
    defs = {},
    owned = {},
    scratch = {},
    nextSweepMs = 0,
    settings = { sweepEveryMs = 1000, graceMs = 1500, minStepMs = 600, variable = "ALifeAnimAct" },
    metrics = { started = 0, finished = 0, refused = 0, orphans = 0, byActivity = {}, refusals = {}, stops = {} },
}
ProjectALife.AnimActs = Acts

Acts.presetRows = {
    { id = "refuel_pour", bumpType = "ALifeRefuelPour", hidden = true, looped = true, idle = true,
        handsFree = true, timeoutMs = 60000, prop = "Base.PetrolCan", hand = "primary" },
    { id = "refuel_fill", bumpType = "ALifeRefuelFill", hidden = true, looped = true, idle = true,
        handsFree = true, timeoutMs = 60000, prop = "Base.PetrolCan", hand = "primary" },
    { id = "ready_down_mid_handgun", bumpType = "ALifeAimMidHandgun", hidden = true, combat = true, held = true },
    { id = "ready_down_deep_handgun", bumpType = "ALifeAimDownHandgun", hidden = true, combat = true, held = true },
    { id = "ready_down_mid_rifle", bumpType = "ALifeAimMidRifle", hidden = true, combat = true, held = true },
    { id = "ready_down_deep_rifle", bumpType = "ALifeAimDownRifle", hidden = true, combat = true, held = true },
    { id = "shot_down_handgun", bumpType = "ALifeSidearmDischargeDown", hidden = true, combat = true, timeoutMs = 700 },
    { id = "shot_down_rifle", bumpType = "ALifeLongarmDischargeDown", hidden = true, combat = true, timeoutMs = 800 },
}

for index = 1, #Acts.presetRows do
    local row = Acts.presetRows[index]
    if Animations.presetOf(row.id) == nil then Animations.registerPreset(row) end
end

function Acts.define(id, row, presets, maxMs)
    local set = {}
    for index = 1, #presets do
        set[presets[index]] = true
        Acts.owned[presets[index]] = id
    end
    Acts.defs[id] = { id = id, row = row, presets = presets, presetSet = set, maxMs = maxMs }
    Acts.metrics.byActivity[id] = Acts.metrics.byActivity[id] or { started = 0, finished = 0, refused = 0 }
end

Acts.define("refuel", "anim_refuel", { "refuel_pour", "refuel_fill" }, 180000)

function Acts.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Acts.setVar(shell, name, value)
    if shell == nil then return false end
    local text = tostring(value)
    local ok = false
    if type(shell.SetVariable) == "function" then ok = pcall(shell.SetVariable, shell, name, text) end
    if not ok and type(shell.setVariable) == "function" then ok = pcall(shell.setVariable, shell, name, text) end
    return ok
end

function Acts.dead(shell)
    if type(shell.isDead) ~= "function" then return false end
    local ok, dead = pcall(shell.isDead, shell)
    return ok and dead == true
end

function Acts.identity(shell)
    if type(shell.getModData) ~= "function" then return nil, nil end
    local ok, data = pcall(shell.getModData, shell)
    if not ok or type(data) ~= "table" then return nil, nil end
    return data.ProjectALifeUID, data.ProjectALifeGeneration
end

function Acts.drives(shell)
    local fence = ProjectALife.AIFence
    if fence == nil or type(fence.drivesBody) ~= "function" then return true end
    return fence.drivesBody(shell) == true
end

function Acts.refuse(activity, reason)
    local metrics = Acts.metrics
    metrics.refused = metrics.refused + 1
    metrics.refusals[reason] = (metrics.refusals[reason] or 0) + 1
    local row = metrics.byActivity[activity]
    if row ~= nil then row.refused = row.refused + 1 end
    return false, reason
end

function Acts.active(shell)
    local rec = Acts.state[shell]
    return rec ~= nil and rec.activity or nil
end

function Acts.start(shell, activity, opts)
    local def = Acts.defs[activity]
    if def == nil then return Acts.refuse(activity, "unknown_activity") end
    if shell == nil then return Acts.refuse(activity, "no_body") end
    if not Experiments.enabled(def.row) then return Acts.refuse(activity, "row_off") end
    opts = opts or {}
    local steps = opts.steps
    if type(steps) ~= "table" or #steps == 0 then return Acts.refuse(activity, "no_steps") end
    if Acts.dead(shell) then return Acts.refuse(activity, "dead") end
    if Animations.released(shell) then return Acts.refuse(activity, "released") end
    if not Acts.drives(shell) then return Acts.refuse(activity, "not_driver") end
    local existing = Acts.state[shell]
    if existing ~= nil then
        if existing.activity == activity and existing.owner == opts.owner then return true end
        return Acts.refuse(activity, "busy")
    end
    local total = 0
    for index = 1, #steps do
        local step = steps[index]
        if type(step) ~= "table" or def.presetSet[step.preset] ~= true then return Acts.refuse(activity, "step_not_in_activity") end
        if not Animations.supports(step.preset) then return Acts.refuse(activity, "preset_missing") end
        step.ms = math.max(Acts.settings.minStepMs, math.min(def.maxMs, tonumber(step.ms) or Acts.settings.minStepMs))
        total = total + step.ms
    end
    local now = Acts.now()
    local first = steps[1]
    local applied, reason = Animations.apply(shell, first.preset, false, first.ms + Acts.settings.graceMs)
    if applied ~= true then return Acts.refuse(activity, reason or "apply_refused") end
    local uid, generation = Acts.identity(shell)
    Acts.state[shell] = {
        activity = activity, owner = opts.owner, steps = steps, index = 1, startedMs = now,
        stepEndsMs = now + first.ms, deadlineMs = now + total + Acts.settings.graceMs * 2,
        uid = uid, generation = generation, alive = opts.alive, onStop = opts.onStop,
    }
    Acts.setVar(shell, Acts.settings.variable, activity)
    local fence = ProjectALife.AIFence
    if opts.faceX ~= nil and opts.faceY ~= nil and fence ~= nil and type(fence.faceAimPoint) == "function" then
        fence.faceAimPoint(shell, opts.faceX, opts.faceY, now)
    end
    local metrics = Acts.metrics
    metrics.started = metrics.started + 1
    metrics.byActivity[activity].started = metrics.byActivity[activity].started + 1
    return true
end

function Acts.stop(shell, reason)
    local rec = shell ~= nil and Acts.state[shell] or nil
    if rec == nil then return false end
    Acts.state[shell] = nil
    reason = reason or "stopped"
    local def = Acts.defs[rec.activity]
    local ours = def ~= nil and def.presetSet[Animations.current[shell]] == true
    if ours and reason ~= "dead" and reason ~= "rebuilt" then Animations.clear(shell) end
    Acts.setVar(shell, Acts.settings.variable, "")
    if type(rec.onStop) == "function" then pcall(rec.onStop, shell, reason, rec) end
    local metrics = Acts.metrics
    metrics.finished = metrics.finished + 1
    metrics.stops[reason] = (metrics.stops[reason] or 0) + 1
    local row = metrics.byActivity[rec.activity]
    if row ~= nil then row.finished = row.finished + 1 end
    return true
end

function Acts.forget(shell)
    if shell == nil or Acts.state[shell] == nil then return false end
    Acts.state[shell] = nil
    Acts.setVar(shell, Acts.settings.variable, "")
    return true
end

function Acts.step(shell, rec, now)
    local def = Acts.defs[rec.activity]
    if def == nil then return Acts.stop(shell, "unknown_activity") end
    if now >= rec.deadlineMs then return Acts.stop(shell, "timeout") end
    if Experiments.enabled("anim_sweep") then
        if not Experiments.enabled(def.row) then return Acts.stop(shell, "row_off") end
        if Acts.dead(shell) then return Acts.stop(shell, "dead") end
        local uid, generation = Acts.identity(shell)
        if uid ~= rec.uid or generation ~= rec.generation then return Acts.stop(shell, "rebuilt") end
        if type(rec.alive) == "function" then
            local ok, alive = pcall(rec.alive, shell, rec)
            if not ok or alive ~= true then return Acts.stop(shell, "owner_inactive") end
        end
        if def.presetSet[Animations.current[shell]] ~= true then return Acts.stop(shell, "interrupted") end
    end
    if now < rec.stepEndsMs then return false end
    local nextIndex = rec.index + 1
    local step = rec.steps[nextIndex]
    if step == nil then return Acts.stop(shell, "done") end
    local applied = Animations.apply(shell, step.preset, false, step.ms + Acts.settings.graceMs)
    if applied ~= true then return Acts.stop(shell, "step_refused") end
    rec.index, rec.stepEndsMs = nextIndex, now + step.ms
    return true
end

function Acts.orphanSweep()
    if not Experiments.enabled("anim_sweep") then return 0 end
    local list = Acts.scratch
    for index = #list, 1, -1 do list[index] = nil end
    for shell, id in pairs(Animations.current) do
        if Acts.owned[id] ~= nil and Acts.state[shell] == nil then list[#list + 1] = shell end
    end
    for index = 1, #list do
        local shell = list[index]
        list[index] = nil
        Animations.clear(shell)
        Acts.setVar(shell, Acts.settings.variable, "")
        Acts.metrics.orphans = Acts.metrics.orphans + 1
    end
    return 0
end

function Acts.tick(now)
    now = tonumber(now) or Acts.now()
    for shell, rec in pairs(Acts.state) do Acts.step(shell, rec, now) end
    if now >= Acts.nextSweepMs then
        Acts.nextSweepMs = now + Acts.settings.sweepEveryMs
        Acts.orphanSweep()
    end
end

function Acts.qaLine()
    local m = Acts.metrics
    local down = ProjectALife.AnimAimDown and ProjectALife.AnimAimDown.metrics or {}
    local switch = ProjectALife.AnimSwitch and ProjectALife.AnimSwitch.metrics or {}
    local refuel = ProjectALife.AnimRefuel and ProjectALife.AnimRefuel.metrics or {}
    local chop = ProjectALife.AnimChop and ProjectALife.AnimChop.metrics or {}
    return " anim=" .. m.started .. "/" .. m.finished .. "/" .. m.refused .. "/orph:" .. m.orphans
        .. " aimdown=" .. tostring(down.served or 0) .. "/" .. tostring(down.shots or 0)
        .. " stow=" .. tostring(switch.stowed or 0) .. "/" .. tostring(switch.refused or 0)
        .. " refuel=" .. tostring(refuel.begun or 0) .. "/nobody:" .. tostring(refuel.noBody or 0)
        .. " chop=" .. tostring(chop.worked or 0) .. "/felled:" .. tostring(chop.felled or 0)
end

function Acts.reset()
    Acts.state = setmetatable({}, { __mode = "k" })
    Acts.nextSweepMs = 0
    Acts.metrics = { started = 0, finished = 0, refused = 0, orphans = 0, byActivity = {}, refusals = {}, stops = {} }
    for id in pairs(Acts.defs) do Acts.metrics.byActivity[id] = { started = 0, finished = 0, refused = 0 } end
end

return Acts
