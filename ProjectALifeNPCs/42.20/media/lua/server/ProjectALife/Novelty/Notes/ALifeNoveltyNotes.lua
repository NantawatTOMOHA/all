require "ProjectALife/Core/ALifeText"
require "ProjectALife/Novelty/Core/ALifeNoveltyHub"
require "ProjectALife/Novelty/Notes/ALifeNoveltyNotesData"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty
local World = ProjectALife.NoveltyWorld
local Hub = ProjectALife.NoveltyHub

local Notes = {
    id = "notes",
    metrics = { made = 0, stashes = 0, fromDeath = 0, fromHouse = 0, expired = 0, refused = 0, refusedBy = {} },
}
ProjectALife.NoveltyNotes = Notes
Novelty.register("notes", Notes)

function Notes.num(name) return Novelty.number("notes", name, 0) end

function Notes.slot()
    local slot = Hub.slot("notes")
    if type(slot.list) ~= "table" then slot.list = {} end
    slot.seq = tonumber(slot.seq) or 0
    slot.lastHouse = tonumber(slot.lastHouse) or -1e9
    return slot
end

function Notes.reset()
    Notes.metrics = { made = 0, stashes = 0, fromDeath = 0, fromHouse = 0, expired = 0, refused = 0, refusedBy = {} }
end

function Notes.refuse(reason)
    local m = Notes.metrics
    m.refused = m.refused + 1
    m.refusedBy[reason] = (m.refusedBy[reason] or 0) + 1
    return nil, reason
end

function Notes.drop(row)
    local ok = true
    if row.handle ~= nil and not Hub.release(row.handle) then ok = false end
    if row.stash ~= nil and row.stash.handle ~= nil and not Hub.release(row.stash.handle) then ok = false end
    return ok
end

function Notes.trim(slot)
    local cap = Notes.num("liveCap")
    while #slot.list > cap do
        Notes.drop(table.remove(slot.list, 1))
    end
    local stashes = 0
    for index = #slot.list, 1, -1 do
        local row = slot.list[index]
        if row.stash ~= nil then
            stashes = stashes + 1
            if stashes > Notes.num("stashCap") then
                if row.stash.handle ~= nil then Hub.release(row.stash.handle) end
                row.stash = nil
            end
        end
    end
end

function Notes.stashSpot(point)
    local low, high = Notes.num("stashMin"), Notes.num("stashMax")
    return World.spot(point, low, high, true) or World.spot(point, low, high, false)
end

