require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Compat/ALifeCompatRegistry"
require "ProjectALife/Compat/ALifeCompanionDogsAdapter"

local Registry = ProjectALife.CompatRegistry
local Adapter = ProjectALife.CompanionDogsAdapter
if Adapter.combatLoaded then return Adapter end
Adapter.combatLoaded = true

Adapter.zombieHealth = 1.8
Adapter.scratchAbove = 70
Adapter.lowParts = { 10, 11, 12, 13, 14, 15, 16 }
Adapter.partCount = 17
Adapter.panicMargin = 0.01
Adapter.reach = { melee = 3, ranged = 40, unowned = 60 }
Adapter.gaps = { bite = 1000, hit = 400, forget = 60000 }
Adapter.rates = { bite = { at = {}, writes = 0 }, hit = { at = {}, writes = 0 } }
Adapter.weaponCache = { items = {}, count = 0, max = 128 }

function Adapter.mult(name)
    return Adapter.number(name, 0.1, 2.0)
end

function Adapter.zombieReference()
    local health = ProjectALife.Health
    local value = type(health) == "table" and type(health.settings) == "table" and tonumber(health.settings.fireZombieHealth) or nil
    if value == nil or value <= 0 then return Adapter.zombieHealth end
    return value
end

function Adapter.reduction(z)
    local hd = ProjectALife.HumanDamage
    if type(hd) ~= "table" or type(hd.reductionOf) ~= "function" then return 0 end
    local percent = tonumber(hd.reductionOf(z)) or 0
    return math.max(0, math.min(90, percent)) / 100
end

function Adapter.isDown(z)
    local combat = ProjectALife.Combat
    if type(combat) == "table" and type(combat.targetIsDown) == "function" then
        local ok, down = pcall(combat.targetIsDown, z)
        if ok then return down == true end
    end
    return Registry.ask(z, "isOnFloor") == true or Registry.ask(z, "isKnockedDown") == true
end

