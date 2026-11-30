ProjectALife = ProjectALife or {}

if ProjectALife.RadioEvents ~= nil then return ProjectALife.RadioEvents end

local Events = {
    defs = {},
    order = {},
    maxOptions = 4,
    tones = { normal = true, important = true, risky = true },
    kinds = { house = true, gas = true, farm = true, road = true, warehouse = true, medical = true },
    vars = { place = true, dir = true, dist = true, hours = true, caller = true, name = true },
    metrics = { added = 0, refused = 0, lastRefusal = "-" },
}
ProjectALife.RadioEvents = Events

function Events.reset()
    Events.defs, Events.order = {}, {}
    Events.metrics = { added = 0, refused = 0, lastRefusal = "-" }
end

function Events.get(id) return Events.defs[id] end

function Events.ids()
    local list = {}
    for index = 1, #Events.order do list[index] = Events.order[index] end
    return list
end

function Events.visible(node, lie, used)
    local list = {}
    for _, option in ipairs(node.options or {}) do
        local when = option.when
        if (when == nil or (when == "lie") == (lie == true)) and not (used ~= nil and used[option.id]) then
            list[#list + 1] = option
        end
    end
    return list
end

function Events.castOf(def, key)
    for _, member in ipairs(def.cast or {}) do
        if member.key == key then return member end
    end
    return nil
end

function Events.eachText(def, fn)
    fn(def.title, "title")
    if def.task ~= nil then
        fn(def.task.summary, "task.summary")
        for index, stage in ipairs(def.task.stages or {}) do fn(stage, "task.stage" .. index) end
    end
    local function lines(list, path)
        for index, line in ipairs(list or {}) do fn(line.text, path .. "[" .. index .. "]") end
    end
    for _, member in ipairs(def.cast or {}) do fn(member.name, "cast." .. tostring(member.key) .. ".name") end
    for nodeId, node in pairs(def.nodes or {}) do
        local base = "nodes." .. nodeId
        lines(node.lines, base .. ".lines")
        lines(node.truth, base .. ".truth")
        lines(node.lie, base .. ".lie")
        lines(node.blind, base .. ".blind")
        if node.ask ~= nil then fn(node.ask.text, base .. ".ask") end
        for _, option in ipairs(node.options or {}) do
            fn(option.text, base .. "." .. tostring(option.id))
            if option.lack ~= nil then fn(option.lack.text, base .. "." .. tostring(option.id) .. ".lack") end
            if option.say ~= nil then fn(option.say.text, base .. "." .. tostring(option.id) .. ".say") end
            if option.say2 ~= nil then fn(option.say2.text, base .. "." .. tostring(option.id) .. ".say2") end
        end
    end
    for outcomeId, outcome in pairs(def.outcomes or {}) do
        fn(outcome.text, "outcomes." .. outcomeId .. ".text")
        if outcome.say ~= nil then fn(outcome.say.text, "outcomes." .. outcomeId .. ".say") end
    end
    for index, line in ipairs(def.memory or {}) do fn(line.text, "memory[" .. index .. "]") end
    for at, row in ipairs(def.callbacks or {}) do
        for index, line in ipairs(row.lines or {}) do fn(line.text, "callbacks" .. at .. "[" .. index .. "]") end
    end
    for index, line in ipairs(def.reminder or {}) do fn(line.text, "reminder[" .. index .. "]") end
    for index, row in ipairs(def.rumor or {}) do fn(row.text, "rumor[" .. index .. "]") end
end

function Events.validate(def)
    local problems = {}
    local function bad(text) problems[#problems + 1] = text end
    if type(def) ~= "table" then return { "not_a_table" } end
    if type(def.id) ~= "string" or not string.match(def.id, "^[a-z][a-z0-9_]*$") then bad("id") end
    if type(def.title) ~= "string" or def.title == "" then bad("title") end
    if type(def.weight) ~= "number" or def.weight <= 0 then bad("weight") end
    if type(def.place) ~= "table" or type(def.place.kinds) ~= "table" or #def.place.kinds == 0
            or type(def.place.min) ~= "number" or type(def.place.max) ~= "number" or def.place.min >= def.place.max then
        bad("place")
    else
        for _, kind in ipairs(def.place.kinds) do
            if Events.kinds[kind] ~= true then bad("place_kind:" .. tostring(kind)) end
        end
    end
    if type(def.windowHours) ~= "number" or def.windowHours < 2 then bad("windowHours") end
    if def.liar ~= nil and (type(def.liar) ~= "number" or def.liar < 0 or def.liar > 1) then bad("liar") end
    if def.kit ~= nil and def.kit ~= "carCrash" and def.kit ~= "camp" and def.kit ~= "brokenCar" then bad("kit") end
    if type(def.cast) ~= "table" or #def.cast == 0 then bad("cast") else
        local seen = {}
        for _, member in ipairs(def.cast) do
            if type(member.key) ~= "string" or seen[member.key] then bad("cast_key") end
            seen[tostring(member.key)] = true
            if type(member.name) ~= "string" or member.name == "" then bad("cast_name:" .. tostring(member.key)) end
            if member.sex ~= "m" and member.sex ~= "f" then bad("cast_sex:" .. tostring(member.key)) end
            if type(member.role) ~= "string" or type(member.quirk) ~= "string" then bad("cast_role:" .. tostring(member.key)) end
            if type(member.profile) ~= "string" or type(member.faction) ~= "string" then bad("cast_carrier:" .. tostring(member.key)) end
        end
    end
    if type(def.nodes) ~= "table" or type(def.nodes.call) ~= "table" then bad("call_node") end
    if type(def.nodes) == "table" and type(def.nodes.scene) ~= "table" then bad("scene_node") end
    if type(def.outcomes) ~= "table" then bad("outcomes") end
    local function speaker(who, where)
        if who == nil or Events.castOf(def, who) == nil then bad("speaker:" .. where) end
    end
    local function target(next, where)
        if next == "wait" then return end
        local outcome = type(next) == "string" and string.match(next, "^end:(.+)$") or nil
        if outcome ~= nil then
            if type(def.outcomes) ~= "table" or def.outcomes[outcome] == nil then bad("outcome:" .. where .. ":" .. outcome) end
        elseif type(next) ~= "string" or type(def.nodes) ~= "table" or def.nodes[next] == nil then
            bad("next:" .. where .. ":" .. tostring(next))
        end
    end
    for nodeId, node in pairs(def.nodes or {}) do
        for _, key in ipairs({ "lines", "truth", "lie", "blind" }) do
            for index, line in ipairs(node[key] or {}) do speaker(line.who, nodeId .. "." .. key .. index) end
        end
        if node.ask ~= nil then speaker(node.ask.who, nodeId .. ".ask") end
        local options = node.options or {}
        for _, variant in ipairs({ "truth", "lie" }) do
            if #Events.visible(node, variant == "lie") > Events.maxOptions then bad("too_many_options:" .. nodeId .. ":" .. variant) end
        end
        local ids = {}
        for _, option in ipairs(options) do
            if type(option.id) ~= "string" or ids[option.id] then bad("option_id:" .. nodeId) end
            ids[tostring(option.id)] = true
            if not Events.tones[option.tone or "normal"] then bad("tone:" .. nodeId .. "." .. tostring(option.id)) end
            local where = nodeId .. "." .. tostring(option.id)
            if option.branch ~= nil then
                if type(option.branch.flag) ~= "string" then bad("branch:" .. where) end
                target(option.branch.yes, where .. ".yes")
                target(option.branch.no, where .. ".no")
            elseif option.again ~= true then
                target(option.next, where)
            end
            if option.cost ~= nil then
                for _, pair in ipairs(option.cost) do
                    if type(pair[1]) ~= "string" or not string.match(pair[1], "^Base%.[%w_]+$") then bad("cost:" .. where) end
                end
                if option.lack == nil then bad("lack_missing:" .. where) else speaker(option.lack.who, where .. ".lack") end
            end
            if option.say ~= nil then speaker(option.say.who, nodeId .. "." .. tostring(option.id)) end
            if option.say2 ~= nil then speaker(option.say2.who, nodeId .. "." .. tostring(option.id) .. ".2") end
        end
        for _, key in ipairs({ "onTimeout", "onSilent" }) do
            if node[key] ~= nil then target(node[key], key .. ":" .. nodeId) end
        end
        if #options > 0 and node.onTimeout == nil then bad("onTimeout_missing:" .. nodeId) end
    end
    for outcomeId, outcome in pairs(def.outcomes or {}) do
        if type(outcome.text) ~= "string" then bad("outcome_text:" .. outcomeId) end
        if outcome.say ~= nil then speaker(outcome.say.who, "outcome." .. outcomeId) end
        for _, pair in ipairs(outcome.give or {}) do
            if type(pair[1]) ~= "string" or not string.match(pair[1], "^Base%.[%w_]+$") then bad("give:" .. outcomeId) end
        end
    end
    for _, key in ipairs({ "memory", "reminder" }) do
        for index, line in ipairs(def[key] or {}) do speaker(line.who, key .. index) end
    end
    for at, row in ipairs(def.rumor or {}) do
        if type(row.outcome) ~= "string" or type(def.outcomes) ~= "table" or def.outcomes[row.outcome] == nil then bad("rumor:" .. at) end
    end
    if def.experiment ~= nil and not string.match(tostring(def.experiment), "^[a-z][a-z0-9_]*$") then bad("experiment") end
    for at, row in ipairs(def.callbacks or {}) do
        if type(row.from) ~= "string" or type(row.outcome) ~= "string" then bad("callback:" .. at) end
        for index, line in ipairs(row.lines or {}) do speaker(line.who, "callbacks" .. at .. "." .. index) end
    end
    Events.eachText(def, function(text, path)
        if type(text) ~= "string" or text == "" then bad("text_empty:" .. path)
        else
            if string.sub(text, -1) == "." then bad("full_stop:" .. path) end
            if string.find(text, "\226\128\148", 1, true) or string.find(text, "\226\128\147", 1, true) then bad("dash:" .. path) end
            for name in string.gmatch(text, "{([a-z]+)}") do
                if not Events.vars[name] then bad("var:" .. path .. ":" .. name) end
            end
        end
    end)
    return problems
end

function Events.add(def)
    local problems = Events.validate(def)
    if #problems > 0 then
        Events.metrics.refused = Events.metrics.refused + 1
        Events.metrics.lastRefusal = tostring(def ~= nil and def.id or "?") .. ":" .. problems[1]
        return false, problems
    end
    if Events.defs[def.id] == nil then Events.order[#Events.order + 1] = def.id end
    Events.defs[def.id] = def
    Events.metrics.added = Events.metrics.added + 1
    return true
end

return Events
