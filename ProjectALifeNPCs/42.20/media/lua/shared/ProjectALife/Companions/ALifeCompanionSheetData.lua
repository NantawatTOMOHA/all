require "ProjectALife/Core/ALifeText"
require "ProjectALife/Companions/ALifeCompanionRules"
require "ProjectALife/Companions/ALifeCompanionInventory"

ProjectALife = ProjectALife or {}

local Text = ProjectALife.Text

local Data = { refreshMs = 250, pollMs = 2000, diaryMax = 40, confirmMs = 4000 }
ProjectALife.CompanionSheetData = Data

Data.TAB_IDS = { "stats", "tasks", "journal", "gear" }
Data.SKILL_ORDER = { "melee", "aiming", "firstAid", "cooking", "carpentry", "mechanics", "music", "stealth", "foraging" }
Data.ROLE_ICON = { firstAid = "heal_self", aiming = "guns_free", melee = "melee_only", stealth = "stealth_on",
    mechanics = "follow", carpentry = "breach", cooking = "eat_now", foraging = "pickup_on", music = "who", general = "who" }
Data.PENDING = { eat = "eat_now", heal = "heal_self", healPlayer = "heal_me" }
Data.ROOM_JOB = { stack = "stack_door", clear = "stack_clear", building = "clear_building", breach = "breach" }
Data.STANDING = {
    weapons = { melee = "melee_only", needed = "guns_needed", free = "guns_free", people = "guns_people", infected = "guns_infected" },
    fire = { hold = "hold_fire", free = "fire_free" },
    pickup = { on = "pickup_on", use = "pickup_use", off = "pickup_off" },
}

function Data.enabled()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" and vars.Companion_SheetEnabled == false then return false end
    return true
end

function Data.number(value)
    if type(value) ~= "number" or value ~= value then return nil end
    return value
end

function Data.tabLabel(id)
    if id == "stats" then return Text.ui("Stats") end
    if id == "tasks" then return Text.ui("Tasks") end
    if id == "journal" then return Text.ui("Journal") end
    if id == "gear" then return Text.ui("Gear") end
    return tostring(id)
end

function Data.skillLabel(id)
    if id == "melee" then return Text.ui("Melee") end
    if id == "aiming" then return Text.ui("Aiming") end
    if id == "firstAid" then return Text.ui("First aid") end
    if id == "cooking" then return Text.ui("Cooking") end
    if id == "carpentry" then return Text.ui("Carpentry") end
    if id == "mechanics" then return Text.ui("Mechanics") end
    if id == "music" then return Text.ui("Music") end
    if id == "stealth" then return Text.ui("Stealth") end
    if id == "foraging" then return Text.ui("Foraging") end
    return tostring(id)
end

function Data.roleLabel(id)
    if id == "firstAid" then return Text.ui("Medic") end
    if id == "aiming" then return Text.ui("Marksman") end
    if id == "melee" then return Text.ui("Fighter") end
    if id == "stealth" then return Text.ui("Scout") end
    if id == "mechanics" then return Text.ui("Mechanic") end
    if id == "carpentry" then return Text.ui("Builder") end
    if id == "cooking" then return Text.ui("Cook") end
    if id == "foraging" then return Text.ui("Forager") end
    if id == "music" then return Text.ui("Musician") end
    return Text.ui("Companion")
end

function Data.role(row)
    local skills = type(row) == "table" and type(row.skills) == "table" and row.skills or {}
    local best, bestLevel = nil, 2
    for _, id in ipairs(Data.SKILL_ORDER) do
        local level = Data.number(skills[id])
        if level ~= nil and level > bestLevel then best, bestLevel = id, level end
    end
    local key = best or "general"
    return { id = key, label = Data.roleLabel(best), icon = Data.ROLE_ICON[key] }
end

function Data.levelWord(id)
    if id == "hostile" then return Text.ui("Hostile") end
    if id == "wary" then return Text.ui("Wary") end
    if id == "stranger" then return Text.ui("Stranger") end
    if id == "companion" then return Text.ui("Companion") end
    if id == "friend" then return Text.ui("Friend") end
    if id == "close" then return Text.ui("Close") end
    if id == "devoted" then return Text.ui("Devoted") end
    return nil
