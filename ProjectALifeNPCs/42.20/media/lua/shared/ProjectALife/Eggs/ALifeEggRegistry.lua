ProjectALife = ProjectALife or {}

if ProjectALife.EggRegistry ~= nil then return ProjectALife.EggRegistry end

local Registry = {
    eggs = {},
    order = {},
    metrics = { added = 0, rejected = 0, lastRejection = "none" },
}
ProjectALife.EggRegistry = Registry

Registry.RARITY = { common = 1, rare = 0.35, mythic = 0.08 }
Registry.WEATHER = { clear = true, cloudy = true, rain = true, fog = true, snow = true, storm = true }
Registry.AREAS = { indoors = true, outdoors = true, road = true, forest = true, town = true, open = true }
Registry.PLAYER = { foot = true, car = true, base = true }
Registry.GROUND = { road = true, open = true, any = true }
Registry.LOS = { any = true, visible = true, hidden = true }
Registry.ACTS = {
    stand = true, wander = true, dance = true, follow = true, flee = true, vanish = true, wave = true, face = true,
}
Registry.TOP = {
    id = true, title = true, weight = true, rarity = true, flags = true, conditions = true, site = true,
    actors = true, props = true, vehicle = true, loot = true, script = true, lines = true,
    lifetimeMinutes = true, farTiles = true,
}
Registry.TRANSITIONS = { shot = true, near = true, far = true, unseen = true, after = true, lost = true, talk = true }

function Registry.isNumber(value)
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function Registry.isText(value)
    return type(value) == "string" and value ~= ""
end

function Registry.inRange(value, low, high)
    return Registry.isNumber(value) and value >= low and value <= high
end

