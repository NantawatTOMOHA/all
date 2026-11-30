ProjectALife = ProjectALife or {}

local Contacts = {
    mem = {},
    cache = {},
    metrics = { added = 0, updated = 0, capped = 0, removed = 0, cleared = 0, rejected = 0, marked = 0, markFailed = 0, synced = 0, touched = 0 },
}
ProjectALife.Contacts = Contacts

Contacts.numbers = { cap = 60, nameMax = 48, textMax = 120, noteMax = 160, roleMax = 40, factionMax = 48 }

function Contacts.enabled()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("talk5_contacts")
end

function Contacts.remoteClient()
    return type(isClient) == "function" and isClient() == true
end

function Contacts.localPlayer()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function Contacts.keyOf(player)
    if player == nil then player = Contacts.localPlayer() end
    if player == nil then return "local" end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.playerKey) == "function" then
        local key = speech.playerKey(player)
        if key ~= nil then return tostring(key) end
    end
    if type(player.getUsername) == "function" then
        local name = player:getUsername()
        if name ~= nil then return tostring(name) end
    end
    return "local"
end

function Contacts.clean(value, limit)
    if type(value) ~= "string" then return "" end
    value = string.gsub(value, "<[^>]*>", "")
    value = string.gsub(value, "%s+", " ")
    value = string.gsub(value, "^%s+", "")
    value = string.gsub(value, "%s+$", "")
    if #value > limit then value = string.sub(value, 1, limit) end
    return value
end

function Contacts.clock()
    local clock = { day = 1, hour = 0, minute = 0 }
    local time = type(getGameTime) == "function" and getGameTime() or nil
    if time == nil then return clock end
    if type(time.getNightsSurvived) == "function" then clock.day = math.floor(tonumber(time:getNightsSurvived()) or 0) + 1 end
    if type(time.getHour) == "function" then clock.hour = math.floor(tonumber(time:getHour()) or 0) end
    if type(time.getMinutes) == "function" then clock.minute = math.floor(tonumber(time:getMinutes()) or 0) end
    return clock
end

function Contacts.dirty()
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function Contacts.root()
    if not Contacts.remoteClient() then
        local persistence = ProjectALife.Persistence
        if persistence ~= nil and type(persistence.bucket) == "function" then
            local bucket = persistence.bucket("contacts", { byKey = {} })
            if type(bucket) == "table" then
                bucket.byKey = type(bucket.byKey) == "table" and bucket.byKey or {}
                return bucket.byKey, true
            end
        end
        return Contacts.mem, true
    end
    return Contacts.cache, false
end

function Contacts.book(player, create)
    local root, authoritative = Contacts.root()
    local key = Contacts.keyOf(player)
    local book = root[key]
    if type(book) ~= "table" or type(book.list) ~= "table" then
        if create ~= true then return nil, key, authoritative end
        book = { list = {} }
        root[key] = book
    end
    return book, key, authoritative
end

function Contacts.idOf(args)
    if type(args) ~= "table" then return nil end
    if args.uid ~= nil and tostring(args.uid) ~= "" then return "u:" .. string.sub(tostring(args.uid), 1, 80) end
    local name = string.lower(Contacts.clean(args.name, Contacts.numbers.nameMax))
    if name == "" then return nil end
    return "n:" .. name .. "|" .. string.lower(Contacts.clean(args.faction, Contacts.numbers.factionMax))
end

function Contacts.number(value)
    value = tonumber(value)
    if value == nil then return nil end
    return math.floor(value)
end

function Contacts.cleanHome(home)
    if type(home) ~= "table" then return nil end
    local out = { text = Contacts.clean(home.text, Contacts.numbers.textMax), kind = Contacts.clean(home.kind, 16),
        town = Contacts.clean(home.town, Contacts.numbers.nameMax) }
    out.x, out.y, out.z = Contacts.number(home.x), Contacts.number(home.y), Contacts.number(home.z)
    if out.x ~= nil and out.y ~= nil and out.z == nil then out.z = 0 end
    if out.x == nil or out.y == nil then out.x, out.y, out.z = nil, nil, nil end
    if out.text == "" and out.x == nil then return nil end
    return out
end

