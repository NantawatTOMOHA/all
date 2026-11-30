require "ProjectALife/Companions/ALifeCompanions"
require "ProjectALife/Companions/ALifeCompanionSheetData"
require "ProjectALife/Companions/ALifeCompanionInventoryServer"

ProjectALife = ProjectALife or {}

local Sheet = { installed = false, diaryMax = ProjectALife.CompanionSheetData.diaryMax, metrics = { built = 0, sent = 0, refused = 0, notes = 0 } }
ProjectALife.CompanionSheetServer = Sheet

Sheet.EMIT_KINDS = {
    companion_recruited = "joined", companion_dismissed = "parted", companion_died = "died",
    companion_relation = "relation", companion_remark = "remark", companion_talk = "talk",
}

function Sheet.companions()
    return ProjectALife.Companions
end

function Sheet.note(uid, entry)
    local c = Sheet.companions()
    if c == nil or type(c.write) ~= "function" or type(uid) ~= "string" or type(entry) ~= "table" then return false end
    entry.h = c.worldHours()
    local limit = Sheet.diaryMax
    local updated = c.write(uid, function(record)
        local diary = type(record.memory.companionDiary) == "table" and record.memory.companionDiary or {}
        diary[#diary + 1] = entry
        while #diary > limit do table.remove(diary, 1) end
        record.memory.companionDiary = diary
    end)
    if updated ~= nil then Sheet.metrics.notes = Sheet.metrics.notes + 1 end
    return updated ~= nil
end

function Sheet.onEmit(name, fields)
    local kind = Sheet.EMIT_KINDS[name]
    if kind == nil or type(fields) ~= "table" or type(fields.uid) ~= "string" then return false end
    if kind == "relation" then
        if type(fields.level) == "string" then Sheet.note(fields.uid, { k = "level", a = fields.level }) end
        return Sheet.note(fields.uid, { k = "deed", a = fields.kind, d = fields.delta })
    end
    if kind == "remark" then return Sheet.note(fields.uid, { k = "remark", a = fields.kind }) end
    return Sheet.note(fields.uid, { k = kind })
end

function Sheet.uidOfShell(shell)
    if shell == nil then return nil end
    local ok, data = pcall(function() return shell:getModData() end)
    if ok and type(data) == "table" and type(data.ProjectALifeUID) == "string" then return data.ProjectALifeUID end
    return nil
end

function Sheet.itemName(item)
    local name = nil
    pcall(function() name = tostring(item:getDisplayName()) end)
    return name
end

function Sheet.weaponFacts(shell, facts)
    local weapons = ProjectALife.Weapons
    if weapons == nil or type(weapons.current) ~= "function" then return end
    local ok, item = pcall(weapons.current, shell)
    if not ok or item == nil then return end
    facts.weapon = Sheet.itemName(item)
    local ranged = false
    local maximum = nil
    pcall(function() maximum = tonumber(item:getMaxAmmo()) end)
    ranged = maximum ~= nil and maximum > 0
    if not ranged then return end
    local loaded = nil
    pcall(function() loaded = tonumber(item:getCurrentAmmoCount()) end)
    facts.ammoLoaded = loaded
    local magazines = ProjectALife.MagazineState
    if magazines ~= nil and type(magazines.reserve) == "function" then
        local slot = type(weapons.slot) == "function" and weapons.slot(item) or nil
        local okReserve, rounds = pcall(magazines.reserve, shell, slot, item)
        if okReserve and type(rounds) == "number" then facts.ammoReserve = rounds end
    end
end

function Sheet.bagName(shell)
    local name = nil
    pcall(function()
        local worn = shell:getWornItems()
        for index = 0, worn:size() - 1 do
            local item = worn:get(index):getItem()
            if name == nil and item ~= nil and instanceof(item, "InventoryContainer") then name = tostring(item:getDisplayName()) end
        end
    end)
    return name
end

function Sheet.gearFacts(shell, facts)
    local inventory = nil
    pcall(function() inventory = shell:getInventory() end)
    if inventory == nil then return end
    pcall(function() facts.items = tonumber(inventory:getItems():size()) end)
    pcall(function() facts.weight = tonumber(inventory:getCapacityWeight()) end)
    facts.bag = Sheet.bagName(shell)
end

function Sheet.build(uid, viewer, wantInventory)
    local c = Sheet.companions()
    local actors = ProjectALife.ActorRegistry
    local record = actors ~= nil and actors.read(uid) or nil
    local entry = c ~= nil and c.entry(record) or nil
    if entry == nil then return nil end
    local state = type(entry.state) == "table" and entry.state or {}
    local facts = { uid = uid }
    local since = tonumber(entry.since)
    if since ~= nil then facts.days = math.max(0, math.floor((c.worldHours() - since) / 24)) end
    facts.pending = state.pending
    facts.cqb = type(state.cqb) == "table" and state.cqb.kind or nil
    facts.anchor = type(state.anchor) == "table" or nil
    facts.light = state.light
    local shell = c.shellOf(uid)
    if shell ~= nil then
        Sheet.weaponFacts(shell, facts)
        Sheet.gearFacts(shell, facts)
        local inventory = ProjectALife.CompanionInventoryServer
        local rules = ProjectALife.CompanionInventory
        if wantInventory == true and inventory ~= nil and rules.enabled() then
            local owner, admin = inventory.access(viewer, entry)
            facts.inv = inventory.snapshot(shell, owner or admin)
        end
    end
    local diary = type(record.memory) == "table" and record.memory.companionDiary or nil
    if type(diary) == "table" and #diary > 0 then
        local copy = {}
        for index, row in ipairs(diary) do copy[index] = { k = row.k, a = row.a, d = row.d, h = row.h } end
        facts.diary = copy
    end
    Sheet.metrics.built = Sheet.metrics.built + 1
    return facts
end

function Sheet.send(player, args)
    local c = Sheet.companions()
    if c == nil or not ProjectALife.CompanionSheetData.enabled() then
        Sheet.metrics.refused = Sheet.metrics.refused + 1
        return false
    end
    c.sendRoster(player)
    local uid = type(args) == "table" and args.uid or nil
    if type(uid) ~= "string" or uid == "" or uid == "all" then return true end
    local actors = ProjectALife.ActorRegistry
    local entry = c.entry(actors ~= nil and actors.read(uid) or nil)
    local inventory = ProjectALife.CompanionInventoryServer
    local owner, admin, mate = false, false, false
    if entry ~= nil and inventory ~= nil then owner, admin, mate = inventory.access(player, entry) end
    if entry == nil or not (owner or (args.inv == true and (admin or mate))) then
        Sheet.metrics.refused = Sheet.metrics.refused + 1
        return false
    end
    local facts = Sheet.build(uid, player, args.inv == true)
    if facts == nil then return false end
    if not owner then facts.diary = nil end
    Sheet.metrics.sent = Sheet.metrics.sent + 1
    return c.reply(player, "companionSheet", { uid = uid, sheet = facts })
end

function Sheet.install()
    local c = Sheet.companions()
    if c == nil or Sheet.installed then return false end
    Sheet.installed = true
    local baseHandle, baseEmit, basePickup = c.handle, c.emit, c.pickupNear
    c.handle = function(command, player, args)
        if command == "companionSheet" then return Sheet.send(player, args) end
        return baseHandle(command, player, args)
    end
    c.emit = function(name, fields)
        baseEmit(name, fields)
        pcall(Sheet.onEmit, name, fields)
    end
    c.pickupNear = function(shell, state)
        local item = basePickup(shell, state)
        if item ~= nil then pcall(function() Sheet.note(Sheet.uidOfShell(shell), { k = "found", a = Sheet.itemName(item) }) end) end
        return item
    end
    return true
end

Sheet.install()

return Sheet
