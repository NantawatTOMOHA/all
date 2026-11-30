require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Novelty/Core/ALifeNoveltyCore"
require "ProjectALife/Novelty/Core/ALifeNoveltyWorld"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty
local World = ProjectALife.NoveltyWorld

local Hub = {
    fallback = nil,
    metrics = { hourly = 0, walks = 0, walkSkips = 0, deaths = 0, deathsSeen = 0, faults = 0, saves = 0, debtRetries = 0, debtDone = 0 },
    walkEvery = 120,
    lastFault = nil,
}
ProjectALife.NoveltyHub = Hub

function Hub.reset()
    Hub.fallback = nil
    Hub.metrics = { hourly = 0, walks = 0, walkSkips = 0, deaths = 0, deathsSeen = 0, faults = 0, saves = 0, debtRetries = 0, debtDone = 0 }
    Hub.lastFault = nil
    for _, id in ipairs(Novelty.order) do
        local module = Novelty.modules[id]
        if module ~= nil and type(module.reset) == "function" then module.reset() end
    end
end

function Hub.state()
    local store = World.load()
    if store == nil then
        Hub.fallback = Hub.fallback or { v = 1 }
        store = Hub.fallback
    end
    return store
end

function Hub.slot(name)
    local state = Hub.state()
    if type(state[name]) ~= "table" then state[name] = {} end
    return state[name]
end

function Hub.touch()
    Hub.metrics.saves = Hub.metrics.saves + 1
    World.touch()
end

function Hub.fault(id, err)
    Hub.metrics.faults = Hub.metrics.faults + 1
    Hub.lastFault = tostring(id) .. ": " .. string.sub(tostring(err), 1, 140)
    if Hub.metrics.faults <= 3 then print("[ALIFE-NOVELTY] " .. Hub.lastFault) end
end

function Hub.each(method, ...)
    for _, id in ipairs(Novelty.order) do
        local module = Novelty.modules[id]
        if module ~= nil and type(module[method]) == "function" and Novelty.enabled(id) then
            local ok, err = pcall(module[method], ...)
            if not ok then Hub.fault(id, err) end
        end
    end
end

