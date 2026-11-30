require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Log = {
    settings = { logMax = 12, factionMax = 10, nameMax = 64, defenceGapHours = 1, defenceRing = 16 },
    metrics = { notes = 0, met = 0, attached = 0 },
}
ProjectALife.RepLog = Log

function Log.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("reptab_v2") == true
end

function Log.book(row)
    local book = row.rl
    if type(book) ~= "table" or book.life ~= row.life then
        book = { life = row.life, list = {}, fac = {} }
        row.rl = book
    end
    if type(book.list) ~= "table" then book.list = {} end
    if type(book.fac) ~= "table" then book.fac = {} end
    return book
end

function Log.hours(value)
    local hours = tonumber(value) or 0
    return math.floor(hours * 60 + 0.5) / 60
end

function Log.trimFactions(fac)
    local count, oldestId, oldestAt = 0, nil, nil
    for id, entry in pairs(fac) do
        count = count + 1
        local at = math.max(tonumber(entry.at) or 0, tonumber(entry.s) or 0)
        if oldestAt == nil or at < oldestAt then oldestId, oldestAt = id, at end
    end
    if count > Log.settings.factionMax and oldestId ~= nil then
        fac[oldestId] = nil
        return Log.trimFactions(fac)
    end
    return count
end

function Log.note(row, cause, delta, hours, factionId, tag, intended)
    if not Log.on() or type(row) ~= "table" or cause == nil then return false end
    local book = Log.book(row)
    local change = tonumber(delta) or 0
    local at = Log.hours(hours)
    local entry = { c = tostring(cause), d = change, h = at }
    if type(factionId) == "string" and factionId ~= "" then entry.f = factionId end
    if type(tag) == "string" and tag ~= "" then entry.t = tag end
    local want = tonumber(intended)
    if want ~= nil and want > 0 and change < want then entry.cap = true end
    local list = book.list
    list[#list + 1] = entry
    while #list > Log.settings.logMax do table.remove(list, 1) end
    if entry.f ~= nil then
        local fac = book.fac[entry.f]
        if type(fac) ~= "table" then
            fac = { n = 0, k = 0 }
            book.fac[entry.f] = fac
        end
        fac.n = (tonumber(fac.n) or 0) + change
        fac.k = (tonumber(fac.k) or 0) + 1
        if change ~= 0 or entry.t == "defence" or fac.c == nil then fac.at, fac.c, fac.t = at, entry.c, entry.t end
        Log.trimFactions(book.fac)
    end
    Log.metrics.notes = Log.metrics.notes + 1
    return true
end

function Log.met(row, factionId, hours)
    if not Log.on() or type(row) ~= "table" or type(factionId) ~= "string" or factionId == "" then return false end
    local book = Log.book(row)
    local fac = book.fac[factionId]
    local fresh = type(fac) ~= "table"
    if fresh then
        fac = { n = 0, k = 0 }
        book.fac[factionId] = fac
    end
    fac.s = Log.hours(hours)
    if fresh then
        Log.trimFactions(book.fac)
        Log.metrics.met = Log.metrics.met + 1
    end
    return fresh
end

function Log.defended(row, actor, hours)
    if not Log.on() or type(row) ~= "table" or type(actor) ~= "table" or actor.uid == nil then return false end
    local book = Log.book(row)
    local token = tostring(actor.uid) .. ":" .. tostring(actor.generation)
    local at = Log.hours(hours)
    local seen = type(book.def) == "table" and book.def or {}
    book.def = seen
    local last = nil
    for _, item in ipairs(seen) do
        if item.k == token then last = item end
    end
    if last ~= nil and at - (tonumber(last.h) or -math.huge) < Log.settings.defenceGapHours then return false end
    if last ~= nil then
        last.h = at
    else
        seen[#seen + 1] = { k = token, h = at }
        while #seen > Log.settings.defenceRing do table.remove(seen, 1) end
    end
    return Log.note(row, "hit_defence", 0, at, actor.factionId, "defence")
end

function Log.factionName(factionId)
    local catalog = ProjectALife.Catalog
    local name = nil
    if catalog ~= nil and type(catalog.faction) == "function" then
        local faction = catalog.faction(factionId)
        local general = type(faction) == "table" and faction.general or nil
        if type(general) == "table" and type(general.name) == "string" and general.name ~= "" then name = general.name end
    end
    name = tostring(name or factionId)
    if #name > Log.settings.nameMax then name = string.sub(name, 1, Log.settings.nameMax) end
    return name
end

function Log.statusOf(player, factionId)
    local reputation = ProjectALife.Reputation
    if reputation == nil or type(reputation.statusFor) ~= "function" then return "neutral" end
    local ok, status = pcall(reputation.statusFor, player, factionId)
    if ok and type(status) == "string" and status ~= "" then return status end
    return "neutral"
end

function Log.attach(row, player, result)
    if not Log.on() or type(row) ~= "table" or type(result) ~= "table" then return false end
    local book = row.rl
    local names = {}
    local log, factions = {}, {}
    if type(book) == "table" and book.life == row.life then
        for _, entry in ipairs(type(book.list) == "table" and book.list or {}) do
            local out = { c = entry.c, d = entry.d, h = entry.h, t = entry.t, cap = entry.cap }
            if entry.f ~= nil then
                names[entry.f] = names[entry.f] or Log.factionName(entry.f)
                out.f, out.fn = entry.f, names[entry.f]
            end
            log[#log + 1] = out
        end
        for id, fac in pairs(type(book.fac) == "table" and book.fac or {}) do
            factions[#factions + 1] = { id = id, name = names[id] or Log.factionName(id), status = Log.statusOf(player, id),
                n = fac.n, k = fac.k, at = fac.at, c = fac.c, t = fac.t, s = fac.s }
        end
    end
    result.log, result.factions = log, factions
    Log.metrics.attached = Log.metrics.attached + 1
    return true
end

return Log
