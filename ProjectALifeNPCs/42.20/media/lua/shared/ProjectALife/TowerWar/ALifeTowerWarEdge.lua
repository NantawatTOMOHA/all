require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/TowerWar/ALifeTowerWarData"
require "ProjectALife/TowerWar/ALifeTowerWarLooks"

ProjectALife = ProjectALife or {}

local Edge = {
    cueAt = {},
    metrics = { refused = 0, fiesta = 0, intruders = 0, kept = 0, cues = 0, muted = 0, beds = 0, dressed = 0 },
}
ProjectALife.TowerWarEdge = Edge

function Edge.on(name)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("towerwar_master") ~= true then return false end
    return lab.enabled(name) == true
end

function Edge.explicitOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("quickspawn_explicit_bypass") == true
end

function Edge.towerId(id)
    return ProjectALife.TowerWarData.isTowerId(id)
end

function Edge.held(memory)
    if type(memory) ~= "table" then return false end
    return memory.captive ~= nil or memory.hostage ~= nil or memory.companion ~= nil or memory.companionKept ~= nil
end

function Edge.actor(record)
    if type(record) ~= "table" or not Edge.towerId(record.factionId) then return false end
    if Edge.held(record.memory) then return false end
    return Edge.on("towerwar_kos")
end

function Edge.pair(source, target)
    if type(source) ~= "table" or type(target) ~= "table" then return false end
    if source.factionId == target.factionId then return false end
    if not Edge.towerId(source.factionId) or not Edge.towerId(target.factionId) then return false end
    if Edge.held(source.memory) or Edge.held(target.memory) then return false end
    return Edge.on("towerwar_kos")
end

function Edge.inZone(x, y, margin)
    local foot = ProjectALife.TowerWarData.tower.foot
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    margin = tonumber(margin) or 0
    return x >= foot.x1 - margin and x < foot.x2 + 1 + margin and y >= foot.y1 - margin and y < foot.y2 + 1 + margin
end

