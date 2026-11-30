require "ProjectALife/Radio/ALifeRadioDirector"

ProjectALife = ProjectALife or {}

local Journal = { shown = { waiting = true, spawning = true, arrival = true, scene = true, ending = true } }
ProjectALife.RadioMissions = Journal

function Journal.instOf(player)
    local director = ProjectALife.RadioDirector
    if director == nil or not director.enabled("radio_director") then return nil end
    local inst = director.liveFor(player)
    if inst ~= nil and Journal.shown[inst.phase] == true and inst.def.task ~= nil then return inst end
    return nil
end

function Journal.has(player) return Journal.instOf(player) ~= nil end

function Journal.stageOf(inst)
    if inst.phase == "scene" then return 2 end
    if inst.phase == "ending" then return #inst.def.task.stages + 1 end
    return 1
end

function Journal.decorate(player, out)
    local ending = ProjectALife.EndingDirector
    if ending ~= nil then ending.decorate(player, out) end
    local inst = Journal.instOf(player)
    if inst == nil or type(out) ~= "table" or type(out.missions) ~= "table" then return false end
    local rules = ProjectALife.RadioRules
    local task = inst.def.task
    local at = Journal.stageOf(inst)
    local stages = {}
    for index, text in ipairs(task.stages) do
        stages[index] = { text = rules.text(text, inst.vars), detail = "", done = index < at, current = index == at and inst.phase ~= "ending" }
    end
    local outcome = inst.outcome ~= nil and inst.def.outcomes[inst.outcome] or nil
    out.missions["radio_" .. inst.def.id] = {
        id = "radio_" .. inst.def.id, title = rules.text(inst.def.title), summary = rules.text(task.summary, inst.vars),
        state = inst.phase == "ending" and "done" or "active", stage = at, stages = stages,
        target = { x = inst.place.x, y = inst.place.y }, outcome = inst.outcome,
        log = outcome ~= nil and { rules.text(outcome.text, inst.vars) } or nil,
    }
    return true
end

function Journal.digest(player)
    local ending = ProjectALife.EndingDirector
    local extra = ending ~= nil and ending.digest(player) or ""
    local inst = Journal.instOf(player)
    if inst == nil then return extra end
    return extra .. "|r" .. inst.id .. ":" .. tostring(inst.phase) .. ":" .. tostring(inst.outcome)
end

return Journal
