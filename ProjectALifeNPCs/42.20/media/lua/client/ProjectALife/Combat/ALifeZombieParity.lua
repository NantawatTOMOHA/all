require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeHordeRelations"
ProjectALife = ProjectALife or {}

-- Zombie hits on NPC shells follow the vanilla player rules (BodyDamage.AddRandomDamageFromZombie,
-- IsoGameCharacter.testDefense, getSurroundingAttackingZombies).
local Parity = {
    rules = {
        noWound = 15, noWoundPerZombie = 10,
        lac = 65, lacPerZombie = 15,
        bite = 85, bitePerZombie = 30,
        side = { noWound = -30, bite = -7, lac = -27 },
        behind = { noWound = -15, bite = -25, lac = -35, crowd = -15 },
        rear = {
            [1] = { side = { 30, 7, 27 }, behind = { 15, 25, 35 } },
            [2] = { side = { 15, 4, 15 }, behind = { 7, 17, 23 } },
        },
        meleeMod = { [1] = -2, [2] = 0, [3] = 1, [4] = 2, [5] = 3, [6] = 4, [7] = 5, [8] = 5, [9] = 6 },
        meleeModTop = 7, meleeModNone = -5,
        defendSkill = 3, defendFitness = 2, defendStrength = 2, defendPerZombie = 5, defendMaxCrowd = 3,
        defendLore = { [1] = -7, [3] = 7 },
        statDefault = 5, dragReachSquared = 0.81,
    },
    metrics = { rolled = 0, none = 0, scratch = 0, laceration = 0, bite = 0, defendRolls = 0, defended = 0,
        dragChecks = 0, dragLoreOff = 0 },
}
ProjectALife.ZombieParity = Parity

function Parity.lore(key, fallback)
    local lore = type(SandboxVars) == "table" and SandboxVars.ZombieLore or nil
    if type(lore) ~= "table" or lore[key] == nil then return fallback end
    return lore[key]
end

function Parity.rearSetting()
    local value = type(SandboxVars) == "table" and tonumber(SandboxVars.RearVulnerability) or nil
    return value or 3
end

function Parity.crawling(zombie)
    if zombie == nil or type(zombie.isCrawling) ~= "function" then return false end
    return zombie:isCrawling() == true
end

function Parity.alive(body)
    if body == nil or type(body.isDead) ~= "function" then return false end
    return body:isDead() ~= true
end

function Parity.attackers(actor, crawlers)
    local horde = ProjectALife.HordeRelations
    if horde == nil or type(horde.bites) ~= "table" then return 0 end
    local count = 0
    local near = type(horde.hitOn) == "function" and horde.hitOn("combat4_vanilla_drag")
    for zombie, bite in pairs(horde.bites) do
        if bite.actor == actor and Parity.alive(zombie) and (crawlers == true or not Parity.crawling(zombie))
                and (not near or Parity.within(actor, zombie, Parity.rules.dragReachSquared)) then
            count = count + 1
        end
    end
    return count
end

function Parity.within(actor, zombie, squared)
    if type(actor.getX) ~= "function" or type(zombie.getX) ~= "function" then return true end
    return (actor:getX() - zombie:getX()) ^ 2 + (actor:getY() - zombie:getY()) ^ 2 < squared
end

function Parity.side(actor, zombie)
    if actor == nil or zombie == nil or type(actor.testDotSide) ~= "function" then return "front" end
    local side = actor:testDotSide(zombie)
    if side == nil then return "front" end
    return string.lower(tostring(side))
end

function Parity.meleeLevel()
    local settings = ProjectALife.BehaviorSettings
    local combat = settings ~= nil and settings.combat or nil
    local level = combat ~= nil and tonumber(combat.meleeSkillLevel) or nil
    return math.floor(math.max(0, math.min(10, level or 2)))
end