function Edge.prefixed(value, prefix)
    return type(value) == "string" and string.sub(value, 1, #prefix) == prefix
end

function Edge.passes(job)
    if type(job) ~= "table" then return false end
    if job.encounterId == "towerwar" or Edge.towerId(job.factionId) then return true end
    for _, prefix in ipairs(ProjectALife.TowerWarData.war.passPrefixes) do
        if Edge.prefixed(job.requestId, prefix) or Edge.prefixed(job.groupId, prefix) then return true end
    end
    return false
end

function Edge.gateJob(job)
    return type(job) == "table" and not Edge.passes(job)
end

function Edge.refuses(position, options)
    if type(options) ~= "table" or options.towerGate ~= true or type(position) ~= "table" then return false end
    if not Edge.inZone(position.x, position.y, ProjectALife.TowerWarData.war.zoneMargin) then return false end
    if not Edge.on("towerwar_exclusive") then return false end
    Edge.metrics.refused = Edge.metrics.refused + 1
    return true
end

function Edge.fiestaBlocked(item)
    if type(item) ~= "table" or item.type ~= "spawn" then return false end
    if not Edge.inZone(item.x, item.y, ProjectALife.TowerWarData.war.fiestaMargin) then return false end
    if not Edge.on("towerwar_exclusive") then return false end
    Edge.metrics.fiesta = Edge.metrics.fiesta + 1
    return true
end

function Edge.intruder(record)
    if type(record) ~= "table" or record.lifecycle == "dead" or Edge.towerId(record.factionId) then return false end
    local at = record.worldPosition
    if type(at) ~= "table" or not Edge.inZone(at.x, at.y, ProjectALife.TowerWarData.war.zoneMargin) then return false end
    local memory = type(record.memory) == "table" and record.memory or {}
    if Edge.held(memory) or memory.supportRole ~= nil or memory.ending ~= nil or memory.endingRole ~= nil then return false end
    if memory.visitor ~= nil or memory.playerBase ~= nil or memory.mission ~= nil then return false end
    if memory.explicitSpawn == true and Edge.explicitOn() then return false end
    if Edge.passes({ groupId = memory.groupId, encounterId = memory.encounterKind }) then return false end
    return true
end

function Edge.kitKey(key, index)
    local looks = ProjectALife.TowerWarLooks
    local kit = looks ~= nil and looks.gearKey(key, tonumber(index) or 0) or nil
    if kit == nil then
        local loadout = ProjectALife.TowerWarData.gear.loadout[key]
        kit = loadout ~= nil and loadout[tonumber(index) or 0] or nil
    end
    if kit == nil or not Edge.on("towerwar_gear") then return nil end
    return kit
end

function Edge.lookKit(key, index)
    local kit = Edge.kitKey(key, index)
    if kit == nil then return nil end
    return ProjectALife.TowerWarData.gear.lookAs[kit] or kit
end

function Edge.dress(profile, spec, index)
    local gear = ProjectALife.TowerWarData.gear
    local kitKey = type(spec) == "table" and Edge.kitKey(spec.key, index) or nil
    local looks = ProjectALife.TowerWarLooks
    local kit = nil
    if kitKey ~= nil then kit = looks ~= nil and looks.kitDef(kitKey) or gear.kits[kitKey] end
    if kit == nil or type(profile) ~= "table" then return false end
    local tierName = spec.role == "raider" and "holding" or "assault"
    local tier = gear.tiers[tierName]
    if looks ~= nil and looks.late() then
        tier = { mags = looks.settings.lateMags[tierName], rounds = tier.rounds, damageReduction = tier.damageReduction }
    end
    local options = ProjectALife.Options
    local main = kit.main
    if options ~= nil and type(options.weaponFor) == "function" then main = options.weaponFor(kit.main) end
    profile.general = type(profile.general) == "table" and profile.general or {}
    profile.weapons = type(profile.weapons) == "table" and profile.weapons or {}
    profile.ammo = type(profile.ammo) == "table" and profile.ammo or {}
    profile.weapons.primary = main
    profile.weapons.secondary = "none"
    profile.weapons.melee = gear.melee
    profile.ammo.secondary = 0
    if kit.mags == true or main ~= kit.main then
        profile.general.ammoMode = "magazines"
        profile.general.primaryMagazines = tier.mags
        profile.ammo.primary = tier.mags
    else
        profile.general.ammoMode = "rounds"
        profile.general.primaryMagazines = nil
        profile.ammo.primary = tier.rounds
    end
    if kit.attach ~= nil and main == kit.main then
        profile.weaponAttachments = type(profile.weaponAttachments) == "table" and profile.weaponAttachments or {}
        profile.weaponAttachments[main] = kit.attach
    end
    local reduction = tonumber(profile.general.damageReduction) or 0
    if reduction < tier.damageReduction then profile.general.damageReduction = tier.damageReduction end
    profile.general.outfitPinned = true
    profile.general.towerKit = kitKey
    Edge.metrics.dressed = Edge.metrics.dressed + 1
    return true
end

function Edge.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Edge.shellRecord(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    if type(shell.hasModData) == "function" and shell:hasModData() ~= true then return nil end
    local data = shell:getModData()
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    local registry = ProjectALife.ActorRegistry
    if uid == nil or registry == nil or type(registry.peek) ~= "function" then return nil end
    return registry.peek(uid)
end

function Edge.listener(shell)
    if type(getSpecificPlayer) ~= "function" then return nil end
    local player = getSpecificPlayer(0)
    if player == nil or type(player.getX) ~= "function" or type(shell.getX) ~= "function" then return nil end
    local dx, dy = player:getX() - shell:getX(), player:getY() - shell:getY()
    local dz = math.abs(math.floor(player:getZ()) - math.floor(shell:getZ()))
    return math.sqrt(dx * dx + dy * dy), dz
end

function Edge.shotKind(weapon)
    local name = ""
    if weapon ~= nil and type(weapon.getFullType) == "function" then
        local ok, value = pcall(weapon.getFullType, weapon)
        if ok and type(value) == "string" then name = string.lower(value) end
    end
    if string.find(name, "shotgun", 1, true) then return "shotgun" end
    if string.find(name, "js5", 1, true) or string.find(name, "smg", 1, true) or name == "base.assaultrifle" then return "auto" end
    if string.find(name, "rifle", 1, true) then return "rifle" end
    return "other"
end

function Edge.shot(shell, weapon, report, brass)
    if shell == nil or not Edge.on("towerwar_gunsfx") then return report, brass end
    local record = Edge.shellRecord(shell)
    if record == nil or not Edge.towerId(record.factionId) then return report, brass end
    local distance, dz = Edge.listener(shell)
    if distance == nil then return report, brass end
    local war = ProjectALife.TowerWarData.war
    local now = Edge.nowMs()
    local budget = ProjectALife.SoundBudget
    if budget ~= nil and type(budget.bedDue) == "function" then
        local bed = budget.bedDue(now)
        if bed ~= nil then
            Edge.metrics.beds = Edge.metrics.beds + 1
            return bed, nil
        end
    end
    if dz < 1 and distance <= war.sfxNearTiles then
        Edge.metrics.kept = Edge.metrics.kept + 1
        if distance > war.brassTiles then brass = nil end
        return report, brass
    end
    local floor = math.floor(shell:getZ())
    if now < (Edge.cueAt[floor] or 0) then
        Edge.metrics.muted = Edge.metrics.muted + 1
        return nil, nil
    end
    Edge.cueAt[floor] = now + war.sfxFloorCueMs
    Edge.metrics.cues = Edge.metrics.cues + 1
    return war.cues[Edge.shotKind(weapon)] or war.cues.other, nil
end

function Edge.line()
    local m = Edge.metrics
    return string.format("edge refused=%d fiesta=%d intruders=%d dressed=%d sfx kept=%d cues=%d muted=%d beds=%d",
        m.refused, m.fiesta, m.intruders, m.dressed, m.kept, m.cues, m.muted, m.beds)
end

return Edge
