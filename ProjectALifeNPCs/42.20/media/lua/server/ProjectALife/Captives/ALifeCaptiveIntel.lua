require "ProjectALife/Captives/ALifeCaptives"
require "ProjectALife/Outposts/ALifeOutpostPresets"
require "ProjectALife/Outposts/ALifeOutpostRegistry"
require "ProjectALife/Records/ALifeFactionSpawnRules"

ProjectALife = ProjectALife or {}

if ProjectALife.CaptiveIntel ~= nil then return ProjectALife.CaptiveIntel end

local C = ProjectALife.Captives
local D = ProjectALife.CaptivesData

local Intel = { name = "ProjectALifeCaptives.v1", metrics = { tried = 0, marked = 0, generated = 0, none = 0, cooled = 0, capped = 0, busy = 0, failed = 0 } }
ProjectALife.CaptiveIntel = Intel

function Intel.store()
    if Intel.storage ~= nil then return Intel.storage end
    local data
    if type(Intel.adapter) == "function" then
        data = Intel.adapter(Intel.name)
    elseif type(ModData) == "table" and type(ModData.getOrCreate) == "function" then
        data = ModData.getOrCreate(Intel.name)
    end
    if type(data) ~= "table" then return nil end
    data.cool = type(data.cool) == "table" and data.cool or {}
    data.revealed = type(data.revealed) == "table" and data.revealed or {}
    data.generated = type(data.generated) == "table" and data.generated or {}
    Intel.storage = data
    return data
end

function Intel.reset()
    Intel.storage = nil
end

function Intel.factionName(factionId)
    local catalog = ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    local name = faction ~= nil and type(faction.general) == "table" and faction.general.name or nil
    if type(name) ~= "string" or name == "" then return "Camp" end
    return string.sub(name, 1, D.limits.maxNameLen)
end

function Intel.accept(factionId)
    local rules = ProjectALife.FactionSpawnRules
    local catalog = ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    if rules == nil or faction == nil then return nil end
    return function(preset)
        return rules.holdsGround(faction, preset) == true and rules.seatAllows(faction, preset.id) == true
    end
end

function Intel.raidOnly(factionId)
    local late = ProjectALife.LateFactions
    return late ~= nil and type(late.raidOnly) == "function" and late.raidOnly(factionId) == true
end

function Intel.canHold(factionId)
    if Intel.raidOnly(factionId) then return false end
    local accept = Intel.accept(factionId)
    local presets = ProjectALife.OutpostPresets
    if accept == nil or presets == nil then return false end
    for _, preset in ipairs(presets.list) do
        if preset.placeholder ~= true and preset.manualOnly ~= true and accept(preset) then return true end
    end
    return false
end