function Notes.make(point, author, force, hours)
    local data = ProjectALife.NoveltyData.notes
    if World.squareAt(point.x, point.y, point.z) == nil then return Notes.refuse("unloaded") end
    local slot = Notes.slot()
    slot.seq = slot.seq + 1
    local id = "pn" .. tostring(slot.seq) .. "_" .. tostring(math.floor(hours))
    local place = Novelty.place(point.x, point.y)
    local note = {
        n = author.name or "", f = author.friend or "", fa = author.faction or "", p = place or "",
        d = math.floor(hours / 24) + 1,
    }
    local wantStash = force == "stash" or (force == nil and World.random() < Notes.num("stashShare"))
    local spot = wantStash and Notes.stashSpot(point) or nil
    if spot ~= nil then note.sx, note.sy = spot.x, spot.y end
    local kinds = ProjectALife.NoveltyNotesText.kindsFor(note)
    local kind = force
    if kind == nil or not Novelty.contains(kinds, kind) then
        local pool = {}
        for index = 1, #kinds do
            if kinds[index] ~= "stash" or spot ~= nil then pool[#pool + 1] = kinds[index] end
        end
        if spot ~= nil then
            kind = "stash"
        else
            local others = {}
            for index = 1, #pool do
                if pool[index] ~= "stash" then others[#others + 1] = pool[index] end
            end
            if #others == 0 then return Notes.refuse("no_kind") end
            kind = others[math.floor(World.random() * #others) + 1] or others[1]
        end
    end
    if kind ~= "stash" then note.sx, note.sy, spot = nil, nil, nil end
    note.t = kind
    local usable = ProjectALife.NoveltyNotesText.usable(kind, note)
    if #usable == 0 then return Notes.refuse("no_variant") end
    note.v = usable[math.floor(World.random() * #usable) + 1] or usable[1]
    local label = ProjectALife.Text.forPlayer("Handwritten note")
    local handle = World.place(point, data.paper, label, { PALId = id, PALNote = note }, id)
    if handle == nil then return Notes.refuse("place_failed") end
    local row = { id = id, kind = kind, hours = hours, handle = handle, x = point.x, y = point.y }
    if spot ~= nil then
        local rolls = {}
        local total = 0
        for index = 1, #data.loot do total = total + data.loot[index][2] end
        for _ = 1, Notes.num("lootRolls") do
            local pick = World.random() * total
            for index = 1, #data.loot do
                pick = pick - data.loot[index][2]
                if pick <= 0 then rolls[#rolls + 1] = { data.loot[index][1], 1 } break end
            end
        end
        local bagName = ProjectALife.Text.forPlayer("{name}'s bag", { name = author.name ~= "" and author.name or ProjectALife.Text.forPlayer("Someone") })
        local bag, item = World.place(spot, data.bag, bagName, { PALId = id .. "s" }, id .. "s")
        if bag ~= nil then
            World.stock(item, rolls)
            row.stash = { handle = bag, x = spot.x, y = spot.y }
            Notes.metrics.stashes = Notes.metrics.stashes + 1
        end
    end
    slot.list[#slot.list + 1] = row
    Notes.trim(slot)
    Notes.metrics.made = Notes.metrics.made + 1
    Hub.touch()
    return row, note
end

function Notes.authorOf(record)
    local names = ProjectALife.Names
    local friends = Hub.friends(record)
    local friend = ""
    for index = 1, #friends do
        if friends[index].name ~= nil then friend = friends[index].name break end
    end
    return {
        name = names ~= nil and names.of(record) or "",
        friend = friend,
        faction = World.factionLabel(record.factionId) or "",
    }
end

function Notes.onDeath(fact)
    if fact.name == nil or fact.name == "" then return end
    if World.random() >= Notes.num("deathChance") then return end
    local author = Notes.authorOf(fact.record)
    if Notes.make({ x = fact.x, y = fact.y, z = fact.z }, author, nil, fact.hours) ~= nil then
        Notes.metrics.fromDeath = Notes.metrics.fromDeath + 1
    end
end

function Notes.randomAuthor()
    local names = ProjectALife.Names
    local pool = {}
    for _, record in ipairs(World.records()) do
        if record.lifecycle ~= "dead" and names ~= nil and names.of(record) ~= nil then pool[#pool + 1] = record end
    end
    if #pool == 0 then return nil end
    return Notes.authorOf(pool[math.floor(World.random() * #pool) + 1] or pool[1])
end

function Notes.hourly(ctx)
    local slot = Notes.slot()
    local limit = ctx.hours - Notes.num("expireDays") * 24
    local changed = false
    for index = #slot.list, 1, -1 do
        if (tonumber(slot.list[index].hours) or 0) < limit then
            Notes.drop(table.remove(slot.list, index))
            Notes.metrics.expired = Notes.metrics.expired + 1
            changed = true
        end
    end
    if changed then Hub.touch() end
    if ctx.hours - slot.lastHouse < Notes.num("houseEveryHours") then return end
    slot.lastHouse = ctx.hours
    if World.random() >= Notes.num("houseChance") then return end
    local entry = ctx.players[math.floor(World.random() * #ctx.players) + 1]
    if entry == nil then return end
    local author = Notes.randomAuthor()
    if author == nil then return end
    local spot = World.spot(entry, Notes.num("houseMin"), Notes.num("houseMax"), true)
    if spot == nil then return Notes.refuse("no_spot") end
    if Notes.make(spot, author, nil, ctx.hours) ~= nil then Notes.metrics.fromHouse = Notes.metrics.fromHouse + 1 end
end

function Notes.clean()
    local slot = Notes.slot()
    local count = #slot.list
    for index = #slot.list, 1, -1 do Notes.drop(table.remove(slot.list, index)) end
    Hub.touch()
    return count
end

function Notes.admin(action, entry)
    local hours = World.hours()
    if action == "list" then
        local slot = Notes.slot()
        return true, "Notes live: " .. #slot.list
    end
    if action == "force" or action == "stash" then
        local author = Notes.randomAuthor() or { name = "Marcus", friend = "Dale", faction = "" }
        local point = { x = math.floor(entry.x) + 1, y = math.floor(entry.y), z = math.floor(entry.z) }
        local row, note = Notes.make(point, author, action == "stash" and "stash" or nil, hours)
        if row == nil then return false, "Note refused: " .. tostring(note) end
        return true, "Note placed (" .. tostring(row.kind) .. ")" .. (row.stash ~= nil and (" stash at " .. row.stash.x .. "," .. row.stash.y) or "")
    end
    return false, "Unknown notes action"
end

function Notes.walkNeeded() return false end

function Notes.qa()
    local m = Notes.metrics
    return "live=" .. #Notes.slot().list .. " made=" .. m.made .. " stashes=" .. m.stashes .. " death=" .. m.fromDeath
        .. " house=" .. m.fromHouse .. " expired=" .. m.expired .. " refused=" .. m.refused
end

return Notes
