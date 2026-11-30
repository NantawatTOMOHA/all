require "ProjectALife/Core/ALifeText"
require "ProjectALife/Novelty/Core/ALifeNoveltyHub"
require "ProjectALife/Novelty/Rumors/ALifeNoveltyRumorsData"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty
local World = ProjectALife.NoveltyWorld
local Hub = ProjectALife.NoveltyHub

local Rumors = {
    id = "rumors",
    recent = {},
    metrics = { added = 0, told = 0, skipped = 0, noListener = 0, expired = 0, byKind = {} },
}
ProjectALife.NoveltyRumors = Rumors
Novelty.register("rumors", Rumors)

function Rumors.num(name) return Novelty.number("rumors", name, 0) end

function Rumors.slot()
    local slot = Hub.slot("rumors")
    if type(slot.list) ~= "table" then slot.list = {} end
    if type(slot.lastTold) ~= "table" then slot.lastTold = {} end
    if type(slot.heard) ~= "table" then slot.heard = {} end
    slot.seq = tonumber(slot.seq) or 0
    return slot
end

function Rumors.reset()
    Rumors.recent = {}
    Rumors.metrics = { added = 0, told = 0, skipped = 0, noListener = 0, expired = 0, byKind = {} }
end

function Rumors.walkNeeded() return false end

