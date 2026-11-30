require "ProjectALife/Evolution/ALifeEvolutionLive"

ProjectALife = ProjectALife or {}

local Loot = {
    adapters = {},
    worthWindowMs = 0,
    worthCount = 0,
    metrics = { events = 0, refused = 0, worn = 0, worthAsked = 0, worthSkipped = 0, worthFree = 0, noActor = 0 },
}
ProjectALife.EvolutionLoot = Loot

Loot.worthPerSecond = 6
Loot.worthRetryMs = 120000

function Loot.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Loot.ask(object, method, ...)
    if object == nil or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if ok then return value end
    return nil
end

function Loot.actorOf(shell)
    if type(Loot.adapters.actorOf) == "function" then return Loot.adapters.actorOf(shell) end
    local executor, registry = ProjectALife.Executor, ProjectALife.ActorRegistry
    if type(executor) ~= "table" or type(executor.byShell) ~= "table" or type(registry) ~= "table" then return nil end
    local uid = executor.byShell[shell]
    if uid == nil or type(registry.peek) ~= "function" then return nil end
    return registry.peek(uid)
end

function Loot.group(actor)
    local evolution, plus = ProjectALife.Evolution, ProjectALife.EvolutionPlus
    if evolution == nil or plus == nil or type(actor) ~= "table" or not evolution.on() then return nil end
    return evolution.groupOf(actor)
end

function Loot.classify(item)
    local plus, data = ProjectALife.EvolutionPlus, ProjectALife.EvolutionData
    if type(Loot.adapters.classify) == "function" then return Loot.adapters.classify(item) end
    local id = Loot.ask(item, "getFullType")
    if type(id) ~= "string" or string.find(string.lower(id), "projectalife", 1, true) ~= nil then return nil end
    if data.guns[id] ~= nil then return "gun", id end
    if plus.meleeTier(id) ~= nil then return "tool", id end
    if plus.calOfAmmoItem(id) ~= nil then return "ammo", id end
    local isBag, isClothing = false, false
    pcall(function()
        isBag = instanceof(item, "InventoryContainer")
        isClothing = instanceof(item, "Clothing")
    end)
    if isBag then return "bag", id end
    if isClothing then return "cloth", id end
    local scavenging = ProjectALife.Scavenging
    if scavenging ~= nil and type(scavenging.foundEventFor) == "function" then
        local text = string.lower(id)
        local found = scavenging.foundEventFor(text)
        if found == "FOUND_MEDICINE" then return "med", id end
        if found == "FOUND_FOOD" or found == "FOUND_WATER" then return "food", id end
    end
    return nil
end

function Loot.record(actor, spec)
    local evolution, plus, live = ProjectALife.Evolution, ProjectALife.EvolutionPlus, ProjectALife.EvolutionLive
    if not plus.on("evo2_liveloot") then return false, "off" end
    local evo, squad = Loot.group(actor)
    if evo == nil then return false, "no_record" end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    spec.by = spec.by or tostring(memory.identitySeed or actor.uid or "")
    spec.season = spec.season or plus.season(actor)
    local hours = live.worldHours()
    local ok, why = false, "mutation_failed"
    local edited = live.edit(squad, function(q)
        if type(q.evo) == "table" then ok, why = plus.absorb(evolution, q, q.evo, spec, hours) end
    end, actor)
    if not edited then return false, why end
    if ok then Loot.metrics.events = Loot.metrics.events + 1 else Loot.metrics.refused = Loot.metrics.refused + 1 end
    return ok, why
end

function Loot.roundsOf(item)
    local weapons = ProjectALife.Weapons
    if type(weapons) == "table" and type(weapons.ammoValue) == "function" then
        local ok, value = pcall(weapons.ammoValue, item)
        if ok and tonumber(value) ~= nil and value > 0 then return math.floor(value) end
    end
    local data, plus = ProjectALife.EvolutionData, ProjectALife.EvolutionPlus
    local cal = plus.calOfAmmoItem(Loot.ask(item, "getFullType"))
    local row = cal ~= nil and data.calibres[cal] or nil
    return row ~= nil and row.pickup[1] or 0
end

function Loot.onTransfer(shell, item, credited)
    local actor = Loot.actorOf(shell)
    if actor == nil then
        Loot.metrics.noActor = Loot.metrics.noActor + 1
        return false
    end
    local kind, id = Loot.classify(item)
    if kind == nil then return false end
    local spec = { kind = kind, item = id }
    if kind == "ammo" then spec.rounds = Loot.roundsOf(item) end
    if kind == "cloth" then spec.location = Loot.ask(item, "getBodyLocation") end
    return Loot.record(actor, spec)
end

function Loot.bodyData(body)
    if body == nil or type(body.getModData) ~= "function" then return nil end
    local data = Loot.ask(body, "getModData")
    return type(data) == "table" and data or nil
end

function Loot.wornSet(body)
    local set = {}
    local list = Loot.ask(body, "getWornItems")
    local size = list ~= nil and tonumber(Loot.ask(list, "size")) or 0
    for index = 0, size - 1 do
        local worn = Loot.ask(list, "get", index)
        local item = worn ~= nil and Loot.ask(worn, "getItem") or nil
        if item ~= nil then set[item] = true end
    end
    return set
end

