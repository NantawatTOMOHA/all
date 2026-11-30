require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Companions/ALifeCompanionRules"
require "ProjectALife/Companions/ALifeHireGate"

ProjectALife = ProjectALife or {}

local C = {
    settings = { recruitReach = 4, orderReach = 60, crowdMs = 1500, crowdRadius = 5, tickMs = 2000, targetMs = 20000, targetRadius = 3, witnessRadius = 25, healReach = 3.5, healGapMs = 60000,
        commandGapMs = 150, placeReach = 3, remarkRadius = 8, remarkMs = 3000 },
    crowdCache = {},
    gate = {},
    lastTick = 0,
    index = nil,
    metrics = { recruited = 0, dismissed = 0, refused = 0, orders = 0, spared = 0, softened = 0, zombiesSkipped = 0,
        humansSkipped = 0, shotsRefused = 0, placed = 0, ate = 0, drank = 0, remarks = 0, refusedBy = {} },
}
ProjectALife.Companions = C

function C.rules()
    return ProjectALife.CompanionRules
end

function C.enabled()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = nil
    if type(vars) == "table" then value = vars.Companions_Enabled end
    if value == false then return false end
    return true
end

function C.torchRules()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then vars = {} end
    return vars.Companions_TorchNeedsItem ~= false, C.rules().torchHours(vars.Companions_TorchHours)
end

C.torchCache = {}

function C.findTorch(shell, now)
    local data = nil
    pcall(function() data = shell:getModData() end)
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if uid == nil then return nil end
    local hit = C.torchCache[uid]
    if hit ~= nil and now < hit.untilMs then return hit.item end
    local torch = C.rules().TORCH
    local found = nil
    pcall(function()
        local items = shell:getInventory():getItems()
        for index = 0, items:size() - 1 do
            local item = items:get(index)
            if item:isTorchCone() == true and (tonumber(item:getCurrentUsesFloat()) or 0) >= torch.minCharge then
                found = item
                break
            end
        end
    end)
    C.torchCache[uid] = { item = found, untilMs = now + torch.cacheMs }
    return found
end

function C.ownsLight(shell, now)
    local needs = C.torchRules()
    if not needs then return true end
    return C.findTorch(shell, now) ~= nil
end

function C.drainTorch(shell, hoursLit, now)
    local _, fullHours = C.torchRules()
    if fullHours <= 0 or (tonumber(hoursLit) or 0) <= 0 then return false end
    local item = C.findTorch(shell, now)
    if item == nil then return false end
    local ok = pcall(function()
        item:setCurrentUsesFloat(C.rules().torchLeft(item:getCurrentUsesFloat(), hoursLit, fullHours))
    end)
    local data = shell:getModData()
    if type(data) == "table" and data.ProjectALifeUID ~= nil then C.torchCache[data.ProjectALifeUID] = nil end
    if ok then C.metrics.torchDrained = (C.metrics.torchDrained or 0) + 1 end
    return ok
end

C.torchAt = {}

function C.burnTorch(uid, shell, hours, now)
    local last = C.torchAt[uid]
    C.torchAt[uid] = hours
    if last == nil then return false end
    local lit = false
    pcall(function() lit = shell:getModData().ProjectALifeCompanionLight == true end)
    if not lit then return false end
    return C.drainTorch(shell, math.min(math.max(hours - last, 0), 1), now)
end

function C.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function C.worldHours()
    if type(getGameTime) ~= "function" then return 0 end
    local time = getGameTime()
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function C.entry(actor)
    if type(actor) ~= "table" or type(actor.memory) ~= "table" then return nil end
    local entry = actor.memory.companion
    if type(entry) ~= "table" or type(entry.owner) ~= "string" or entry.owner == "" then return nil end
    if not C.enabled() then return nil end
    return entry
end

function C.owns(actor)
    return C.entry(actor) ~= nil
end

function C.stateOf(actor)
    local entry = C.entry(actor)
    if entry == nil then return nil end
    if type(entry.state) ~= "table" then entry.state = C.rules().fresh(C.rules().defaultsFor(actor.profileId)) end
    return entry.state
end

function C.isCandidate(actor)
    if type(actor) ~= "table" then return false end
    if type(actor.memory) == "table" and actor.memory.companionCandidate == true then return true end
    return C.rules().defaultsFor(actor.profileId) ~= nil
end

function C.playerKey(player)
    if player == nil then return nil end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.playerKey) == "function" then return speech.playerKey(player) end
    if type(player.getUsername) == "function" then return tostring(player:getUsername()) end
    return nil
end

function C.isPlayer(object)
    if object == nil or type(instanceof) ~= "function" then return false end
    local ok, yes = pcall(instanceof, object, "IsoPlayer")
    return ok and yes == true
end

