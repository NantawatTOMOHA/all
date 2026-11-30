require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/Core/ALifeBodyKind"
require "ProjectALife/Phones/ALifePhonesData"

ProjectALife = ProjectALife or {}

if ProjectALife.Phones ~= nil then return ProjectALife.Phones end

local Phones = { metrics = { created = 0, refused = 0, answered = 0, rings = 0 }, adapters = {} }
ProjectALife.Phones = Phones

Phones.maxVisible = 4

function Phones.row(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Phones.enabled()
    local options = ProjectALife.Options
    if options == nil or type(options.get) ~= "function" then return true end
    return options.get("Phones_Enabled") ~= false
end

function Phones.step(name)
    local options = ProjectALife.Options
    if options == nil then return 1 end
    return options.choice(name, nil, 3)
end

function Phones.rates()
    return ProjectALife.PhonesData.rates[Phones.step("Phones_Frequency")]
end

function Phones.lootPct()
    return ProjectALife.PhonesData.lootPct[Phones.step("Phones_Rarity")]
end

-- reply window per line: seconds, timed. Preview calls and the row off keep the long hold and never time out
function Phones.replySeconds(state)
    local data = ProjectALife.PhonesData
    if (type(state) == "table" and state.test == true) or not Phones.row("phones_reply_timer") then
        return data.numbers.holdSeconds, false
    end
    local options = ProjectALife.Options
    if options == nil or type(options.number) ~= "function" then return data.numbers.replySeconds, true end
    return math.floor(ProjectALife.Options.number("Phones_ReplySeconds", nil, 5, 120)), true
end

function Phones.roll()
    if type(Phones.adapters.roll) == "function" then return Phones.adapters.roll() end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0.999
end

function Phones.pickFrom(list, roll)
    local index = 1 + math.floor((tonumber(roll) or 0) * #list)
    if index > #list then index = #list end
    if index < 1 then index = 1 end
    return list[index]
end

function Phones.pickName(female, roll)
    local data = ProjectALife.PhonesData
    return Phones.pickFrom(female == true and data.femaleNames or data.maleNames, roll)
end

function Phones.isFemale(body)
    if body == nil or type(body.isFemale) ~= "function" then return false end
    local ok, value = pcall(body.isFemale, body)
    return ok and value == true
end

function Phones.isZombieBody(body)
    if body == nil then return false end
    if type(instanceof) == "function" then return instanceof(body, "IsoZombie") == true end
    return type(body.isZombie) == "function" and body:isZombie() == true
end

-- only plain zombie bodies may carry a phone: never the zombie shells that A-Life NPCs wear
function Phones.mayCarry(body)
    if not Phones.row("phones_cell_item") or not Phones.row("phones_rarity") or not Phones.enabled() then return false end
    if not Phones.isZombieBody(body) then return false end
    local kind = ProjectALife.BodyKind
    if kind == nil or type(kind.marked) ~= "function" or kind.marked(body) then return false end
    return true
end

function Phones.lootRoll(rollA)
    local pct = Phones.lootPct()
    return (tonumber(rollA) or Phones.roll()) * 100 < pct
end

-- indices into Data.trees of one kind ("cell" or "office")
function Phones.treesOf(kind)
    local out = {}
    for index, tree in ipairs(ProjectALife.PhonesData.trees) do
        if tree.kind == kind then out[#out + 1] = index end
    end
    return out
end

function Phones.pickTree(kind, roll)
    local list = Phones.treesOf(kind)
    if #list == 0 then return nil end
    return Phones.pickFrom(list, roll)
end

function Phones.newState(female, test)
    local tree = Phones.pickTree("cell", Phones.roll())
    return { female = female == true, lost = Phones.pickName(female == true, Phones.roll()), tree = tree, test = test == true or nil }
end

-- the state of a ringing desk phone: no missing person, office callers only
function Phones.newOfficeState()
    return { tree = Phones.pickTree("office", Phones.roll()), office = true }
end

function Phones.stateOf(item)
    if item == nil or type(item.hasModData) ~= "function" or item:hasModData() ~= true then return nil end
    local data = item:getModData()
    if type(data) ~= "table" or type(data.alifePhone) ~= "table" then return nil end
    return data.alifePhone
end

-- a phone whose state never reached this client (items made on a server) gets one on first sight
function Phones.ensure(item)
    if not Phones.isPhone(item) then return nil end
    local state = Phones.stateOf(item)
    if state == nil then
        Phones.attach(item, Phones.newState(Phones.roll() < 0.5, Phones.isTestPhone(item)))
        state = Phones.stateOf(item)
    end
    return state
end

function Phones.attach(item, state)
    if item == nil or type(item.getModData) ~= "function" or type(state) ~= "table" then return false end
    item:getModData().alifePhone = state
    Phones.metrics.created = Phones.metrics.created + 1
    return true
end

function Phones.isPhone(item)
    if item == nil or type(item.getFullType) ~= "function" then return false end
    local full = item:getFullType()
    local data = ProjectALife.PhonesData
    return full == data.item or full == data.testItem
end

function Phones.isTestPhone(item)
    return item ~= nil and type(item.getFullType) == "function" and item:getFullType() == ProjectALife.PhonesData.testItem
end

function Phones.ringing(item, nowMs)
    local state = Phones.stateOf(item)
    if state == nil or not Phones.row("phones_cell_item") or not Phones.enabled() then return false end
    local untilMs = tonumber(state.ringUntil)
    return untilMs ~= nil and (tonumber(nowMs) or 0) < untilMs
end

function Phones.startRing(item, nowMs)
    local state = Phones.stateOf(item)
    if state == nil or not Phones.row("phones_cell_item") or not Phones.enabled() then return false end
    state.ringUntil = (tonumber(nowMs) or 0) + ProjectALife.PhonesData.numbers.ringMs
    state.nextRing = nil
    Phones.metrics.rings = Phones.metrics.rings + 1
    return true
end

function Phones.stopRing(item)
    local state = Phones.stateOf(item)
    if state == nil then return false end
    state.ringUntil = nil
    state.nextRing = nil
    return true
end

-- a count per in-game week: store = { week = n, count = n }
function Phones.weekOpen(store, hours, cap)
    local week = math.floor((tonumber(hours) or 0) / 168)
    if store.week ~= week then store.week, store.count = week, 0 end
    return (store.count or 0) < cap
end

function Phones.weekNote(store, hours)
    local week = math.floor((tonumber(hours) or 0) / 168)
    if store.week ~= week then store.week, store.count = week, 0 end
    store.count = (store.count or 0) + 1
end

function Phones.fill(text, state, you)
    local pron = ProjectALife.PhonesData.pronouns[(type(state) == "table" and state.female == true) and "female" or "male"]
    local lost = type(state) == "table" and state.lost or "them"
    local out = string.gsub(tostring(text or ""), "{(%a+)}", function(key)
        if key == "lost" then return lost end
        if key == "you" then return you or "friend" end
        return pron[key] or ("{" .. key .. "}")
    end)
    return out
end

function Phones.tree(index)
    return ProjectALife.PhonesData.trees[tonumber(index) or 1]
end

-- a gated option (need) is offered only while the player meets it; the checks are the talk UI's own
function Phones.needMet(need, player)
    if need == nil then return true end
    if player == nil then return false end
    if need.kind == "skill" then
        local trees = ProjectALife.TalkTrees
        if trees == nil or type(trees.skillAtLeast) ~= "function" then return false end
        return trees.skillAtLeast({ player = player }, need.perk, need.min) == true
    end
    if need.kind == "rep" then
        local checks = ProjectALife.TalkChecks
        if checks == nil or type(checks.repLevel) ~= "function" then return false end
        return (tonumber(checks.repLevel(player, nil)) or 0) >= (tonumber(need.min) or 1)
    end
    return false
end

-- the visible options of a node: unasked ones in order, at most maxVisible; an asked option is replaced by the next one
-- player = whose skills and standing open the gated options; open = true counts every gate as met (validator worst case)
function Phones.visible(tree, nodeId, asked, player, open)
    local node = tree.nodes[nodeId]
    local out = {}
    if node == nil then return out end
    for _, option in ipairs(node.opts) do
        if #out < Phones.maxVisible and not (asked ~= nil and asked[nodeId .. "|" .. option.id] == true)
                and (open == true or Phones.needMet(option.need, player)) then
            out[#out + 1] = option
        end
    end
    return out
end

function Phones.isExit(option)
    return option.to ~= nil or option.ends ~= nil
end

-- result of choosing an option: { kind = "node", node } | { kind = "end", ending, id } | { kind = "reply", lines }
function Phones.choose(tree, nodeId, optionId, asked)
    local option
    for _, candidate in ipairs(tree.nodes[nodeId] ~= nil and tree.nodes[nodeId].opts or {}) do
        if candidate.id == optionId then option = candidate end
    end
    if option == nil then return nil end
    if option.to ~= nil then return { kind = "node", node = option.to, option = option } end
    if option.ends ~= nil then return { kind = "end", id = option.ends, ending = tree.ends[option.ends], option = option } end
    if asked ~= nil then asked[nodeId .. "|" .. option.id] = true end
    return { kind = "reply", lines = option.reply, option = option }
end

-- problems of one tree: empty list = valid (no dead ends, <= 4 visible options, every option goes somewhere)
function Phones.validate(tree)
    local problems = {}
    if type(tree) ~= "table" or type(tree.nodes) ~= "table" or tree.nodes[tree.start] == nil then return { "no start node" } end
    if tree.kind ~= "cell" and tree.kind ~= "office" then problems[#problems + 1] = "kind must be cell or office" end
    for nodeId, node in pairs(tree.nodes) do
        if type(node.say) ~= "table" or #node.say == 0 then problems[#problems + 1] = nodeId .. ": caller says nothing" end
        if type(node.opts) ~= "table" or #node.opts == 0 then
            problems[#problems + 1] = nodeId .. ": no options"
        else
            local seen, exits = {}, 0
            for _, option in ipairs(node.opts) do
                if seen[option.id] then problems[#problems + 1] = nodeId .. ": duplicate option " .. tostring(option.id) end
                seen[option.id] = true
                local targets = (option.to ~= nil and 1 or 0) + (option.ends ~= nil and 1 or 0) + (option.reply ~= nil and 1 or 0)
                if targets ~= 1 then problems[#problems + 1] = nodeId .. "/" .. tostring(option.id) .. ": needs exactly one of to, ends, reply" end
                if option.to ~= nil and tree.nodes[option.to] == nil then problems[#problems + 1] = nodeId .. "/" .. option.id .. ": unknown node " .. tostring(option.to) end
                if option.ends ~= nil and tree.ends[option.ends] == nil then problems[#problems + 1] = nodeId .. "/" .. option.id .. ": unknown ending " .. tostring(option.ends) end
                if Phones.isExit(option) and option.need == nil then exits = exits + 1 end
                if option.need ~= nil and not ((option.need.kind == "skill" and type(option.need.perk) == "string" or option.need.kind == "rep")
                        and tonumber(option.need.min) ~= nil and type(option.tag) == "string") then
                    problems[#problems + 1] = nodeId .. "/" .. tostring(option.id) .. ": bad need or no tag"
                end
                if type(option.label) ~= "string" or option.label == "" then problems[#problems + 1] = nodeId .. "/" .. tostring(option.id) .. ": no label" end
            end
            if exits == 0 then problems[#problems + 1] = nodeId .. ": no exit option" end
            -- every state of the node (any number of asks used up) must still show at least one exit
            local asked = {}
            for _, option in ipairs(node.opts) do
                if not Phones.isExit(option) then asked[nodeId .. "|" .. option.id] = true end
            end
            local left = Phones.visible(tree, nodeId, asked)
            local anyExit = false
            for _, option in ipairs(left) do
                if Phones.isExit(option) then anyExit = true end
            end
            if not anyExit then problems[#problems + 1] = nodeId .. ": exits hidden once the asks are used" end
            local first = false
            for _, option in ipairs(Phones.visible(tree, nodeId, nil)) do
                if Phones.isExit(option) then first = true end
            end
            if not first then problems[#problems + 1] = nodeId .. ": no exit visible at first" end
            if #Phones.visible(tree, nodeId, nil) > Phones.maxVisible then problems[#problems + 1] = nodeId .. ": too many visible" end
        end
    end
    for endId, ending in pairs(tree.ends) do
        if type(ending.impact) ~= "string" or ending.impact == "" then problems[#problems + 1] = "ending " .. endId .. ": no impact line" end
    end
    return problems
end

-- office desk phones: world objects, one record per square, kept in memory (answered squares are kept by the client)
Phones.office = {}

function Phones.officeLive()
    return Phones.row("phones_office_object") and Phones.enabled()
end

-- only the real vanilla desk phone sprites (location_business_office_generic_02_0 .. 23)
function Phones.isOfficeSprite(name)
    if type(name) ~= "string" then return false end
    local office = ProjectALife.PhonesData.office
    local prefix = office.spritePrefix
    if string.sub(name, 1, #prefix) ~= prefix then return false end
    local tail = string.sub(name, #prefix + 1)
    if string.find(tail, "^%d+$") == nil then return false end
    local number = tonumber(tail)
    return number >= office.first and number <= office.last
end

function Phones.officeKey(x, y, z)
    return math.floor(tonumber(x) or 0) .. ":" .. math.floor(tonumber(y) or 0) .. ":" .. math.floor(tonumber(z) or 0)
end

function Phones.officeStart(x, y, z, spriteName, nowMs, test)
    if not Phones.officeLive() or not Phones.isOfficeSprite(spriteName) then return nil end
    local key = Phones.officeKey(x, y, z)
    local entry = Phones.office[key]
    if entry ~= nil and entry.done == true then return nil end
    if entry == nil then
        entry = Phones.newOfficeState()
        entry.key, entry.x, entry.y, entry.z = key, math.floor(x), math.floor(y), math.floor(z)
        Phones.office[key] = entry
    end
    if test == true then entry.test = true end
    entry.ringUntil = (tonumber(nowMs) or 0) + ProjectALife.PhonesData.numbers.ringMs
    entry.nextRing = nil
    Phones.metrics.rings = Phones.metrics.rings + 1
    return entry
end

function Phones.officeRinging(entry, nowMs)
    if type(entry) ~= "table" or entry.done == true or not Phones.officeLive() then return false end
    local untilMs = tonumber(entry.ringUntil)
    return untilMs ~= nil and untilMs > (tonumber(nowMs) or 0)
end

function Phones.officeStop(entry)
    if type(entry) ~= "table" then return false end
    entry.ringUntil, entry.nextRing = nil, nil
    return true
end

return Phones