function Registry.listOf(value, allowed, name, problems)
    if type(value) ~= "table" or #value == 0 then
        problems[#problems + 1] = name .. " must be a non-empty list"
        return
    end
    for _, entry in ipairs(value) do
        if allowed[entry] ~= true then problems[#problems + 1] = name .. " has an unknown entry " .. tostring(entry) end
    end
end

function Registry.checkConditions(c, problems)
    if c == nil then return end
    if type(c) ~= "table" then
        problems[#problems + 1] = "conditions must be a table"
        return
    end
    local known = { days = true, hours = true, weather = true, area = true, player = true, minDaysSurvived = true,
        maxZombiesNear = true, noCombat = true, notInBase = true }
    for key in pairs(c) do
        if known[key] ~= true then problems[#problems + 1] = "conditions." .. tostring(key) .. " is unknown" end
    end
    if c.days ~= nil then
        if type(c.days) ~= "table" or not Registry.inRange(c.days.min, 0, 100000)
                or not Registry.inRange(c.days.max, 0, 100000) or c.days.min > c.days.max then
            problems[#problems + 1] = "conditions.days needs min <= max"
        end
    end
    if c.hours ~= nil then
        if type(c.hours) ~= "table" or not Registry.inRange(c.hours.from, 0, 23) or not Registry.inRange(c.hours.to, 0, 24) then
            problems[#problems + 1] = "conditions.hours needs from 0-23 and to 0-24"
        end
    end
    if c.weather ~= nil then Registry.listOf(c.weather, Registry.WEATHER, "conditions.weather", problems) end
    if c.area ~= nil then Registry.listOf(c.area, Registry.AREAS, "conditions.area", problems) end
    if c.player ~= nil then Registry.listOf(c.player, Registry.PLAYER, "conditions.player", problems) end
    if c.minDaysSurvived ~= nil and not Registry.inRange(c.minDaysSurvived, 0, 100000) then
        problems[#problems + 1] = "conditions.minDaysSurvived must be 0 or more"
    end
    if c.maxZombiesNear ~= nil and not Registry.inRange(c.maxZombiesNear, 0, 200) then
        problems[#problems + 1] = "conditions.maxZombiesNear must be 0-200"
    end
    if c.noCombat ~= nil and type(c.noCombat) ~= "boolean" then problems[#problems + 1] = "conditions.noCombat must be true or false" end
    if c.notInBase ~= nil and type(c.notInBase) ~= "boolean" then problems[#problems + 1] = "conditions.notInBase must be true or false" end
end

function Registry.checkSite(s, problems)
    if type(s) ~= "table" then
        problems[#problems + 1] = "site is required"
        return
    end
    if not Registry.inRange(s.minDist, 25, 90) or not Registry.inRange(s.maxDist, 25, 90) or s.minDist > s.maxDist then
        problems[#problems + 1] = "site needs 25 <= minDist <= maxDist <= 90"
    end
    if s.ground ~= nil and Registry.GROUND[s.ground] ~= true then problems[#problems + 1] = "site.ground is unknown" end
    if s.los ~= nil and Registry.LOS[s.los] ~= true then problems[#problems + 1] = "site.los is unknown" end
    for key in pairs(s) do
        if key ~= "minDist" and key ~= "maxDist" and key ~= "ground" and key ~= "los" then
            problems[#problems + 1] = "site." .. tostring(key) .. " is unknown"
        end
    end
end

function Registry.checkActors(list, problems)
    if type(list) ~= "table" or #list < 1 or #list > 8 then
        problems[#problems + 1] = "actors needs 1-8 rows"
        return
    end
    local seen, total = {}, 0
    for index, row in ipairs(list) do
        local name = "actors[" .. index .. "]"
        if type(row) ~= "table" or not Registry.isText(row.key) then
            problems[#problems + 1] = name .. " needs a key"
        else
            if seen[row.key] then problems[#problems + 1] = name .. " repeats key " .. row.key end
            seen[row.key] = true
            local count = row.count == nil and 1 or row.count
            if not Registry.inRange(count, 1, 8) or count ~= math.floor(count) then
                problems[#problems + 1] = name .. ".count must be a whole number 1-8"
            else
                total = total + count
            end
            for _, field in ipairs({ "faction", "outfit", "weapon", "role" }) do
                if row[field] ~= nil and not Registry.isText(row[field]) then problems[#problems + 1] = name .. "." .. field .. " must be text" end
            end
            for field in pairs(row) do
                if field ~= "key" and field ~= "count" and field ~= "faction" and field ~= "outfit" and field ~= "weapon"
                        and field ~= "role" and field ~= "dx" and field ~= "dy" then
                    problems[#problems + 1] = name .. "." .. tostring(field) .. " is unknown"
                end
            end
            for _, field in ipairs({ "dx", "dy" }) do
                if row[field] ~= nil and not Registry.inRange(row[field], -12, 12) then problems[#problems + 1] = name .. "." .. field .. " must be within 12" end
            end
        end
    end
    if total > 8 then problems[#problems + 1] = "actors total more than 8 bodies" end
end

function Registry.checkItems(list, name, limit, problems)
    if list == nil then return end
    if type(list) ~= "table" or #list > limit then
        problems[#problems + 1] = name .. " is a list of at most " .. limit
        return
    end
    for index, row in ipairs(list) do
        if type(row) ~= "table" or not Registry.isText(row.item) or string.sub(row.item, 1, 5) ~= "Base." then
            problems[#problems + 1] = name .. "[" .. index .. "] needs item = \"Base.X\""
        else
            if row.count ~= nil and (not Registry.inRange(row.count, 1, 5) or row.count ~= math.floor(row.count)) then
                problems[#problems + 1] = name .. "[" .. index .. "].count must be 1-5"
            end
            for _, field in ipairs({ "dx", "dy" }) do
                if row[field] ~= nil and not Registry.inRange(row[field], -12, 12) then problems[#problems + 1] = name .. "[" .. index .. "]." .. field .. " must be within 12" end
            end
        end
    end
end

function Registry.checkScript(script, problems, lines)
    if type(script) ~= "table" or type(script.states) ~= "table" or not Registry.isText(script.start) then
        problems[#problems + 1] = "script needs start and states"
        return
    end
    if script.states[script.start] == nil then problems[#problems + 1] = "script.start names no state" end
    local count, ends = 0, false
    for name, state in pairs(script.states) do
        count = count + 1
        if type(state) ~= "table" or Registry.ACTS[state.act] ~= true then
            problems[#problems + 1] = "state " .. tostring(name) .. " has an unknown act"
        else
            if state.act == "vanish" then ends = true end
            if state.say ~= nil and (type(lines) ~= "table" or type(lines[state.say]) ~= "table") then
                problems[#problems + 1] = "state " .. tostring(name) .. " says " .. tostring(state.say) .. " but lines has no such list"
            end
            for key, rule in pairs(state) do
                if key == "gap" or key == "radius" then
                    if not Registry.inRange(rule, 1, 60) then problems[#problems + 1] = "state " .. tostring(name) .. "." .. key .. " must be 1-60" end
                elseif key == "say" or key == "gesture" then
                    if not Registry.isText(rule) then problems[#problems + 1] = "state " .. tostring(name) .. "." .. key .. " must be text" end
                elseif key == "loot" then
                    if type(rule) ~= "boolean" then problems[#problems + 1] = "state " .. tostring(name) .. ".loot must be true or false" end
                elseif key ~= "act" then
                    if Registry.TRANSITIONS[key] ~= true then
                        problems[#problems + 1] = "state " .. tostring(name) .. " has an unknown field " .. tostring(key)
                    else
                        local target = type(rule) == "table" and rule.to or rule
                        if type(target) ~= "string" or script.states[target] == nil then
                            problems[#problems + 1] = "state " .. tostring(name) .. "." .. key .. " leads nowhere"
                        end
                        if type(rule) == "table" and (key == "near" or key == "far") and not Registry.inRange(rule.tiles, 2, 150) then
                            problems[#problems + 1] = "state " .. tostring(name) .. "." .. key .. ".tiles must be 2-150"
                        end
                        if type(rule) == "table" and (key == "after" or key == "unseen") and not Registry.inRange(rule.seconds, 1, 7200) then
                            problems[#problems + 1] = "state " .. tostring(name) .. "." .. key .. ".seconds must be 1-7200"
                        end
                    end
                end
            end
        end
    end
    if count > 12 then problems[#problems + 1] = "script has more than 12 states" end
    if not ends then problems[#problems + 1] = "script has no vanish state" end
end

function Registry.checkLines(lines, problems)
    if lines == nil then return end
    if type(lines) ~= "table" then
        problems[#problems + 1] = "lines must be a table of lists"
        return
    end
    for event, list in pairs(lines) do
        if type(list) ~= "table" or #list == 0 then
            problems[#problems + 1] = "lines." .. tostring(event) .. " must be a non-empty list"
        else
            for index, text in ipairs(list) do
                if not Registry.isText(text) or #text > 140 then
                    problems[#problems + 1] = "lines." .. tostring(event) .. "[" .. index .. "] must be text up to 140 characters"
                elseif string.find(text, "%.%s*$") ~= nil then
                    problems[#problems + 1] = "lines." .. tostring(event) .. "[" .. index .. "] ends with a full stop"
                end
            end
        end
    end
end

function Registry.validate(def)
    local problems = {}
    if type(def) ~= "table" then return false, { "egg is not a table" } end
    for key in pairs(def) do
        if Registry.TOP[key] ~= true then problems[#problems + 1] = "unknown field " .. tostring(key) end
    end
    if not Registry.isText(def.id) or string.find(def.id, "^[a-z][a-z0-9_]*$") == nil or #def.id > 40 then
        problems[#problems + 1] = "id must be lowercase letters, digits and _ (up to 40)"
    end
    if not Registry.isText(def.title) then problems[#problems + 1] = "title is required" end
    if not Registry.inRange(def.weight, 0.01, 1000) then problems[#problems + 1] = "weight must be 0.01-1000" end
    if Registry.RARITY[def.rarity] == nil then problems[#problems + 1] = "rarity must be common, rare or mythic" end
    if def.flags ~= nil then
        if type(def.flags) ~= "table" then
            problems[#problems + 1] = "flags must be a table"
        else
            for key, value in pairs(def.flags) do
                if key == "cooldownHours" then
                    if not Registry.inRange(value, 0, 100000) then problems[#problems + 1] = "flags.cooldownHours must be 0 or more" end
                elseif key == "oncePerWorld" or key == "oncePerSession" then
                    if type(value) ~= "boolean" then problems[#problems + 1] = "flags." .. key .. " must be true or false" end
                else
                    problems[#problems + 1] = "flags." .. tostring(key) .. " is unknown"
                end
            end
        end
    end
    Registry.checkConditions(def.conditions, problems)
    Registry.checkSite(def.site, problems)
    Registry.checkActors(def.actors, problems)
    Registry.checkItems(def.props, "props", 12, problems)
    Registry.checkItems(def.loot, "loot", 6, problems)
    if def.vehicle ~= nil and (type(def.vehicle) ~= "table" or not Registry.isText(def.vehicle.script)) then
        problems[#problems + 1] = "vehicle needs a script name"
    end
    Registry.checkScript(def.script, problems, def.lines)
    Registry.checkLines(def.lines, problems)
    if not Registry.inRange(def.lifetimeMinutes, 2, 120) then problems[#problems + 1] = "lifetimeMinutes must be 2-120" end
    if not Registry.inRange(def.farTiles, 60, 200) then problems[#problems + 1] = "farTiles must be 60-200" end
    return #problems == 0, problems
end

function Registry.add(def)
    local ok, problems = Registry.validate(def)
    if not ok then
        Registry.metrics.rejected = Registry.metrics.rejected + 1
        Registry.metrics.lastRejection = tostring(type(def) == "table" and def.id or "?") .. ": " .. tostring(problems[1])
        return false, problems
    end
    if Registry.eggs[def.id] == nil then
        Registry.order[#Registry.order + 1] = def.id
        table.sort(Registry.order)
    end
    Registry.eggs[def.id] = def
    Registry.metrics.added = Registry.metrics.added + 1
    return true
end

function Registry.get(id)
    return Registry.eggs[id]
end

function Registry.ids()
    local result = {}
    for index, id in ipairs(Registry.order) do result[index] = id end
    return result
end

function Registry.list()
    local result = {}
    for index, id in ipairs(Registry.order) do result[index] = Registry.eggs[id] end
    return result
end

function Registry.reset()
    Registry.eggs, Registry.order = {}, {}
    Registry.metrics = { added = 0, rejected = 0, lastRejection = "none" }
end

return Registry
