ProjectALife = ProjectALife or {}

local CV = {
    settings = {
        scanTiles = 6,
        groupCount = 3,
        hordeCount = 5,
        lowAmmoShare = 0.25,
        lowAmmoMinimum = 4,
        allyRadius = 12,
        coverMeRadius = 8,
        coverMeChance = 50,
        zombieCloseTiles = 1.6,
    },
    metrics = { said = 0, skipped = 0 },
}
ProjectALife.CombatVoice = CV

function CV.say(shell, event, options)
    local voice = ProjectALife.Voice
    if shell == nil or type(event) ~= "string" or voice == nil or type(voice.play) ~= "function" then return false end
    local ok, played = pcall(voice.play, shell, event, options)
    if ok and played == true then
        CV.metrics.said = CV.metrics.said + 1
        CV.metrics[event] = (CV.metrics[event] or 0) + 1
        return true
    end
    CV.metrics.skipped = CV.metrics.skipped + 1
    return false
end

function CV.roll(chance)
    if type(ZombRand) == "function" then return ZombRand(100) < chance end
    return chance >= 50
end

function CV.kindOf(body)
    local combat = ProjectALife.Combat
    if body == nil or combat == nil or type(combat.kindOf) ~= "function" then return nil end
    local ok, kind = pcall(combat.kindOf, body)
    if ok then return kind end
    return nil
end

function CV.zombiesNear(shell, tiles)
    local combat = ProjectALife.Combat
    if shell == nil or combat == nil or type(combat.footZombies) ~= "function" then return 0 end
    local ok, list = pcall(combat.footZombies, shell, tiles or CV.settings.scanTiles)
    if ok and type(list) == "table" then return #list end
    return 0
end

function CV.contactEvent(shell, threatKind)
    if threatKind == "player" then return "CONTACT_PLAYER" end
    if threatKind ~= "zombie" then return "CONTACT_HOSTILE" end
    local count = CV.zombiesNear(shell, CV.settings.scanTiles)
    if count >= CV.settings.hordeCount then return "HORDE_SPOTTED" end
    if count >= CV.settings.groupCount then return "MULTIPLE_CONTACTS" end
    return "CONTACT_INFECTED"
end

function CV.kill(shell, target)
    if CV.kindOf(target) == "zombie" then return CV.say(shell, "INFECTED_DOWN") end
    return CV.say(shell, "KILL_CONFIRMED")
end

function CV.hit(shell, target)
    local kind = CV.kindOf(target)
    if kind == nil or kind == "zombie" then return false end
    return CV.say(shell, "HIT_CONFIRMED")
end

function CV.ammo(shell, weapon, aim)
    if type(aim) ~= "table" or weapon == nil then return false end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.currentAmmo) ~= "function" or type(weapon.getMaxAmmo) ~= "function" then return false end
    local current = tonumber(combat.currentAmmo(weapon)) or 0
    local maximum = tonumber(weapon:getMaxAmmo()) or 0
    if maximum < CV.settings.lowAmmoMinimum or current <= 0 or current > maximum * CV.settings.lowAmmoShare then
        if current > maximum * CV.settings.lowAmmoShare then aim.lowAmmoSaid = nil end
        return false
    end
    if aim.lowAmmoSaid == true then return false end
    aim.lowAmmoSaid = true
    return CV.say(shell, "LOW_AMMO")
end

function CV.melee(shell, target, aim, distance)
    if type(aim) ~= "table" or target == nil or aim.meleeVoiced == target then return false end
    aim.meleeVoiced = target
    local kind = CV.kindOf(target)
    if kind == "zombie" then
        if (tonumber(distance) or 99) > CV.settings.zombieCloseTiles then return false end
        return CV.say(shell, "ZOMBIE_CLOSE")
    end
    if kind == nil then return false end
    return CV.say(shell, "MELEE_ENGAGE")
end

function CV.cover(shell, disengage)
    return CV.say(shell, "TAKING_COVER", { context = { disengage = disengage == true } })
end

function CV.groupOf(shell)
    local registry = ProjectALife.ActorRegistry
    if shell == nil or registry == nil or type(shell.getModData) ~= "function" then return nil, nil end
    local okData, data = pcall(shell.getModData, shell)
    local uid = okData and type(data) == "table" and data.ProjectALifeUID or nil
    if uid == nil then return nil, nil end
    local record = (registry.peek or registry.read)(tostring(uid))
    local memory = type(record) == "table" and record.memory or nil
    return type(memory) == "table" and memory.groupId or nil, tostring(uid)
end

function CV.mates(shell, radius)
    local tactics = ProjectALife.SquadTactics
    if shell == nil or tactics == nil or type(tactics.livingMembers) ~= "function" then return 0, {} end
    local groupId, uid = CV.groupOf(shell)
    if groupId == nil then return 0, {} end
    local ok, count, list = pcall(tactics.livingMembers, groupId, uid, shell:getX(), shell:getY(), radius)
    if not ok or type(list) ~= "table" then return 0, {} end
    return tonumber(count) or #list, list
end

function CV.reload(shell)
    local count = CV.mates(shell, CV.settings.coverMeRadius)
    if count > 0 and CV.roll(CV.settings.coverMeChance) and CV.say(shell, "COVER_ME") then return true end
    return CV.say(shell, "RELOAD")
end

function CV.allyHit(victim)
    local count, list = CV.mates(victim, CV.settings.allyRadius)
    if count <= 0 then return false end
    for _, entry in ipairs(list) do
        if type(entry) == "table" and entry.shell ~= nil and entry.shell ~= victim then
            return CV.say(entry.shell, "ALLY_HIT")
        end
    end
    return false
end

function CV.leaderDown(shells, successorShell)
    if type(shells) ~= "table" then return false end
    for _, shell in ipairs(shells) do
        if shell ~= nil and shell ~= successorShell then return CV.say(shell, "LEADER_DOWN", { urgent = true }) end
    end
    return false
end

return CV