function Contacts.cleanSeen(seen)
    if type(seen) ~= "table" then return nil end
    local out = { text = Contacts.clean(seen.text, Contacts.numbers.textMax) }
    local clock = Contacts.clock()
    out.day = Contacts.number(seen.day) or clock.day
    out.hour = Contacts.number(seen.hour) or clock.hour
    out.minute = Contacts.number(seen.minute) or clock.minute
    out.x, out.y, out.z = Contacts.number(seen.x), Contacts.number(seen.y), Contacts.number(seen.z)
    return out
end

function Contacts.cleanRep(rep)
    if type(rep) ~= "table" then return nil end
    return { level = Contacts.number(rep.level) or 0, stance = Contacts.clean(rep.stance, 12), tag = Contacts.clean(rep.tag, 24) }
end

function Contacts.find(book, id)
    for index = 1, #book.list do
        if book.list[index].id == id then return book.list[index], index end
    end
    return nil, nil
end

function Contacts.copy(entry)
    local out = {}
    for key, value in pairs(entry) do
        if type(value) == "table" then
            local inner = {}
            for innerKey, innerValue in pairs(value) do inner[innerKey] = innerValue end
            out[key] = inner
        else
            out[key] = value
        end
    end
    return out
end

function Contacts.list(player)
    local book = Contacts.book(player, false)
    local out = {}
    if book == nil then return out end
    for index = 1, #book.list do out[index] = Contacts.copy(book.list[index]) end
    return out
end

function Contacts.count(player)
    local book = Contacts.book(player, false)
    return book ~= nil and #book.list or 0
end

function Contacts.get(id, player)
    local book = Contacts.book(player, false)
    if book == nil or id == nil then return nil end
    local entry = Contacts.find(book, tostring(id))
    return entry ~= nil and Contacts.copy(entry) or nil
end

function Contacts.add(args, player)
    if not Contacts.enabled() then return false, "off" end
    if type(args) ~= "table" then Contacts.metrics.rejected = Contacts.metrics.rejected + 1; return false, "bad_entry" end
    local id = Contacts.idOf(args)
    if id == nil then Contacts.metrics.rejected = Contacts.metrics.rejected + 1; return false, "no_name" end
    local book, key, authoritative = Contacts.book(player, true)
    if not authoritative then return false, "server_only" end
    local clock = Contacts.clock()
    local existing, index = Contacts.find(book, id)
    local entry = existing
    local status = "updated"
    if entry == nil then
        entry = { id = id, added = { day = clock.day, hour = clock.hour, minute = clock.minute }, source = Contacts.clean(args.source, 12) }
        status = "added"
    else
        table.remove(book.list, index)
    end
    if args.uid ~= nil and tostring(args.uid) ~= "" then entry.uid = string.sub(tostring(args.uid), 1, 80) end
    local name = Contacts.clean(args.name, Contacts.numbers.nameMax)
    if name ~= "" then entry.name = name end
    entry.name = entry.name or "Someone"
    local faction = Contacts.clean(args.faction, Contacts.numbers.factionMax)
    if faction ~= "" then entry.faction = faction end
    local factionId = Contacts.clean(args.factionId, Contacts.numbers.factionMax)
    if factionId ~= "" then entry.factionId = factionId end
    local role = Contacts.clean(args.role, Contacts.numbers.roleMax)
    if role ~= "" then entry.role = role end
    local home = Contacts.cleanHome(args.home)
    if home ~= nil then entry.home = home end
    entry.seen = Contacts.cleanSeen(args.seen) or entry.seen or Contacts.cleanSeen({})
    local rep = Contacts.cleanRep(args.rep)
    if rep ~= nil then entry.rep = rep end
    local note = Contacts.clean(args.notes, Contacts.numbers.noteMax)
    if note ~= "" then entry.notes = note end
    if args.source ~= nil and entry.source == nil then entry.source = Contacts.clean(args.source, 12) end
    table.insert(book.list, 1, entry)
    while #book.list > Contacts.numbers.cap do
        table.remove(book.list)
        Contacts.metrics.capped = Contacts.metrics.capped + 1
    end
    Contacts.metrics[status] = Contacts.metrics[status] + 1
    Contacts.dirty()
    Contacts.sync(player)
    return status, Contacts.copy(entry)
end

function Contacts.touch(uid, seen, rep, player)
    if not Contacts.enabled() or uid == nil then return false end
    local book, key, authoritative = Contacts.book(player, false)
    if book == nil or not authoritative then return false end
    local entry, index = Contacts.find(book, "u:" .. string.sub(tostring(uid), 1, 80))
    if entry == nil then return false end
    entry.seen = Contacts.cleanSeen(seen) or entry.seen
    local clean = Contacts.cleanRep(rep)
    if clean ~= nil then entry.rep = clean end
    if index > 1 then
        table.remove(book.list, index)
        table.insert(book.list, 1, entry)
    end
    Contacts.metrics.touched = Contacts.metrics.touched + 1
    Contacts.dirty()
    Contacts.sync(player)
    return true
