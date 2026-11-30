require "ProjectALife/Eggs/ALifeEggRegistry"

ProjectALife = ProjectALife or {}

local Rules = {
    recentLimit = 3,
    frequencyScale = { [1] = 0.6, [2] = 1, [3] = 1.4 },
}
ProjectALife.EggRules = Rules

function Rules.hourIn(hour, from, to)
    hour = tonumber(hour) or 0
    if from == to then return true end
    if from < to then return hour >= from and hour < to end
    return hour >= from or hour < to
end

function Rules.listHas(list, value)
    for _, entry in ipairs(list) do
        if entry == value then return true end
    end
    return false
end

function Rules.areaMatch(tags, wanted)
    if type(tags) ~= "table" then return false end
    for _, name in ipairs(wanted) do
        if tags[name] == true then return true end
    end
    return false
end

function Rules.conditionFail(def, ctx)
    local c = def.conditions
    if c == nil then return nil end
    if c.days ~= nil and (ctx.day < c.days.min or ctx.day > c.days.max) then return "day_range" end
    if c.hours ~= nil and not Rules.hourIn(ctx.hour, c.hours.from, c.hours.to) then return "hour_range" end
    if c.weather ~= nil and not Rules.listHas(c.weather, ctx.weather) then return "weather" end
    if c.area ~= nil and not Rules.areaMatch(ctx.area, c.area) then return "area" end
    if c.player ~= nil and not Rules.listHas(c.player, ctx.playerState) then return "player_state" end
    if c.minDaysSurvived ~= nil and (tonumber(ctx.daysSurvived) or 0) < c.minDaysSurvived then return "days_survived" end
    if c.maxZombiesNear ~= nil and (tonumber(ctx.zombiesNear) or 0) > c.maxZombiesNear then return "zombies_near" end
    if c.noCombat == true and ctx.combatNear == true then return "combat_near" end
    if c.notInBase == true and ctx.inBase == true then return "in_base" end
    return nil
end

function Rules.flagFail(def, saved, session, hours)
    local flags = def.flags
    if flags == nil then return nil end
    local row = type(saved) == "table" and saved[def.id] or nil
    if flags.oncePerWorld == true and type(row) == "table" and (tonumber(row.count) or 0) > 0 then return "once_per_world" end
    if flags.oncePerSession == true and type(session) == "table" and session[def.id] == true then return "once_per_session" end
    if flags.cooldownHours ~= nil and type(row) == "table" and row.lastHours ~= nil
            and hours - row.lastHours < flags.cooldownHours then
        return "cooldown"
    end
    return nil
end

function Rules.weightOf(def, frequency, allowMythic)
    if def.rarity == "mythic" and allowMythic ~= true then return 0 end
    local factor = ProjectALife.EggRegistry.RARITY[def.rarity] or 0
    local scale = Rules.frequencyScale[frequency] or 1
    return def.weight * factor * scale
end

function Rules.isRecent(recent, id)
    for _, entry in ipairs(recent) do
        if entry == id then return true end
    end
    return false
end

function Rules.remember(recent, id)
    recent[#recent + 1] = id
    while #recent > Rules.recentLimit do table.remove(recent, 1) end
end

function Rules.eligible(defs, ctx, saved, session, hours, options)
    local result, refused = {}, {}
    for _, def in ipairs(defs) do
        local why = Rules.flagFail(def, saved, session, hours)
        if why == nil and Rules.weightOf(def, options.frequency, options.allowMythic) <= 0 then why = "rarity_off" end
        if why == nil and options.ignoreConditions ~= true then why = Rules.conditionFail(def, ctx) end
        if why == nil then
            result[#result + 1] = def
        else
            refused[def.id] = why
        end
    end
    return result, refused
end

function Rules.pick(defs, recent, unit, options)
    local pool, total = {}, 0
    for _, def in ipairs(defs) do
        if not Rules.isRecent(recent, def.id) then
            local weight = Rules.weightOf(def, options.frequency, options.allowMythic)
            if weight > 0 then
                pool[#pool + 1] = { def = def, weight = weight }
                total = total + weight
            end
        end
    end
    if #pool == 0 then return nil end
    unit = math.max(0, math.min(0.999999, tonumber(unit) or 0))
    local target = unit * total
    local running = 0
    for _, row in ipairs(pool) do
        running = running + row.weight
        if target < running then return row.def end
    end
    return pool[#pool].def
end

function Rules.slots(def, point)
    local slots, index = {}, 0
    for _, row in ipairs(def.actors) do
        for _ = 1, row.count or 1 do
            local dx, dy = row.dx, row.dy
            if dx == nil then dx = ((index % 3) - 1) * 2 end
            if dy == nil then dy = math.floor(index / 3) * 2 end
            index = index + 1
            slots[#slots + 1] = { x = point.x + dx + 0.5, y = point.y + dy + 0.5, z = 0 }
        end
    end
    return slots
end

function Rules.siteFail(def, origin, point, facts)
    local dx, dy = point.x - origin.x, point.y - origin.y
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance < def.site.minDist or distance > def.site.maxDist then return "distance" end
    if type(facts) ~= "table" then return "no_facts" end
    if facts.loaded ~= true then return "unloaded" end
    if facts.free ~= true then return "not_free" end
    if facts.wall == true then return "wall" end
    if facts.water == true then return "water" end
    if facts.inBase == true then return "in_base" end
    if facts.nearOutpost == true then return "near_outpost" end
    if facts.nearEncounter == true then return "near_encounter" end
    local ground = def.site.ground or "any"
    if ground == "road" and facts.road ~= true then return "not_road" end
    if ground == "open" and facts.open ~= true then return "not_open" end
    local los = def.site.los or "any"
    if los == "visible" and facts.visible ~= true then return "not_visible" end
    if los == "hidden" and facts.visible == true then return "visible" end
    return nil
end

return Rules