function Parity.meleeMod(level)
    local rules = Parity.rules
    if level >= 10 then return rules.meleeModTop end
    return rules.meleeMod[level] or rules.meleeModNone
end

function Parity.stat(actor, key)
    local data = type(actor.getModData) == "function" and actor:getModData() or nil
    local value = type(data) == "table" and tonumber(data[key]) or nil
    if value == nil then value = Parity.rules.statDefault end
    return math.max(0, math.min(10, value))
end

function Parity.cantBite(zombie)
    if zombie == nil or type(zombie.cantBite) ~= "function" then return false end
    return zombie:cantBite() == true
end

function Parity.thresholds(actor, zombie)
    local rules = Parity.rules
    local n = math.max(1, Parity.attackers(actor, false))
    local a = rules.noWound + Parity.meleeMod(Parity.meleeLevel()) - (n - 1) * rules.noWoundPerZombie
    local b = rules.bite - (n - 1) * rules.bitePerZombie
    local l = rules.lac - (n - 1) * rules.lacPerZombie
    local side = Parity.side(actor, zombie)
    local back = side == "behind"
    local flank = side == "left" or side == "right"
    local rear = rules.rear[Parity.rearSetting()]
    if back then
        a, b, l = a + rules.behind.noWound, b + rules.behind.bite, l + rules.behind.lac
        if rear ~= nil then a, b, l = a + rear.behind[1], b + rear.behind[2], l + rear.behind[3] end
        if n > 2 then b, l = b + rules.behind.crowd, l + rules.behind.crowd end
    elseif flank then
        a, b, l = a + rules.side.noWound, b + rules.side.bite, l + rules.side.lac
        if rear ~= nil then a, b, l = a + rear.side[1], b + rear.side[2], l + rear.side[3] end
    end
    return a, l, b, side, n
end

function Parity.wound(actor, zombie)
    if type(ZombRand) ~= "function" or actor == nil then return nil end
    local a, l, b = Parity.thresholds(actor, zombie)
    local metrics = Parity.metrics
    metrics.rolled = metrics.rolled + 1
    local kind = "scratch"
    if ZombRand(100) <= a then
        kind = "none"
    else
        if ZombRand(100) > l then kind = "laceration" end
        if ZombRand(100) > b and not Parity.cantBite(zombie) then kind = "bite" end
    end
    metrics[kind] = (metrics[kind] or 0) + 1
    return kind
end

function Parity.defendChance(actor, zombie)
    local rules = Parity.rules
    if Parity.side(actor, zombie) ~= "front" or Parity.crawling(zombie) then return 0 end
    local n = Parity.attackers(actor, false)
    if n > rules.defendMaxCrowd then return 0 end
    local strength = Parity.stat(actor, "ProjectALifeStrength")
    local chance = rules.defendSkill * Parity.meleeLevel() + rules.defendFitness * strength
        + rules.defendStrength * strength - rules.defendPerZombie * math.max(1, n)
    chance = chance + (rules.defendLore[tonumber(Parity.lore("Strength", 2)) or 2] or 0)
    return math.max(0, chance)
end

function Parity.defends(actor, zombie)
    if type(ZombRand) ~= "function" or actor == nil or zombie == nil then return false end
    local chance = Parity.defendChance(actor, zombie)
    if chance <= 0 then return false end
    local metrics = Parity.metrics
    metrics.defendRolls = metrics.defendRolls + 1
    if ZombRand(100) < chance then
        metrics.defended = metrics.defended + 1
        return true
    end
    return false
end

function Parity.dragCount(actor, landed)
    if landed ~= true then return 0 end
    local metrics = Parity.metrics
    if Parity.lore("ZombiesDragDown", true) == false then
        metrics.dragLoreOff = metrics.dragLoreOff + 1
        return 0
    end
    metrics.dragChecks = metrics.dragChecks + 1
    return Parity.attackers(actor, Parity.lore("ZombiesCrawlersDragDown", false) == true)
end

return Parity