function Hub.defer(handle)
    if type(handle) ~= "table" then return end
    local debt = Hub.slot("debt")
    debt[#debt + 1] = { id = handle.id, type = handle.type, x = handle.x, y = handle.y, z = handle.z }
    while #debt > 60 do table.remove(debt, 1) end
    Hub.touch()
end

function Hub.release(handle)
    if type(handle) ~= "table" then return true end
    local done, why = World.remove(handle)
    if done then return true end
    Hub.defer(handle)
    return false, why
end

function Hub.retryDebt()
    local debt = Hub.slot("debt")
    if #debt == 0 then return end
    local keep = {}
    for index = 1, #debt do
        Hub.metrics.debtRetries = Hub.metrics.debtRetries + 1
        local done = World.remove(debt[index])
        if done then Hub.metrics.debtDone = Hub.metrics.debtDone + 1 else keep[#keep + 1] = debt[index] end
    end
    if #keep ~= #debt then
        local state = Hub.state()
        state.debt = keep
        Hub.touch()
    end
end

function Hub.context()
    local hours = World.hours()
    return { hours = hours, day = math.floor(hours / 24) + 1, hour = World.hourOfDay(), players = World.players(),
        weather = World.weather() }
end

function Hub.anyEnabled()
    for _, id in ipairs(Novelty.order) do
        if Novelty.enabled(id) and Novelty.modules[id] ~= nil then return true end
    end
    return false
end

function Hub.hourly()
    if not World.authoritative() or not Hub.anyEnabled() then return end
    Hub.metrics.hourly = Hub.metrics.hourly + 1
    local ctx = Hub.context()
    Hub.retryDebt()
    Hub.each("hourly", ctx)
end

function Hub.walkNeeded()
    for _, id in ipairs(Novelty.order) do
        local module = Novelty.modules[id]
        if module ~= nil and type(module.walkNeeded) == "function" and Novelty.enabled(id) and module.walkNeeded() then return true end
    end
    return false
end

function Hub.walk()
    if not World.authoritative() then return end
    if not Hub.walkNeeded() then
        Hub.metrics.walkSkips = Hub.metrics.walkSkips + 1
        return
    end
    Hub.metrics.walks = Hub.metrics.walks + 1
    local ctx = { hours = World.hours(), players = World.players() }
    Hub.each("walk", ctx)
end

function Hub.attacker(shell)
    local result = { cause = "other" }
    pcall(function()
        if type(shell.getAttackedBy) ~= "function" then return end
        local who = shell:getAttackedBy()
        if who == nil or type(instanceof) ~= "function" then return end
        if instanceof(who, "IsoPlayer") then
            result.cause, result.player = "person", who
        elseif instanceof(who, "IsoZombie") then
            if who:hasModData() and who:getModData().ProjectALifeUID ~= nil then result.cause = "person" else result.cause = "zombie" end
        end
    end)
    return result
end

function Hub.friends(record)
    local out = {}
    local memory = type(record) == "table" and record.memory or nil
    if type(memory) ~= "table" or memory.groupId == nil then return out end
    local names = ProjectALife.Names
    for _, other in ipairs(World.records()) do
        local m = other.memory
        if other.uid ~= record.uid and other.lifecycle ~= "dead" and type(m) == "table" and m.groupId == memory.groupId then
            out[#out + 1] = { uid = other.uid, record = other, name = names ~= nil and names.of(other) or nil }
        end
    end
    return out
end

function Hub.cheap()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("audfix_a16_deathcheap") == true
end

function Hub.onDeath(shell)
    if shell == nil then return end
    local cheap = Hub.cheap()
    if not cheap and not Hub.anyEnabled() then return end
    local uid
    if cheap then
        if type(shell.hasModData) == "function" and shell:hasModData() == true then
            local data = shell:getModData()
            if type(data) == "table" then uid = data.ProjectALifeUID end
        end
    else
        pcall(function()
            if shell:hasModData() then uid = shell:getModData().ProjectALifeUID end
        end)
    end
    if type(uid) ~= "string" then return end
    if cheap and not Hub.anyEnabled() then return end
    if not World.authoritative() then return end
    Hub.metrics.deaths = Hub.metrics.deaths + 1
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and registry.read(uid) or nil
    if record == nil then return end
    local names = ProjectALife.Names
    local x, y, z = World.pointOf(shell)
    if x == nil then
        local at = record.worldPosition or {}
        x, y, z = tonumber(at.x), tonumber(at.y), tonumber(at.z) or 0
    end
    if x == nil then return end
    local hit = Hub.attacker(shell)
    local hours = World.hours()
    local fact = {
        uid = uid, record = record, name = names ~= nil and names.of(record) or nil, factionId = record.factionId,
        faction = World.factionLabel(record.factionId), x = x, y = y, z = z or 0, cause = hit.cause, killer = hit.player,
        hours = hours, day = math.floor(hours / 24) + 1, shell = shell,
    }
    Hub.metrics.deathsSeen = Hub.metrics.deathsSeen + 1
    Hub.each("onDeath", fact)
end

function Hub.qaLine()
    local parts = {}
    for _, id in ipairs(Novelty.order) do
        local module = Novelty.modules[id]
        local text = module ~= nil and type(module.qa) == "function" and module.qa() or "absent"
        parts[#parts + 1] = id .. "[" .. (Novelty.enabled(id) and "on" or "off") .. "] " .. tostring(text)
    end
    local m = Hub.metrics
    return "Novelty: hourly=" .. m.hourly .. " walks=" .. m.walks .. " skips=" .. m.walkSkips .. " deaths=" .. m.deaths
        .. " faults=" .. m.faults .. " debt=" .. #(Hub.slot("debt")) .. " | " .. table.concat(parts, " | ")
end

function Hub.cleanAll(reason)
    local total = 0
    for _, id in ipairs(Novelty.order) do
        local module = Novelty.modules[id]
        if module ~= nil and type(module.clean) == "function" then
            local ok, count = pcall(module.clean, reason)
            if ok then total = total + (tonumber(count) or 0) else Hub.fault(id, count) end
        end
    end
    Hub.retryDebt()
    return total
end

Hub.admin = {}

function Hub.admin.reply(Service, player, payload)
    Service.sendReply(player, "adminNoveltyResult", payload)
    return payload.ok == true
end

function Hub.admin.handle(Service, player, args)
    local action = type(args) == "table" and args.action or nil
    local feature = type(args) == "table" and args.feature or nil
    if action == "qa" then
        local line = Hub.qaLine()
        print("[ALIFE-QA] " .. line)
        return Hub.admin.reply(Service, player, { ok = true, action = action, text = line })
    end
    if action == "clean" then
        local count = Hub.cleanAll("admin")
        return Hub.admin.reply(Service, player, { ok = true, action = action, count = count, text = "Novelty cleaned: " .. tostring(count) })
    end
    local module = feature ~= nil and Novelty.modules[feature] or nil
    if module == nil or type(module.admin) ~= "function" then
        return Hub.admin.reply(Service, player, { ok = false, action = tostring(action), text = "Unknown novelty feature" })
    end
    if not Novelty.enabled(feature) then
        return Hub.admin.reply(Service, player, { ok = false, action = tostring(action), text = "Row off: " .. tostring(Novelty.rows[feature]) })
    end
    local entry
    for _, row in ipairs(World.players()) do
        if row.player == player then entry = row end
    end
    entry = entry or World.players()[1]
    if entry == nil then
        return Hub.admin.reply(Service, player, { ok = false, action = tostring(action), text = "No player found" })
    end
    local ok, done, text = pcall(module.admin, action, entry, args)
    if not ok then
        Hub.fault(feature, done)
        return Hub.admin.reply(Service, player, { ok = false, action = tostring(action), text = "Novelty fault" })
    end
    return Hub.admin.reply(Service, player, { ok = done == true, action = tostring(action), text = tostring(text or "") })
end

function Hub.register()
    local handlers = ProjectALife.Handlers
    if handlers == nil then return false end
    handlers.add("EveryHours", "ALifeNoveltyHourly", Hub.hourly)
    handlers.add("OnTick", "ALifeNoveltyWalk", Hub.walk, { every = Hub.walkEvery })
    handlers.add("OnZombieDead", "ALifeNoveltyDeath", Hub.onDeath)
    handlers.add("OnGameStart", "ALifeNoveltyReset", Hub.reset)
    handlers.add("OnServerStarted", "ALifeNoveltyResetServer", Hub.reset)
    handlers.add("OnMainMenuEnter", "ALifeNoveltyResetMenu", Hub.reset)
    return true
end

Hub.register()

return Hub