function Intel.sitesOf(factionId)
    local registry = ProjectALife.OutpostRegistry
    local out = {}
    if registry == nil or type(registry.list) ~= "function" then return out end
    for _, site in ipairs(registry.list()) do
        if site.factionId == factionId and site.state ~= "expired" and tonumber(site.x) ~= nil then out[#out + 1] = site end
    end
    return out
end

function Intel.nearest(list, player, seen)
    local px, py = player:getX(), player:getY()
    local best, bestD
    for _, site in ipairs(list) do
        if seen == nil or seen[site.id] == nil then
            local d = (site.x - px) ^ 2 + (site.y - py) ^ 2
            if bestD == nil or d < bestD then best, bestD = site, d end
        end
    end
    return best
end

function Intel.generatedCount(store)
    local registry = ProjectALife.OutpostRegistry
    local count = 0
    for id in pairs(store.generated) do
        local site = registry ~= nil and registry.read(id) or nil
        if site ~= nil and site.state ~= "expired" then count = count + 1 else store.generated[id] = nil end
    end
    return count
end

function Intel.remember(store, key, siteId, hours)
    local seen = type(store.revealed[key]) == "table" and store.revealed[key] or {}
    store.revealed[key] = seen
    seen[siteId] = hours
    local count = 0
    for _ in pairs(seen) do count = count + 1 end
    if count > D.intel.revealedKeep then
        local oldest, oldestAt
        for id, at in pairs(seen) do
            if oldestAt == nil or at < oldestAt then oldest, oldestAt = id, at end
        end
        if oldest ~= nil then seen[oldest] = nil end
    end
end

function Intel.mark(player, site, factionId)
    local marker = { x = site.x, y = site.y, name = Intel.factionName(factionId) .. " outpost" }
    if type(isServer) == "function" and isServer() == true then
        if type(sendServerCommand) == "function" then pcall(sendServerCommand, player, "ProjectALife", "havenMarker", marker) end
        return true
    end
    local client = ProjectALife.SafehouseClient
    if client ~= nil and type(client.mark) == "function" then
        client.mark(marker, player)
        return true
    end
    return false
end

function Intel.finish(key, factionId, site, why)
    local store = Intel.store()
    if store == nil then return false end
    local hours = C.hours()
    local player = C.playerByKey(key)
    if site == nil then
        Intel.metrics.failed = Intel.metrics.failed + 1
        store.cool[factionId] = hours - D.intel.cooldownHours + 6
        if player ~= nil then C.send(player, "captiveResult", { act = "intel", ok = false, reason = "nosite", detail = tostring(why) }) end
        return false
    end
    store.generated[site.id] = hours
    Intel.remember(store, key, site.id, hours)
    Intel.metrics.generated = Intel.metrics.generated + 1
    if player ~= nil then Intel.mark(player, site, factionId) end
    return true
end

function Intel.attempt(player, record)
    Intel.metrics.tried = Intel.metrics.tried + 1
    local store = Intel.store()
    local factionId = record.factionId
    if store == nil or factionId == nil then return "none" end
    local hours = C.hours()
    local key = C.keyOf(player)
    local cooled = store.cool[factionId]
    local existing = Intel.nearest(Intel.sitesOf(factionId), player, store.revealed[key])
    if existing ~= nil then
        Intel.remember(store, key, existing.id, hours)
        Intel.mark(player, existing, factionId)
        Intel.metrics.marked = Intel.metrics.marked + 1
        return "marked"
    end
    if #Intel.sitesOf(factionId) > 0 then return "known" end
    if cooled ~= nil and hours - cooled < D.intel.cooldownHours then
        Intel.metrics.cooled = Intel.metrics.cooled + 1
        return "cooldown"
    end
    if not Intel.canHold(factionId) then
        Intel.metrics.none = Intel.metrics.none + 1
        return "none"
    end
    if Intel.generatedCount(store) >= D.intel.globalCap then
        Intel.metrics.capped = Intel.metrics.capped + 1
        return "cap"
    end
    local director = ProjectALife.OutpostDirector
    if director == nil or type(director.requestFor) ~= "function" then return "busy" end
    local job, why = director.requestFor({ factionId = factionId, player = player, accept = Intel.accept(factionId),
        onDone = function(_, site, reason) Intel.finish(key, factionId, site, reason) end })
    if job == nil then
        Intel.metrics.busy = Intel.metrics.busy + 1
        return "busy", why
    end
    store.cool[factionId] = hours
    return "pending"
end

function Intel.talkChance(cap)
    local base = D.intel.base[cap.group] or D.intel.base.civ
    local value = base + (tonumber(cap.mood) or 0) * D.intel.moodScale
    if value > D.intel.cap then value = D.intel.cap end
    return value
end

function Intel.strength(player)
    if type(Perks) ~= "table" or Perks.Strength == nil or player == nil or type(player.getPerkLevel) ~= "function" then return 0 end
    return tonumber(player:getPerkLevel(Perks.Strength)) or 0
end

function Intel.armed(player)
    if player == nil or type(player.getPrimaryHandItem) ~= "function" or type(instanceof) ~= "function" then return false end
    local item = player:getPrimaryHandItem()
    return item ~= nil and instanceof(item, "HandWeapon") == true
end

function Intel.forceChance(player, cap)
    local f = D.intel.force
    local value = f.base + Intel.strength(player) * f.perStrength + (Intel.armed(player) and f.armed or 0)
        - (f.resolve[cap.group] or 0)
    if value > f.cap then value = f.cap end
    if value < f.floor then value = f.floor end
    return value
end

function Intel.outcomeKind(outcome)
    if outcome == "marked" or outcome == "pending" then return "hit" end
    if outcome == "none" then return "none" end
    if outcome == "known" then return "done" end
    return "miss"
end

function Intel.spent(outcome)
    return outcome == "marked" or outcome == "pending" or outcome == "none" or outcome == "known"
end

return Intel
