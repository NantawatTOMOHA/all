require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/Trees/ALifeTreeRegistry"
require "ProjectALife/Talk/Trees/ALifeTreeTasks"
require "ProjectALife/Talk/Trees/ALifeTreeTwoPart"

ProjectALife = ProjectALife or {}

local E = { metrics = { offers = 0, picked = 0, nodes = 0, skipped = 0, charmWins = 0, charmLosses = 0 }, adapters = {} }
ProjectALife.TreeEngine = E

E.settings = {
    slots = { Personal = 2, World = 2, Orders = 1, Info = 3, Trade = 3, Tasks = 3 },
    visible = 4,
    cooldownHours = 12,
    rotateHours = 6,
    readMsBase = 1400, readMsPerChar = 45, readMsMax = 6500,
    finishMs = 3000,
    charmDc = 10, charmRoll = 6, charmMax = 20, charmBase = 4, charmRep = 2, charmMatch = 3, charmSmallDc = 7,
    boostPhase = 1.5, boostWho = 1.5, boostOnce = 1.3, boostTurnIn = 20,
}

E.phases = { { id = "d0", min = 0, max = 7 }, { id = "d7", min = 7, max = 14 }, { id = "d14", min = 14, max = 30 },
    { id = "d30", min = 30, max = 60 }, { id = "d60", min = 60, max = math.huge } }
E.temperaments = { "calm", "nervous", "hard", "warm", "bitter" }
E.blocOfGroup = { law = "law", mil = "military", out = "crime", raid = "crime", civ = "survivor", work = "survivor", rescue = "rescue" }
E.jobOfProfession = { police = "law", soldier = "military", medic = "medical", firefighter = "rescue", farmer = "trade",
    builder = "trade", mechanic = "trade", laborer = "trade", crook = "thief" }
E.jobAlias = { police = "law", cop = "law", sheriff = "law", law = "law", officer = "law", policeofficer = "law", securityguard = "law",
    parkranger = "law", soldier = "military", military = "military", army = "military", veteran = "military", medic = "medical",
    doctor = "medical", nurse = "medical", medical = "medical", firefighter = "rescue", fireofficer = "rescue", fire = "rescue",
    rescue = "rescue", trade = "trade", mechanic = "trade", mechanics = "trade", repairman = "trade", builder = "trade",
    carpenter = "trade", constructionworker = "trade", electrician = "trade", engineer = "trade", metalworker = "trade",
    farmer = "trade", lumberjack = "trade", thief = "thief", burglar = "thief", crook = "thief" }
E.proAlias = { mechanics = "mechanic", repairman = "mechanic", nurse = "medic", doctor = "medic", paramedic = "medic",
    policeofficer = "police", cop = "police", sheriff = "police", deputy = "police", officer = "police", securityguard = "police",
    fireofficer = "firefighter", veteran = "soldier", army = "soldier", burglar = "crook", thief = "crook", raider = "crook",
    chef = "cook", priest = "clergy", constructionworker = "builder", carpenter = "builder", unemployed = "survivor", civilian = "survivor" }

function E.proTags(info)
    local tags = {}
    local function add(word)
        word = string.lower(tostring(word or ""))
        if word == "" then return end
        tags[word] = true
        local alias = E.proAlias[word]
        if alias ~= nil then tags[alias] = true end
    end
    if type(info) ~= "table" then return tags end
    add(info.profession)
    add(info.role)
    for word in string.gmatch(string.lower(tostring(info.title or "")), "[%a]+") do add(word) end
    for word in string.gmatch(string.lower(tostring(info.role or "")), "[%a]+") do add(word) end
    return tags
end

function E.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_engine") == true
end

function E.charmOn()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_charm") == true
end

function E.hash(text)
    local h = 5381
    text = tostring(text)
    for index = 1, #text do
        h = (h * 33 + string.byte(text, index)) % 2147483647
    end
    return h
end

function E.stream(seed)
    local state = (math.floor(tonumber(seed) or 1) % 2147483646) + 1
    return function()
        state = (state * 16807) % 2147483647
        return state / 2147483647
    end
end