function Loot.zombieNear(x, y, radius, now)
    if type(Loot.adapters.zombieNear) == "function" then return Loot.adapters.zombieNear(x, y, radius, now) == true end
    local perception = ProjectALife.Perception
    if type(perception) ~= "table" or type(perception.snapshotFor) ~= "function" then return false end
    local snapshot = perception.snapshotFor(now)
    local rows = type(snapshot) == "table" and snapshot.bodies or nil
    if type(rows) ~= "table" then return false end
    local limit = radius * radius
    for index = 1, #rows do
        local row = rows[index]
        if row.x ~= nil and (row.x - x) ^ 2 + (row.y - y) ^ 2 <= limit then return true end
    end
    return false
end

function Loot.clothValue(actor, item, body, worn)
    local plus = ProjectALife.EvolutionPlus
    if not plus.on("evo2_taste") then return nil end
    local evo = Loot.group(actor)
    if evo == nil then return nil end
    if worn then return 0 end
    local id = Loot.ask(item, "getFullType")
    if type(id) ~= "string" then return 0 end
    local wanted, score = plus.wants(evo, id, plus.season(actor), Loot.ask(item, "getBodyLocation"))
    if not wanted then return 0 end
    return math.max(1, math.floor(score))
end

function Loot.takeWorn(actor, shell, body, container)
    local plus, data = ProjectALife.EvolutionPlus, ProjectALife.EvolutionData
    if not plus.on("evo2_taste") then return 0 end
    local evo = Loot.group(actor)
    if evo == nil or container == nil then return 0 end
    local now = Loot.nowMs()
    local bx, by = Loot.ask(body, "getX"), Loot.ask(body, "getY")
    if bx ~= nil and Loot.zombieNear(bx, by, 5, now) then return 0 end
    local info = Loot.bodyData(body)
    local taken = info ~= nil and type(info.ProjectALifeEvoTaken) == "table" and info.ProjectALifeEvoTaken or {}
    local worn = Loot.wornSet(body)
    local items = Loot.ask(container, "getItems")
    local total = items ~= nil and tonumber(Loot.ask(items, "size")) or 0
    local season = plus.season(actor)
    local best = {}
    for index = 0, math.min(total, 96) - 1 do
        local item = Loot.ask(items, "get", index)
        if item ~= nil and worn[item] == true then
            local id = Loot.ask(item, "getFullType")
            if type(id) == "string" and taken[id] ~= true and Loot.classify(item) == "cloth" then
                local wanted, score, slot = plus.wants(evo, id, season, Loot.ask(item, "getBodyLocation"))
                if wanted then best[#best + 1] = { id = id, score = score, slot = slot, location = Loot.ask(item, "getBodyLocation") } end
            end
        end
    end
    table.sort(best, function(a, b) return a.score > b.score end)
    local count = 0
    for _, entry in ipairs(best) do
        if count >= data.v2.wornPerSearch then break end
        local ok = Loot.record(actor, { kind = "cloth", item = entry.id, location = entry.location, force = true })
        if ok then
            count = count + 1
            taken[entry.id] = true
            Loot.metrics.worn = Loot.metrics.worn + 1
            plus.bump("wornTaken")
        end
    end
    if count > 0 and info ~= nil then info.ProjectALifeEvoTaken = taken end
    return count
end

function Loot.worth(actor, shell, body, now)
    local plus = ProjectALife.EvolutionPlus
    if not plus.on("evo2_taste") then return true end
    local evo = Loot.group(actor)
    if evo == nil then return true end
    local info = Loot.bodyData(body)
    if info == nil then return true end
    now = tonumber(now) or Loot.nowMs()
    local season = plus.season(actor)
    local key = tostring(season) .. ":" .. tostring(evo.rev) .. ":" .. tostring(evo.dry == true)
    local cache = info.ProjectALifeEvoWorth
    if type(cache) == "table" and cache.key == key and (cache.worth == true or now < (cache.untilMs or 0)) then
        return cache.worth == true
    end
    if now - Loot.worthWindowMs >= 1000 then Loot.worthWindowMs, Loot.worthCount = now, 0 end
    if Loot.worthCount >= Loot.worthPerSecond then
        Loot.metrics.worthFree = Loot.metrics.worthFree + 1
        return true
    end
    Loot.worthCount = Loot.worthCount + 1
    Loot.metrics.worthAsked = Loot.metrics.worthAsked + 1
    local container = Loot.ask(body, "getContainer")
    local items = container ~= nil and Loot.ask(container, "getItems") or nil
    local total = items ~= nil and tonumber(Loot.ask(items, "size")) or 0
    local bodyLoot = ProjectALife.BodyLoot
    local worn = Loot.wornSet(body)
    local taken = type(info.ProjectALifeEvoTaken) == "table" and info.ProjectALifeEvoTaken or {}
    local worthy = false
    for index = 0, math.min(total, 96) - 1 do
        local item = Loot.ask(items, "get", index)
        if item ~= nil then
            if worn[item] == true then
                local id = Loot.ask(item, "getFullType")
                if type(id) == "string" and taken[id] ~= true and Loot.classify(item) == "cloth"
                        and plus.wants(evo, id, season, Loot.ask(item, "getBodyLocation")) then
                    worthy = true
                end
            elseif type(bodyLoot) == "table" and type(bodyLoot.valueOf) == "function" then
                local ok, value = pcall(bodyLoot.valueOf, item, shell, actor, body)
                if ok and (tonumber(value) or 0) > 0 then worthy = true end
            else
                worthy = true
            end
        end
        if worthy then break end
    end
    info.ProjectALifeEvoWorth = { key = key, worth = worthy, untilMs = now + Loot.worthRetryMs }
    if not worthy then Loot.metrics.worthSkipped = Loot.metrics.worthSkipped + 1 end
    return worthy
end

return Loot