end

function Data.orderName(id)
    local client = ProjectALife.CompanionClient
    if client ~= nil and type(client.label) == "function" then return client.label(id) end
    return tostring(id)
end

function Data.needWord(value)
    if value >= 80 then return Text.ui("Urgent"), "red" end
    if value >= 55 then return Text.ui("Bad"), "amber" end
    if value >= 30 then return Text.ui("Getting low"), "amber" end
    return Text.ui("Fine"), "green"
end

function Data.hpTone(percent)
    if percent < 30 then return "red" end
    if percent < 60 then return "amber" end
    return "green"
end

function Data.stateText(row)
    if type(row) ~= "table" then return Text.ui("Unknown"), "dim" end
    if row.loaded == false then return Text.ui("Out of sight"), "dim" end
    if type(row.order) == "string" then return Data.orderName(row.order), "accent" end
    return Text.ui("Waiting"), "dim"
end

function Data.railRows(rows, selected)
    local out = {}
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        if type(row) == "table" and type(row.uid) == "string" then
            local role = Data.role(row)
            local hp = Data.number(row.hp)
            local stateText, stateTone = Data.stateText(row)
            out[#out + 1] = { uid = row.uid, name = tostring(row.name or row.uid), role = role, hp = hp,
                hpTone = hp ~= nil and Data.hpTone(hp) or nil, state = stateText, stateTone = stateTone, selected = row.uid == selected }
        end
    end
    return out
end

