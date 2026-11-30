require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Trees = {
    option = "dialogue_hostage_hook",
    kinds = { captive = true, interrogation = true },
    groups = { civ = true, work = true, rescue = true, law = true, mil = true, out = true, raid = true },
    outcomes = { strength_ok = true, strength_fail = true, talk_ok = true, talk_fail = true, reveal = true, silent = true },
    maxDay = 5,
    byId = {},
    order = {},
    metrics = { registered = 0, refused = 0 },
}
ProjectALife.DialogueTrees = Trees

function Trees.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(Trees.option) == true
end

function Trees.reset()
    Trees.byId, Trees.order = {}, {}
    Trees.metrics = { registered = 0, refused = 0 }
end

function Trees.cleanLines(lines)
    if type(lines) ~= "table" or #lines == 0 then return false end
    for _, text in ipairs(lines) do
        if type(text) ~= "string" or text == "" or #text > 160 then return false end
        if string.find(text, "[^%.%s]%.%s*$") ~= nil then return false end
    end
    return true
end

function Trees.validateNode(node)
    if type(node) ~= "table" or type(node.id) ~= "string" or node.id == "" then return false, "node_id" end
    if type(node.ask) ~= "string" or node.ask == "" or #node.ask > 62 then return false, "node_ask" end
    if not Trees.cleanLines(node.lines) then return false, "node_lines" end
    return true
end

function Trees.validate(def)
    if type(def) ~= "table" or type(def.id) ~= "string" or def.id == "" then return false, "id" end
    if Trees.kinds[def.kind] ~= true then return false, "kind" end
    if type(def.groups) ~= "table" or #def.groups == 0 then return false, "groups" end
    for _, group in ipairs(def.groups) do
        if Trees.groups[group] ~= true then return false, "group" end
    end
    if def.kind == "captive" then
        if type(def.days) ~= "table" then return false, "days" end
        for day, nodes in pairs(def.days) do
            if type(day) ~= "number" or day < 1 or day > Trees.maxDay or type(nodes) ~= "table" then return false, "day" end
            for _, node in ipairs(nodes) do
                local ok, why = Trees.validateNode(node)
                if not ok then return false, why end
            end
        end
    else
        if type(def.outcomes) ~= "table" then return false, "outcomes" end
        for name, lines in pairs(def.outcomes) do
            if Trees.outcomes[name] ~= true then return false, "outcome" end
            if not Trees.cleanLines(lines) then return false, "outcome_lines" end
        end
    end
    return true
end

function Trees.register(def)
    if not Trees.on() then return false, "off" end
    local ok, why = Trees.validate(def)
    if not ok then
        Trees.metrics.refused = Trees.metrics.refused + 1
        return false, why
    end
    if Trees.byId[def.id] == nil then Trees.order[#Trees.order + 1] = def.id end
    Trees.byId[def.id] = def
    Trees.metrics.registered = Trees.metrics.registered + 1
    return true
end

function Trees.find(kind, group)
    if not Trees.on() then return nil end
    for index = #Trees.order, 1, -1 do
        local def = Trees.byId[Trees.order[index]]
        if def.kind == kind then
            for _, name in ipairs(def.groups) do
                if name == group then return def end
            end
        end
    end
    return nil
end

function Trees.unlocked(group, dayHeld)
    local def = Trees.find("captive", group)
    if def == nil then return {} end
    local out = {}
    local limit = math.min(Trees.maxDay, math.max(1, math.floor(tonumber(dayHeld) or 1)))
    for day = 1, limit do
        for _, node in ipairs(def.days[day] or {}) do out[#out + 1] = node end
    end
    return out
end

function Trees.outcomeLines(group, outcome)
    local def = Trees.find("interrogation", group)
    if def == nil or Trees.outcomes[outcome] ~= true then return nil end
    return def.outcomes[outcome]
end

return Trees
