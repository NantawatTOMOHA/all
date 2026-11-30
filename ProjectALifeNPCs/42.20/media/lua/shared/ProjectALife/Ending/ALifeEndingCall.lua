require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"
require "ProjectALife/Ending/ALifeEndingCallData"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingCall ~= nil then return ProjectALife.EndingCall end

local Call = { listeners = {} }
ProjectALife.EndingCall = Call

Call.known = { name = true, time = true, days = true, place = true, minutes = true }

function Call.data() return ProjectALife.EndingCallData end

function Call.row(name)
    local rules = ProjectALife.EndingRules
    if rules == nil or rules.on(name) ~= true then return false end
    return true
end

function Call.treeOn() return Call.row("ending_radio") and Call.row("endingdlg_tree") end

function Call.vars(name)
    local vars = ProjectALife.EndingRules.vars(ProjectALife.EndingData.numbers.landHour)
    local own = Call.data().numbers.place
    if type(own) == "string" and own ~= "" then vars.place = own end
    vars.name = name or "survivor"
    return vars
end

function Call.fill(text, vars)
    local out = ProjectALife.EndingRules.fill(tostring(text or ""), vars)
    local name = tostring(vars ~= nil and vars.name or "survivor")
    if ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_namefill") == true then name = string.gsub(name, "%%", "%%%%") end
    out = string.gsub(out, "PLAYERNAME", name)
    return out
end

function Call.fresh()
    return { node = nil, visits = {}, asked = {}, flags = {}, path = {}, reminded = {}, tries = 0 }
end

function Call.repair(call)
    if type(call) ~= "table" then return Call.fresh() end
    for _, key in ipairs({ "visits", "asked", "flags", "path", "reminded" }) do
        if type(call[key]) ~= "table" then call[key] = {} end
    end
    call.tries = tonumber(call.tries) or 0
    return call
end

function Call.gateOk(gate, call, facts)
    if gate == nil then return true end
    facts = facts or {}
    local flags = call ~= nil and call.flags or {}
    if gate.flag ~= nil and flags[gate.flag] ~= true then return false end
    if gate.noflag ~= nil and flags[gate.noflag] == true then return false end
    if gate.repMin ~= nil and (tonumber(facts.rep) or 0) < gate.repMin then return false end
    if gate.repMax ~= nil and (tonumber(facts.rep) or 0) > gate.repMax then return false end
    if gate.mil ~= nil and facts.mil ~= gate.mil then return false end
    if gate.companions ~= nil and (tonumber(facts.companions) or 0) < gate.companions then return false end
    if gate.item ~= nil and not (type(facts.items) == "table" and facts.items[gate.item] == true) then return false end
    if gate.perk ~= nil then
        local level = type(facts.perks) == "table" and tonumber(facts.perks[gate.perk[1]]) or 0
        if level < gate.perk[2] then return false end
    end
    return true
end

function Call.askedKey(nodeId, optionId) return nodeId .. "." .. optionId end

function Call.node(id)
    return Call.data().nodes[id]
end

function Call.leaf(id)
    return Call.data().leaves[id]
end

function Call.lines(nodeId, call, facts)
    local node = Call.node(nodeId)
    if node == nil then return {} end
    for _, alt in ipairs(node.alt or {}) do
        if Call.gateOk(alt.gate, call, facts) then return alt.lines end
    end
    if call ~= nil and (tonumber(call.visits[nodeId]) or 0) > 0 and node.again ~= nil then return node.again end
    return node.lines
end

