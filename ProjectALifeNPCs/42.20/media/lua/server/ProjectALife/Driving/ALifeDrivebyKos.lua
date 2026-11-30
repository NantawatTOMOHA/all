require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.DrivebyKos then return ProjectALife.DrivebyKos end

local K = { refusal = "driveby_no_kos_faction", metrics = { asked = 0, eligible = 0, notHostile = 0, notKos = 0, refused = 0 } }
ProjectALife.DrivebyKos = K

function K.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("drivebykos_only") == true
end

function K.actorFor(faction)
    local id = tostring(faction.id)
    return { uid = "drivebykos:" .. id, factionId = faction.id,
        memory = { encounterKind = "drive_by", groupId = "drivebykos:" .. id } }
end

function K.hostile(faction, actor, player)
    local relations = ProjectALife.Relations
    if relations ~= nil and type(relations.hostileToPlayer) == "function" then
        local ok, answer = pcall(relations.hostileToPlayer, actor, player)
        return ok and answer == true
    end
    local rules = ProjectALife.FactionSpawnRules
    return rules ~= nil and rules.hostile(faction) == true
end

function K.kos(actor, player)
    local warning = ProjectALife.ModuleWarning
    if warning == nil or type(warning.kosFor) ~= "function" then return false end
    local ok, answer = pcall(warning.kosFor, actor, player)
    return ok and answer == true
end

function K.eligible(faction, player)
    if type(faction) ~= "table" or faction.id == nil then return false end
    K.metrics.asked = K.metrics.asked + 1
    local actor = K.actorFor(faction)
    if not K.hostile(faction, actor, player) then
        K.metrics.notHostile = K.metrics.notHostile + 1
        return false
    end
    if not K.kos(actor, player) then
        K.metrics.notKos = K.metrics.notKos + 1
        return false
    end
    K.metrics.eligible = K.metrics.eligible + 1
    return true
end

function K.filter(player)
    return function(faction) return K.eligible(faction, player) end
end

function K.applies(definitionId)
    return definitionId == "drive_by" and K.on()
end

function K.poolEmpty(rules, catalog, player)
    local rows = rules.pickList(catalog, "drive_by", true, nil, nil, nil, K.filter(player))
    return #rows == 0
end

function K.refuse()
    K.metrics.refused = K.metrics.refused + 1
    return K.refusal
end

return K
