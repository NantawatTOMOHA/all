require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Driving/ALifeCars3"

ProjectALife = ProjectALife or {}

local Scout = { seq = 0, adapters = {} }
ProjectALife.Scout = Scout

local C3 = ProjectALife.Cars3

function Scout.world()
    return ProjectALife.RadioWorld
end

function Scout.entry(key)
    if type(Scout.adapters.entry) == "function" then return Scout.adapters.entry(key) end
    local world = Scout.world()
    if world == nil or key == nil then return nil end
    for _, entry in ipairs(world.players()) do
        if tostring(entry.key) == tostring(key) then return entry end
    end
    return nil
end

function Scout.canHear(entry)
    if type(Scout.adapters.canHear) == "function" then return Scout.adapters.canHear(entry) == true end
    local world, rules = Scout.world(), ProjectALife.RadioRules
    if world == nil or rules == nil then return false end
    local caps = rules.best(world.deviceFacts(entry.player), world.frequency())
    return caps.receive == true
end

function Scout.send(entry, payload)
    if type(Scout.adapters.send) == "function" then return Scout.adapters.send(entry, payload) == true end
    local world = Scout.world()
    return world ~= nil and world.card(entry, payload) == true
end

function Scout.deliver(key, text, which)
    if not C3.on("cars3_scout") or type(text) ~= "string" or text == "" then return false end
    local entry = Scout.entry(key)
    if entry == nil or not Scout.canHear(entry) then
        C3.metrics.scoutNotice = C3.metrics.scoutNotice + 1
        return false
    end
    Scout.seq = Scout.seq + 1
    local ok = Scout.send(entry, { id = "scout:" .. tostring(Scout.seq), kind = "call", title = ProjectALife.Text.forPlayer("Scout report"),
        name = ProjectALife.Text.forPlayer("Scout"), text = text, aired = true, transmit = false })
    if ok then C3.metrics.scoutRadio = C3.metrics.scoutRadio + 1 end
    return ok
end

function Scout.radioLine(inst, entry)
    local Text = ProjectALife.Text
    local director = ProjectALife.RadioDirector
    local gap = director.distanceTo(inst, entry)
    local v = { place = tostring(inst.vars.place), dir = tostring(inst.vars.dir), dist = tostring(math.max(10, math.floor(gap / 10 + 0.5) * 10)) }
    local list = { Text.forPlayer("Eyes on {place}, {dist} steps {dir} of you, go slow", v),
        Text.forPlayer("You're almost on it, {place} is {dist} steps {dir}, keep low", v),
        Text.forPlayer("Movement at {place}, they're up and about, mind yourself", v) }
    return list[1 + math.floor(C3.hash(tostring(inst.id) .. "|scout") * #list) % #list]
end

function Scout.radioAhead(inst, entry, now)
    if not C3.on("cars3_scout") or type(inst) ~= "table" or inst.scouted == true or inst.vars == nil then return false end
    inst.scouted = true
    local director = ProjectALife.RadioDirector
    local api = director.api()
    local text = Scout.radioLine(inst, entry)
    local name = ProjectALife.Text.forPlayer("Scout")
    local aired = type(api.air) == "function" and api.air(inst, { { who = "scout", name = name, text = text } }) == true
    if type(api.card) == "function" then
        api.card(entry, { id = tostring(inst.id) .. ":scout", kind = "call", title = ProjectALife.Text.forPlayer("Scout report"), name = name,
            text = text, freq = director.frequency(), aired = aired, transmit = inst.transmit })
    end
    if aired then C3.metrics.scoutRadio = C3.metrics.scoutRadio + 1 else C3.metrics.scoutNotice = C3.metrics.scoutNotice + 1 end
    return true
end

return Scout
