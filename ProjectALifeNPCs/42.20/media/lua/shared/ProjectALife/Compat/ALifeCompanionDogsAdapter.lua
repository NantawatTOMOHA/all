require "ProjectALife/Compat/ALifeCompatRegistry"
require "ProjectALife/Core/ALifeLeakSweep"

ProjectALife = ProjectALife or {}
if ProjectALife.CompanionDogsAdapter ~= nil then return ProjectALife.CompanionDogsAdapter end

local Registry = ProjectALife.CompatRegistry
local Adapter = {
    id = "CompanionDogs",
    module = "ALifeCompatDogs",
    patchIds = { "CDALifePatch" },
    partialIds = { "CDAJCompatPatch" },
    partial = false,
    checkMemo = setmetatable({}, { __mode = "k" }),
    sentinelKey = "sq.sentinel",
    memoMs = 1000,
    ownMemoMs = 2000,
    installed = false,
    standDown = false,
    defaults = { Target = 1, CanDieByNPC = false, HealthThreshold = 0.1, ThresholdStatus = 1,
        NpcDamageMult = 1.0, NpcDefenseMult = 1.0, AlertHumans = true, SenseLevel = 2, StanceLevel = 8 },
    stanceRank = { hostile = 1, careful = 2, neutral = 3, friendly = 4 },
    targetOff = 5,
    injuredStates = { down = true, dragged = true, healing = true },
    memo = setmetatable({}, { __mode = "k" }),
    ownMemo = setmetatable({}, { __mode = "k" }),
    combatLists = setmetatable({}, { __mode = "k" }),
    metrics = { refused = 0, allowed = 0, dropped = 0, threats = 0, bites = 0, dogHits = 0, relayed = 0, rejected = 0 },
}
ProjectALife.CompanionDogsAdapter = Adapter
if ProjectALife.LeakSweep ~= nil and ProjectALife.Experiments.enabled("audfix_a15_sweep") then ProjectALife.LeakSweep.add(Adapter, "memo") end
if ProjectALife.LeakSweep ~= nil and ProjectALife.Experiments.enabled("audfix_a15_sweep") then ProjectALife.LeakSweep.add(Adapter, "ownMemo") end

function Adapter.option(name)
    local value
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" then value = vars["CompatDogs_" .. name] end
    if value == nil then value = Adapter.defaults[name] end
    return value
end

function Adapter.number(name, low, high)
    local value = tonumber(Adapter.option(name)) or Adapter.defaults[name]
    if value < low then return low end
    if value > high then return high end
    return value
end

function Adapter.nowMs()
    return type(getTimestampMs) == "function" and (tonumber(getTimestampMs()) or 0) or 0
end

function Adapter.isBody(entity)
    if entity == nil then return false end
    if Registry.ask(entity, "hasModData") == false then return false end
    local data = Registry.ask(entity, "getModData")
    return type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true)
end

