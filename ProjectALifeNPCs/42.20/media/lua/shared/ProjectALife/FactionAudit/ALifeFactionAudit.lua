require "ProjectALife/FactionAudit/ALifeFactionAuditData"

ProjectALife = ProjectALife or {}

local Audit = { metrics = { members = 0, vetoes = 0, factions = 0, pools = 0 } }
ProjectALife.FactionAudit = Audit

function Audit.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("factionaudit_fixes") == true
end

function Audit.setAll(target, values)
    local changed = 0
    for id, value in pairs(values) do
        if target[id] ~= value then
            target[id] = value
            changed = changed + 1
        end
    end
    return changed
end

function Audit.retarget(pool, from, to)
    local list, found = {}, false
    for entry in string.gmatch(tostring(pool) .. "|", "(.-)|") do
        if entry == from then
            entry = to
            found = true
        end
        if entry ~= "" then list[#list + 1] = entry end
    end
    if not found then return pool, false end
    return table.concat(list, "|"), true
end

function Audit.applyCatalog(loaded)
    local metrics = Audit.metrics
    metrics.members, metrics.vetoes, metrics.factions, metrics.pools = 0, 0, 0, 0
    if not Audit.on() or type(loaded) ~= "table" or type(loaded.npcs) ~= "table" or type(loaded.factions) ~= "table" then return 0 end
    local data = ProjectALife.FactionAuditData
    for id, values in pairs(data.memberHabits) do
        local profile = loaded.npcs[id]
        if type(profile) == "table" then
            profile.moduleOverrides = type(profile.moduleOverrides) == "table" and profile.moduleOverrides or {}
            metrics.members = metrics.members + Audit.setAll(profile.moduleOverrides, values)
        end
    end
    for id, values in pairs(data.memberVeto) do
        local profile = loaded.npcs[id]
        if type(profile) == "table" and type(profile.moduleOverrides) == "table" then
            metrics.vetoes = metrics.vetoes + Audit.setAll(profile.moduleOverrides, values)
        end
    end
    for id, values in pairs(data.factionVeto) do
        local faction = loaded.factions[id]
        if type(faction) == "table" and type(faction.memberModules) == "table" then
            metrics.factions = metrics.factions + Audit.setAll(faction.memberModules, values)
        end
    end
    for id, change in pairs(data.pools) do
        local faction = loaded.factions[id]
        if type(faction) == "table" and type(faction.spawn) == "table" and type(faction.spawn.encounterPool) == "string" then
            local pool, found = Audit.retarget(faction.spawn.encounterPool, change.from, change.to)
            if found then
                faction.spawn.encounterPool = pool
                metrics.pools = metrics.pools + 1
            end
        end
    end
    return metrics.members + metrics.vetoes + metrics.factions + metrics.pools
end

function Audit.qaLine()
    local metrics = Audit.metrics
    return "FactionAudit: on=" .. (Audit.on() and "1" or "0") .. " habits=" .. metrics.members .. " vetoes=" .. metrics.vetoes
        .. " factionVetoes=" .. metrics.factions .. " pools=" .. metrics.pools
end

return Audit
