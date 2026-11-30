require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local R = {
    prefix = "ProjectALife/Talk/Trees/Data/ALifeTrees_",
    blocs = { "law", "military", "crime", "survivor", "rescue", "social" },
    splits = { "2", "3", "4" },
    extras = { "engine_samples" },
    trees = {}, byId = {}, byTab = {}, byBloc = {}, lines = {}, counts = {}, files = {}, missing = {}, errors = {},
    loaded = false, logged = false,
    metrics = { files = 0, trees = 0, refused = 0, lines = 0, warnings = 0, errors = 0 },
}
ProjectALife.TreeRegistry = R

R.tabs = { talk = "Personal", ask = "World", order = "Orders", info = "Info", trade = "Trade", task = "Tasks" }
R.stances = { friendly = true, neutral = true, careful = true, hostile = true }
R.emotes = { smile = true, laugh = true, sigh = true, nod = true, shrug = true, scared = true, angry = true, cry = true, look_away = true }
R.moods = { warm = true, cold = true, hostile = true, scared = true }
R.contacts = { home = true, outpost = true, self = true }
R.roles = { stranger = true, companion = true, excompanion = true, visitor = true, trader = true, party = true, injured = true, captive = true, any = true }
R.needKeys = { item = true, count = true, rep = true, day = true, skill = true, level = true, profession = true, unarmed = true, armed = true,
    flag = true, notFlag = true, taskDone = true, taskActive = true, taskNone = true, charm = true, female = true, maxRep = true }
R.effectKeys = { rep = true, factionRep = true, contact = true, task = true, reward = true, give = true, take = true, negotiate = true,
    surrender = true, flee = true, hostile = true, join = true, leave = true, memory = true, flagScope = true, call = true }
R.whoKeys = { blocs = true, factions = true, professions = true, female = true, roles = true, temperaments = true, names = true }
R.placeholders = { name = true, playerName = true, town = true, nearTown = true, day = true, season = true, faction = true,
    outpost = true, home = true, profession = true, weapon = true }
R.eventKeys = { greet_stranger = true, greet_known = true, greet_friend = true, warn_lower_weapon = true, warn_back_off = true,
    refuse_talk = true, bye = true, ask_supplies_yes = true, ask_supplies_no = true, give_thanks = true, surrender_beg = true,
    surrender_comply = true, flee_panic = true, hurt_pain = true, help_me = true, ally_down = true, taking_fire = true,
    reloading = true, kill_confirm = true, threat_spotted = true, all_in_charge = true, fear_break = true, melee_taunt = true,
    idle_chatter = true, visitor_arrive = true, visitor_wait_gate = true, visitor_leave = true, companion_follow_ack = true,
    companion_hold_ack = true, companion_idle = true, radio_chatter = true }
R.limits = { choices = 4, lineChars = 90, hardChars = 220, nodes = 60, nextChain = 12 }
R.taskIds = nil
R.rewardIds = nil

function R.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_engine") == true
end

function R.log(text)
    if type(print) == "function" then print("[ALIFE-TREES] " .. tostring(text)) end
end

