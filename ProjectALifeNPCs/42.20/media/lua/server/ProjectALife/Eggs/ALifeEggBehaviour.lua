require "ProjectALife/Eggs/ALifeEggRegistry"

ProjectALife = ProjectALife or {}

local Behaviour = {
    metrics = { started = 0, moves = 0, held = 0 },
    order = { "lost", "shot", "talk", "near", "far", "unseen", "after" },
}
ProjectALife.EggBehaviour = Behaviour

function Behaviour.reset()
    Behaviour.metrics = { started = 0, moves = 0, held = 0 }
end

function Behaviour.start(def, nowMs)
    Behaviour.metrics.started = Behaviour.metrics.started + 1
    return { state = def.script.start, enteredMs = nowMs, unseenSinceMs = nil, moves = 0, pendingEntry = true }
end

function Behaviour.targetOf(rule)
    if type(rule) == "table" then return rule.to end
    return rule
end

function Behaviour.noteSight(machine, seen, nowMs)
    if seen == true then
        machine.unseenSinceMs = nil
    elseif machine.unseenSinceMs == nil then
        machine.unseenSinceMs = nowMs
    end
end

function Behaviour.due(key, rule, machine, facts, nowMs)
    if key == "lost" then return facts.lost == true end
    if key == "shot" then return facts.shot == true end
    if key == "talk" then return facts.talkOpen == true end
    if key == "near" then return facts.playerDist ~= nil and facts.playerDist <= rule.tiles end
    if key == "far" then return facts.playerDist == nil or facts.playerDist >= rule.tiles end
    if key == "unseen" then
        return machine.unseenSinceMs ~= nil and nowMs - machine.unseenSinceMs >= rule.seconds * 1000
    end
    if key == "after" then return nowMs - machine.enteredMs >= rule.seconds * 1000 end
    return false
end

function Behaviour.enter(machine, state, nowMs)
    machine.state = state
    machine.enteredMs = nowMs
    machine.pendingEntry = true
    machine.moves = machine.moves + 1
    Behaviour.metrics.moves = Behaviour.metrics.moves + 1
end

function Behaviour.step(machine, def, facts, nowMs)
    Behaviour.noteSight(machine, facts.seen, nowMs)
    local spec = def.script.states[machine.state]
    if spec == nil then
        Behaviour.enter(machine, def.script.start, nowMs)
        spec = def.script.states[machine.state]
    end
    local held = facts.talkOpen == true
    for _, key in ipairs(Behaviour.order) do
        local rule = spec[key]
        if rule ~= nil and (not held or key == "talk") and Behaviour.due(key, rule, machine, facts, nowMs) then
            local target = Behaviour.targetOf(rule)
            if target ~= machine.state and def.script.states[target] ~= nil then
                Behaviour.enter(machine, target, nowMs)
                spec = def.script.states[target]
                break
            end
        end
    end
    if held then Behaviour.metrics.held = Behaviour.metrics.held + 1 end
    local entered = machine.pendingEntry == true
    machine.pendingEntry = false
    return { state = machine.state, act = spec.act, entered = entered, say = entered and spec.say or nil,
        gesture = entered and spec.gesture or nil, loot = entered and spec.loot == true or false,
        gap = spec.gap, radius = spec.radius, held = held }
end

function Behaviour.line(def, key, unit)
    local list = type(def.lines) == "table" and def.lines[key] or nil
    if type(list) ~= "table" or #list == 0 then return nil end
    unit = math.max(0, math.min(0.999999, tonumber(unit) or 0))
    return list[1 + math.floor(unit * #list)]
end

return Behaviour
