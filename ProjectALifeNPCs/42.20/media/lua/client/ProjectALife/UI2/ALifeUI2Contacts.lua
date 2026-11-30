require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local C = { providers = {}, cap = 60, version = 0, merged = nil, mergedVersion = -1 }
ProjectALife.UI2Contacts = C

function C.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("journalui_journal") == true
end

function C.hours()
    if type(getGameTime) ~= "function" then return 0 end
    local time = getGameTime()
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function C.store()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(player.getModData) ~= "function" then return nil end
    local data = player:getModData()
    if type(data) ~= "table" then return nil end
    if type(data.ProjectALifeContacts) ~= "table" then data.ProjectALifeContacts = {} end
    return data.ProjectALifeContacts
end

function C.factionName(record)
    local catalog = ProjectALife.Catalog
    if catalog == nil or type(catalog.faction) ~= "function" or type(record) ~= "table" then return "" end
    local identity = ProjectALife.Identity
    if identity ~= nil and identity.hide() then return "" end
    local faction = catalog.faction(record.factionId)
    local name = faction ~= nil and faction.general ~= nil and faction.general.name or nil
    if type(name) ~= "string" then return "" end
    return ProjectALife.Text.ui(name)
end

function C.find(rows, uid)
    for index = 1, #rows do
        if rows[index].uid == uid then return rows[index] end
    end
    return nil
end

function C.native()
    local source = ProjectALife.Contacts
    if source == nil or type(source.list) ~= "function" then return nil end
    if type(source.enabled) == "function" and source.enabled() ~= true then return nil end
    return source
end

function C.tag(tag)
    local Text = ProjectALife.Text
    if tag == "acquaintance" then return Text.ui("Acquaintance") end
    if tag == "known" then return Text.ui("Known") end
    if tag == "trusted" then return Text.ui("Trusted") end
    if tag == "friend" then return Text.ui("Friend") end
    if tag == "ally" then return Text.ui("Ally") end
    return Text.ui("Stranger")
end

function C.fromEntry(entry)
    local Text = ProjectALife.Text
    local seen = type(entry.seen) == "table" and entry.seen or {}
    local home = type(entry.home) == "table" and entry.home or nil
    local row = { uid = entry.id, name = entry.name, faction = entry.faction or "", id = entry.id, native = true,
        last = ((tonumber(seen.day) or 1) - 1) * 24 + (tonumber(seen.hour) or 0), lines = {}, canMark = home ~= nil and home.x ~= nil and home.y ~= nil }
    local lines = row.lines
    if type(entry.role) == "string" and entry.role ~= "" then lines[#lines + 1] = { label = Text.ui("Role"), text = entry.role } end
    if type(entry.rep) == "table" then lines[#lines + 1] = { label = Text.ui("Standing"), text = C.tag(entry.rep.tag) } end
    if home ~= nil and home.text ~= nil then lines[#lines + 1] = { label = Text.ui("Home"), text = home.text } end
    if seen.text ~= nil then lines[#lines + 1] = { label = Text.ui("Last seen"), text = seen.text } end
    if type(entry.notes) == "string" and entry.notes ~= "" then lines[#lines + 1] = { label = Text.ui("Notes"), text = entry.notes } end
    return row
end

function C.markHome(row)
    local source = C.native()
    if source == nil or row == nil or type(source.markHome) ~= "function" then return nil end
    local ok, reason = source.markHome(row.id)
    local Text = ProjectALife.Text
    if ok == true then return Text.ui("Pinned on the map") end
    if reason == "map_closed" or reason == "no_map" then return Text.ui("Open the map first") end
    return Text.ui("No place to pin")
end

function C.note(panel, record)
    if C.native() ~= nil then return false end
    local name = panel ~= nil and panel.npcName or nil
    if type(name) ~= "string" or name == "" or panel.uid == nil then return false end
    local rows = C.store()
    if rows == nil then return false end
    local uid = tostring(panel.uid)
    local now = C.hours()
    local row = C.find(rows, uid)
    if row == nil then
        row = { uid = uid, name = name, first = now, talks = 0 }
        rows[#rows + 1] = row
    end
    row.name, row.last, row.talks = name, now, (row.talks or 0) + 1
    row.faction = C.factionName(record)
    if #rows > C.cap then
        local oldest = 1
        for index = 2, #rows do
            if (rows[index].last or 0) < (rows[oldest].last or 0) then oldest = index end
        end
        table.remove(rows, oldest)
    end
    C.version = C.version + 1
    return true
end

function C.provide(fn)
    if type(fn) ~= "function" then return false end
    C.providers[#C.providers + 1] = fn
    C.version = C.version + 1
    return true
end

function C.rows()
    local source = C.native()
    if source ~= nil then
        local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
        if C.nativeRows ~= nil and now - (C.nativeAt or -1e9) < 1000 and now >= (C.nativeAt or 0) then return C.nativeRows end
        local list = {}
        for _, entry in ipairs(source.list() or {}) do
            if type(entry) == "table" and entry.id ~= nil and type(entry.name) == "string" then list[#list + 1] = C.fromEntry(entry) end
        end
        C.nativeRows, C.nativeAt = list, now
        return list
    end
    if C.merged ~= nil and C.mergedVersion == C.version then return C.merged end
    local list, seen = {}, {}
    local own = C.store() or {}
    for index = 1, #own do
        local row = own[index]
        if type(row) == "table" and row.uid ~= nil and not seen[row.uid] then
            seen[row.uid] = true
            list[#list + 1] = row
        end
    end
    for index = 1, #C.providers do
        local ok, extra = pcall(C.providers[index])
        if ok and type(extra) == "table" then
            for _, row in ipairs(extra) do
                if type(row) == "table" and row.uid ~= nil and not seen[row.uid] then
                    seen[row.uid] = true
                    list[#list + 1] = row
                end
            end
        end
    end
    table.sort(list, function(a, b) return (a.last or 0) > (b.last or 0) end)
    C.merged, C.mergedVersion = list, C.version
    return list
end

function C.day(row)
    return math.floor((tonumber(row.last) or 0) / 24) + 1
end

function C.reset()
    C.merged, C.mergedVersion = nil, -1
    C.nativeRows, C.nativeAt = nil, nil
    C.version = C.version + 1
end

if type(Events) == "table" and Events.OnGameStart ~= nil then Events.OnGameStart.Add(C.reset) end

return C