function Call.visible(nodeId, call, facts)
    local node = Call.node(nodeId)
    if node == nil then return {} end
    local over = {}
    for _, option in ipairs(node.opts) do
        if option.over ~= nil and Call.gateOk(option.gate, call, facts) and over[option.over] == nil then over[option.over] = option end
    end
    local eligible = {}
    for _, option in ipairs(node.opts) do
        if option.over == nil then
            local spent = option.once == true and call ~= nil and call.asked[Call.askedKey(nodeId, option.id)] == true
            if not spent and Call.gateOk(option.gate, call, facts) then
                eligible[#eligible + 1] = over[option.id] or option
            end
        end
    end
    if #eligible == 0 then
        for _, option in ipairs(node.opts) do
            if option.anchor == true then eligible[#eligible + 1] = option break end
        end
    end
    local max = Call.data().numbers.maxOptions
    if #eligible <= max then return eligible end
    local anchors = 0
    for _, option in ipairs(eligible) do if option.anchor == true then anchors = anchors + 1 end end
    local room = max - anchors
    local out = {}
    for _, option in ipairs(eligible) do
        if option.anchor == true then
            out[#out + 1] = option
        elseif room > 0 then
            out[#out + 1] = option
            room = room - 1
        end
    end
    return out
end

function Call.pick(nodeId, optionId, call, facts)
    for _, option in ipairs(Call.visible(nodeId, call, facts)) do
        if option.id == optionId then return option end
    end
    return nil
end

function Call.wanted()
    local data = Call.data()
    local items, perks = {}, {}
    for _, node in pairs(data.nodes) do
        for _, option in ipairs(node.opts) do
            local gate = option.gate
            if gate ~= nil and gate.item ~= nil then items[gate.item] = true end
            if gate ~= nil and gate.perk ~= nil then perks[gate.perk[1]] = true end
        end
    end
    return items, perks
end

function Call.cooldownHours(outcome)
    local spec = Call.data().outcomes[outcome]
    if spec == nil or spec.cool == nil then return nil end
    return Call.data().numbers.cooldownHours[spec.cool]
end

function Call.listen(fn)
    if type(fn) == "function" then Call.listeners[#Call.listeners + 1] = fn end
end

function Call.emit(event, payload)
    for _, fn in ipairs(Call.listeners) do pcall(fn, event, payload) end
end

local function scan(text, problems, where, cap)
    if type(text) ~= "string" or text == "" then problems[#problems + 1] = where .. ": empty text" return end
    if string.find(text, "[^%.%s]%.%s*$") ~= nil or string.find(text, "%.$") ~= nil then problems[#problems + 1] = where .. ": trailing full stop" end
    if string.find(text, "\226\128\148", 1, true) ~= nil then problems[#problems + 1] = where .. ": em dash" end
    if string.find(text, "PLAYERNAME", 1, true) ~= nil then problems[#problems + 1] = where .. ": raw PLAYERNAME" end
    for key in string.gmatch(text, "{(%w+)}") do
        if Call.known[key] ~= true then problems[#problems + 1] = where .. ": unknown placeholder " .. key end
    end
    if #text > (cap or 110) then problems[#problems + 1] = where .. ": line over " .. tostring(cap or 110) .. " characters" end
end

function Call.lint()
    local data = Call.data()
    local problems, stats = {}, { nodes = 0, leaves = 0, outcomes = {}, depth = 0, edges = 0, options = 0 }
    local seen, order, depth = {}, {}, {}
    local startId = data.numbers.startNode
    if data.nodes[startId] == nil then problems[#problems + 1] = "start node missing" return problems, stats end
    local queue, head = { startId }, 1
    depth[startId] = 0
    seen[startId] = true
    local leavesSeen = {}
    while head <= #queue do
        local id = queue[head]
        head = head + 1
        local node = data.nodes[id]
        order[#order + 1] = id
        if data.who[node.who] == nil then problems[#problems + 1] = id .. ": unknown speaker" end
        if type(node.opts) ~= "table" or #node.opts == 0 then problems[#problems + 1] = id .. ": dead end, no options" end
        for index, text in ipairs(Call.lines(id, nil, {})) do scan(text, problems, id .. ".lines" .. index) end
        for index, text in ipairs(node.again or {}) do scan(text, problems, id .. ".again" .. index) end
        for _, alt in ipairs(node.alt or {}) do
            for index, text in ipairs(alt.lines) do scan(text, problems, id .. ".alt" .. index) end
        end
        local guaranteed, ids = false, {}
        for _, option in ipairs(node.opts or {}) do
            stats.options = stats.options + 1
            if ids[option.id] then problems[#problems + 1] = id .. "." .. option.id .. ": duplicate option id" end
            ids[option.id] = true
            scan(option.label, problems, id .. "." .. option.id .. ".label")
            if type(option.label) == "string" and #option.label > 48 then problems[#problems + 1] = id .. "." .. option.id .. ": label over 48 characters" end
            if option.impact ~= nil then
                scan(option.impact, problems, id .. "." .. option.id .. ".impact")
                if #option.impact > 62 then problems[#problems + 1] = id .. "." .. option.id .. ": impact over 62 characters" end
            end
            if option.over == nil and option.gate == nil and option.once ~= true then guaranteed = true end
            if (option.to == nil) == (option.leaf == nil) then problems[#problems + 1] = id .. "." .. option.id .. ": needs exactly one of to and leaf" end
            if option.to ~= nil then
                stats.edges = stats.edges + 1
                if data.nodes[option.to] == nil then
                    problems[#problems + 1] = id .. "." .. option.id .. ": target node missing " .. tostring(option.to)
                elseif not seen[option.to] then
                    seen[option.to] = true
                    depth[option.to] = depth[id] + 1
                    queue[#queue + 1] = option.to
                end
            end
            if option.leaf ~= nil then
                stats.edges = stats.edges + 1
                if data.leaves[option.leaf] == nil then problems[#problems + 1] = id .. "." .. option.id .. ": leaf missing " .. tostring(option.leaf) else leavesSeen[option.leaf] = depth[id] + 1 end
            end
        end
        if not guaranteed then problems[#problems + 1] = id .. ": no always-available option" end
        local worst = Call.visible(id, Call.fresh(), {})
        if #worst < 1 then problems[#problems + 1] = id .. ": nothing visible with no gates" end
        if #worst > data.numbers.maxOptions then problems[#problems + 1] = id .. ": more than the maximum options visible" end
        local full = Call.fresh()
        local facts = { rep = 1000, mil = "friendly", companions = 3, items = {}, perks = {} }
        for item in pairs((Call.wanted())) do facts.items[item] = true end
        for _, option in ipairs(node.opts or {}) do
            if option.gate ~= nil and option.gate.perk ~= nil then facts.perks[option.gate.perk[1]] = option.gate.perk[2] end
        end
        if #Call.visible(id, full, facts) > data.numbers.maxOptions then problems[#problems + 1] = id .. ": more than the maximum options with every gate open" end
        local spent = Call.fresh()
        for _, option in ipairs(node.opts or {}) do spent.asked[Call.askedKey(id, option.id)] = true end
        if #Call.visible(id, spent, {}) < 1 then problems[#problems + 1] = id .. ": nothing visible after every option was asked" end
    end
    for id in pairs(data.nodes) do
        if not seen[id] then problems[#problems + 1] = id .. ": unreachable node" end
    end
    for id, leaf in pairs(data.leaves) do
        stats.leaves = stats.leaves + 1
        if leavesSeen[id] == nil then problems[#problems + 1] = id .. ": unreachable leaf" end
        if data.outcomes[leaf.outcome] == nil then problems[#problems + 1] = id .. ": unknown outcome" else stats.outcomes[leaf.outcome] = (stats.outcomes[leaf.outcome] or 0) + 1 end
        if data.who[leaf.who] == nil then problems[#problems + 1] = id .. ": unknown speaker" end
        for index, text in ipairs(leaf.lines or {}) do scan(text, problems, "leaf " .. id .. ".lines" .. index) end
        if type(leaf.lines) ~= "table" or #leaf.lines == 0 then problems[#problems + 1] = id .. ": leaf has no lines" end
        if leavesSeen[id] ~= nil and leavesSeen[id] > stats.depth then stats.depth = leavesSeen[id] end
    end
    stats.nodes = #order
    for _, group in ipairs({ data.reminders, data.failure }) do
        for index, row in ipairs(group) do
            if data.who[row.who] == nil then problems[#problems + 1] = "timeline row " .. index .. ": unknown speaker" end
            for lineIndex, text in ipairs(row.lines) do scan(text, problems, "timeline " .. tostring(row.id or index) .. "." .. lineIndex) end
        end
    end
    for key, row in pairs(data.arrival) do
        for index, text in ipairs(row.lines) do scan(text, problems, "arrival " .. key .. "." .. index) end
    end
    for index, text in ipairs(data.cut.lines) do scan(text, problems, "cut." .. index) end
    scan(data.notice.title, problems, "notice.title")
    scan(data.notice.text, problems, "notice.text", 140)
    return problems, stats
end

return Call
