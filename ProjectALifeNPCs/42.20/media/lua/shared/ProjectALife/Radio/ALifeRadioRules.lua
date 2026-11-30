require "ProjectALife/Core/ALifeText"
require "ProjectALife/Radio/ALifeRadioEvents"
require "ProjectALife/Radio/ALifeRadioReach"
require "ProjectALife/Radio/ALifeRadio3"

ProjectALife = ProjectALife or {}

if ProjectALife.RadioRules ~= nil then return ProjectALife.RadioRules end

local Rules = {
    defaults = {
        meanDays = 3.5,
        jitterDays = 1,
        firstDay = 2,
        retryHours = 2,
        fieldFrequency = 143400,
        askDelayMs = 4000,
        askMsPerChar = 45,
        reminderFraction = 0.6,
        spawnRadius = 45,
        sceneRadius = 14,
        giveUpRadius = 160,
        stepMs = 2000,
        maxActive = 1,
        recentSkip = 2,
    },
    toneRank = { important = 1, normal = 2, risky = 3 },
    placeWords = { house = "a house", gas = "a gas station", farm = "a farm", road = "the road", medical = "a clinic",
        warehouse = "a warehouse" },
    compass = { "east", "south east", "south", "south west", "west", "north west", "north", "north east" },
}
ProjectALife.RadioRules = Rules

function Rules.nextDue(hours, rand, first)
    local d = Rules.defaults
    if first == true and ProjectALife.Radio3.on("radio3_early") then return ProjectALife.Radio3.firstDue(hours, rand) end
    local gap = (d.meanDays + ((tonumber(rand) or 0.5) * 2 - 1) * d.jitterDays) * 24
    local due = hours + gap
    if first == true then due = math.max(d.firstDay * 24, due) end
    return due
end

function Rules.facing(dx, dy)
    local angle = (math.atan2 or math.atan)(dy, dx)
    local index = math.floor((angle / (math.pi / 4)) + 0.5) % 8
    if index < 0 then index = index + 8 end
    return Rules.compass[index + 1]
end

function Rules.vars(place, from, def)
    local dx, dy = (place.x or 0) - (from.x or 0), (place.y or 0) - (from.y or 0)
    local dist = math.sqrt(dx * dx + dy * dy)
    return {
        place = Rules.placeWords[place.kind] or "a building",
        dir = Rules.facing(dx, dy),
        dist = tostring(math.max(10, math.floor(dist / 10 + 0.5) * 10)),
        hours = tostring(def ~= nil and def.windowHours or 12),
    }
end

function Rules.fill(text, vars)
    if type(text) ~= "string" or type(vars) ~= "table" or string.find(text, "{", 1, true) == nil then return text end
    return (string.gsub(text, "{([a-z]+)}", function(name)
        local value = vars[name]
        if value == nil then return "{" .. name .. "}" end
        return tostring(value)
    end))
end

function Rules.text(text, vars)
    local engineText = ProjectALife.Text
    if engineText ~= nil and type(engineText.ui) == "function" then return engineText.ui(text, vars) end
    return Rules.fill(text, vars)
end

function Rules.classify(facts, frequency)
    if type(facts) ~= "table" or facts.on ~= true then return false, false, "off" end
    if facts.battery == true and (tonumber(facts.power) or 0) <= 0 then return false, false, "no_power" end
    if facts.battery ~= true and facts.powered ~= true then return false, false, "no_power" end
    local low, high = tonumber(facts.min), tonumber(facts.max)
    local wanted = tonumber(frequency) or Rules.defaults.fieldFrequency
    if low ~= nil and high ~= nil and (wanted < low or wanted > high) then return false, false, "out_of_range" end
    if facts.television == true then return false, false, "television" end
    local reach = ProjectALife.RadioReach
    local retune = false
    if reach ~= nil then
        local why
        why, retune = reach.refuse(facts, wanted)
        if why ~= nil then return false, false, why end
    end
    local transmit = facts.twoWay == true and facts.micMuted ~= true and (facts.kind == "walkie" or facts.kind == "ham")
    return true, transmit == true, transmit and "ok" or (facts.twoWay == true and "mic_muted" or "receive_only"), retune == true
end

function Rules.best(list, frequency)
    local result = { receive = false, transmit = false, reason = "no_radio" }
    for _, facts in ipairs(list or {}) do
        local receive, transmit, why, retune = Rules.classify(facts, frequency)
        if transmit then return { receive = true, transmit = true, reason = "ok", device = facts.name, retune = retune == true, where = facts.where } end
        if receive and not result.receive then result = { receive = true, transmit = false, reason = why, device = facts.name, retune = retune == true, where = facts.where }
        elseif not result.receive and (ProjectALife.RadioReach == nil or ProjectALife.RadioReach.better(why, result.reason)) then result.reason = why end
    end
    return result
end

function Rules.pick(defs, ctx, rand)
    local d = Rules.defaults
    local seen, recent = ctx.seen or {}, {}
    local skip = math.max(0, d.recentSkip)
    for index = math.max(1, #(ctx.recent or {}) - skip + 1), #(ctx.recent or {}) do recent[ctx.recent[index]] = true end
    local pool, fresh = {}, {}
    for _, def in ipairs(defs) do
        if (def.minDay or 0) <= (ctx.day or 0) and not recent[def.id] then
            pool[#pool + 1] = def
            if (seen[def.id] or 0) == 0 then fresh[#fresh + 1] = def end
        end
    end
    if #fresh > 0 then pool = fresh end
    if #pool == 0 then return nil, "no_event" end
    local total = 0
    for _, def in ipairs(pool) do total = total + def.weight end
    local roll = (tonumber(rand) or 0) * total
    for _, def in ipairs(pool) do
        roll = roll - def.weight
        if roll < 0 then return def end
    end
    return pool[#pool]
end

function Rules.options(def, node, lie, used)
    local shown = {}
    for index, option in ipairs(ProjectALife.RadioEvents.visible(node, lie, used)) do
        shown[#shown + 1] = { option = option, order = index }
    end
    table.sort(shown, function(a, b)
        local ra, rb = Rules.toneRank[a.option.tone or "normal"], Rules.toneRank[b.option.tone or "normal"]
        if ra ~= rb then return ra < rb end
        return a.order < b.order
    end)
    local rows = {}
    for index = 1, math.min(#shown, ProjectALife.RadioEvents.maxOptions) do rows[index] = shown[index].option end
    return rows
end

function Rules.askMs(lines)
    local chars = 0
    for _, line in ipairs(lines or {}) do chars = chars + #tostring(line.text or "") end
    return Rules.defaults.askDelayMs + chars * Rules.defaults.askMsPerChar
end

return Rules