function Adapter.uidOf(entity)
    local data = Registry.ask(entity, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if type(uid) == "string" then return uid end
    return nil
end

function Adapter.actorOf(entity)
    local data = Registry.ask(entity, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if type(uid) ~= "string" and type(uid) ~= "number" then return nil end
    local registry = ProjectALife.ActorRegistry
    local look = type(registry) == "table" and (registry.peek or registry.read) or nil
    if type(look) ~= "function" then return nil end
    local ok, actor = pcall(look, tostring(uid))
    if ok and type(actor) == "table" then return actor end
    return nil
end

function Adapter.normalStance(value)
    local text = string.lower(tostring(value or ""))
    if text == "allied" then return "friendly" end
    if text == "suspicious" then return "careful" end
    if Adapter.stanceRank[text] ~= nil then return text end
    return "unknown"
end

function Adapter.stanceOf(entity, owner)
    if entity == nil or owner == nil then return "unknown" end
    local actor = Adapter.actorOf(entity)
    local relations = ProjectALife.Relations
    if actor == nil or type(relations) ~= "table" or type(relations.playerStance) ~= "function" then return "unknown" end
    local ok, stance = pcall(relations.playerStance, actor, owner)
    if not ok then return "unknown" end
    return Adapter.normalStance(stance)
end

function Adapter.stanceAllowed(stance)
    local rank = Adapter.stanceRank[stance]
    local limit = tonumber(Adapter.option("Target")) or Adapter.defaults.Target
    return rank ~= nil and limit < Adapter.targetOff and rank <= limit
end

function Adapter.surrendered(entity)
    local animations = ProjectALife.Animations
    if type(animations) == "table" and type(animations.current) == "table" and animations.current[entity] == "surrender" then
        return true
    end
    local data = Registry.ask(entity, "getModData")
    if type(data) == "table" and data.ProjectALifeHeldAct == "surrender" then return true end
    local actor = Adapter.actorOf(entity)
    local memory = actor ~= nil and actor.memory or nil
    if type(memory) ~= "table" then return false end
    local ordered = memory.orderedTo
    if type(ordered) == "table" and ordered.kind == "surrender" and Adapter.nowMs() < (tonumber(ordered.untilMs) or 0) then
        return true
    end
    local hold = memory.jimmySurrender
    if type(hold) ~= "table" or type(getGameTime) ~= "function" then return false end
    return getGameTime():getWorldAgeHours() < (tonumber(hold.untilHours) or 0)
end

function Adapter.injuredDown(entity)
    local data = Registry.ask(entity, "getModData")
    if type(data) == "table" and Adapter.injuredStates[data.ProjectALifeInjured] then return true end
    local actor = Adapter.actorOf(entity)
    local injury = actor ~= nil and type(actor.memory) == "table" and actor.memory.injury or nil
    return type(injury) == "table" and injury.s == "down"
end

function Adapter.truthy(fn, ...)
    local ok, result = pcall(fn, ...)
    return ok and result == true
end

function Adapter.followsOwner(memory, owner, now)
    local ordered = memory.orderedTo
    if type(ordered) ~= "table" or ordered.kind ~= "follow" or now >= (tonumber(ordered.untilMs) or 0) then return false end
    local speech = ProjectALife.Speech
    return type(speech) == "table" and type(speech.playerKey) == "function" and ordered.playerKey == speech.playerKey(owner)
end

function Adapter.ownedBy(entity, owner, now)
    local actor = Adapter.actorOf(entity)
    if actor == nil then return false end
    local party = ProjectALife.Party
    if type(party) == "table" and type(party.friendly) == "function" and Adapter.truthy(party.friendly, actor, owner) then
        return true
    end
    if type(actor.memory) == "table" and Adapter.truthy(Adapter.followsOwner, actor.memory, owner, now) then return true end
    local ext = ProjectALifeJimmy
    return type(ext) == "table" and type(ext.isOwnSide) == "function" and Adapter.truthy(ext.isOwnSide, actor, owner, now)
end

function Adapter.ownPerson(entity, owner)
    if entity == nil or owner == nil then return false end
    local now = Adapter.nowMs()
    local entry = Adapter.ownMemo[entity]
    if entry ~= nil and entry.owner == owner and entry.untilMs > now then return entry.own end
    local own = Adapter.truthy(Adapter.ownedBy, entity, owner, now)
    if entry == nil then
        entry = {}
        Adapter.ownMemo[entity] = entry
    end
    entry.owner, entry.own, entry.untilMs = owner, own, now + Adapter.ownMemoMs
    return own
end

function Adapter.dyingOrDead(entity)
    if entity == nil then return false end
    if Registry.ask(entity, "isDead") == true then return true end
    local health = tonumber(Registry.ask(entity, "getHealth"))
    if health ~= nil and health <= 0 then return true end
    if Adapter.isBody(entity) then return false end
    return Registry.ask(entity, "isOnKillDone") == true
end

function Adapter.decide(animal, entity, fresh)
    local owner = CompanionDogs.getOwnerPlayer(animal)
    if owner == nil then return false end
    local now = Adapter.nowMs()
    local entry = Adapter.memo[entity]
    if not fresh and entry ~= nil and entry.owner == owner and entry.untilMs > now then return entry.allowed end
    local allowed = not Adapter.ownPerson(entity, owner)
        and Adapter.stanceAllowed(Adapter.stanceOf(entity, owner))
        and not Adapter.surrendered(entity)
        and not Adapter.injuredDown(entity)
    if entry == nil then
        entry = {}
        Adapter.memo[entity] = entry
    end
    entry.owner, entry.allowed, entry.untilMs = owner, allowed, now + Adapter.memoMs
    return allowed
end

function Adapter.mayAttack(animal, entity, fresh)
    if not Adapter.isBody(entity) then return true end
    local limit = tonumber(Adapter.option("Target")) or Adapter.defaults.Target
    if limit >= Adapter.targetOff or Adapter.dyingOrDead(entity) then return false end
    if Adapter.truthy(Adapter.immuneStandsDown, CompanionDogs, animal) then return false end
    local allowed = Adapter.truthy(Adapter.decide, animal, entity, fresh)
    if allowed then Adapter.metrics.allowed = Adapter.metrics.allowed + 1
    else Adapter.metrics.refused = Adapter.metrics.refused + 1 end
    return allowed
end

function Adapter.dropTarget(CD, animal, entity)
    local targets = CD.combatTarget
    if type(targets) ~= "table" or animal == nil then return end
    local id = animal:getOnlineID()
    if targets[id] ~= nil and (entity == nil or targets[id] == entity) then
        targets[id] = nil
        Adapter.metrics.dropped = Adapter.metrics.dropped + 1
    end
end

function Adapter.maxHealth(CD, dog)
    local data = type(CD.data) == "function" and CD.data(dog) or nil
    local base = type(data) == "table" and tonumber(data.maxHealth) or nil
    if base == nil then base = tonumber(dog:getHealth()) or 1 end
    if base <= 0 then base = 1 end
    return base
end

function Adapter.threshold()
    return Adapter.number("HealthThreshold", 0.01, 0.99)
end

function Adapter.atThreshold(CD, dog)
    return dog:getHealth() <= (Adapter.threshold() * 1.01 + 0.00001) * Adapter.maxHealth(CD, dog)
end

function Adapter.panicking(CD, dog)
    return type(CD.panicTier) == "function" and (tonumber(CD.panicTier(dog)) or 0) >= 2
end

function Adapter.immuneStandsDown(CD, animal)
    if type(CD.breedPanicThreshold) ~= "function" or CD.breedPanicThreshold(animal) ~= math.huge then return false end
    return Adapter.atThreshold(CD, animal) or Adapter.panicking(CD, animal)
end

function Adapter.filterCombat(CD, animal, list)
    local forbidden
    for _, entity in ipairs(list) do
        if not Adapter.mayAttack(animal, entity) then
            forbidden = forbidden or {}
            forbidden[entity] = true
        end
    end
    if forbidden == nil then return list end
    local kept = {}
    for _, entity in ipairs(list) do
        if not forbidden[entity] then kept[#kept + 1] = entity end
    end
    return kept
end

function Adapter.sentinelLevel(CD, animal)
    if Adapter.option("AlertHumans") == false then return nil end
    if type(CD.skillsEnabled) == "function" and CD.skillsEnabled() ~= true then return "stance" end
    if type(CD.getSkillLevel) ~= "function" then return "stance" end
    local skill = tonumber(CD.getSkillLevel(animal, "scent")) or 0
    local senseAt = Adapter.number("SenseLevel", 0, 10)
    local stanceAt = math.max(senseAt, Adapter.number("StanceLevel", 0, 10))
    if skill >= stanceAt then return "stance" end
    if skill >= senseAt then return "sense" end
    return nil
end

function Adapter.filterSentinel(CD, animal, list)
    local people = false
    for _, body in ipairs(list) do
        if Adapter.isBody(body) then people = true; break end
    end
    if not people then return list end
    local owner = CD.getOwnerPlayer(animal)
    local level = Adapter.sentinelLevel(CD, animal)
    local kept = {}
    for _, body in ipairs(list) do
        local keep = true
        if Adapter.isBody(body) then
            keep = level ~= nil and owner ~= nil and not Adapter.ownPerson(body, owner)
            if keep and level == "stance" then keep = Adapter.stanceOf(body, owner) == "hostile" end
        end
        if keep then kept[#kept + 1] = body end
    end
    return kept
end

function Adapter.onZsnap(original, animal, cx, cy, z, radius, perfKey, ...)
    local list = original(animal, cx, cy, z, radius, perfKey, ...)
    local CD = CompanionDogs
    local current = type(CD.combatTarget) == "table" and CD.combatTarget[animal:getOnlineID()] or nil
    if current ~= nil and not Adapter.mayAttack(animal, current) then Adapter.dropTarget(CD, animal, current) end
    if type(list) ~= "table" then return list end
    if perfKey == Adapter.sentinelKey then return Adapter.filterSentinel(CD, animal, list) end
    local kept = Adapter.filterCombat(CD, animal, list)
    Adapter.combatLists[animal] = kept
    return kept
end

Adapter.engagementFreshMs = 4000

function Adapter.sameCharacter(a, b)
    if a == nil or b == nil then return false end
    if a == b then return true end
    if type(instanceof) ~= "function" or not (instanceof(a, "IsoPlayer") and instanceof(b, "IsoPlayer")) then return false end
    local idA, idB = a:getOnlineID(), b:getOnlineID()
    return type(idA) == "number" and idA >= 0 and idA == idB
end

function Adapter.inCombat(body)
    local phase
    local animations = ProjectALife.Animations
    local pose = type(animations) == "table" and type(animations.ownerPose) == "table" and animations.ownerPose[body] or nil
    if type(pose) == "table" then phase = pose.combatPhase end
    if phase == nil then
        local data = Registry.ask(body, "getModData")
        if type(data) == "table" then phase = data.ProjectALifeCombatPhase end
    end
    return type(phase) == "string" and phase ~= "" and phase ~= "idle" and phase ~= "aborted"
end

function Adapter.threatens(animal, owner, body)
    local uid = Adapter.uidOf(body)
    local perception = ProjectALife.Perception
    if uid ~= nil and type(perception) == "table" then
        local now = Adapter.nowMs()
        local hit = type(perception.attackers) == "table" and perception.attackers[uid] or nil
        if type(hit) == "table" and now < (tonumber(hit.untilMs) or 0) and Adapter.sameCharacter(hit.attacker, animal) then
            return true
        end
        local held = type(perception.engagements) == "table" and perception.engagements[uid] or nil
        if type(held) == "table" and now - (tonumber(held.atMs) or -math.huge) <= Adapter.engagementFreshMs then
            return Adapter.sameCharacter(held.target, owner) or Adapter.sameCharacter(held.target, animal)
        end
    end
    return Adapter.inCombat(body)
end

function Adapter.anyThreat(CD, animal, owner, ref, radius, list)
    for _, body in ipairs(list) do
        if Adapter.isBody(body) and not Adapter.dyingOrDead(body) then
            local near = CD.dist2D(animal, body) <= radius or (ref ~= nil and ref ~= animal and CD.dist2D(ref, body) <= radius)
            if near and Adapter.threatens(animal, owner, body) then return true end
        end
    end
    return false
end

function Adapter.onScan(original, animal, radius, owner, ref, ...)
    Adapter.combatLists[animal] = nil
    local target, count, threat = original(animal, radius, owner, ref, ...)
    local list = Adapter.combatLists[animal]
    Adapter.combatLists[animal] = nil
    if not threat and list ~= nil and owner ~= nil and Adapter.truthy(Adapter.anyThreat, CompanionDogs, animal, owner, ref, radius, list) then
        threat = true
        Adapter.metrics.threats = Adapter.metrics.threats + 1
    end
    return target, count, threat
end

function Adapter.onStrike(original, animal, z, ...)
    local CD = CompanionDogs
    if not Adapter.mayAttack(animal, z, true) then
        Adapter.dropTarget(CD, animal, z)
        return nil
    end
    if not Adapter.isBody(z) or type(Adapter.landBite) ~= "function" then return original(animal, z, ...) end
    local rawBefore = tonumber(Registry.ask(z, "getHealth"))
    local sim = ProjectALife.ShellSimulation
    local trueBefore
    if type(sim) == "table" and type(sim.trueHealth) == "function" then
        local ok, value = pcall(sim.trueHealth, z)
        if ok then trueBefore = tonumber(value) end
    end
    local result = original(animal, z, ...)
    local ok, landed = pcall(Adapter.landBite, CD, animal, z, rawBefore, trueBefore)
    if ok and landed == true and type(Adapter.relayBite) == "function" then pcall(Adapter.relayBite, animal, z) end
    return result
end

function Adapter.active(set, id)
    return type(set) == "table" and (set[id] == true or set[string.lower(id)] == true)
end

function Adapter.lab(name)
    local experiments = ProjectALife.Experiments
    if type(experiments) ~= "table" or type(experiments.enabled) ~= "function" then return true end
    return experiments.enabled(name) == true
end

function Adapter.anyActive(ids)
    local compat = ProjectALife.ModCompat
    local set = compat ~= nil and type(compat.activeSet) == "function" and compat.activeSet() or nil
    for _, id in ipairs(ids) do
        if Adapter.active(set, id) then return true end
    end
    return false
end

function Adapter.partnerPatch()
    return Adapter.lab("compat_cdaj_partial") and Adapter.anyActive(Adapter.partialIds)
end

function Adapter.patchActive()
    if Adapter.anyActive(Adapter.patchIds) then return true end
    return not Adapter.lab("compat_cdaj_partial") and Adapter.anyActive(Adapter.partialIds)
end

function Adapter.ownToAnyPlayer(entity)
    local list = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    if list ~= nil and type(list.size) == "function" and (tonumber(list:size()) or 0) > 0 then
        for i = 0, list:size() - 1 do
            local player = list:get(i)
            if player ~= nil and Adapter.ownPerson(entity, player) then return true end
        end
        return false
    end
    local player = type(getPlayer) == "function" and getPlayer() or nil
    return player ~= nil and Adapter.ownPerson(entity, player)
end

function Adapter.protects(entity, owner)
    if not Adapter.isBody(entity) then return false end
    local limit = tonumber(Adapter.option("Target")) or Adapter.defaults.Target
    if limit >= Adapter.targetOff then return true end
    if Adapter.surrendered(entity) or Adapter.injuredDown(entity) then return true end
    if owner ~= nil then return Adapter.ownPerson(entity, owner) end
    return Adapter.ownToAnyPlayer(entity)
end

function Adapter.npcCheck(entity, owner)
    if entity == nil or not Adapter.lab("compat_dogs_npcchecks") then return nil end
    local entry = Registry.entries[Adapter.id]
    if entry == nil or entry.state ~= "applied" then return nil end
    local now = Adapter.nowMs()
    local key = owner == nil and false or owner
    local memo = Adapter.checkMemo[entity]
    if memo ~= nil and memo.owner == key and memo.untilMs > now then return memo.friendly and true or nil end
    local friendly = Adapter.truthy(Adapter.protects, entity, owner)
    if memo == nil then
        memo = {}
        Adapter.checkMemo[entity] = memo
    end
    memo.owner, memo.friendly, memo.untilMs = key, friendly, now + Adapter.memoMs
    return friendly and true or nil
end

function Adapter.installChecks(CD)
    if type(CD.npcChecks) ~= "table" or not Adapter.lab("compat_dogs_npcchecks") then return false end
    for _, existing in ipairs(CD.npcChecks) do
        if existing == Adapter.npcCheck then return true end
    end
    CD.npcChecks[#CD.npcChecks + 1] = Adapter.npcCheck
    return true
end

function Adapter.removeChecks()
    local CD = CompanionDogs
    if type(CD) ~= "table" or type(CD.npcChecks) ~= "table" then return end
    for index = #CD.npcChecks, 1, -1 do
        if CD.npcChecks[index] == Adapter.npcCheck then table.remove(CD.npcChecks, index) end
    end
end

function Adapter.detect()
    if Adapter.patchActive() then
        if not Adapter.standDown then
            Adapter.standDown = true
            print("[A-Life] compat adapter CompanionDogs stands down: a separate Companion Dogs patch mod is active")
        end
        return false
    end
    local CD = CompanionDogs
    return type(CD) == "table" and type(CD.zsnap) == "function" and type(CD.strikeExchange) == "function"
        and type(CD.getOwnerPlayer) == "function"
end

function Adapter.install()
    if Adapter.installed then return true end
    local CD = CompanionDogs
    Adapter.partial = Adapter.partnerPatch()
    if Adapter.partial then
        print("[A-Life] compat adapter CompanionDogs: a Companion Dogs patch mod handles dog bites on NPCs; target and strike wraps skipped, NPC hits on a dog and friendly checks stay on")
    else
        if not Registry.wrap(Adapter.id, CD, "zsnap", Adapter.onZsnap) then return false end
        if not Registry.wrap(Adapter.id, CD, "strikeExchange", Adapter.onStrike) then return false end
        if type(CD.scanZombies) == "function" and type(CD.dist2D) == "function" then
            Registry.wrap(Adapter.id, CD, "scanZombies", Adapter.onScan)
        end
    end
    Adapter.installChecks(CD)
    if type(Adapter.installCombat) == "function" then Adapter.installCombat(CD) end
    Adapter.installed = true
    return true
end

function Adapter.undo()
    Registry.restore(Adapter.id)
    Adapter.removeChecks()
    Adapter.installed = false
    Adapter.partial = false
end

function Adapter.qaLine()
    local m = Adapter.metrics
    return "[ALIFE-QA] CompanionDogs: active=" .. tostring(Adapter.installed) .. " standDown=" .. tostring(Adapter.standDown) .. " partial=" .. tostring(Adapter.partial)
        .. " refused=" .. m.refused .. " allowed=" .. m.allowed .. " dropped=" .. m.dropped .. " threats=" .. m.threats
        .. " bites=" .. m.bites .. " dogHits=" .. m.dogHits .. " relayed=" .. m.relayed .. " rejected=" .. m.rejected
end

Registry.register({ id = "CompanionDogs", mods = { "CompanionDogs" }, phase = "gameStart",
    detect = Adapter.detect, apply = Adapter.install, undo = Adapter.undo })

return Adapter