function C.players()
    local out = {}
    if type(getOnlinePlayers) == "function" then
        local list = getOnlinePlayers()
        if list ~= nil and type(list.size) == "function" and list:size() > 0 then
            for index = 0, list:size() - 1 do out[#out + 1] = list:get(index) end
            return out
        end
    end
    if type(getSpecificPlayer) == "function" then
        for index = 0, 3 do
            local player = getSpecificPlayer(index)
            if player ~= nil then out[#out + 1] = player end
        end
    end
    return out
end

C.playerCache = { untilMs = 0, byKey = {} }

function C.playerByKey(key)
    if key == nil then return nil end
    local now = C.nowMs()
    local cache = C.playerCache
    if now >= cache.untilMs then
        cache.byKey = {}
        for _, player in ipairs(C.players()) do
            local playerKey = C.playerKey(player)
            if playerKey ~= nil then cache.byKey[playerKey] = player end
        end
        cache.untilMs = now + 1000
    end
    return cache.byKey[key]
end

function C.ownerOf(actor)
    local entry = C.entry(actor)
    if entry == nil then return nil end
    local player = C.playerByKey(entry.owner)
    if player == nil or (type(player.isDead) == "function" and player:isDead()) then return nil end
    return player
end

function C.audfixOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function C.forgetUid(uid)
    if uid == nil or not C.audfixOn("audfix_a15_uidclear") then return end
    C.torchCache[uid], C.torchAt[uid], C.hitDeedAt[uid] = nil, nil, nil
end

function C.actorOfShell(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    local ok, data = pcall(shell.getModData, shell)
    if not ok or type(data) ~= "table" or data.ProjectALifeUID == nil then return nil end
    local actors = ProjectALife.ActorRegistry
    if actors == nil or type(actors.read) ~= "function" then return nil end
    local reader = actors.read
    if type(actors.peek) == "function" and C.audfixOn("audfix_a15_peek") then reader = actors.peek end
    local read, actor = pcall(reader, data.ProjectALifeUID)
    if not read or type(actor) ~= "table" then return nil end
    return actor
end

function C.xyz(object)
    if object == nil or type(object.getX) ~= "function" then return nil end
    return object:getX(), object:getY(), object:getZ()
end

function C.flatDistance(a, b)
    local ax, ay, az = C.xyz(a)
    local bx, by, bz = C.xyz(b)
    if ax == nil or bx == nil then return 99 end
    if math.abs((az or 0) - (bz or 0)) > 0.5 then return 99 end
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function C.hpScale(actor)
    if C.entry(actor) == nil then return 1 end
    return C.rules().buffs.hpScale
end

function C.biteDamageScale(shell)
    local actor = C.actorOfShell(shell)
    local scale = C.hpScale(actor)
    if scale <= 1 then return 1 end
    return 1 / scale
end

function C.softenWound(shell, kind)
    if kind == nil or kind == "killed" then return kind, false end
    local actor = C.actorOfShell(shell)
    if C.entry(actor) == nil then return kind, false end
    local roll = 0.99
    if type(ZombRand) == "function" then roll = ZombRand(1000) / 1000 end
    local softer = C.rules().softerWound(kind, roll)
    if softer ~= kind then C.metrics.softened = C.metrics.softened + 1 end
    return softer, softer == "graze"
end

function C.spares(shell, attacker)
    if attacker == nil or shell == nil or attacker == shell then return false end
    local actor = C.actorOfShell(shell)
    local entry = C.entry(actor)
    if entry == nil then return false end
    local spared = false
    if C.isPlayer(attacker) then
        spared = C.rules().blocksHit(entry.owner, C.playerKey(attacker), nil)
        if spared then pcall(C.noteOwnerHit, actor.uid, C.nowMs()) end
    else
        local other = C.actorOfShell(attacker)
        local otherEntry = C.entry(other)
        spared = otherEntry ~= nil and C.rules().blocksHit(entry.owner, nil, otherEntry.owner)
    end
    if spared then C.metrics.spared = C.metrics.spared + 1 end
    return spared
end

function C.stanceWord(relations, actor, player)
    if relations == nil or type(relations.playerStance) ~= "function" or player == nil then return nil end
    local ok, stance = pcall(relations.playerStance, actor, player)
    if not ok then return nil end
    return stance
end

function C.status(source, target)
    local sourceEntry, targetEntry = C.entry(source), C.entry(target)
    if sourceEntry == nil and targetEntry == nil then return nil end
    if sourceEntry ~= nil and targetEntry ~= nil and sourceEntry.owner == targetEntry.owner then return "friendly" end
    local relations = ProjectALife.Relations
    if sourceEntry ~= nil then
        local stance = C.stanceWord(relations, target, C.playerByKey(sourceEntry.owner))
        if stance == "hostile" then return "hostile" end
        if stance == "friendly" or stance == "allied" then return "friendly" end
        return "neutral"
    end
    local stance = C.stanceWord(relations, source, C.playerByKey(targetEntry.owner))
    if stance == "hostile" then return "hostile" end
    if stance == "friendly" or stance == "allied" then return "friendly" end
    return "neutral"
end

function C.playerStance(actor, player)
    local entry = C.entry(actor)
    if entry == nil or player == nil then return nil end
    if C.playerKey(player) == entry.owner then return "friendly" end
    return nil
end

function C.fixOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function C.ownerBody(victim, body)
    local entry = C.entry(victim)
    if entry == nil or body == nil then return false end
    if C.isPlayer(body) then return C.playerKey(body) == entry.owner end
    local other = C.entry(C.actorOfShell(body))
    return other ~= nil and other.owner == entry.owner
end

function C.sparesTarget(actor, target)
    if actor == nil or target == nil then return false end
    local record = actor
    if type(actor) == "string" then
        local actors = ProjectALife.ActorRegistry
        if actors == nil then return false end
        record = (actors.peek or actors.read)(actor)
    end
    return C.ownerBody(record, target)
end

function C.forgiveOwner(uid, key)
    local perception = ProjectALife.Perception
    local held = perception ~= nil and type(perception.attackers) == "table" and perception.attackers[uid] or nil
    if type(held) ~= "table" or not C.ownerBody({ memory = { companion = { owner = key } } }, held.attacker) then return false end
    perception.attackers[uid] = nil
    C.metrics.grudgesCleared = (C.metrics.grudgesCleared or 0) + 1
    return true
end

function C.mayEnter(actor, x, y)
    local entry = C.entry(actor)
    if entry == nil then return false end
    local owner = C.playerByKey(entry.owner)
    if owner == nil or (type(owner.isDead) == "function" and owner:isDead()) then return false end
    local ox, oy = C.xyz(owner)
    if ox == nil or tonumber(x) == nil or tonumber(y) == nil then return false end
    return (ox - x) ^ 2 + (oy - y) ^ 2 <= 30 * 30
end

function C.crowdNear(center, key, now)
    now = tonumber(now) or C.nowMs()
    local cached = C.crowdCache[key]
    if cached ~= nil and now < cached.untilMs then return cached.count end
    local count = 0
    local cx, cy, cz = C.xyz(center)
    if cx ~= nil and type(getCell) == "function" then
        local cell = getCell()
        local list = cell ~= nil and cell:getZombieList() or nil
        local radius2 = C.settings.crowdRadius ^ 2
        for index = 0, (list ~= nil and list:size() or 0) - 1 do
            local zombie = list:get(index)
            if zombie ~= nil and math.abs(zombie:getZ() - cz) < 0.5
                    and (zombie:getX() - cx) ^ 2 + (zombie:getY() - cy) ^ 2 <= radius2 then
                local data = zombie:getModData()
                if not (type(data) == "table" and data.ProjectALifeUID ~= nil) and zombie:isDead() ~= true then
                    count = count + 1
                end
            end
        end
    end
    C.crowdCache[key] = { count = count, untilMs = now + C.settings.crowdMs }
    return count
end

function C.zombieRelevant(actor, shell, zombie, flat, now)
    local state = C.stateOf(actor)
    if state == nil then return nil end
    if C.orderedTarget(state, zombie, now) then return true end
    local dSelf = tonumber(flat) ~= nil and math.sqrt(flat) or C.flatDistance(shell, zombie)
    local owner = C.ownerOf(actor)
    local dPlayer = owner ~= nil and C.flatDistance(owner, zombie) or 99
    local crowd = C.crowdNear(owner or shell, C.entry(actor).owner, now)
    local pinned = false
    local stuck = ProjectALife.EdgeStuck
    if stuck ~= nil and type(stuck.pinnedFire) == "function" and crowd >= C.rules().presetOf(state).crowd
            and C.rules().gunAllowed(state, false, crowd, C.hpFraction(shell)) then
        pinned = stuck.pinnedFire(shell, owner, dSelf, dPlayer) == true
    end
    local keep = C.rules().engageZombie(state, dSelf, dPlayer, crowd, C.hpFraction(shell), pinned)
    if not keep then C.metrics.zombiesSkipped = C.metrics.zombiesSkipped + 1 end
    return keep
end

function C.humanRelevant(actor, shell, threat, threatKind, now)
    local state = C.stateOf(actor)
    if state == nil or threatKind == "zombie" then return nil end
    if C.orderedTarget(state, threat, now) and not C.isPlayer(threat) then return true end
    local owner = C.ownerOf(actor)
    local hostile = false
    local perception = ProjectALife.Perception
    local held = perception ~= nil and type(perception.attackers) == "table" and perception.attackers[actor.uid] or nil
    local attacking = type(held) == "table" and held.attacker == threat and (tonumber(now) or 0) < (tonumber(held.untilMs) or -1e12)
    if C.isPlayer(threat) then
        hostile = false
    else
        local other = C.actorOfShell(threat)
        local stance = C.stanceWord(ProjectALife.Relations, other, owner)
        hostile = stance == "hostile"
    end
    local keep = C.rules().engageHuman(state, hostile, attacking == true, false)
    if not keep then C.metrics.humansSkipped = C.metrics.humansSkipped + 1 end
    return keep
end

function C.hpFraction(shell)
    local sim = ProjectALife.ShellSimulation
    if sim == nil or shell == nil then return 1 end
    local maximum = tonumber(sim.maximumFor(shell)) or 0
    if maximum <= 0 then return 1 end
    return (tonumber(sim.trueHealth(shell)) or maximum) / maximum
end

function C.gunWanted(actor, shell, target)
    local state = C.stateOf(actor)
    if state == nil then return nil end
    local combat = ProjectALife.Combat
    local human = not (combat ~= nil and type(combat.kindOf) == "function" and combat.kindOf(target) == "zombie")
    local owner = C.ownerOf(actor)
    local crowd = C.crowdNear(owner or shell, C.entry(actor).owner)
    return C.rules().gunAllowed(state, human, crowd, C.hpFraction(shell))
end

function C.preferredWeapon(actor, shell, weapon, target)
    local wanted = C.gunWanted(actor, shell, target)
    if wanted == nil then return nil end
    local combat, weapons = ProjectALife.Combat, ProjectALife.Weapons
    if combat == nil or weapons == nil then return nil end
    local ranged = weapon ~= nil and combat.isRanged(weapon)
    if wanted then
        if ranged then return nil end
        local gun = weapons.bestReloadableRanged(shell)
        if gun ~= nil and gun ~= weapon then return gun end
        return nil
    end
    local melee = weapons.bestMelee(shell)
    if melee ~= nil and melee ~= weapon then return melee end
    return nil
end

function C.friendsOf(actor, shell)
    local out = {}
    local entry = C.entry(actor)
    if entry == nil then return out end
    local owner = C.playerByKey(entry.owner)
    if owner ~= nil then
        local x, y, z = C.xyz(owner)
        if x ~= nil then out[#out + 1] = { x = x, y = y, z = math.floor(z) } end
    end
    for _, uid in ipairs(C.roster(entry.owner)) do
        local other = C.shellOf(uid)
        if other ~= nil and other ~= shell then
            local x, y, z = C.xyz(other)
            out[#out + 1] = { x = x, y = y, z = math.floor(z) }
        end
    end
    return out
end

function C.friendInLine(actor, shell, target)
    local sx, sy, sz = C.xyz(shell)
    local tx, ty, tz = C.xyz(target)
    if sx == nil or tx == nil then return false end
    return C.rules().lineBlocked({ x = sx, y = sy, z = math.floor(sz) }, { x = tx, y = ty, z = math.floor(tz) },
        C.friendsOf(actor, shell), 0.8)
end

function C.refusesShot(actor, shell, target)
    if C.entry(actor) == nil then return false end
    local wanted = C.gunWanted(actor, shell, target)
    if wanted == false then
        C.metrics.shotsRefused = C.metrics.shotsRefused + 1
        return true
    end
    if C.friendInLine(actor, shell, target) then
        C.metrics.linesBlocked = (C.metrics.linesBlocked or 0) + 1
        return true
    end
    return false
end

function C.orderedTarget(state, object, now)
    local mark = type(state) == "table" and state.target or nil
    if type(mark) ~= "table" or (tonumber(now) or 0) - (tonumber(mark.ms) or 0) > C.settings.targetMs then return false end
    local x, y, z = C.xyz(object)
    if x == nil or math.abs((tonumber(mark.z) or 0) - z) > 1.5 then return false end
    return (x - mark.x) ^ 2 + (y - mark.y) ^ 2 <= C.settings.targetRadius ^ 2
end

function C.gunVerdict(actor, shell, target)
    local wanted = C.gunWanted(actor, shell, target)
    if wanted == nil then return nil, nil end
    if wanted then return true, "companion_rules" end
    return false, "companion_rules"
end

function C.refuse(player, reason, uid)
    C.metrics.refused = C.metrics.refused + 1
    C.metrics.refusedBy[reason] = (C.metrics.refusedBy[reason] or 0) + 1
    C.reply(player, "companionResult", { ok = false, reason = reason, uid = uid })
    return false, reason
end

function C.reply(player, command, payload)
    if player == nil then return false end
    if type(isServer) == "function" and isServer() and type(sendServerCommand) == "function" then
        return pcall(sendServerCommand, player, "ProjectALife", command, payload)
    end
    local client = ProjectALife.CompanionClient
    if client ~= nil and type(client.receive) == "function" then
        pcall(client.receive, command, payload)
        return true
    end
    return false
end

function C.shellOf(uid)
    local watchdog = ProjectALife.Watchdog
    local binding = watchdog ~= nil and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    local shell = binding ~= nil and binding.shell or nil
    if shell == nil or (type(shell.isDead) == "function" and shell:isDead()) then return nil end
    return shell
end

function C.roster(key)
    local out = {}
    local actors = ProjectALife.ActorRegistry
    if key == nil or actors == nil or type(actors.records) ~= "table" then return out end
    for uid, record in pairs(actors.records) do
        local memory = type(record) == "table" and record.memory or nil
        local entry = type(memory) == "table" and memory.companion or nil
        if type(entry) == "table" and entry.owner == key and record.lifecycle ~= "dead" then out[#out + 1] = uid end
    end
    table.sort(out)
    return out
end

function C.write(uid, mutate)
    local actors = ProjectALife.ActorRegistry
    if actors == nil or type(actors.read) ~= "function" or type(actors.update) ~= "function" then return nil, "no_registry" end
    local record = actors.read(uid)
    if type(record) ~= "table" then return nil, "no_actor" end
    C.pendingMutation = mutate
    local updated, why = actors.update(uid, record.revision, C.applyPending)
    C.pendingMutation = nil
    return updated, why
end

function C.applyPending(record)
    record.memory = type(record.memory) == "table" and record.memory or {}
    C.pendingMutation(record)
end

function C.gateOpen(player, now)
    local key = C.playerKey(player) or "?"
    if now < (C.gate[key] or 0) then return false end
    C.gate[key] = now + C.settings.commandGapMs
    return true
end

function C.applyHealthScale(shell, factor)
    if shell == nil or factor == nil or factor == 1 then return false end
    local sim = ProjectALife.ShellSimulation
    local data = shell:getModData()
    if sim == nil or type(data) ~= "table" then return false end
    local maximum = tonumber(sim.maximumFor(shell)) or 0
    local current = tonumber(sim.trueHealth(shell)) or maximum
    if maximum <= 0 then return false end
    data.ProjectALifeMaximumHealth = maximum * factor
    pcall(sim.setHealth, shell, math.max(0.01, current * factor))
    return true
end

function C.recruit(player, uid, opts)
    local open = type(opts) == "table" and opts.open == true
    if not C.enabled() then return C.refuse(player, "disabled", uid) end
    local key = C.playerKey(player)
    if key == nil then return C.refuse(player, "no_player", uid) end
    local actors = ProjectALife.ActorRegistry
    local record = actors ~= nil and actors.read(uid) or nil
    if type(record) ~= "table" or record.lifecycle ~= "active" then return C.refuse(player, "unavailable", uid) end
    if not open and not C.isCandidate(record) then return C.refuse(player, "not_candidate", uid) end
    local held = type(record.memory) == "table" and record.memory.companion or nil
    if type(held) == "table" and held.owner ~= nil and held.owner ~= "" then
        if held.owner == key then return C.refuse(player, "already_yours", uid) end
        return C.refuse(player, "taken", uid)
    end
    local hire = ProjectALife.HireGate
    if not open and hire ~= nil and not hire.check(player, record.profileId) then return C.refuse(player, "low_rep", uid) end
    if #C.roster(key) >= C.rules().maxPerPlayer then return C.refuse(player, "roster_full", uid) end
    local shell = C.shellOf(uid)
    if shell == nil then return C.refuse(player, "unavailable", uid) end
    if C.flatDistance(shell, player) > C.settings.recruitReach then return C.refuse(player, "too_far", uid) end
    local defaults = C.rules().defaultsFor(record.profileId)
    local hours = C.worldHours()
    local keep = type(record.memory) == "table" and type(record.memory.companionKept) == "table" and record.memory.companionKept or nil
    local updated, why = C.write(uid, function(r)
        local state = C.rules().fresh(defaults)
        if keep ~= nil and keep.owner == key and type(keep.state) == "table" then
            state = C.rules().sanitize(C.rules().copy(keep.state))
            state.move, state.order, state.point = "follow", "follow", nil
        end
        C.rules().settleNeeds(state, hours)
        r.memory.companion = { owner = key, since = hours, profile = r.profileId, state = state }
        r.memory.companionKept = nil
        r.memory.stance = nil
        if C.fixOn("compfix_owner_grudge") and type(r.memory.hostileToPlayerKeys) == "table" then
            r.memory.hostileToPlayerKeys[key] = nil
            local rep = ProjectALife.Reputation
            local repKey = rep ~= nil and type(rep.playerKey) == "function" and rep.playerKey(player) or nil
            if repKey ~= nil then r.memory.hostileToPlayerKeys[repKey] = nil end
        end
    end)
    if updated == nil then return C.refuse(player, why or "write_failed", uid) end
    if C.fixOn("compfix_owner_grudge") then C.forgiveOwner(uid, key) end
    C.applyHealthScale(shell, C.rules().buffs.hpScale)
    C.metrics.recruited = C.metrics.recruited + 1
    C.emit("companion_recruited", { uid = uid, owner = key })
    C.reply(player, "companionResult", { ok = true, action = "recruit", uid = uid })
    C.sendRoster(player)
    return true
end

function C.dismiss(player, uid, reason)
    local key = C.playerKey(player)
    local actors = ProjectALife.ActorRegistry
    local record = actors ~= nil and actors.read(uid) or nil
    local entry = type(record) == "table" and type(record.memory) == "table" and record.memory.companion or nil
    if type(entry) ~= "table" or (key ~= nil and entry.owner ~= key) then return C.refuse(player, "not_yours", uid) end
    local crewMod = ProjectALife.BaseCrew
    if crewMod ~= nil and type(crewMod.flush) == "function" and player ~= nil then
        local flushing = type(entry.crew) == "table" and entry.crew or {}
        pcall(crewMod.flush, { uid = uid, crew = flushing }, player)
    end
    local updated, why = C.write(uid, function(r)
        local held = r.memory.companion
        r.memory.companionKept = { owner = held.owner, state = held.state, at = C.worldHours() }
        r.memory.companion = nil
    end)
    if updated == nil then return C.refuse(player, why or "write_failed", uid) end
    C.applyHealthScale(C.shellOf(uid), 1 / C.rules().buffs.hpScale)
    C.leaveCar(uid, "dismiss")
    C.forgetUid(uid)
    C.metrics.dismissed = C.metrics.dismissed + 1
    C.emit("companion_dismissed", { uid = uid, owner = entry.owner, reason = reason or "order" })
    C.reply(player, "companionResult", { ok = true, action = "dismiss", uid = uid })
    C.sendRoster(player)
    return true
end

function C.order(player, args)
    local key = C.playerKey(player)
    if key == nil then return C.refuse(player, "no_player") end
    local orderId = type(args) == "table" and tostring(args.order or "") or ""
    if C.rules().ORDERS[orderId] == nil then return C.refuse(player, "unknown_order") end
    if orderId == "dismiss" then return C.dismiss(player, tostring(args.uid or "")) end
    local targets = {}
    if args.uid ~= nil and args.uid ~= "all" then targets[1] = tostring(args.uid) else targets = C.roster(key) end
    if #targets == 0 then return C.refuse(player, "no_companions") end
    local point = nil
    if tonumber(args.x) ~= nil and tonumber(args.y) ~= nil then
        point = { x = tonumber(args.x), y = tonumber(args.y), z = tonumber(args.z) or 0 }
    end
    local now = C.nowMs()
    local row = C.rules().ORDERS[orderId]
    if row.ride ~= nil then
        local ride = ProjectALife.CompanionRide
        if ride == nil or type(ride.order) ~= "function" then return C.refuse(player, "unknown_order") end
        return ride.order(player, key, targets, row.ride, now)
    end
    if row.stand == true and point ~= nil then
        local gx, gy = C.groundedNear(point.x, point.y, point.z, 1)
        if gx == nil then return C.refuse(player, "no_footing") end
        point.x, point.y = gx, gy
    end
    local done, last = 0, nil
    for _, uid in ipairs(targets) do
        local shell = C.shellOf(uid)
        local here = nil
        if shell ~= nil then here = { x = shell:getX(), y = shell:getY(), z = shell:getZ() } end
        local okOrder, reason = false, "not_yours"
        local updated = C.write(uid, function(r)
            local entry = r.memory.companion
            if type(entry) ~= "table" or entry.owner ~= key then return end
            entry.state = C.rules().sanitize(type(entry.state) == "table" and entry.state or C.rules().fresh(nil))
            okOrder, reason = C.rules().applyOrder(entry.state, orderId, point, now)
            local move = entry.state.move
            if okOrder and entry.state.anchor == nil and here ~= nil and (move == "hold" or move == "wait" or move == "cover") then
                entry.state.anchor = here
            end
        end)
        if updated ~= nil and okOrder then done = done + 1 else last = reason end
    end
    C.metrics.orders = C.metrics.orders + done
    if done == 0 then return C.refuse(player, last or "refused") end
    if C.rules().ORDERS[orderId].cqb ~= nil then
        local cqb = ProjectALife.CompanionCqb
        if cqb ~= nil and type(cqb.onOrder) == "function" then pcall(cqb.onOrder, key, now) end
    end
    C.reply(player, "companionResult", { ok = true, action = "order", order = orderId, count = done })
    return true
end

function C.setPreset(player, args)
    local key = C.playerKey(player)
    local presetId = type(args) == "table" and tostring(args.preset or "") or ""
    if C.rules().PRESETS[presetId] == nil then return C.refuse(player, "unknown_preset") end
    local targets = {}
    if args.uid ~= nil and args.uid ~= "all" then targets[1] = tostring(args.uid) else targets = C.roster(key) end
    local done = 0
    for _, uid in ipairs(targets) do
        C.write(uid, function(r)
            local entry = r.memory.companion
            if type(entry) ~= "table" or entry.owner ~= key then return end
            entry.state = C.rules().sanitize(entry.state)
            if C.rules().applyPreset(entry.state, presetId) then done = done + 1 end
        end)
    end
    if done == 0 then return C.refuse(player, "refused") end
    C.reply(player, "companionResult", { ok = true, action = "preset", preset = presetId, count = done })
    return true
end

function C.teach(player, args)
    local key = C.playerKey(player)
    local uid = type(args) == "table" and tostring(args.uid or "") or ""
    local skill = type(args) == "table" and tostring(args.skill or "") or ""
    local level = C.playerSkill(player, skill)
    local hours = C.worldHours()
    local ok, reason = false, "not_yours"
    C.write(uid, function(r)
        local entry = r.memory.companion
        if type(entry) ~= "table" or entry.owner ~= key then return end
        entry.state = C.rules().sanitize(entry.state)
        ok, reason = C.rules().teach(entry.state, skill, level, hours)
    end)
    if not ok then return C.refuse(player, reason or "refused", uid) end
    C.reply(player, "companionResult", { ok = true, action = "teach", uid = uid, skill = skill })
    return true
end

C.PERKS = { melee = "Blunt", aiming = "Aiming", firstAid = "Doctor", cooking = "Cooking", carpentry = "Woodwork",
    mechanics = "Mechanics", music = nil, stealth = "Sneak", foraging = "PlantScavenging" }

function C.playerSkill(player, skill)
    local perkName = C.PERKS[skill]
    if perkName == nil or player == nil or type(Perks) ~= "table" or Perks[perkName] == nil then return 0 end
    local ok, level = pcall(function() return player:getPerkLevel(Perks[perkName]) end)
    if ok then return tonumber(level) or 0 end
    return 0
end

function C.deed(uid, kind, day)
    local actors = ProjectALife.ActorRegistry
    local record = actors ~= nil and actors.read(uid) or nil
    local entry = C.entry(record)
    if entry == nil then return 0 end
    local delta = C.rules().deedValue(C.rules().defaultsFor(record.profileId), kind)
    if delta == 0 then return 0 end
    local applied, level = 0, nil
    C.write(uid, function(r)
        local held = r.memory.companion
        held.state = C.rules().sanitize(held.state)
        applied, level = C.rules().applyDeed(held.state, delta, kind, day or math.floor(C.worldHours() / 24))
    end)
    if applied ~= 0 then C.emit("companion_relation", { uid = uid, kind = kind, delta = applied, level = level }) end
    return applied
end

function C.healSelf(uid, shell, state)
    local health, wounds = ProjectALife.Health, ProjectALife.Wounds
    if health == nil or wounds == nil or shell == nil then return false, "unavailable" end
    local data = shell:getModData()
    if type(data) ~= "table" then return false, "unavailable" end
    local open = 0
    pcall(function()
        health.refreshInjuries(data)
        for _, injury in ipairs(health.injuriesOf(shell, data) or {}) do
            local kind = wounds.kinds[injury.k]
            if kind ~= nil and kind.bleed ~= nil and injury.b ~= true then open = open + 1 end
        end
    end)
    if open == 0 and data.ProjectALifeBleedOutAtMs == nil then return false, "not_needed" end
    local item, kit = health.kitOf(shell)
    if item == nil then return false, "no_kit" end
    local ok, why = C.rules().canDo(state, "treat_self", { [tostring(item:getFullType())] = true })
    if not ok then return false, why end
    health.useKit(shell, item)
    data.ProjectALifeHealToFraction = kit.fraction
    health.heal(shell, data)
    C.metrics.selfHealed = (C.metrics.selfHealed or 0) + 1
    return true
end

C.BANDAGES = { "Base.AlcoholBandage", "Base.Bandage" }

function C.healPlayer(shell, owner, state)
    if shell == nil or owner == nil or C.flatDistance(shell, owner) > C.settings.healReach then return false, "too_far" end
    local target = nil
    pcall(function()
        local parts = owner:getBodyDamage():getBodyParts()
        for index = 0, parts:size() - 1 do
            local part = parts:get(index)
            if part:bleeding() == true and part:bandaged() ~= true then target = part return end
        end
    end)
    if target == nil then return false, "not_needed" end
    local inventory = shell:getInventory()
    local item = nil
    for _, id in ipairs(C.BANDAGES) do
        if item == nil then item = inventory:getFirstTypeRecurse(id) end
    end
    if item == nil then return false, "no_kit" end
    local ok, why = C.rules().canDo(state, "treat_player", { [tostring(item:getFullType())] = true })
    if not ok then return false, why end
    local applied = pcall(function()
        target:setBandaged(true, 10.0, string.find(tostring(item:getFullType()), "Alcohol", 1, true) ~= nil, tostring(item:getType()))
    end)
    if not applied then return false, "unavailable" end
    pcall(function() item:getContainer():Remove(item) end)
    C.metrics.playerHealed = (C.metrics.playerHealed or 0) + 1
    return true
end

function C.deedBy(player, uid, kind)
    local actors = ProjectALife.ActorRegistry
    local entry = C.entry(actors ~= nil and actors.read(uid) or nil)
    if entry == nil or C.playerKey(player) ~= entry.owner then return 0 end
    return C.deed(uid, kind)
end

function C.leaveCar(uid, why)
    local ride = ProjectALife.CompanionRide
    if ride ~= nil and type(ride.release) == "function" then pcall(ride.release, uid, why) end
end

function C.coverOrdered(actor)
    local state = C.stateOf(actor)
    return state ~= nil and C.rules().coverWanted(state) == true
end

function C.onDeath(record)
    local entry = type(record) == "table" and type(record.memory) == "table" and record.memory.companion or nil
    if type(entry) ~= "table" or type(entry.owner) ~= "string" then return false end
    C.metrics.died = (C.metrics.died or 0) + 1
    C.leaveCar(record.uid, "gone")
    C.forgetUid(record.uid)
    local player = C.playerByKey(entry.owner)
    if player ~= nil then C.reply(player, "companionDied", { uid = record.uid, name = record.memory.personName }) end
    C.emit("companion_died", { uid = record.uid, owner = entry.owner })
    local hours = C.worldHours()
    for _, uid in ipairs(C.roster(entry.owner)) do
        if uid ~= record.uid then
            C.write(uid, function(r)
                local held = r.memory.companion
                if type(held) == "table" and type(held.state) == "table" then C.rules().addStress(held.state, hours, 25) end
            end)
        end
    end
    return true
end

function C.onOwnerDeath(player)
    local key = C.playerKey(player)
    if key == nil then return 0 end
    C.playerCache.untilMs = 0
    local released = 0
    for _, uid in ipairs(C.roster(key)) do
        local ok = C.dismiss(player, uid, "owner_died")
        if ok then
            C.write(uid, function(r) r.memory.companionKept = nil end)
            released = released + 1
        end
    end
    C.metrics.ownerDeaths = (C.metrics.ownerDeaths or 0) + released
    return released
end

function C.witness(player, kind)
    local mapped = C.rules().WITNESS[kind or ""]
    local key = C.playerKey(player)
    if mapped == nil or key == nil then return 0 end
    local total = 0
    for _, uid in ipairs(C.roster(key)) do
        local shell = C.shellOf(uid)
        if shell ~= nil and C.flatDistance(shell, player) <= C.settings.witnessRadius then total = total + C.deed(uid, mapped) end
    end
    return total
end

function C.snapshot(uid)
    local actors = ProjectALife.ActorRegistry
    local record = actors ~= nil and actors.read(uid) or nil
    local entry = C.entry(record)
    if entry == nil then return nil end
    local state = entry.state or {}
    local shell = C.shellOf(uid)
    return {
        uid = uid, name = record.memory.personName or record.profileId, profile = record.profileId,
        order = state.order, move = state.move, weapons = state.weapons, fire = state.fire, stealth = state.stealth,
        pickup = state.pickup, preset = state.preset, relation = state.relation, level = state.level,
        needs = C.rules().needsAt(state, C.worldHours()), skills = C.rules().copy(state.skills),
        hp = shell ~= nil and math.floor(C.hpFraction(shell) * 100 + 0.5) or nil, loaded = shell ~= nil,
        riding = ProjectALife.CompanionRide ~= nil and ProjectALife.CompanionRide.riding[uid] ~= nil,
    }
end

function C.sendRoster(player)
    local key = C.playerKey(player)
    local rows = {}
    for _, uid in ipairs(C.roster(key)) do
        local row = C.snapshot(uid)
        if row ~= nil then rows[#rows + 1] = row end
    end
    return C.reply(player, "companionRoster", { rows = rows })
end

function C.emit(name, fields)
    local telemetry = ProjectALife.Telemetry
    if telemetry ~= nil and type(telemetry.emit) == "function" then pcall(telemetry.emit, name, fields) end
end

function C.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or type(command) ~= "string" or string.sub(command, 1, 9) ~= "companion" then return end
    if not C.gateOpen(player, C.nowMs()) then return end
    args = type(args) == "table" and args or {}
    local ok, failure = pcall(C.handle, command, player, args)
    if not ok then
        C.metrics.faults = (C.metrics.faults or 0) + 1
        C.lastFault = tostring(failure)
    end
end

function C.findProfileRecord(profileId)
    local actors = ProjectALife.ActorRegistry
    if actors == nil or type(actors.records) ~= "table" then return nil end
    for uid, record in pairs(actors.records) do
        if type(record) == "table" and record.profileId == profileId and record.lifecycle ~= "dead" then return uid, record end
    end
    return nil
end

function C.bringNear(shell, player)
    local px, py, pz = C.xyz(player)
    if px == nil then return false end
    for ring = 1, C.settings.placeReach + 1 do
        for step = 0, 7 do
            local angle = step * math.pi / 4
            local square = C.safeSquare(px + math.cos(angle) * (ring + 0.5), py + math.sin(angle) * (ring + 0.5), pz)
            if square ~= nil then
                local fence = ProjectALife.AIFence
                if fence ~= nil and type(fence.moveBody) == "function" then
                    pcall(fence.moveBody, shell, square:getX() + 0.5, square:getY() + 0.5, square:getZ())
                end
                return true
            end
        end
    end
    return false
end

function C.spawnProfile(player, args)
    local debug = ProjectALife.DebugService
    if debug == nil or type(debug.authorizedPlayer) ~= "function" or not debug.authorizedPlayer(player) then
        return C.refuse(player, "admin_required")
    end
    local profileId = tostring(args.profile or C.rules().ARIANNE.id)
    if C.rules().defaultsFor(profileId) == nil then return C.refuse(player, "not_candidate") end
    local uid = C.findProfileRecord(profileId)
    if uid ~= nil then
        local shell = C.shellOf(uid)
        if shell ~= nil and C.bringNear(shell, player) then
            C.reply(player, "companionResult", { ok = true, action = "spawn", uid = uid, moved = true })
            return true
        end
        return C.refuse(player, "already_spawned_far", uid)
    end
    if type(debug.spawnEncounter) ~= "function" then return C.refuse(player, "spawn_unavailable") end
    local ok, reason = debug.spawnEncounter(player, { profileId = profileId, count = 1, mode = "patrol", persistent = true, ownerSpawn = true,
        radius = 6, distance = 0, requestId = "companion:" .. profileId .. ":" .. tostring(C.nowMs()) }, true)
    if not ok then return C.refuse(player, reason or "spawn_failed") end
    C.reply(player, "companionResult", { ok = true, action = "spawn" })
    return true
end

function C.handle(command, player, args)
    if command == "companionSpawn" then return C.spawnProfile(player, args) end
    if command == "companionRecruit" then return C.recruit(player, tostring(args.uid or "")) end
    if command == "companionDismiss" then return C.dismiss(player, tostring(args.uid or "")) end
    if command == "companionOrder" then return C.order(player, args) end
    if command == "companionPreset" then return C.setPreset(player, args) end
    if command == "companionTeach" then return C.teach(player, args) end
    if command == "companionRoster" then return C.sendRoster(player) end
    return nil
end

function C.foodValue(item)
    if item == nil then return nil end
    local ok, category = pcall(function() return item:getCategory() end)
    if not ok or tostring(category) ~= "Food" then return nil end
    local thirst, hunger = 0, 0
    pcall(function() thirst = -(tonumber(item:getThirstChange()) or 0) * 100 end)
    pcall(function() hunger = -(tonumber(item:getHungerChange()) or 0) * 100 end)
    local rotten = false
    pcall(function() rotten = item:isRotten() == true end)
    if rotten then return nil end
    return { hunger = hunger, thirst = thirst }
end

function C.consume(shell, state, hours, wish)
    if shell == nil or type(shell.getInventory) ~= "function" then return false end
    local inventory = shell:getInventory()
    if inventory == nil then return false end
    local items = inventory:getItems()
    local best, bestScore, bestValue = nil, 0, nil
    for index = 0, (items ~= nil and items:size() or 0) - 1 do
        local item = items:get(index)
        local value = C.foodValue(item)
        if value ~= nil then
            local score = wish == "drink" and value.thirst or value.hunger
            if score > bestScore then best, bestScore, bestValue = item, score, value end
        end
    end
    if best == nil then return false end
    pcall(function() inventory:Remove(best) end)
    if bestValue.hunger > 0 then C.rules().relieve(state, hours, "food", math.max(10, bestValue.hunger * 2)) end
    if bestValue.thirst > 0 then C.rules().relieve(state, hours, "drink", math.max(10, bestValue.thirst * 2)) end
    if wish == "drink" then C.metrics.drank = C.metrics.drank + 1 else C.metrics.ate = C.metrics.ate + 1 end
    return true
end

function C.tickOne(uid, hours, now)
    local actors = ProjectALife.ActorRegistry
    local record = actors.read(uid)
    local entry = C.entry(record)
    if entry == nil then return end
    local shell = C.shellOf(uid)
    local owner = C.ownerOf(record)
    local player = owner
    local state = C.rules().copy(entry.state or {})
    C.rules().sanitize(state)
    local sleeping = false
    if owner ~= nil then pcall(function() sleeping = owner:isAsleep() == true end) end
    local needs = C.rules().settleNeeds(state, hours, sleeping)
    local changed = false
    local wish = C.rules().needWish(needs)
    local calm = shell ~= nil and C.calm(record, shell, now)
    if shell ~= nil then C.burnTorch(uid, shell, hours, now) end
    if shell ~= nil and not calm then
        C.rules().addStress(state, hours, 2)
        changed = true
    end
    if calm and state.pickup ~= "off" and owner ~= nil and C.flatDistance(owner, shell) <= 8 and C.pickupNear(shell, state) ~= nil then
        changed = true
    end
    if calm and owner ~= nil and state.stealth ~= true then
        local kind, rx, ry = C.remarkNear(state, owner, now)
        if kind ~= nil then
            changed = true
            C.emit("companion_remark", { uid = uid, owner = entry.owner, kind = kind })
            C.reply(player, "companionRemark", { uid = uid, kind = kind, x = rx, y = ry })
        end
    end
    if (wish == "food" or wish == "drink") and calm and C.consume(shell, state, hours, wish) then changed = true end
    if state.pending == "eat" and shell ~= nil then
        C.consume(shell, state, hours, "food")
        state.pending, changed = nil, true
    end
    if shell ~= nil and calm and (state.pending == "heal" or state.pending == "healPlayer" or now >= (tonumber(state.healAtMs) or 0)) then
        local asked = state.pending
        if asked == "healPlayer" then
            C.healPlayer(shell, owner, state)
        elseif asked == "heal" or C.hpFraction(shell) < 0.9 then
            C.healSelf(uid, shell, state)
        end
        if asked ~= nil then state.pending = nil end
        state.healAtMs = now + C.settings.healGapMs
        changed = true
    end
    if type(state.cqb) == "table" and shell ~= nil then
        local cqb = ProjectALife.CompanionCqb
        if cqb ~= nil and type(cqb.ensure) == "function" then pcall(cqb.ensure, entry.owner, state.cqb, now) end
    end
    local backToFollow = false
    if C.fixOn("audcomp_once_orders") then
        local gap = owner ~= nil and shell ~= nil and C.flatDistance(owner, shell) or nil
        backToFollow = shell ~= nil and C.rules().onceDone(state, gap, calm, now)
    elseif state.order == "come" and owner ~= nil and shell ~= nil and C.flatDistance(owner, shell) <= 2.5 then
        backToFollow = true
    end
    if backToFollow then
        C.rules().applyOrder(state, "follow", nil, now)
        changed = true
    end
    if C.rules().wantsToLeave(state) and calm then
        C.dismiss(owner or C.playerByKey(entry.owner), uid, "relation")
        return
    end
    if shell ~= nil and owner ~= nil then C.placeIfLost(record, shell, owner) end
    local due = C.rules().talkDue(state, hours, calm)
    if due ~= nil then
        C.rules().markTalked(state, hours)
        changed = true
        C.emit("companion_talk", { uid = uid, owner = entry.owner, topic = due })
        if player ~= nil then C.reply(player, "companionTalk", { uid = uid, topic = due }) end
    end
    if changed or (hours - (tonumber(entry.state and entry.state.needs and entry.state.needs.atHours) or hours)) >= 0.5 then
        C.write(uid, function(r)
            local held = r.memory.companion
            if type(held) == "table" then held.state = state end
        end)
    end
end

C.TAKE = { Ammo = true, FirstAid = true, Food = true, Weapon = true, Medical = true }
C.REMARKS = { { match = "piano", kind = "piano", skip = "stool" }, { match = "arcade", kind = "arcade" },
    { match = "bathtub", kind = "bath" }, { match = "jukebox", kind = "music" }, { match = "guitar", kind = "guitar" } }
C.REMARK_CLASSES = { IsoTelevision = "tv", IsoRadio = "radio", IsoJukebox = "music", IsoFireplace = "fireplace" }

function C.armorOf(item)
    local armor = false
    pcall(function()
        armor = instanceof(item, "Clothing") == true
            and ((tonumber(item:getBiteDefense()) or 0) > 0 or (tonumber(item:getScratchDefense()) or 0) > 0)
    end)
    return armor
end

function C.locationFree(shell, item)
    local free = false
    pcall(function()
        local location = item:getBodyLocation()
        local worn = shell:getWornItems()
        free = location ~= nil and location ~= "" and worn:getItem(location) == nil
    end)
    return free
end

function C.useFound(shell, item, state)
    if type(state) ~= "table" or state.pickup ~= "use" or not C.armorOf(item) or not C.locationFree(shell, item) then return false end
    local orders = ProjectALife.TalkOrders
    if orders == nil or type(orders.wearArmor) ~= "function" then return false end
    local worn = orders.wearArmor(shell, item) == true
    if worn then C.metrics.worn = (C.metrics.worn or 0) + 1 end
    return worn
end

function C.worthTaking(item, state, shell)
    if item == nil or type(state) ~= "table" then return false end
    if state.pickup == "use" and C.armorOf(item) then return C.locationFree(shell, item) end
    local category, weight = nil, 99
    pcall(function() category = tostring(item:getDisplayCategory()) end)
    pcall(function() weight = tonumber(item:getActualWeight()) or 99 end)
    return C.TAKE[category or ""] == true and weight <= 3
end

function C.pickupNear(shell, state)
    if type(getCell) ~= "function" or shell == nil then return nil end
    local inventory = shell:getInventory()
    if inventory == nil then return nil end
    local carried = 0
    pcall(function() carried = tonumber(inventory:getCapacityWeight()) or 0 end)
    if carried >= 15 then return nil end
    local cell = getCell()
    local x, y, z = math.floor(shell:getX()), math.floor(shell:getY()), math.floor(shell:getZ())
    for dx = -2, 2 do
        for dy = -2, 2 do
            local square = cell:getGridSquare(x + dx, y + dy, z)
            local objects = square ~= nil and square:getWorldObjects() or nil
            for index = 0, (objects ~= nil and objects:size() or 0) - 1 do
                local holder = objects:get(index)
                local item = holder ~= nil and holder:getItem() or nil
                if C.worthTaking(item, state, shell) then
                    local taken = pcall(function()
                        square:transmitRemoveItemFromSquare(holder)
                        holder:removeFromWorld()
                        holder:removeFromSquare()
                        holder:setSquare(nil)
                        inventory:AddItem(item)
                    end)
                    if taken then
                        C.metrics.pickedUp = (C.metrics.pickedUp or 0) + 1
                        C.useFound(shell, item, state)
                        return item
                    end
                end
            end
        end
    end
    return nil
end

function C.propertyOf(object, name)
    local props = nil
    pcall(function() props = object:getProperties() end)
    if props == nil then pcall(function() props = object:getSprite():getProperties() end) end
    if props == nil then return nil end
    local value = nil
    pcall(function() if props:has(name) then value = props:get(name) end end)
    return value
end

function C.remarkKind(object)
    if object == nil or type(instanceof) ~= "function" then return nil end
    for class, kind in pairs(C.REMARK_CLASSES) do
        local ok, yes = pcall(instanceof, object, class)
        if ok and yes == true then return kind end
    end
    local name = C.propertyOf(object, "CustomName")
    if name == nil then return nil end
    name = string.lower(tostring(name))
    for _, row in ipairs(C.REMARKS) do
        if string.find(name, row.match, 1, true) and not (row.skip ~= nil and string.find(name, row.skip, 1, true)) then
            return row.kind
        end
    end
    return nil
end

function C.remarkNear(state, owner, now)
    if type(getCell) ~= "function" or owner == nil then return nil end
    state.remarked = type(state.remarked) == "table" and state.remarked or {}
    if now < (tonumber(state.remarkAtMs) or 0) then return nil end
    state.remarkAtMs = now + C.rules().CHATTER.objectGapMs
    local cell = getCell()
    local x, y, z = math.floor(owner:getX()), math.floor(owner:getY()), math.floor(owner:getZ())
    local reach = C.settings.remarkRadius
    for dx = -reach, reach do
        for dy = -reach, reach do
            local square = cell:getGridSquare(x + dx, y + dy, z)
            local objects = square ~= nil and square:getObjects() or nil
            for index = 0, (objects ~= nil and objects:size() or 0) - 1 do
                local kind = C.remarkKind(objects:get(index))
                local key = kind ~= nil and (kind .. ":" .. (x + dx) .. ":" .. (y + dy)) or nil
                if key ~= nil and state.remarked[key] == nil and state.remarked[kind] == nil then
                    state.remarked[key], state.remarked[kind] = true, true
                    C.metrics.remarks = C.metrics.remarks + 1
                    return kind, x + dx, y + dy
                end
            end
            if square ~= nil and square.getDeadBody ~= nil and square:getDeadBody() ~= nil and state.remarked.corpse == nil then
                state.remarked.corpse = true
                C.metrics.remarks = C.metrics.remarks + 1
                return "corpse", x + dx, y + dy
            end
        end
    end
    state.remarkAtMs = now + C.rules().CHATTER.minGapMs
    return nil
end

C.hitDeedAt = {}

function C.noteOwnerHit(uid, now)
    if type(isClient) == "function" and isClient() then return end
    if now < (C.hitDeedAt[uid] or 0) then return end
    C.hitDeedAt[uid] = now + 30000
    C.deed(uid, "hit_her")
end

function C.calm(actor, shell, now)
    local decisions = ProjectALife.DecisionLoop
    local current = decisions ~= nil and type(decisions.states) == "table" and decisions.states[actor.uid] or nil
    if type(current) == "table" and (current.kind == "combat" or current.kind == "retreat") then return false end
    local perception = ProjectALife.Perception
    local held = perception ~= nil and type(perception.attackers) == "table" and perception.attackers[actor.uid] or nil
    if type(held) == "table" and (tonumber(now) or 0) < (tonumber(held.untilMs) or -1e12) then return false end
    return true
end

function C.floorState(x, y, z)
    if type(getCell) ~= "function" then return "unknown" end
    local cell = getCell()
    local square = cell ~= nil and cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) or nil
    if square == nil then return "unknown" end
    if type(square.TreatAsSolidFloor) == "function" and square:TreatAsSolidFloor() ~= true then return "air" end
    if type(square.isFree) == "function" and square:isFree(false) ~= true then return "blocked" end
    if C.waterAt(square) then return "water" end
    return "ok"
end

function C.waterAt(square)
    if IsoFlagType == nil or IsoFlagType.water == nil or type(square.getProperties) ~= "function" then return false end
    local properties = square:getProperties()
    return properties ~= nil and type(properties.has) == "function" and properties:has(IsoFlagType.water) == true
end

function C.lineClear(x0, y0, x1, y1, z)
    if type(getCell) ~= "function" then return true end
    local cell = getCell()
    if cell == nil then return true end
    local length = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
    local steps = math.max(1, math.ceil(length * 2))
    local px, py = math.floor(x0), math.floor(y0)
    local floorZ = math.floor(z or 0)
    for step = 1, steps do
        local t = step / steps
        local cx, cy = math.floor(x0 + (x1 - x0) * t), math.floor(y0 + (y1 - y0) * t)
        while px ~= cx or py ~= cy do
            local nx, ny = px, py
            if px ~= cx then nx = px + (cx > px and 1 or -1) else ny = py + (cy > py and 1 or -1) end
            local from, to = cell:getGridSquare(px, py, floorZ), cell:getGridSquare(nx, ny, floorZ)
            if from ~= nil and to ~= nil and type(from.isBlockedTo) == "function" and from:isBlockedTo(to) == true then
                return false
            end
            px, py = nx, ny
        end
    end
    return true
end

function C.groundedNear(x, y, z, radius)
    if C.floorState(x, y, z) == "ok" or C.floorState(x, y, z) == "unknown" then return x, y end
    local bestX, bestY, bestD
    local reach = math.max(1, math.floor(tonumber(radius) or 2))
    for dx = -reach, reach do
        for dy = -reach, reach do
            local cx, cy = math.floor(x) + dx + 0.5, math.floor(y) + dy + 0.5
            if C.floorState(cx, cy, z) == "ok" then
                local d = (cx - x) ^ 2 + (cy - y) ^ 2
                if bestD == nil or d < bestD then bestX, bestY, bestD = cx, cy, d end
            end
        end
    end
    return bestX, bestY
end

function C.safeSquare(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    local square = cell ~= nil and cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) or nil
    if square == nil then return nil end
    if type(square.isFree) ~= "function" or square:isFree(false) ~= true then return nil end
    if type(square.TreatAsSolidFloor) == "function" and square:TreatAsSolidFloor() ~= true then return nil end
    if C.waterAt(square) then return nil end
    return square
end

function C.stationary(actor)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("fix5_companion_hold") ~= true then return false end
    local entry = C.entry(actor)
    local state = entry ~= nil and type(entry.state) == "table" and entry.state or nil
    local move = state ~= nil and state.move or nil
    return move == "hold" or move == "wait" or move == "cover"
end

function C.placeIfLost(actor, shell, owner)
    if C.stationary(actor) then return false end
    local guard = ProjectALife.CompanionFollow
    if guard ~= nil and type(guard.holdPlace) == "function" and guard.holdPlace(actor, shell, owner, C.nowMs()) then
        return false
    end
    local distance = C.flatDistance(shell, owner)
    local _, _, sz = C.xyz(shell)
    local _, _, pz = C.xyz(owner)
    if math.abs((sz or 0) - (pz or 0)) > 0.5 then distance = 99 end
    local onScreen = false
    pcall(function() onScreen = shell:isOnScreen() == true end)
    local seen = false
    pcall(function() seen = owner:CanSee(shell) == true end)
    local follow = ProjectALife.CompanionFollow
    local reach = follow ~= nil and follow.teleportTiles() or nil
    if C.rules().catchUp(distance, seen, onScreen, reach) ~= "place" then return false end
    local px, py, pz2 = C.xyz(owner)
    local facing = 0
    pcall(function() facing = owner:getForwardDirection():getDirection() end)
    for ring = 1, C.settings.placeReach do
        for step = 0, 7 do
            local angle = facing + math.pi + (step - 3.5) * 0.45
            local x, y = px + math.cos(angle) * (ring + 1), py + math.sin(angle) * (ring + 1)
            local square = C.safeSquare(x, y, pz2)
            if square ~= nil then
                local fence = ProjectALife.AIFence
                if fence ~= nil and type(fence.moveBody) == "function" then
                    pcall(fence.moveBody, shell, square:getX() + 0.5, square:getY() + 0.5, square:getZ())
                else
                    pcall(function() shell:setX(square:getX() + 0.5); shell:setY(square:getY() + 0.5); shell:setZ(square:getZ()) end)
                end
                C.metrics.placed = C.metrics.placed + 1
                if follow ~= nil then follow.accept(actor.uid, shell) end
                return true
            end
        end
    end
    return false
end

function C.tick()
    if not C.enabled() then return end
    if type(isClient) == "function" and isClient() then return end
    local now = C.nowMs()
    if now - C.lastTick < C.settings.tickMs then return end
    C.lastTick = now
    local actors = ProjectALife.ActorRegistry
    if actors == nil or type(actors.records) ~= "table" then return end
    local hours = C.worldHours()
    local uids, parked = {}, {}
    for uid, record in pairs(actors.records) do
        local memory = type(record) == "table" and record.memory or nil
        if type(memory) == "table" and type(memory.companion) == "table" then
            if record.lifecycle == "active" then
                uids[#uids + 1] = uid
            elseif record.lifecycle == "dormant" and ProjectALife.CompanionFollow ~= nil then
                parked[#parked + 1] = uid
            end
        end
    end
    local guard = ProjectALife.CompanionFollow
    for _, uid in ipairs(uids) do
        pcall(C.tickOne, uid, hours, now)
        if guard ~= nil and type(guard.guardTick) == "function" then pcall(guard.guardTick, actors.records[uid], now) end
    end
    for _, uid in ipairs(parked) do
        local record = actors.records[uid]
        if record ~= nil then
            pcall(ProjectALife.CompanionFollow.carry, record, now)
            if type(guard.guardTick) == "function" then pcall(guard.guardTick, record, now) end
        end
    end
end

function C.qaLine()
    local m = C.metrics
    local parts = {}
    for reason, count in pairs(m.refusedBy) do parts[#parts + 1] = reason .. ":" .. count end
    table.sort(parts)
    return "[ALIFE-QA] Companions: enabled=" .. tostring(C.enabled()) .. " recruited=" .. m.recruited
        .. " dismissed=" .. m.dismissed .. " orders=" .. m.orders .. " spared=" .. m.spared .. " softened=" .. m.softened
        .. " zombiesSkipped=" .. m.zombiesSkipped .. " humansSkipped=" .. m.humansSkipped .. " shotsRefused=" .. m.shotsRefused
        .. " placed=" .. m.placed .. " ate=" .. m.ate .. " drank=" .. m.drank .. " refusedBy=" .. table.concat(parts, ",")
end

if type(Events) == "table" then
    if Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then
        Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:C.onClientCommand", C.onClientCommand) or C.onClientCommand)
    end
    if Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeCompanions", C.tick, C.audfixOn("audfix_a15_ticks") and { every = 30 } or nil) else Events.OnTick.Add(C.tick) end
    end
end

return C