function Adapter.armorRoll(z, amount)
    local armor = ProjectALife.Armor
    if type(armor) ~= "table" or type(armor.reduce) ~= "function" then return nil end
    if type(armor.enabled) == "function" and not armor.enabled() then return nil end
    if type(armor.dressed) == "function" and not armor.dressed(z) then return nil end
    local kind = "bite"
    if ZombRand(100) > Adapter.scratchAbove then kind = "scratch" end
    local part
    if Adapter.isDown(z) then part = ZombRand(Adapter.partCount)
    else part = Adapter.lowParts[ZombRand(#Adapter.lowParts) + 1] end
    local damage, outcome = armor.reduce(z, part, kind, amount)
    return { damage = damage, outcome = outcome }
end

function Adapter.landBite(CD, animal, z, rawBefore, trueBefore)
    local sim = ProjectALife.ShellSimulation
    if rawBefore == nil or type(sim) ~= "table" or type(sim.setHealth) ~= "function" then return false end
    if z:isDead() then return false end
    local after = tonumber(z:getHealth())
    if after == nil or after >= rawBefore - 0.0001 then return false end
    local ratio = sim.maximumFor(z) / Adapter.zombieReference()
    local dealt = (rawBefore - after) * ratio * Adapter.mult("NpcDamageMult") * (1 - Adapter.reduction(z))
    local okRoll, strike = pcall(Adapter.armorRoll, z, dealt)
    if not okRoll then strike = nil end
    local health = ProjectALife.Health
    local base = trueBefore or rawBefore
    if strike ~= nil and strike.outcome == "blocked" then
        z:setHealth(rawBefore)
        if type(health) == "table" and type(health.onDamage) == "function" then
            health.onDamage(animal, z, "body", base, sim.maximumFor(z), nil, nil, nil, true)
        end
        return true
    end
    if strike ~= nil and tonumber(strike.damage) ~= nil then dealt = tonumber(strike.damage) end
    local remaining = math.max(0, base - dealt)
    if remaining <= 0 and not (type(CD.breedCanKill) == "function" and CD.breedCanKill(animal)) then
        remaining = (tonumber(CD.SUBLETHAL_HEALTH_FLOOR) or 0.1) * ratio
    end
    sim.setHealth(z, remaining)
    Adapter.metrics.bites = Adapter.metrics.bites + 1
    if remaining > 0 and type(health) == "table" and type(health.onDamage) == "function" then
        health.onDamage(animal, z, "body", remaining, sim.maximumFor(z))
    end
    if remaining <= 0 then z:Kill(animal) end
    return true
end

function Adapter.floorFraction()
    if Adapter.option("CanDieByNPC") == true then return 0 end
    return Adapter.threshold()
end

function Adapter.spared(CD, target)
    if Adapter.option("CanDieByNPC") == true then return false end
    if not (CD.isDog(target) and CD.isCompanion(target)) then return false end
    return Adapter.atThreshold(CD, target) or Adapter.panicking(CD, target)
end

function Adapter.thresholdStatus(CD, dog)
    local full = tonumber(CD.PANIC_TIER3_FRAC) or 1
    local goal = full
    local panicAt = type(CD.breedPanicThreshold) == "function" and CD.breedPanicThreshold(dog) or math.huge
    if tonumber(Adapter.option("ThresholdStatus")) == 1 and panicAt ~= math.huge and panicAt + Adapter.panicMargin < full then
        goal = panicAt + Adapter.panicMargin
    end
    local d = CD.data(dog)
    local calm = type(CD.petCalm) == "function" and (tonumber(CD.petCalm(dog)) or 0) or 0
    local raw = (d.stress or 0) + (d.combatStress or 0) - calm
    if raw < goal then CD.addCombatStress(dog, goal - raw) end
end

function Adapter.damageDog(CD, shell, dog, weapon)
    local hd, sim = ProjectALife.HumanDamage, ProjectALife.ShellSimulation
    if type(hd) ~= "table" or type(sim) ~= "table" or dog:isDead() then return false end
    local points = hd.scaled(hd.points(weapon, 1), hd.outputOf(shell), 0)
    local pool = sim.standardHealth() / sim.healthScale()
    if pool <= 0 then return false end
    local base = Adapter.maxHealth(CD, dog)
    local before = dog:getHealth()
    local after = math.max(Adapter.floorFraction() * base, before - base * points / pool / Adapter.mult("NpcDefenseMult"))
    if after < before then
        dog:setIsInvincible(false)
        local ok = pcall(dog.setHealth, dog, after)
        dog:setIsInvincible(true)
        if not ok then return false end
    end
    if Adapter.atThreshold(CD, dog) then
        Adapter.thresholdStatus(CD, dog)
    elseif type(CD.effectiveCombatStress) == "function" then
        CD.addCombatStress(dog, CD.effectiveCombatStress(dog))
    end
    if type(CD.transmit) == "function" then CD.transmit(dog) end
    Adapter.metrics.dogHits = Adapter.metrics.dogHits + 1
    return true
end

function Adapter.rateOk(rate, key, gapMs)
    local now = Adapter.nowMs()
    local last = rate.at[key]
    if last ~= nil and now - last < gapMs then return false end
    rate.at[key] = now
    rate.writes = rate.writes + 1
    if rate.writes >= 256 then
        rate.writes = 0
        for k, at in pairs(rate.at) do
            if now - at > Adapter.gaps.forget then rate.at[k] = nil end
        end
    end
    return true
end

function Adapter.delegating()
    local executor = ProjectALife.Executor
    return type(isServer) == "function" and isServer() == true and type(executor) == "table"
        and type(executor.serverDelegates) == "function" and executor.serverDelegates() == true
end

function Adapter.relayBite(animal, z)
    if not Adapter.delegating() then return end
    local uid = Adapter.uidOf(z)
    local owner = uid ~= nil and Registry.ask(z, "getOwnerPlayer") or nil
    if owner == nil or not Adapter.rateOk(Adapter.rates.bite, uid, Adapter.gaps.bite) then return end
    sendServerCommand(owner, Adapter.module, "dogBit", { uid = uid, dog = animal:getOnlineID() })
    Adapter.metrics.relayed = Adapter.metrics.relayed + 1
end

function Adapter.relayHit(shell, dog, weapon)
    local uid = Adapter.uidOf(shell)
    if uid == nil then return false end
    local full = Registry.ask(weapon, "getFullType")
    sendClientCommand(Adapter.module, "npcHitDog", { uid = uid, dog = dog:getOnlineID(), weapon = type(full) == "string" and full or nil })
    Adapter.metrics.relayed = Adapter.metrics.relayed + 1
    return true
end

function Adapter.weaponItem(fullType)
    if type(fullType) ~= "string" or type(instanceItem) ~= "function" then return nil end
    local cache = Adapter.weaponCache
    local cached = cache.items[fullType]
    if cached ~= nil then return cached or nil end
    local ok, item = pcall(instanceItem, fullType)
    if not ok then item = nil end
    if cache.count < cache.max then
        cache.items[fullType] = item or false
        cache.count = cache.count + 1
    end
    return item
end

function Adapter.isRanged(weapon)
    local combat = ProjectALife.Combat
    if weapon == nil or type(combat) ~= "table" or type(combat.isRanged) ~= "function" then return false end
    return Adapter.truthy(combat.isRanged, weapon)
end

function Adapter.boundShell(uid)
    local watchdog = ProjectALife.Watchdog
    local binding = type(watchdog) == "table" and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    if shell == nil or Adapter.uidOf(shell) ~= uid then return nil end
    return shell
end

function Adapter.sentByRunner(CD, player, shell)
    local owner = Registry.ask(shell, "getOwnerPlayer")
    if owner ~= nil then return owner == player end
    return CD.dist2D(player, shell) <= Adapter.reach.unowned
end

function Adapter.applyHit(player, args)
    if not Adapter.installed or not Adapter.delegating() or type(args) ~= "table" then return false end
    local uid, dogId = args.uid, tonumber(args.dog)
    if type(uid) ~= "string" or #uid > 128 or dogId == nil then return false end
    if args.weapon ~= nil and (type(args.weapon) ~= "string" or #args.weapon > 128) then return false end
    local CD = CompanionDogs
    local dog = type(getAnimal) == "function" and getAnimal(dogId) or nil
    if dog == nil or not (CD.isDog(dog) and CD.isCompanion(dog)) or Adapter.dyingOrDead(dog) then return false end
    local shell = Adapter.boundShell(uid)
    if shell == nil or Adapter.dyingOrDead(shell) or not Adapter.sentByRunner(CD, player, shell) then return false end
    local weapon = Adapter.weaponItem(args.weapon)
    local reach = Adapter.isRanged(weapon) and Adapter.reach.ranged or Adapter.reach.melee
    if CD.dist2D(shell, dog) > reach then return false end
    if Adapter.spared(CD, dog) then return false end
    if not Adapter.rateOk(Adapter.rates.hit, uid, Adapter.gaps.hit) then return false end
    return Adapter.damageDog(CD, shell, dog, weapon)
end

function Adapter.onClientCommand(module, command, player, args)
    if module ~= Adapter.module or command ~= "npcHitDog" or player == nil then return end
    local ok, applied = pcall(Adapter.applyHit, player, args)
    if not (ok and applied == true) then Adapter.metrics.rejected = Adapter.metrics.rejected + 1 end
end

function Adapter.isAnimal(target)
    return type(instanceof) == "function" and instanceof(target, "IsoAnimal") == true
end

function Adapter.onResolve(original, actor, shell, target, ...)
    if target == nil or not Adapter.isAnimal(target) then return original(actor, shell, target, ...) end
    local CD = CompanionDogs
    if not CD.isDog(target) then return original(actor, shell, target, ...) end
    local combat = ProjectALife.Combat
    if Adapter.dyingOrDead(target) or not CD.isCompanion(target) then
        if type(combat.attackRefused) == "function" then return combat.attackRefused("target_unsupported") end
        return false
    end
    if type(combat.adapters) ~= "table" then combat.adapters = {} end
    local adapters = combat.adapters
    local previous = adapters.applyDamage
    adapters.applyDamage = function(attacker, victim, weapon)
        if victim ~= target then return false end
        if type(isClient) == "function" and isClient() == true and not (type(isServer) == "function" and isServer() == true) then
            return Adapter.truthy(Adapter.relayHit, attacker, victim, weapon)
        end
        return Adapter.truthy(Adapter.damageDog, CD, attacker, victim, weapon)
    end
    local done, result = pcall(original, actor, shell, target, ...)
    adapters.applyDamage = previous
    if not done then error(result, 0) end
    return result
end

function Adapter.onCanAttack(original, target, ...)
    if target ~= nil and Adapter.isAnimal(target) then
        local CD = CompanionDogs
        if CD.isDog(target) then
            if Adapter.dyingOrDead(target) then return false, "dog_dying" end
            if Adapter.spared(CD, target) then return false, "dog_spared" end
        end
    end
    return original(target, ...)
end

function Adapter.installCombat(CD)
    if type(CD.isDog) ~= "function" or type(CD.isCompanion) ~= "function" then return false end
    local combat, policy = ProjectALife.Combat, ProjectALife.TargetPolicy
    if type(combat) == "table" and type(CD.addCombatStress) == "function" then
        Registry.wrap(Adapter.id, combat, "resolveAttack", Adapter.onResolve)
    end
    if type(policy) == "table" then
        Registry.wrap(Adapter.id, policy, "canAttack", Adapter.onCanAttack)
    end
    if not Adapter.commandHooked and type(isServer) == "function" and isServer() == true
            and type(Events) == "table" and Events.OnClientCommand ~= nil then
        Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Adapter.onClientCommand", Adapter.onClientCommand) or Adapter.onClientCommand)
        Adapter.commandHooked = true
    end
    return true
end

return Adapter