function E.roll(n)
    if type(E.adapters.roll) == "function" then return E.adapters.roll(n) end
    if type(ZombRand) == "function" then return ZombRand(n) end
    E.rollSeed = ((E.rollSeed or 12345) * 16807) % 2147483647
    return E.rollSeed % n
end

function E.phaseOf(day)
    day = tonumber(day) or 0
    for _, phase in ipairs(E.phases) do
        if day >= phase.min and day < phase.max then return phase.id end
    end
    return "d0"
end

function E.temperamentOf(uid)
    return E.temperaments[(E.hash("temper:" .. tostring(uid)) % #E.temperaments) + 1]
end

function E.persona(record, info, day)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    local group = type(info) == "table" and info.group or "civ"
    return {
        uid = type(record) == "table" and tostring(record.uid) or "",
        profession = string.lower(tostring(type(info) == "table" and info.profession or "survivor")),
        group = group,
        bloc = E.blocOfGroup[group] or "survivor",
        temperament = E.temperamentOf(type(record) == "table" and record.uid or ""),
        factionId = type(record) == "table" and record.factionId ~= nil and string.lower(tostring(record.factionId)) or nil,
        day = tonumber(day) or 0,
        phase = E.phaseOf(day),
        female = memory.female == true,
    }
end

function E.inSet(set, value)
    if set == nil then return true end
    return value ~= nil and set[string.lower(tostring(value))] == true
end

function E.anyIn(set, values)
    if set == nil then return true end
    for key in pairs(values or {}) do
        if set[key] == true then return true end
    end
    return false
end

function E.fits(tree, view)
    if tree._blocs ~= nil and tree._factions ~= nil then
        if not E.anyIn(tree._blocs, view.blocs) and not E.inSet(tree._factions, view.factionId) then return false, "bloc" end
    else
        if not E.anyIn(tree._blocs, view.blocs) then return false, "bloc" end
        if not E.inSet(tree._factions, view.factionId) then return false, "faction" end
    end
    if tree._pros ~= nil and not E.anyIn(tree._pros, view.pros or { [tostring(view.profession)] = true }) then return false, "profession" end
    if tree._roles ~= nil and not E.anyIn(tree._roles, view.roles) then return false, "role" end
    if not E.inSet(tree._temps, view.temperament) then return false, "temperament" end
    if tree._names ~= nil and not E.inSet(tree._names, view.name)
            and not E.inSet(tree._names, string.match(tostring(view.name or ""), "^(%S+)")) then return false, "name" end
    if tree._female ~= nil and (tree._female == true) ~= (view.female == true) then return false, "female" end
    local day = tonumber(view.day) or 0
    if tree._dmin ~= nil and day < tree._dmin then return false, "day" end
    if tree._dmax ~= nil and day >= tree._dmax then return false, "day" end
    if tree._stance ~= nil then
        if tree._stance[tostring(view.stance)] ~= true then return false, "stance" end
    elseif view.stance == "hostile" then
        return false, "stance"
    end
    if tree.minRep ~= nil and not E.repMet(tree.minRep, view) then return false, "rep" end
    return true
end

function E.taskOf(ctx, id)
    if type(ctx) ~= "table" or type(ctx.tasks) ~= "table" then return nil end
    for _, task in pairs(ctx.tasks) do
        if type(task) == "table" and (id == nil or id == "any" or task.id == id) and task.state ~= "turned" and task.state ~= "failed" then return task end
    end
    return nil
end

function E.jobMatches(want, ctx)
    want = string.lower(tostring(want or ""))
    if want == "" then return true end
    local job = ctx.playerJob ~= nil and string.lower(tostring(ctx.playerJob)) or nil
    if job ~= nil and (E.jobAlias[want] or want) == job then return true end
    local raw = ctx.playerProfession ~= nil and string.lower(tostring(ctx.playerProfession)) or ""
    return raw ~= "" and string.find(raw, want, 1, true) ~= nil
end

E.repLevelMax = 4
function E.repValue(want, ctx)
    if want >= 0 and want <= E.repLevelMax then return tonumber(ctx.repLevel) or 0 end
    return tonumber(ctx.opinion) or 0
end

function E.repMet(want, ctx)
    want = tonumber(want) or 0
    return E.repValue(want, ctx) >= want
end

function E.repAtMost(most, ctx)
    most = tonumber(most) or 0
    return E.repValue(most, ctx) <= most
end

function E.needAllMet(list, ctx)
    if type(list) ~= "table" then return true end
    for _, need in ipairs(list) do
        local met, why = E.needMet(need, ctx)
        if not met then return false, why end
    end
    return true
end

function E.charmNeed(need)
    return type(need) == "table" and (need.charm ~= nil or string.lower(tostring(need.skill or "")) == "charm")
end

function E.needMet(need, ctx)
    if type(need) ~= "table" then return true end
    if type(need[1]) == "table" then return E.needAllMet(need, ctx) end
    if need.maxRep ~= nil and not E.repAtMost(need.maxRep, ctx) then return false, "rep" end
    if need.item ~= nil then
        local have = type(ctx.itemCount) == "function" and (tonumber(ctx.itemCount(need.item)) or 0) or 0
        if have < (tonumber(need.count) or 1) then return false, "item" end
    end
    if need.rep ~= nil and not E.repMet(need.rep, ctx) then return false, "rep" end
    if need.day ~= nil and (tonumber(ctx.day) or 0) < tonumber(need.day) then return false, "day" end
    if E.charmNeed(need) then
        local want = E.charmDc(tonumber(need.charm or need.level) or 1)
        if not E.charmOn() or (tonumber(ctx.charm) or 0) < want then return false, "charm" end
    elseif need.skill ~= nil then
        local level = type(ctx.skill) == "function" and (tonumber(ctx.skill(need.skill)) or 0) or 0
        if level < (tonumber(need.level) or 1) then return false, "skill" end
    end
    if need.profession ~= nil and not E.jobMatches(need.profession, ctx) then return false, "profession" end
    if need.unarmed == true and ctx.armed == true then return false, "armed" end
    if need.armed == true and ctx.armed ~= true then return false, "unarmed" end
    if need.female ~= nil and (need.female == true) ~= (ctx.female == true) then return false, "female" end
    local flags = type(ctx.flags) == "table" and ctx.flags or {}
    if need.flag ~= nil and flags[need.flag] ~= true then return false, "flag" end
    if need.notFlag ~= nil and flags[need.notFlag] == true then return false, "flag" end
    if need.taskDone ~= nil then
        local task = E.taskOf(ctx, need.taskDone)
        if task == nil or task.state ~= "done" then return false, "task" end
    end
    if need.taskActive ~= nil then
        local task = E.taskOf(ctx, need.taskActive)
        if task == nil or task.state ~= "active" then return false, "task" end
    end
    if need.taskNone ~= nil and E.taskOf(ctx, "any") ~= nil then return false, "task" end
    return true
end

function E.cooling(tree, memo, hours)
    local at = type(memo) == "table" and type(memo.cool) == "table" and tonumber(memo.cool[tree.id]) or nil
    if at == nil then return false end
    local window = tree._cool or E.settings.cooldownHours
    return (tonumber(hours) or 0) - at < window
end

function E.weightOf(tree, view, memo)
    local weight = tree._weight
    if tree._dmin ~= nil or tree._dmax ~= nil then weight = weight * E.settings.boostPhase end
    if tree._pros ~= nil or tree._factions ~= nil or tree._roles ~= nil then weight = weight * E.settings.boostWho end
    if tree.once == true then weight = weight * E.settings.boostOnce end
    if type(tree.need) == "table" and tree.need.taskDone ~= nil then weight = weight * E.settings.boostTurnIn end
    return weight
end

function E.dedupeOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("fix5_task_dedupe") == true
end

function E.subjectOf(tree)
    local cached = tree._subject
    if cached ~= nil then return cached end
    local info = { gives = false, flags = {} }
    local function scan(effect)
        if type(effect) ~= "table" or effect.task == nil then return end
        info.gives = true
        local memory = effect.memory
        local list = type(memory) == "table" and memory or { memory }
        for _, flag in ipairs(list) do
            if type(flag) == "string" and string.sub(flag, 1, 1) ~= "!" then info.flags[#info.flags + 1] = flag end
        end
    end
    for _, node in pairs(type(tree.nodes) == "table" and tree.nodes or {}) do
        if type(node) == "table" then
            scan(node.effect)
            for _, choice in ipairs(type(node.choices) == "table" and node.choices or {}) do
                if type(choice) == "table" then scan(choice.effect) end
            end
        end
    end
    tree._subject = info
    return info
end

-- A job this player already took from another NPC (same tree or same memory flag) is not offered by an NPC that never gave it.
function E.subjectTaken(tree, ctx)
    if not E.dedupeOn() or type(ctx) ~= "table" or type(ctx.taken) ~= "table" then return false end
    local info = E.subjectOf(tree)
    if info.gives ~= true then return false end
    local mine = type(ctx.tasks) == "table" and ctx.tasks[1] or nil
    if type(mine) == "table" and mine.tree == tree.id then return false end
    local own = type(ctx.ownFlags) == "table" and ctx.ownFlags or {}
    local trees, flags = ctx.taken.trees, ctx.taken.flags
    local hit = type(trees) == "table" and trees[tree.id] == true
    for _, flag in ipairs(info.flags) do
        if own[flag] == true then return false end
        if type(flags) == "table" and flags[flag] == true then hit = true end
    end
    return hit
end

-- What the player already took from other NPCs: task trees and the memory flags set with them.
function E.takenSubjects(own, uid)
    local trees, flags = {}, {}
    local mine = tostring(uid)
    for giver, task in pairs(type(own) == "table" and type(own.tasks) == "table" and own.tasks or {}) do
        if tostring(giver) ~= mine and type(task) == "table" and type(task.tree) == "string" and task.state ~= "failed" then trees[task.tree] = true end
    end
    local tasks = type(own) == "table" and type(own.tasks) == "table" and own.tasks or {}
    for flag, giver in pairs(type(own) == "table" and type(own.sub) == "table" and own.sub or {}) do
        local task = tasks[tostring(giver)]
        if type(task) == "table" and task.state ~= "failed" then flags[flag] = true end
    end
    return { trees = trees, flags = flags }
end

-- Called after a task effect ran: remember the memory flags of the effect once this NPC's task is active.
function E.noteSubject(own, uid, treeId, effect)
    local task = type(own) == "table" and type(own.tasks) == "table" and own.tasks[tostring(uid)] or nil
    if type(task) ~= "table" or task.state ~= "active" or task.tree ~= treeId then return false end
    local memory = type(effect) == "table" and effect.memory or nil
    if memory == nil then return false end
    local list = type(memory) == "table" and memory or { memory }
    own.sub = type(own.sub) == "table" and own.sub or {}
    for _, flag in ipairs(list) do
        flag = tostring(flag)
        if string.sub(flag, 1, 1) ~= "!" then own.sub[flag] = tostring(uid) end
    end
    return true
end

function E.rowOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

-- The player's own task from this tree (active or done) keeps the tree, and its turn-in, on offer.
function E.ownTask(tree, ctx)
    if type(tree) ~= "table" or type(ctx) ~= "table" or type(ctx.tasks) ~= "table" then return nil end
    local task = ctx.tasks[1]
    if type(task) ~= "table" or task.tree ~= tree.id or (task.state ~= "done" and task.state ~= "active") then return nil end
    if not E.rowOn("tree_turnin_visible") then return nil end
    return task
end

function E.turnInReady(tree, ctx)
    local task = E.ownTask(tree, ctx)
    return task ~= nil and task.state == "done"
end

function E.candidates(tab, view, memo, hours, ctx)
    local out = {}
    local Registry = ProjectALife.TreeRegistry
    for _, tree in ipairs(Registry.byTab[tab] or {}) do
        local mine = E.ownTask(tree, ctx) ~= nil
        local once = tree.once == true and type(memo) == "table" and type(memo.once) == "table" and memo.once[tree.id] == true
            and not mine
        if not once and E.fits(tree, view) and (mine or not E.cooling(tree, memo, hours)) and E.needMet(tree.need, ctx)
                and E.needAllMet(tree.needAll, ctx) and not E.subjectTaken(tree, ctx) then
            out[#out + 1] = tree
        end
    end
    return out
end

function E.pick(list, slots, seed, view, memo)
    if #list <= slots then return list end
    local nextRoll = E.stream(seed)
    local keyed = {}
    for _, tree in ipairs(list) do
        local u = math.max(0.000001, nextRoll())
        keyed[#keyed + 1] = { tree = tree, key = u ^ (1 / E.weightOf(tree, view, memo)) }
    end
    table.sort(keyed, function(a, b)
        if a.key ~= b.key then return a.key > b.key end
        return a.tree.id < b.tree.id
    end)
    local out = {}
    for index = 1, slots do out[index] = keyed[index].tree end
    return out
end

function E.turnInsFirst(list, slots, seed, view, memo, ctx)
    local first, rest = {}, {}
    for _, tree in ipairs(list) do
        if (type(tree.need) == "table" and tree.need.taskDone ~= nil) or E.ownTask(tree, ctx) ~= nil then
            first[#first + 1] = tree
        else
            rest[#rest + 1] = tree
        end
    end
    if #first == 0 then return E.pick(list, slots, seed, view, memo) end
    for _, tree in ipairs(E.pick(rest, math.max(0, slots - #first), seed, view, memo)) do first[#first + 1] = tree end
    return first
end

function E.charmTagged(choice)
    if type(choice) ~= "table" then return false end
    if E.charmNeed(choice.need) then return true end
    local deal = type(choice.effect) == "table" and choice.effect.negotiate or nil
    return type(deal) == "table" and string.lower(tostring(deal.skill or "charm")) == "charm"
end

function E.label(text, charm)
    if charm == true and string.sub(text, 1, 7) ~= "[Charm]" then return "[Charm] " .. text end
    return text
end

function E.offer(view, memo, hours, ctx, vars)
    local out, total = {}, 0
    local seed = E.hash(tostring(view.uid) .. ":" .. tostring(view.playerKey) .. ":" .. tostring(math.floor((tonumber(hours) or 0) / E.settings.rotateHours)))
    for tab, slots in pairs(E.settings.slots) do
        local picked = E.turnInsFirst(E.candidates(tab, view, memo, hours, ctx), slots + 2, seed + E.hash(tab), view, memo, ctx)
        local rows, said = {}, {}
        for _, tree in ipairs(picked) do
            local text = E.fill(tree.prompt, vars)
            local key = text ~= nil and string.lower(E.clean(text)) or nil
            if text ~= nil and said[key] ~= true and #rows < slots then
                said[key] = true
                local handIn = type(tree.need) == "table" and tree.need.taskDone ~= nil or nil
                if handIn == nil and E.turnInReady(tree, ctx) then handIn = true end
                rows[#rows + 1] = { id = tree.id, text = E.clean(text), handIn = handIn }
            end
        end
        if #rows > 0 then
            out[tab] = rows
            total = total + #rows
        end
    end
    E.metrics.offers = E.metrics.offers + 1
    return out, total
end

function E.fill(text, vars)
    if type(text) ~= "string" then return nil end
    vars = type(vars) == "table" and vars or {}
    local Registry = ProjectALife.TreeRegistry
    local missing = false
    local out = string.gsub(text, "{(%a+)}", function(key)
        if Registry.placeholders[key] ~= true then return nil end
        local value = vars[key]
        if value == nil or value == "" then
            missing = true
            return ""
        end
        return tostring(value)
    end)
    if missing then return nil end
    return out
end

function E.clean(text)
    text = string.gsub(tostring(text), "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    if string.find(text, "[^%.]%.$") ~= nil then text = string.sub(text, 1, #text - 1) end
    return text
end

function E.pickLine(lines, vars, seed)
    if type(lines) ~= "table" or #lines == 0 then return nil end
    local start = (math.floor(tonumber(seed) or 0) % #lines)
    for offset = 0, #lines - 1 do
        local text = E.fill(lines[((start + offset) % #lines) + 1], vars)
        if text ~= nil then return E.clean(text) end
    end
    return nil
end

function E.readMs(text, parts)
    local s = E.settings
    local cap = s.readMsMax * math.max(1, math.min(3, tonumber(parts) or 1))
    return math.min(cap, s.readMsBase + #tostring(text or "") * s.readMsPerChar)
end

function E.sequentialOn()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgfix_twopart") == true
end

function E.isSequential(tree, nodeId, node)
    if type(node) ~= "table" or type(node._npc) ~= "table" or #node._npc < 2 then return false end
    if type(node._choices) ~= "table" or #node._choices < 1 then return false end
    local alt = ProjectALife.TreeTwoPartAlt
    if type(alt) == "table" and alt[tostring(type(tree) == "table" and tree.id or "") .. ":" .. tostring(nodeId)] == true then return false end
    return E.sequentialOn()
end

function E.joinLines(lines, vars)
    local parts = {}
    for _, line in ipairs(lines) do
        local text = E.fill(line, vars)
        if text ~= nil then
            text = E.clean(text)
            if text ~= "" then parts[#parts + 1] = text end
        end
    end
    if #parts == 0 then return nil, 0 end
    local out = parts[1]
    for index = 2, #parts do
        if string.find(out, "[%w]$") ~= nil then out = out .. "." end
        out = out .. " " .. parts[index]
    end
    return out, #parts
end

function E.nodeView(tree, nodeId, ctx, vars, seed)
    local node = type(tree) == "table" and type(tree.nodes) == "table" and tree.nodes[nodeId] or nil
    if node == nil then return nil end
    E.metrics.nodes = E.metrics.nodes + 1
    local view = { tree = tree.id, node = nodeId, emote = node.emote, choices = {} }
    local parts = 1
    if E.isSequential(tree, nodeId, node) then view.text, parts = E.joinLines(node._npc, vars) end
    if view.text == nil then view.text, parts = E.pickLine(node._npc or { tostring(node.npc) }, vars, seed), 1 end
    for index, choice in ipairs(node._choices or {}) do
        local text = E.fill(choice.text, vars)
        if text ~= nil then
            local met, why = E.needMet(choice.need, ctx)
            if met then met, why = E.needAllMet(choice.needAll, ctx) end
            local charm = E.charmTagged(choice)
            if met then
                view.choices[#view.choices + 1] = { i = index, text = E.label(E.clean(text), charm), charm = charm }
            elseif why == "charm" then
                view.choices[#view.choices + 1] = { i = index, text = E.label(E.clean(text), true), charm = true, locked = true }
            else
                E.metrics.skipped = E.metrics.skipped + 1
            end
        end
    end
    if #view.choices > ProjectALife.TreeRegistry.limits.choices then
        while #view.choices > ProjectALife.TreeRegistry.limits.choices do table.remove(view.choices) end
    end
    local open = 0
    for _, choice in ipairs(view.choices) do if choice.locked ~= true then open = open + 1 end end
    if open == 0 then
        if node.finish ~= nil then
            view.finish = { afterMs = tonumber(node.finish.afterMs) or E.settings.finishMs, mood = node.finish.mood }
        elseif node.next ~= nil then
            view.next = node.next
            view.autoMs = E.readMs(view.text, parts)
        else
            view.ended = true
        end
    end
    return view
end

function E.charmScore(parts)
    parts = type(parts) == "table" and parts or {}
    local s = E.settings
    local rep = math.max(0, math.min(5, tonumber(parts.repLevel) or 0)) * s.charmRep
    local match = 0
    local want = E.jobOfProfession[tostring(parts.profession or "")]
    if want ~= nil and parts.playerJob ~= nil and want == parts.playerJob then match = s.charmMatch end
    local traits = math.max(-2, math.min(2, tonumber(parts.traits) or 0))
    local treated = math.max(-3, math.min(3, math.floor((tonumber(parts.treated) or 0) / 2)))
    local score = s.charmBase + rep + match + traits + treated
    return math.max(0, math.min(s.charmMax, score)), { rep = rep, match = match, traits = traits, treated = treated }
end

function E.charmDc(dc)
    dc = tonumber(dc) or E.settings.charmDc
    if dc <= E.settings.charmSmallDc then return dc * 2 + 2 end
    return dc
end

function E.charmCheck(score, dc)
    if not E.charmOn() then
        E.metrics.charmLosses = E.metrics.charmLosses + 1
        return false
    end
    local total = (tonumber(score) or 0) + E.roll(E.settings.charmRoll + 1)
    local win = total >= E.charmDc(dc)
    if win then E.metrics.charmWins = E.metrics.charmWins + 1 else E.metrics.charmLosses = E.metrics.charmLosses + 1 end
    return win
end

return E
