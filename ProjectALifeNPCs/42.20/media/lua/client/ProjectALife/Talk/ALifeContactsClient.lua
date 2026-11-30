require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeContacts"
require "ProjectALife/Talk/ALifeTalk5Home"
require "ProjectALife/Admin/ALifeAdminActions"
require "ProjectALife/Admin/ALifeAdminClientActions"

ProjectALife = ProjectALife or {}

local K = { seeded = {}, requested = false }
ProjectALife.ContactsClient = K

local Contacts = ProjectALife.Contacts

function K.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or command ~= "contactsSync" then return end
    if Contacts.onSync(args, Contacts.localPlayer()) then K.seed() end
end

function K.request()
    if K.requested or not Contacts.remoteClient() or type(sendClientCommand) ~= "function" then return false end
    local player = Contacts.localPlayer()
    if player == nil then return false end
    K.requested = true
    sendClientCommand(player, "ProjectALife", "talk5Contacts", { op = "sync" })
    return true
end

function K.label(home)
    local label = home.kind ~= nil and home.kind ~= "" and string.upper(string.sub(home.kind, 1, 1)) .. string.sub(home.kind, 2) or "Home"
    if home.town ~= nil and home.town ~= "" then label = label .. " near " .. home.town end
    return label
end

function K.seed()
    if not ProjectALife.Talk5Home.on("talk5_fieldradio") then return 0 end
    local data = ProjectALife.FieldRadioData
    if data == nil or type(data.addContact) ~= "function" or type(data.contacts) ~= "table" then return 0 end
    local list = Contacts.list(nil)
    local added = 0
    for index = #list, 1, -1 do
        local entry = list[index]
        local home = entry.home
        if K.seeded[entry.id] ~= true and type(home) == "table" and home.x ~= nil and home.y ~= nil then
            K.seeded[entry.id] = true
            if data.addContact({ x = home.x, y = home.y, name = K.label(home), npc = entry.name, uid = entry.uid, faction = entry.faction }, entry.marked == true) then
                local row = data.contacts[1]
                if type(row) == "table" and type(entry.seen) == "table" then
                    row.day, row.hour, row.minute = entry.seen.day, entry.seen.hour, entry.seen.minute
                end
                added = added + 1
            end
        end
    end
    return added
end

function K.reset()
    K.seeded, K.requested = {}, false
end

function K.onStart()
    K.request()
    K.seed()
end

function K.counters()
    local out = {}
    for name, value in pairs(Contacts.metrics) do out["contacts." .. name] = value end
    for name, value in pairs(ProjectALife.Talk5Home.metrics) do out["home." .. name] = value end
    local server = ProjectALife.Talk5HomeServer
    if server ~= nil and type(server.counters) == "function" then out = server.counters() end
    out["contacts.count"] = Contacts.count(nil)
    return out
end

function K.report()
    local names = {}
    for name in pairs(K.counters()) do names[#names + 1] = name end
    table.sort(names)
    local counters = K.counters()
    for _, name in ipairs(names) do print("[ALIFE-TALK5] " .. name .. "=" .. tostring(counters[name])) end
    return #names
end

function K.listAll()
    local list = Contacts.list(nil)
    print("[ALIFE-TALK5] contacts " .. tostring(#list))
    for index, entry in ipairs(list) do
        local home = type(entry.home) == "table" and entry.home.text or "no home"
        print("[ALIFE-TALK5] " .. tostring(index) .. " " .. tostring(entry.name) .. " | " .. tostring(entry.faction) .. " | " .. tostring(entry.role) .. " | " .. tostring(home))
    end
    return #list
end

function K.register()
    if not ProjectALife.Talk5Home.on("talk5_admin") then return 0 end
    local Actions, Handlers = ProjectALife.AdminActions, ProjectALife.AdminClientActions.handlers
    Actions.add("tools", "talk5.contacts.list", "Contacts list", "Print your saved contacts to the console", "safe", "client",
        { client = "talk5ContactsList", section = "logging", keywords = "contacts list home where do you live talk" })
    Actions.add("tools", "talk5.contacts.counters", "Contacts counters", "Print the contact and home answer counters", "safe", "client",
        { client = "talk5ContactsCounters", section = "logging", keywords = "contacts counters qa home talk" })
    Actions.add("tools", "talk5.contacts.clear", "Clear my contacts", "Remove every saved contact", "caution", "client",
        { client = "talk5ContactsClear", section = "logging", keywords = "contacts clear reset talk",
            confirm = "Remove every saved contact?", riskNote = "Only your own contact list. NPCs keep their homes." })
    Handlers.talk5ContactsList = function() return K.listAll() >= 0 end
    Handlers.talk5ContactsCounters = function() return K.report() > 0 end
    Handlers.talk5ContactsClear = function()
        Contacts.clear(nil)
        K.seeded = {}
        return true
    end
    return 3
end

K.register()

if type(Events) == "table" then
    if Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then Events.OnServerCommand.Add(K.onServerCommand) end
    if Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then Events.OnGameStart.Add(K.onStart) end
    if Events.OnMainMenuEnter ~= nil and type(Events.OnMainMenuEnter.Add) == "function" then Events.OnMainMenuEnter.Add(K.reset) end
end

return K