function Rumors.add(kind, fact, hours)
    local slot = Rumors.slot()
    slot.seq = slot.seq + 1
    local row = {
        id = "pr" .. tostring(slot.seq), kind = kind, factionId = fact.factionId or "", faction = fact.faction or "",
        name = fact.name or "", x = math.floor(fact.x or 0), y = math.floor(fact.y or 0), hours = hours or World.hours(), told = {},
    }
    slot.list[#slot.list + 1] = row
    while #slot.list > Rumors.num("cap") do table.remove(slot.list, 1) end
    Rumors.metrics.added = Rumors.metrics.added + 1
    Rumors.metrics.byKind[kind] = (Rumors.metrics.byKind[kind] or 0) + 1
    Hub.touch()
    return row
end

function Rumors.onDeath(fact)
    if fact.killer == nil or fact.faction == nil or fact.faction == "" then return end
    Rumors.add("kill", { factionId = fact.factionId, faction = fact.faction, name = fact.name, x = fact.x, y = fact.y }, fact.hours)
end

function Rumors.standing(factionId)
    local total = 0
    local step = Rumors.num("moodStep")
    for _, row in ipairs(Rumors.slot().list) do
        if row.kind == "kill" and row.factionId == factionId then total = total - step end
        if row.kind == "returned" and row.factionId == factionId then total = total + step end
    end
    return math.max(-1, math.min(1, total))
end

function Rumors.reach(row, hours)
    local age = hours - row.hours
    return math.min(Rumors.num("maxReach"), Rumors.num("speedTilesPerHour") * age), age
end

function Rumors.pick(entry, hours, force)
    local key = entry.key
    for _, row in ipairs(Rumors.slot().list) do
        local reach, age = Rumors.reach(row, hours)
        if row.told[key] ~= true and (force or age >= Rumors.num("hearAfterHours"))
                and age <= Rumors.num("expireDays") * 24
                and (force or Novelty.distance(entry.x, entry.y, row.x, row.y) <= reach) then
            return row
        end
    end
    return nil
end

function Rumors.line(row, entry, body)
    local data = ProjectALife.NoveltyData.rumors
    local list
    if row.kind == "kill" then
        list = (row.factionId ~= "" and body.factionId == row.factionId) and data.lines.kill_same or data.lines.kill_other
    else
        list = data.lines[row.kind] or data.lines.kill_other
    end
    local where = Novelty.place(row.x, row.y)
    if where == nil then where = Novelty.where(row.x, row.y, entry.x, entry.y) end
    local template = Novelty.pickFresh(list, World.random, Rumors.recent, 2)
    return Novelty.text(template, { faction = row.faction ~= "" and row.faction or ProjectALife.Text.forPlayer("the locals"),
        where = where, name = row.name ~= "" and row.name or ProjectALife.Text.forPlayer("someone") })
end

function Rumors.tell(entry, hours, force)
    local row = Rumors.pick(entry, hours, force)
    if row == nil then return nil, "nothing_to_tell" end
    local listeners = World.bodies(entry, Rumors.num("listenTiles"))
    local body
    for index = 1, #listeners do
        if World.friendly(listeners[index]) and World.sees(entry.player, listeners[index].shell) then body = listeners[index] break end
    end
    if body == nil then
        Rumors.metrics.noListener = Rumors.metrics.noListener + 1
        return nil, "no_listener"
    end
    local text = Rumors.line(row, entry, body)
    World.say(body.shell, text)
    local data = ProjectALife.NoveltyData.rumors
    World.card(entry.player, Novelty.card("rumor", Novelty.text(data.cards.title), text,
        { label = Novelty.text(data.cards.label), tone = "warn", icon = "talk", key = "novelty:" .. row.id }))
    row.told[entry.key] = true
    local slot = Rumors.slot()
    slot.lastTold[entry.key] = hours
    slot.heard[entry.key] = slot.heard[entry.key] or {}
    local heard = slot.heard[entry.key]
    heard[#heard + 1] = text
    while #heard > Rumors.num("told") do table.remove(heard, 1) end
    Rumors.metrics.told = Rumors.metrics.told + 1
    Hub.touch()
    return text
end

function Rumors.hourly(ctx)
    local slot = Rumors.slot()
    local limit = ctx.hours - Rumors.num("expireDays") * 24
    for index = #slot.list, 1, -1 do
        if slot.list[index].hours < limit then
            table.remove(slot.list, index)
            Rumors.metrics.expired = Rumors.metrics.expired + 1
        end
    end
    local raid = World.raid()
    if raid.live and raid.id ~= nil and slot.raidSeen ~= raid.id then
        slot.raidSeen = raid.id
        Rumors.add("raid", { factionId = raid.factionId, faction = World.factionLabel(raid.factionId), x = raid.x, y = raid.y }, ctx.hours)
    end
    for _, entry in ipairs(ctx.players) do
        local last = tonumber(slot.lastTold[entry.key]) or -1e9
        if ctx.hours - last >= Rumors.num("coolHours") and World.random() < Rumors.num("chance") then
            Rumors.tell(entry, ctx.hours, false)
        else
            Rumors.metrics.skipped = Rumors.metrics.skipped + 1
        end
    end
end

function Rumors.clean()
    local slot = Rumors.slot()
    local count = #slot.list
    slot.list, slot.lastTold, slot.heard = {}, {}, {}
    Hub.touch()
    return count
end

function Rumors.heardBy(key)
    return Rumors.slot().heard[key] or {}
end

function Rumors.admin(action, entry)
    local hours = World.hours()
    if action == "list" then return true, "Rumors: " .. #Rumors.slot().list end
    if action == "force" then
        local near = World.bodies(entry, 30)
        local faction, factionId = "", ""
        for index = 1, #near do
            local label = World.factionLabel(near[index].factionId)
            if label ~= nil then faction, factionId = label, near[index].factionId break end
        end
        if faction == "" then faction = "Kettle Works Crew" end
        Rumors.add("kill", { factionId = factionId, faction = faction, name = "", x = entry.x + 90, y = entry.y - 40 }, hours - 8)
        local text, why = Rumors.tell(entry, hours, true)
        if text == nil then return false, "Rumor queued, not told: " .. tostring(why) end
        return true, "Told: " .. text
    end
    return false, "Unknown rumors action"
end

function Rumors.qa()
    local m = Rumors.metrics
    local kinds = {}
    for kind, count in pairs(m.byKind) do kinds[#kinds + 1] = kind .. "=" .. count end
    table.sort(kinds)
    return "live=" .. #Rumors.slot().list .. " added=" .. m.added .. " told=" .. m.told .. " skipped=" .. m.skipped
        .. " noListener=" .. m.noListener .. " expired=" .. m.expired .. " {" .. table.concat(kinds, ",") .. "}"
end

return Rumors