function Data.addHead(list, label)
    list[#list + 1] = { kind = "head", label = label }
end

function Data.statRows(row, extra)
    local list = {}
    if type(row) ~= "table" then return list end
    extra = type(extra) == "table" and extra or {}
    local start = #list
    local hp = Data.number(row.hp)
    if hp ~= nil then
        hp = math.max(0, math.min(100, hp))
        list[#list + 1] = { kind = "bar", id = "health", label = Text.ui("Health"), value = hp / 100, text = math.floor(hp) .. "%", tone = Data.hpTone(hp) }
    end
    local needs = type(row.needs) == "table" and row.needs or nil
    if needs ~= nil then
        local pairsList = { { "hunger", Text.ui("Hunger") }, { "thirst", Text.ui("Thirst") },
            { "fatigue", Text.ui("Tiredness") }, { "stress", Text.ui("Stress") } }
        for _, pair in ipairs(pairsList) do
            local value = Data.number(needs[pair[1]])
            if value ~= nil then
                value = math.max(0, math.min(100, value))
                local word, tone = Data.needWord(value)
                list[#list + 1] = { kind = "bar", id = pair[1], label = pair[2], value = value / 100, text = word, tone = tone }
            end
        end
    end
    if #list > start then table.insert(list, start + 1, { kind = "head", label = Text.ui("Condition") }) end
    start = #list
    local skills = type(row.skills) == "table" and row.skills or {}
    local maxLevel = tonumber(ProjectALife.CompanionRules.skillMax) or 10
    for _, id in ipairs(Data.SKILL_ORDER) do
        local level = Data.number(skills[id])
        if level ~= nil and level > 0 then
            list[#list + 1] = { kind = "bar", id = "skill_" .. id, label = Data.skillLabel(id), value = level / maxLevel,
                text = math.floor(level) .. "/" .. math.floor(maxLevel), tone = "accent" }
        end
    end
    if #list > start then table.insert(list, start + 1, { kind = "head", label = Text.ui("Skills") }) end
    start = #list
    if type(extra.weapon) == "string" and extra.weapon ~= "" then
        list[#list + 1] = { kind = "text", id = "weapon", label = Text.ui("Weapon"), text = extra.weapon, tone = "text" }
        local loaded, spare = Data.number(extra.ammoLoaded), Data.number(extra.ammoReserve)
        if loaded ~= nil then
            local line = Text.ui("{count} loaded", { count = math.floor(loaded) })
            if spare ~= nil then line = line .. ", " .. Text.ui("{count} spare", { count = math.floor(spare) }) end
            list[#list + 1] = { kind = "text", id = "ammo", label = Text.ui("Ammo"), text = line, tone = "text" }
        end
    end
    if #list > start then table.insert(list, start + 1, { kind = "head", label = Text.ui("Weapon") }) end
    start = #list
    local relation = Data.number(row.relation)
    if relation ~= nil then
        local rules = ProjectALife.CompanionRules
        local level = Data.levelWord(row.level or rules.relationLevel(relation))
        local tone = "accent"
        if relation >= 40 then tone = "green" elseif relation < rules.RELATION.warnBelow then tone = "red" elseif relation < 0 then tone = "amber" end
        local trust = (relation - rules.RELATION.min) / (rules.RELATION.max - rules.RELATION.min)
        list[#list + 1] = { kind = "bar", id = "trust", label = Text.ui("Trust"), value = trust,
            text = (level or "") .. " (" .. math.floor(relation) .. ")", tone = tone }
        if relation < rules.RELATION.leaveBelow then
            list[#list + 1] = { kind = "text", id = "mood", label = Text.ui("Mood"), text = Text.ui("About to leave"), tone = "red" }
        elseif relation < rules.RELATION.warnBelow then
            list[#list + 1] = { kind = "text", id = "mood", label = Text.ui("Mood"), text = Text.ui("Thinking about leaving"), tone = "amber" }
        end
    end
    local days = Data.number(extra.days)
    if days ~= nil then
        local line = days < 1 and Text.ui("Joined today") or Text.ui("{count} days together", { count = math.floor(days) })
        list[#list + 1] = { kind = "text", id = "since", label = Text.ui("With you"), text = line, tone = "text" }
    end
    if #list > start then table.insert(list, start + 1, { kind = "head", label = Text.ui("You and them") }) end
    return list
end

function Data.trustTone(relation)
    local rules = ProjectALife.CompanionRules
    if relation >= 40 then return "green" end
    if relation < rules.RELATION.warnBelow then return "red" end
    if relation < 0 then return "amber" end
    return "accent"
end

function Data.trustValue(relation)
    local rules = ProjectALife.CompanionRules
    return math.max(0, math.min(1, (relation - rules.RELATION.min) / (rules.RELATION.max - rules.RELATION.min)))
end

function Data.deedCounts(extra)
    local diary = type(extra) == "table" and type(extra.diary) == "table" and extra.diary or nil
    if diary == nil then return nil, nil end
    local favours, complaints = 0, 0
    for _, entry in ipairs(diary) do
        if type(entry) == "table" and entry.k == "deed" then
            local delta = Data.number(entry.d)
            if delta ~= nil and delta > 0 then favours = favours + 1 elseif delta ~= nil and delta < 0 then complaints = complaints + 1 end
        end
    end
    return favours, complaints
end

function Data.bondPanel(row, extra)
    extra = type(extra) == "table" and extra or {}
    local panel = {}
    local relation = Data.number(row.relation)
    if relation ~= nil then
        local rules = ProjectALife.CompanionRules
        panel.level = Data.levelWord(row.level or rules.relationLevel(relation))
        panel.tone = Data.trustTone(relation)
        panel.trust = Data.trustValue(relation)
        panel.score = math.floor(relation)
        if relation < rules.RELATION.leaveBelow then
            panel.mood, panel.moodTone = Text.ui("About to leave"), "red"
        elseif relation < rules.RELATION.warnBelow then
            panel.mood, panel.moodTone = Text.ui("Thinking about leaving"), "amber"
        end
    end
    local days = Data.number(extra.days)
    if days ~= nil then
        panel.days = days < 1 and Text.ui("Joined today") or Text.ui("{count} days together", { count = math.floor(days) })
    end
    panel.favours, panel.complaints = Data.deedCounts(extra)
    if panel.trust == nil and panel.days == nil and panel.favours == nil then return nil end
    return panel
end

function Data.statPanels(row, extra)
    local panels = { condition = {}, skills = {} }
    if type(row) ~= "table" then return panels end
    extra = type(extra) == "table" and extra or {}
    local list = Data.statRows(row, extra)
    local section = nil
    for _, item in ipairs(list) do
        if item.kind == "head" then
            section = item.label
        elseif section == Text.ui("Condition") and item.kind == "bar" then
            panels.condition[#panels.condition + 1] = item
        elseif section == Text.ui("Skills") and item.kind == "bar" then
            local maxLevel = tonumber(ProjectALife.CompanionRules.skillMax) or 10
            panels.skills[#panels.skills + 1] = { id = item.id, label = item.label, level = math.floor(item.value * maxLevel + 0.5), max = math.floor(maxLevel) }
        end
    end
    if type(extra.weapon) == "string" and extra.weapon ~= "" then
        local loaded, spare = Data.number(extra.ammoLoaded), Data.number(extra.ammoReserve)
        panels.weapon = { name = extra.weapon, loaded = loaded ~= nil and math.floor(loaded) or nil, spare = spare ~= nil and math.floor(spare) or nil }
    end
    panels.bond = Data.bondPanel(row, extra)
    return panels
end

function Data.header(row, extra)
    local role = Data.role(row)
    local stateText, stateTone = Data.stateText(row)
    local head = { name = tostring(row.name or row.uid), role = role, state = stateText, stateTone = stateTone, hp = Data.number(row.hp) }
    local relation = Data.number(row.relation)
    if relation ~= nil then
        local rules = ProjectALife.CompanionRules
        head.trust = Data.trustValue(relation)
        head.trustTone = Data.trustTone(relation)
        head.mood = Data.levelWord(row.level or rules.relationLevel(relation))
    end
    return head
end

function Data.gearModel(extra)
    local inv = ProjectALife.CompanionInventory
    local snapshot = type(extra) == "table" and type(extra.inv) == "table" and extra.inv or nil
    if not inv.enabled() then return nil end
    if snapshot == nil or type(snapshot.rows) ~= "table" then return nil end
    return { sections = inv.groups(snapshot.rows), weight = Data.number(snapshot.weight), cap = Data.number(snapshot.cap),
        more = Data.number(snapshot.more) or 0, edit = snapshot.edit == true, count = #snapshot.rows }
end

function Data.activeIds(row)
    local active = {}
    if type(row) ~= "table" then return active end
    if type(row.order) == "string" then active[row.order] = true end
    for key, map in pairs(Data.STANDING) do
        local id = map[row[key]]
        if id ~= nil then active[id] = true end
    end
    if row.stealth == true then active.stealth_on = true elseif row.stealth == false then active.stealth_off = true end
    if type(row.preset) == "string" then active[row.preset] = true end
    return active
end

function Data.taskRows(row, extra)
    local list = {}
    if type(row) ~= "table" then return list end
    extra = type(extra) == "table" and extra or {}
    if type(row.order) == "string" then
        list[#list + 1] = { kind = "text", id = "order", label = Text.ui("Order"), text = Data.orderName(row.order), tone = "accent" }
    end
    if extra.anchor == true then
        list[#list + 1] = { kind = "text", id = "anchor", label = Text.ui("Place"), text = Text.ui("Guarding a spot"), tone = "text" }
    end
    local pending = Data.PENDING[extra.pending or ""]
    if pending ~= nil then
        list[#list + 1] = { kind = "text", id = "pending", label = Text.ui("Up next"), text = Data.orderName(pending), tone = "amber" }
    end
    local job = Data.ROOM_JOB[extra.cqb or ""]
    if job ~= nil then
        list[#list + 1] = { kind = "text", id = "cqb", label = Text.ui("Room job"), text = Data.orderName(job), tone = "amber" }
    end
    if #list > 0 then table.insert(list, 1, { kind = "head", label = Text.ui("Doing now") }) end
    local start = #list
    local standing = { { "weapons", Text.ui("Weapons") }, { "fire", Text.ui("Firing") }, { "pickup", Text.ui("Items on the ground") } }
    for _, pair in ipairs(standing) do
        local id = Data.STANDING[pair[1]][row[pair[1]] or ""]
        if id ~= nil then list[#list + 1] = { kind = "text", id = pair[1], label = pair[2], text = Data.orderName(id), tone = "text" } end
    end
    if row.stealth == true or row.stealth == false then
        list[#list + 1] = { kind = "text", id = "stealth", label = Text.ui("Noise"),
            text = Data.orderName(row.stealth and "stealth_on" or "stealth_off"), tone = "text" }
    end
    if extra.light == true then
        list[#list + 1] = { kind = "text", id = "light", label = Text.ui("Torch"), text = Data.orderName("light_on"), tone = "text" }
    elseif extra.light == false then
        list[#list + 1] = { kind = "text", id = "light", label = Text.ui("Torch"), text = Data.orderName("light_off"), tone = "text" }
    elseif extra.light == "auto" then
        list[#list + 1] = { kind = "text", id = "light", label = Text.ui("Torch"), text = Text.ui("Automatic"), tone = "text" }
    end
    if type(row.preset) == "string" then
        list[#list + 1] = { kind = "text", id = "preset", label = Text.ui("Style"), text = Data.orderName(row.preset), tone = "text" }
    end
    if #list > start then table.insert(list, start + 1, { kind = "head", label = Text.ui("Standing orders") }) end
    return list
end

function Data.orderAllowed(id)
    local row = ProjectALife.CompanionRules.ORDERS[id]
    return row ~= nil and row.point ~= true and id ~= "dismiss"
end

function Data.orderGroups()
    local groups = {}
    local client = ProjectALife.CompanionClient
    if client == nil or type(client.WHEEL) ~= "table" then return groups end
    local top = { id = "move", title = Text.ui("Move"), entries = {} }
    for _, slot in ipairs(client.WHEEL) do
        if slot.id ~= nil then
            if Data.orderAllowed(slot.id) then top.entries[#top.entries + 1] = { id = slot.id } end
        else
            local group = { id = slot.menu, title = client.text(slot.label), entries = {} }
            for _, presetId in ipairs(slot.presets or {}) do group.entries[#group.entries + 1] = { id = presetId, preset = true } end
            for _, id in ipairs(slot.items or {}) do
                if Data.orderAllowed(id) then group.entries[#group.entries + 1] = { id = id } end
            end
            if #group.entries > 0 then groups[#groups + 1] = group end
        end
    end
    table.insert(groups, 1, top)
    return groups
end

function Data.orderItems(row)
    local items = {}
    local active = Data.activeIds(row)
    local client = ProjectALife.CompanionClient
    for _, group in ipairs(Data.orderGroups()) do
        items[#items + 1] = { kind = "head", label = group.title }
        for _, entry in ipairs(group.entries) do
            items[#items + 1] = { kind = "btn", id = entry.id, preset = entry.preset == true, label = Data.orderName(entry.id),
                icon = client ~= nil and client.iconFor(entry.id) or nil, on = active[entry.id] == true }
        end
    end
    return items
end

function Data.gearRows(extra)
    local list = {}
    if type(extra) ~= "table" then return list end
    if type(extra.weapon) == "string" and extra.weapon ~= "" then
        list[#list + 1] = { kind = "text", id = "weapon", label = Text.ui("Weapon"), text = extra.weapon, tone = "text" }
        local loaded, spare = Data.number(extra.ammoLoaded), Data.number(extra.ammoReserve)
        if loaded ~= nil then
            list[#list + 1] = { kind = "text", id = "loaded", label = Text.ui("In the weapon"), text = Text.ui("{count} rounds", { count = math.floor(loaded) }), tone = "text" }
        end
        if spare ~= nil then
            list[#list + 1] = { kind = "text", id = "spare", label = Text.ui("Spare ammo"), text = Text.ui("{count} rounds", { count = math.floor(spare) }), tone = "text" }
        end
    end
    if type(extra.bag) == "string" and extra.bag ~= "" then
        list[#list + 1] = { kind = "text", id = "bag", label = Text.ui("Bag"), text = extra.bag, tone = "text" }
    end
    local items = Data.number(extra.items)
    if items ~= nil then
        list[#list + 1] = { kind = "text", id = "items", label = Text.ui("Items carried"), text = tostring(math.floor(items)), tone = "text" }
    end
    local weight = Data.number(extra.weight)
    if weight ~= nil then
        list[#list + 1] = { kind = "text", id = "weight", label = Text.ui("Weight carried"), text = string.format("%.1f", weight), tone = "text" }
    end
    return list
end

function Data.deedText(kind)
    if kind == "helped_stranger" then return Text.ui("You helped a stranger") end
    if kind == "gave_food" then return Text.ui("You shared food") end
    if kind == "gave_water" then return Text.ui("You shared water") end
    if kind == "bandaged" then return Text.ui("You patched them up") end
    if kind == "shared_ammo" then return Text.ui("You shared ammo") end
    if kind == "careful" then return Text.ui("You played it careful") end
    if kind == "played_music" then return Text.ui("You played music") end
    if kind == "killed_surrendered" then return Text.ui("You killed someone who gave up") end
    if kind == "killed_neutral" then return Text.ui("You killed a bystander") end
    if kind == "robbed_friendly" then return Text.ui("You robbed a friendly") end
    if kind == "left_behind" then return Text.ui("You left them behind") end
    if kind == "shot_near" then return Text.ui("Shots landed close by") end
    if kind == "hit_her" then return Text.ui("You hit them") end
    if kind == "ignored_talk" then return Text.ui("You ignored them") end
    return Text.ui("Something happened between you")
end

function Data.remarkText(kind)
    if kind == "piano" then return Text.ui("Noticed a piano") end
    if kind == "arcade" then return Text.ui("Noticed an arcade machine") end
    if kind == "bath" then return Text.ui("Noticed a bathtub") end
    if kind == "music" then return Text.ui("Noticed something playing music") end
    if kind == "guitar" then return Text.ui("Noticed a guitar") end
    if kind == "tv" then return Text.ui("Noticed a television") end
    if kind == "radio" then return Text.ui("Noticed a radio") end
    if kind == "fireplace" then return Text.ui("Noticed a fireplace") end
    return Text.ui("Noticed something")
end

function Data.diaryText(entry)
    local kind = entry.k
    if kind == "joined" then return Text.ui("Joined you"), "green" end
    if kind == "parted" then return Text.ui("Parted ways"), "amber" end
    if kind == "died" then return Text.ui("Died"), "red" end
    if kind == "level" then
        local word = Data.levelWord(entry.a)
        return Text.ui("Now sees you as: {level}", { level = word or "?" }), "accent"
    end
    if kind == "deed" then
        local delta = Data.number(entry.d)
        local line = Data.deedText(entry.a)
        if delta ~= nil and delta ~= 0 then line = line .. " (" .. (delta > 0 and "+" or "") .. math.floor(delta) .. ")" end
        return line, (delta ~= nil and delta < 0) and "amber" or "text"
    end
    if kind == "remark" then return Data.remarkText(entry.a), "dim" end
    if kind == "talk" then return Text.ui("Wanted a word"), "dim" end
    if kind == "found" then
        local name = type(entry.a) == "string" and entry.a or nil
        if name ~= nil then return Text.ui("Picked up: {item}", { item = name }), "text" end
        return Text.ui("Picked something up"), "text"
    end
    return nil, nil
end

function Data.whenText(hours)
    local value = Data.number(hours)
    if value == nil then return "" end
    return Text.ui("Day {day}", { day = math.floor(value / 24) + 1 })
end

function Data.journalRows(extra)
    local list = {}
    local diary = type(extra) == "table" and type(extra.diary) == "table" and extra.diary or nil
    if diary == nil then return list end
    for index = #diary, 1, -1 do
        local entry = diary[index]
        if type(entry) == "table" then
            local line, tone = Data.diaryText(entry)
            if line ~= nil then list[#list + 1] = { kind = "line", when = Data.whenText(entry.h), text = line, tone = tone } end
        end
    end
    return list
end

function Data.tabItems(id, row, extra)
    if id == "stats" then return Data.statRows(row, extra) end
    if id == "tasks" then
        local list = Data.taskRows(row, extra)
        if type(row.order) == "string" and row.order ~= "follow" then
            list[#list + 1] = { kind = "btn", id = "follow", label = Text.ui("Cancel order"), cancel = true }
        end
        local orders = Data.orderItems(row)
        for _, item in ipairs(orders) do list[#list + 1] = item end
        list[#list + 1] = { kind = "head", label = Text.ui("Other") }
        list[#list + 1] = { kind = "btn", id = "dismiss", label = Text.ui("Part ways"), danger = true }
        return list
    end
    if id == "journal" then return Data.journalRows(extra) end
    if id == "gear" then return Data.gearRows(extra) end
    return {}
end

function Data.emptyText(id)
    if id == "journal" then return Text.ui("Nothing written down yet") end
    return Text.ui("Nothing to show yet")
end

return Data