end

function Contacts.setNote(id, text, player)
    local book, key, authoritative = Contacts.book(player, false)
    if book == nil or not authoritative then return false end
    local entry = Contacts.find(book, tostring(id))
    if entry == nil then return false end
    local note = Contacts.clean(text, Contacts.numbers.noteMax)
    entry.notes = note ~= "" and note or nil
    Contacts.dirty()
    Contacts.sync(player)
    return true
end

function Contacts.remove(id, player)
    if id == nil then return false, "no_id" end
    if Contacts.remoteClient() then
        if type(sendClientCommand) ~= "function" then return false, "no_channel" end
        sendClientCommand(player or Contacts.localPlayer(), "ProjectALife", "talk5Contacts", { op = "remove", id = tostring(id) })
        return true, "sent"
    end
    local book = Contacts.book(player, false)
    if book == nil then return false, "no_contact" end
    local entry, index = Contacts.find(book, tostring(id))
    if entry == nil then return false, "no_contact" end
    table.remove(book.list, index)
    Contacts.metrics.removed = Contacts.metrics.removed + 1
    Contacts.dirty()
    Contacts.sync(player)
    return true
end

function Contacts.clear(player)
    if Contacts.remoteClient() then
        if type(sendClientCommand) ~= "function" then return 0, "no_channel" end
        sendClientCommand(player or Contacts.localPlayer(), "ProjectALife", "talk5Contacts", { op = "clear" })
        return 0, "sent"
    end
    local book = Contacts.book(player, false)
    if book == nil then return 0 end
    local count = #book.list
    book.list = {}
    Contacts.metrics.cleared = Contacts.metrics.cleared + count
    Contacts.dirty()
    Contacts.sync(player)
    return count
end

function Contacts.sync(player)
    if type(isServer) ~= "function" or isServer() ~= true or type(sendServerCommand) ~= "function" or player == nil then return false end
    sendServerCommand(player, "ProjectALife", "contactsSync", { list = Contacts.list(player) })
    Contacts.metrics.synced = Contacts.metrics.synced + 1
    return true
end

function Contacts.onSync(args, player)
    if type(args) ~= "table" or type(args.list) ~= "table" then return false end
    local key = Contacts.keyOf(player)
    local list = {}
    for index = 1, math.min(#args.list, Contacts.numbers.cap) do
        if type(args.list[index]) == "table" then list[#list + 1] = args.list[index] end
    end
    Contacts.cache[key] = { list = list }
    return true
end

function Contacts.markHome(id, player)
    local entry = Contacts.get(id, player)
    if entry == nil then return false, "no_contact" end
    local home = entry.home
    if type(home) ~= "table" or home.x == nil or home.y == nil then
        Contacts.metrics.markFailed = Contacts.metrics.markFailed + 1
        return false, "no_coords"
    end
    local client = ProjectALife.SafehouseClient
    if client == nil or type(client.mark) ~= "function" then
        Contacts.metrics.markFailed = Contacts.metrics.markFailed + 1
        return false, "no_map"
    end
    local label = home.kind ~= nil and home.kind ~= "" and string.upper(string.sub(home.kind, 1, 1)) .. string.sub(home.kind, 2) or "Home"
    if home.town ~= nil and home.town ~= "" then label = label .. " near " .. home.town end
    local ok = client.mark({ x = home.x, y = home.y, name = label, uid = entry.uid, npc = entry.name, faction = entry.faction }, player or Contacts.localPlayer())
    if ok ~= true then
        Contacts.metrics.markFailed = Contacts.metrics.markFailed + 1
        return false, "map_closed"
    end
    local book = Contacts.book(player, false)
    local stored = book ~= nil and Contacts.find(book, tostring(id)) or nil
    if stored ~= nil then stored.marked = true end
    Contacts.metrics.marked = Contacts.metrics.marked + 1
    return true
end

function Contacts.reset()
    Contacts.mem, Contacts.cache = {}, {}
    for name in pairs(Contacts.metrics) do Contacts.metrics[name] = 0 end
    return true
end

return Contacts
