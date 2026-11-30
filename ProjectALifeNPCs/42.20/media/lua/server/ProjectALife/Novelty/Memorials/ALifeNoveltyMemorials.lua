require "ProjectALife/Core/ALifeText"
require "ProjectALife/Novelty/Core/ALifeNoveltyHub"
require "ProjectALife/Novelty/Memorials/ALifeNoveltyMemorialsData"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty
local World = ProjectALife.NoveltyWorld
local Hub = ProjectALife.NoveltyHub

local Memorials = {
    id = "memorials",
    recent = {},
    metrics = { made = 0, refused = 0, refusedBy = {}, shown = 0, checks = 0, cries = 0, expired = 0 },
}
ProjectALife.NoveltyMemorials = Memorials
Novelty.register("memorials", Memorials)

function Memorials.num(name) return Novelty.number("memorials", name, 0) end

function Memorials.slot()
    local slot = Hub.slot("memorials")
    if type(slot.list) ~= "table" then slot.list = {} end
    slot.seq = tonumber(slot.seq) or 0
    return slot
end

function Memorials.reset()
    Memorials.recent = {}
    Memorials.metrics = { made = 0, refused = 0, refusedBy = {}, shown = 0, checks = 0, cries = 0, expired = 0 }
end

function Memorials.refuse(reason)
    local m = Memorials.metrics
    m.refused = m.refused + 1
    m.refusedBy[reason] = (m.refusedBy[reason] or 0) + 1
    return nil, reason
end

function Memorials.drop(row)
    for _, handle in ipairs(row.handles or {}) do Hub.release(handle) end
end

function Memorials.walkNeeded()
    return #Memorials.slot().list > 0
end

function Memorials.worthy(fact)
    if fact.name == nil or fact.name == "" then return false end
    local first = World.players()[1]
    if first == nil then return false end
    local relations = ProjectALife.Relations
    if relations ~= nil and type(relations.playerStance) == "function" then
        local ok, stance = pcall(relations.playerStance, fact.record, first.player)
        if ok and stance == "hostile" then return false end
    end
    return true
end

function Memorials.cry(fact, friends)
    local ids = {}
    for index = 1, #friends do ids[friends[index].uid] = true end
    local bodies = World.bodies({ x = fact.x, y = fact.y, z = fact.z }, Memorials.num("friendTiles"))
    for index = 1, #bodies do
        local body = bodies[index]
        if ids[body.uid] and body.uid ~= fact.uid then
            local line = Novelty.pickFresh(ProjectALife.NoveltyData.memorials.cries, World.random, Memorials.recent, 3)
            if line ~= nil and World.say(body.shell, Novelty.text(line)) then
                Memorials.metrics.cries = Memorials.metrics.cries + 1
                return true
            end
            return false
        end
    end
    return false
end

function Memorials.make(point, who, hours)
    local data = ProjectALife.NoveltyData.memorials
    if World.squareAt(point.x, point.y, point.z) == nil then return Memorials.refuse("unloaded") end
    local slot = Memorials.slot()
    slot.seq = slot.seq + 1
    local id = "pm" .. tostring(slot.seq) .. "_" .. tostring(math.floor(hours))
    local handles = {}
    for index, fullType in ipairs(data.markers) do
        local name = index == 1 and Novelty.text(data.tagName, { name = who.name }) or nil
        local handle = World.place({ x = point.x, y = point.y, z = point.z }, fullType, name, { PALId = id .. "_" .. index }, id .. "_" .. index)
        if handle ~= nil then handles[#handles + 1] = handle end
    end
    if #handles == 0 then return Memorials.refuse("place_failed") end
    local row = {
        id = id, name = who.name, faction = who.faction or "", x = math.floor(point.x), y = math.floor(point.y), z = math.floor(point.z),
        day = math.floor(hours / 24) + 1, cause = who.cause or "other", friend = who.friend or "", hours = hours,
        handles = handles, seen = {},
    }
    slot.list[#slot.list + 1] = row
    while #slot.list > Memorials.num("cap") do Memorials.drop(table.remove(slot.list, 1)) end
    Memorials.metrics.made = Memorials.metrics.made + 1
    Hub.touch()
    return row
end

function Memorials.onDeath(fact)
    if not Memorials.worthy(fact) then return end
    local friends = Hub.friends(fact.record)
    local friendName = ""
    for index = 1, #friends do
        if friends[index].name ~= nil then friendName = friends[index].name break end
    end
    local row = Memorials.make({ x = fact.x, y = fact.y, z = fact.z },
        { name = fact.name, faction = fact.faction, cause = fact.cause, friend = friendName }, fact.hours)
    if row ~= nil and #friends > 0 and World.random() < Memorials.num("friendChance") then
        Memorials.cry(fact, friends)
    end
end

function Memorials.cardFor(row)
    local data = ProjectALife.NoveltyData.memorials
    local list = data.cause[row.cause] or data.cause.other
    local line = Novelty.pickFresh(list, World.random, Memorials.recent, 2)
    local text = Novelty.text(line, { day = row.day })
    local detail = row.friend ~= "" and Novelty.text(data.friend, { friend = row.friend }) or Novelty.text(data.alone)
    return Novelty.card("memorial", row.name, text, { detail = detail, label = ProjectALife.Text.forPlayer("GRAVE"), tone = "info", icon = "info",
        key = "novelty:" .. row.id })
end

function Memorials.walk(ctx)
    local list = Memorials.slot().list
    local reach = Memorials.num("approachTiles")
    for _, entry in ipairs(ctx.players) do
        for index = 1, #list do
            local row = list[index]
            Memorials.metrics.checks = Memorials.metrics.checks + 1
            if row.seen[entry.key] ~= true and math.floor(entry.z) == row.z
                    and Novelty.distance(entry.x, entry.y, row.x, row.y) <= reach then
                row.seen[entry.key] = true
                Memorials.metrics.shown = Memorials.metrics.shown + 1
                World.card(entry.player, Memorials.cardFor(row))
                Hub.touch()
            end
        end
    end
end

function Memorials.hourly(ctx)
    local slot = Memorials.slot()
    local limit = ctx.hours - Memorials.num("expireDays") * 24
    local changed = false
    for index = #slot.list, 1, -1 do
        if (tonumber(slot.list[index].hours) or 0) < limit then
            Memorials.drop(table.remove(slot.list, index))
            Memorials.metrics.expired = Memorials.metrics.expired + 1
            changed = true
        end
    end
    if changed then Hub.touch() end
end

function Memorials.clean()
    local slot = Memorials.slot()
    local count = #slot.list
    for index = #slot.list, 1, -1 do Memorials.drop(table.remove(slot.list, index)) end
    Hub.touch()
    return count
end

function Memorials.admin(action, entry)
    if action == "list" then return true, "Memorials: " .. #Memorials.slot().list end
    if action == "force" then
        local point = { x = math.floor(entry.x) + 2, y = math.floor(entry.y), z = math.floor(entry.z) }
        local row, why = Memorials.make(point, { name = "Marcus Hale", faction = "", cause = "zombie", friend = "Dale" }, World.hours())
        if row == nil then return false, "Memorial refused: " .. tostring(why) end
        return true, "Memorial placed at " .. row.x .. "," .. row.y
    end
    return false, "Unknown memorials action"
end

function Memorials.qa()
    local m = Memorials.metrics
    return "live=" .. #Memorials.slot().list .. " made=" .. m.made .. " shown=" .. m.shown .. " cries=" .. m.cries
        .. " checks=" .. m.checks .. " expired=" .. m.expired .. " refused=" .. m.refused
end

return Memorials