function R.report(file, tree, level, message)
    local row = { file = tostring(file), tree = tree ~= nil and tostring(tree) or "-", level = level, msg = message }
    R.errors[#R.errors + 1] = row
    if level == "error" then R.metrics.errors = R.metrics.errors + 1 else R.metrics.warnings = R.metrics.warnings + 1 end
    return row
end

function R.reset()
    R.trees, R.byId, R.byTab, R.byBloc, R.lines, R.counts = {}, {}, {}, {}, {}, {}
    R.files, R.missing, R.errors = {}, {}, {}
    R.loaded, R.logged = false, false
    R.metrics = { files = 0, trees = 0, refused = 0, lines = 0, warnings = 0, errors = 0 }
end

function R.fileNames()
    local out = {}
    for _, bloc in ipairs(R.blocs) do
        out[#out + 1] = bloc
        for _, suffix in ipairs(R.splits) do out[#out + 1] = bloc .. suffix end
    end
    for _, name in ipairs(R.extras) do out[#out + 1] = name end
    return out
end

function R.loadedNames()
    if type(getLoadedLuaCount) ~= "function" or type(getLoadedLua) ~= "function" then return nil end
    local set, order = {}, {}
    local count = tonumber(getLoadedLuaCount()) or 0
    for index = 0, count - 1 do
        local raw = string.lower(string.gsub(tostring(getLoadedLua(index) or ""), "\\", "/"))
        local name = string.match(raw, "/talk/trees/data/alifetrees_([%w_]+)%.lua$")
        if name ~= nil and set[name] == nil then
            set[name] = true
            order[#order + 1] = name
        end
    end
    return set, order
end

function R.fetch(name, present)
    if type(require) ~= "function" then return nil end
    local ok, data = pcall(require, R.prefix .. name)
    if ok and type(data) == "table" then return data end
    if not ok then
        R.report(name, nil, "error", "file failed to load, skipped: " .. string.sub(tostring(data), 1, 160))
        R.log("tree file " .. tostring(name) .. " failed to load: " .. string.sub(tostring(data), 1, 160))
    elseif present == true then
        R.report(name, nil, "error", "file did not return a table, skipped")
    end
    return nil
end

function R.itemKnown(id)
    if type(id) ~= "string" then return false end
    if type(R.itemCheck) == "function" then return R.itemCheck(id) end
    if type(getScriptManager) ~= "function" then return true end
    local manager = getScriptManager()
    if manager == nil or type(manager.FindItem) ~= "function" then return true end
    return manager:FindItem(id) ~= nil
end

function R.checkItem(file, id, item, where)
    if item ~= nil and not R.itemKnown(item) then R.report(file, id, "warn", where .. " item " .. tostring(item) .. " is not a B42 item") end
end

function R.ensure()
    if not R.loaded then R.load() end
    return R
end

function R.load()
    R.reset()
    R.loaded = true
    local present, order = R.loadedNames()
    local names, listed = R.fileNames(), {}
    for _, name in ipairs(names) do listed[name] = true end
    for _, name in ipairs(order or {}) do
        if listed[name] ~= true then
            names[#names + 1] = name
            R.report(name, nil, "warn", "extra tree file loaded (not in the bloc list)")
        end
    end
    local seen = {}
    for _, name in ipairs(names) do
        local key = string.lower(name)
        if seen[key] ~= true then
            seen[key] = true
            local data = nil
            if present == nil or present[key] == true then data = R.fetch(name, present ~= nil) end
            if data == nil then
                R.missing[#R.missing + 1] = name
            else
                R.ingest(name, data)
            end
        end
    end
    for _, tree in ipairs(R.runtime) do
        if R.validate(tree, tree._file or "runtime", "engine_samples", 0) then R.add(tree, tree._file or "runtime", tree._bloc or "social") end
    end
    R.finishIndex()
    if not R.logged then
        R.logged = true
        R.log("files=" .. tostring(R.metrics.files) .. " trees=" .. tostring(R.metrics.trees) .. " lines=" .. tostring(R.metrics.lines)
            .. " refused=" .. tostring(R.metrics.refused) .. " errors=" .. tostring(R.metrics.errors) .. " warnings=" .. tostring(R.metrics.warnings))
    end
    return R
end

function R.countOf(bloc)
    local row = R.counts[bloc]
    if row == nil then
        row = { files = 0, trees = 0, nodes = 0, npcLines = 0, choices = 0, lines = 0, refused = 0 }
        R.counts[bloc] = row
    end
    return row
end

function R.blocOfFile(name)
    local base = string.gsub(tostring(name), "%d+$", "")
    return base
end

function R.ingest(file, data)
    local bloc = type(data.bloc) == "string" and data.bloc ~= "" and data.bloc or R.blocOfFile(file)
    R.files[#R.files + 1] = { file = file, bloc = bloc }
    R.metrics.files = R.metrics.files + 1
    local count = R.countOf(bloc)
    count.files = count.files + 1
    if type(data.lines) == "table" then R.ingestLines(file, bloc, data.lines, count) end
    if data.trees ~= nil and type(data.trees) ~= "table" then
        R.report(file, nil, "error", "trees is not a list")
        return
    end
    for index, tree in ipairs(data.trees or {}) do
        local ok = R.validate(tree, file, bloc, index)
        if ok then
            R.add(tree, file, bloc)
            count.trees = count.trees + 1
            for _, node in pairs(tree.nodes) do
                count.nodes = count.nodes + 1
                count.npcLines = count.npcLines + #node._npc
                count.choices = count.choices + #node._choices
            end
        else
            count.refused = count.refused + 1
            R.metrics.refused = R.metrics.refused + 1
        end
    end
end

function R.ingestLines(file, bloc, lines, count)
    local store = R.lines[bloc] or {}
    R.lines[bloc] = store
    for key, list in pairs(lines) do
        local event = type(key) == "string" and string.match(key, "^([%w_]+)") or nil
        local phase = type(key) == "string" and string.match(key, "@(d%d+)$") or nil
        if event == nil or R.eventKeys[event] ~= true or (string.find(key, "@", 1, true) ~= nil and phase == nil) then
            R.report(file, "lines." .. tostring(key), "warn", "unknown event key")
        end
        if type(list) ~= "table" then
            R.report(file, "lines." .. tostring(key), "error", "event lines are not a list")
        else
            local bucket = store[key] or {}
            store[key] = bucket
            for _, text in ipairs(list) do
                if type(text) == "string" and text ~= "" then
                    R.lint(file, "lines." .. tostring(key), text, "line")
                    bucket[#bucket + 1] = text
                    count.lines = count.lines + 1
                    R.metrics.lines = R.metrics.lines + 1
                else
                    R.report(file, "lines." .. tostring(key), "error", "empty or non-text line")
                end
            end
        end
    end
end

function R.lint(file, treeId, text, what)
    if string.find(text, "[^%.]%.%s*$") ~= nil or text == "." then
        R.report(file, treeId, "warn", what .. " ends with a full stop: " .. string.sub(text, 1, 70))
    end
    if #text > R.limits.lineChars then
        R.report(file, treeId, "warn", what .. " is " .. tostring(#text) .. " chars (over " .. tostring(R.limits.lineChars) .. "): " .. string.sub(text, 1, 50))
    end
    for token in string.gmatch(text, "{([^}]*)}") do
        if R.placeholders[token] ~= true and string.match(token, "^[a-z]+$") == nil and string.match(token, "^v:") == nil then
            R.report(file, treeId, "warn", what .. " has an unknown placeholder {" .. token .. "}")
        end
    end
end

function R.list(value)
    if value == nil then return nil end
    if type(value) == "string" then return { value } end
    if type(value) ~= "table" then return nil end
    return value
end

function R.setOf(value)
    local list = R.list(value)
    if list == nil then return nil end
    local set, any = {}, false
    for _, item in ipairs(list) do
        if type(item) == "string" then set[string.lower(item)] = true; any = true end
    end
    if not any then return nil end
    return set
end

function R.checkNeedAll(file, id, list, where)
    if list == nil then return true end
    if type(list) ~= "table" then R.report(file, id, "error", where .. " needAll is not a list"); return false end
    for index, need in ipairs(list) do
        if not R.checkNeed(file, id, need, where .. " needAll " .. tostring(index)) then return false end
    end
    return true
end

function R.checkNeed(file, id, need, where)
    if need == nil then return true end
    if type(need) ~= "table" then R.report(file, id, "error", where .. " need is not a table"); return false end
    if type(need[1]) == "table" then return R.checkNeedAll(file, id, need, where) end
    R.checkItem(file, id, need.item, where .. " need")
    for key in pairs(need) do
        if R.needKeys[key] ~= true then R.report(file, id, "warn", where .. " need has unknown key " .. tostring(key)) end
    end
    if need.item ~= nil and (type(need.item) ~= "string" or string.find(need.item, ".", 1, true) == nil) then
        R.report(file, id, "error", where .. " need.item must be a full id like Base.X")
        return false
    end
    if need.taskDone ~= nil or need.taskActive ~= nil then
        local task = need.taskDone or need.taskActive
        if R.taskIds ~= nil and type(task) == "string" and task ~= "any" and R.taskIds[task] ~= true then
            R.report(file, id, "error", where .. " need names unknown task " .. tostring(task))
            return false
        end
    end
    return true
end

function R.checkEffect(file, id, effect, where, nodes, fallback)
    if effect == nil then return true end
    if type(effect) ~= "table" then R.report(file, id, "error", where .. " effect is not a table"); return false end
    local ok = true
    for key in pairs(effect) do
        if R.effectKeys[key] ~= true then R.report(file, id, "warn", where .. " effect has unknown key " .. tostring(key)) end
    end
    if effect.contact ~= nil and R.contacts[effect.contact] ~= true then
        R.report(file, id, "error", where .. " contact must be home, outpost or self")
        ok = false
    end
    if effect.task ~= nil then
        local task = type(effect.task) == "table" and effect.task.id or effect.task
        if type(task) ~= "string" or (R.taskIds ~= nil and R.taskIds[task] ~= true) then
            R.report(file, id, "error", where .. " unknown task " .. tostring(task))
            ok = false
        end
    end
    if effect.reward ~= nil and R.rewardIds ~= nil and R.rewardIds[effect.reward] ~= true then
        R.report(file, id, "error", where .. " unknown reward tier " .. tostring(effect.reward))
        ok = false
    end
    if type(effect.task) == "table" then R.checkItem(file, id, effect.task.item, where .. " task") end
    for _, key in ipairs({ "give", "take" }) do
        local spec = effect[key]
        if type(spec) == "table" then R.checkItem(file, id, spec.item, where .. " " .. key) end
        if spec ~= nil and (type(spec) ~= "table" or type(spec.item) ~= "string" or string.find(spec.item, ".", 1, true) == nil) then
            R.report(file, id, "error", where .. " " .. key .. " needs { item = \"Base.X\", count = n }")
            ok = false
        end
    end
    local deal = effect.negotiate
    if deal ~= nil then
        if type(deal) ~= "table" then
            R.report(file, id, "error", where .. " negotiate is not a table")
            ok = false
        else
            for _, key in ipairs({ "win", "lose" }) do
                local target = deal[key] or fallback
                if target == nil then
                    R.report(file, id, "error", where .. " negotiate has no " .. key .. " node and no go")
                    ok = false
                elseif type(target) ~= "string" or nodes[target] == nil then
                    R.report(file, id, "error", where .. " negotiate " .. key .. " goes to a missing node " .. tostring(target))
                    ok = false
                end
            end
        end
    end
    return ok
end

function R.dealTargets(deal, go)
    if type(deal) ~= "table" then return nil, nil end
    return deal.win or go, deal.lose or go
end

function R.validate(tree, file, bloc, index)
    if type(tree) ~= "table" then R.report(file, "#" .. tostring(index), "error", "tree is not a table"); return false end
    local id = tree.id
    if type(id) ~= "string" or id == "" then R.report(file, "#" .. tostring(index), "error", "tree has no id"); return false end
    if string.match(id, "^[a-z0-9_]+$") == nil then R.report(file, id, "error", "id must be lowercase letters, digits and _"); return false end
    if R.byId[id] ~= nil then
        R.report(file, id, "error", "duplicate tree id (first in " .. tostring(R.byId[id]._file) .. ")")
        return false
    end
    if bloc ~= "engine_samples" and string.sub(id, 1, 3) ~= string.sub(bloc, 1, 3) and string.sub(id, 1, 4) ~= "eng_" then
        R.report(file, id, "warn", "id does not start with the bloc prefix " .. bloc)
    end
    local tab = tree.tab or "talk"
    if R.tabs[tab] == nil then R.report(file, id, "error", "unknown tab " .. tostring(tab)); return false end
    if type(tree.prompt) ~= "string" or tree.prompt == "" then R.report(file, id, "error", "tree has no prompt"); return false end
    R.lint(file, id, tree.prompt, "prompt")
    if type(tree.nodes) ~= "table" or type(tree.nodes.start) ~= "table" then R.report(file, id, "error", "tree has no start node"); return false end
    if tree.days ~= nil and (type(tree.days) ~= "table" or (tree.days[1] ~= nil and type(tree.days[1]) ~= "number")
            or (tree.days[2] ~= nil and type(tree.days[2]) ~= "number")) then
        R.report(file, id, "error", "days must be { min, max }")
        return false
    end
    for _, stance in ipairs(R.list(tree.stance) or {}) do
        if R.stances[stance] ~= true then R.report(file, id, "error", "unknown stance " .. tostring(stance)); return false end
    end
    if tree.who ~= nil then
        if type(tree.who) ~= "table" then R.report(file, id, "error", "who is not a table"); return false end
        for key in pairs(tree.who) do
            if R.whoKeys[key] ~= true then R.report(file, id, "warn", "who has unknown key " .. tostring(key)) end
        end
        for _, role in ipairs(R.list(tree.who.roles) or {}) do
            if R.roles[role] ~= true then R.report(file, id, "warn", "who.roles has unknown role " .. tostring(role)) end
        end
    end
    if tree.weight ~= nil and (type(tree.weight) ~= "number" or tree.weight <= 0) then R.report(file, id, "warn", "weight must be a positive number") end
    if not R.checkNeed(file, id, tree.need, "tree") then return false end
    if not R.checkNeedAll(file, id, tree.needAll, "tree") then return false end
    local ok, count = true, 0
    for nodeId, node in pairs(tree.nodes) do
        count = count + 1
        if not R.validateNode(tree, file, id, nodeId, node) then ok = false end
    end
    if count > R.limits.nodes then R.report(file, id, "warn", "tree has " .. tostring(count) .. " nodes") end
    if ok then ok = R.checkFlow(tree, file, id) end
    return ok
end

function R.validateNode(tree, file, id, nodeId, node)
    local where = "node " .. tostring(nodeId)
    if type(nodeId) ~= "string" or type(node) ~= "table" then R.report(file, id, "error", where .. " is not a named table"); return false end
    local lines = R.list(node.npc)
    if lines == nil or #lines == 0 then R.report(file, id, "error", where .. " has no npc line"); return false end
    for _, text in ipairs(lines) do
        if type(text) ~= "string" or text == "" then R.report(file, id, "error", where .. " has an empty npc line"); return false end
        R.lint(file, id, text, where .. " npc line")
    end
    node._npc = lines
    if node.emote ~= nil and R.emotes[node.emote] ~= true then R.report(file, id, "warn", where .. " unknown emote " .. tostring(node.emote)) end
    if node.next ~= nil and (type(node.next) ~= "string" or tree.nodes[node.next] == nil) then
        R.report(file, id, "error", where .. " next goes to a missing node " .. tostring(node.next))
        return false
    end
    if node.finish ~= nil then
        if type(node.finish) ~= "table" then node.finish = {} end
        if node.finish.mood ~= nil and R.moods[node.finish.mood] ~= true then R.report(file, id, "warn", where .. " unknown finish mood " .. tostring(node.finish.mood)) end
    end
    if not R.checkEffect(file, id, node.effect, where, tree.nodes) then return false end
    local choices = {}
    if node.choices ~= nil and type(node.choices) ~= "table" then R.report(file, id, "error", where .. " choices is not a list"); return false end
    for index, choice in ipairs(node.choices or {}) do
        local label = where .. " choice " .. tostring(index)
        if type(choice) ~= "table" or type(choice.text) ~= "string" or choice.text == "" then
            R.report(file, id, "error", label .. " has no text")
            return false
        end
        R.lint(file, id, choice.text, label)
        local deal = type(choice.effect) == "table" and choice.effect.negotiate or nil
        if choice.go ~= nil and (type(choice.go) ~= "string" or tree.nodes[choice.go] == nil) then
            R.report(file, id, "error", label .. " goes to a missing node " .. tostring(choice.go))
            return false
        end
        if choice.go == nil and deal == nil then R.report(file, id, "warn", label .. " has no go: picking it ends the talk") end
        if not R.checkNeed(file, id, choice.need, label) then return false end
        if not R.checkNeedAll(file, id, choice.needAll, label) then return false end
        if not R.checkEffect(file, id, choice.effect, label, tree.nodes, choice.go) then return false end
        choices[#choices + 1] = choice
    end
    if #choices > R.limits.choices then
        R.report(file, id, "error", where .. " has " .. tostring(#choices) .. " choices (max " .. tostring(R.limits.choices) .. ")")
        return false
    end
    node._choices = choices
    if #choices > 0 and node.next ~= nil then R.report(file, id, "warn", where .. " has both choices and next; next is ignored") end
    return true
end

function R.checkFlow(tree, file, id)
    local reached, queue = { start = true }, { "start" }
    local at = 1
    while at <= #queue do
        local node = tree.nodes[queue[at]]
        at = at + 1
        local targets = {}
        if node.next ~= nil then targets[#targets + 1] = node.next end
        for _, choice in ipairs(node._choices) do
            if choice.go ~= nil then targets[#targets + 1] = choice.go end
            local deal = type(choice.effect) == "table" and choice.effect.negotiate or nil
            if deal ~= nil then
                local win, lose = R.dealTargets(deal, choice.go)
                targets[#targets + 1] = win; targets[#targets + 1] = lose
            end
        end
        local deal = type(node.effect) == "table" and node.effect.negotiate or nil
        if deal ~= nil then
            local win, lose = R.dealTargets(deal, nil)
            targets[#targets + 1] = win; targets[#targets + 1] = lose
        end
        for _, target in ipairs(targets) do
            if reached[target] ~= true then
                reached[target] = true
                queue[#queue + 1] = target
            end
        end
    end
    for nodeId in pairs(tree.nodes) do
        if reached[nodeId] ~= true then R.report(file, id, "warn", "node " .. tostring(nodeId) .. " is never reached") end
    end
    for nodeId, node in pairs(tree.nodes) do
        local hops, cursor, visited = 0, node, {}
        visited[nodeId] = true
        while cursor ~= nil and #cursor._choices == 0 and cursor.next ~= nil and cursor.finish == nil do
            if visited[cursor.next] == true then
                R.report(file, id, "error", "node " .. tostring(nodeId) .. " loops through next with no choice")
                return false
            end
            visited[cursor.next] = true
            hops = hops + 1
            if hops > R.limits.nextChain then R.report(file, id, "warn", "node " .. tostring(nodeId) .. " chains more than " .. tostring(R.limits.nextChain) .. " lines"); break end
            cursor = tree.nodes[cursor.next]
        end
    end
    return true
end

function R.add(tree, file, bloc)
    tree._file, tree._bloc = file, bloc
    tree._tab = R.tabs[tree.tab or "talk"]
    local days = tree.days
    tree._dmin = type(days) == "table" and tonumber(days[1]) or nil
    tree._dmax = type(days) == "table" and tonumber(days[2]) or nil
    tree._stance = R.setOf(tree.stance)
    local who = type(tree.who) == "table" and tree.who or {}
    tree._blocs, tree._factions, tree._pros = R.setOf(who.blocs), R.setOf(who.factions), R.setOf(who.professions)
    tree._roles, tree._temps, tree._names = R.setOf(who.roles), R.setOf(who.temperaments), R.setOf(who.names)
    if tree._roles ~= nil and tree._roles.any == true then tree._roles = nil end
    tree._female = who.female
    tree._weight = tonumber(tree.weight) or 1
    if tree._weight <= 0 then tree._weight = 1 end
    tree._cool = tonumber(tree.cooldownHours)
    tree._pays = R.pays(tree)
    R.trees[#R.trees + 1] = tree
    R.byId[tree.id] = tree
    local tab = R.byTab[tree._tab] or {}
    R.byTab[tree._tab] = tab
    tab[#tab + 1] = tree
    local list = R.byBloc[bloc] or {}
    R.byBloc[bloc] = list
    list[#list + 1] = tree
    R.metrics.trees = R.metrics.trees + 1
end

function R.pays(tree)
    for _, node in pairs(tree.nodes) do
        if type(node.effect) == "table" and node.effect.reward ~= nil then return true end
        for _, choice in ipairs(node._choices or {}) do
            if type(choice.effect) == "table" and choice.effect.reward ~= nil then return true end
        end
    end
    return false
end

function R.finishIndex()
    for _, list in pairs(R.byTab) do
        table.sort(list, function(a, b) return a.id < b.id end)
    end
end

R.runtime = {}
function R.register(tree, source)
    R.ensure()
    local file = tostring(source or "runtime")
    local bloc = type(tree) == "table" and type(tree.who) == "table" and type(tree.who.blocs) == "table" and tree.who.blocs[1] or "social"
    if not R.validate(tree, file, "engine_samples", #R.runtime + 1) then return false end
    R.add(tree, file, bloc)
    R.runtime[#R.runtime + 1] = tree
    R.finishIndex()
    return true
end

function R.lineFor(bloc, key, roll, phase)
    local store = R.lines[bloc]
    local list = store ~= nil and phase ~= nil and store[key .. "@" .. tostring(phase)] or nil
    if list == nil or #list == 0 then list = store ~= nil and store[key] or nil end
    if list == nil or #list == 0 then return nil end
    local index = (math.floor(tonumber(roll) or 0) % #list) + 1
    return list[index]
end

function R.summary()
    local out = {}
    for bloc, row in pairs(R.counts) do
        out[#out + 1] = { bloc = bloc, files = row.files, trees = row.trees, nodes = row.nodes, npcLines = row.npcLines,
            choices = row.choices, lines = row.lines, refused = row.refused }
    end
    table.sort(out, function(a, b) return a.bloc < b.bloc end)
    return out
end

return R
