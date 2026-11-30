require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAIFence"

ProjectALife = ProjectALife or {}

local Crossfire = {
    settings = {
        nearNpcTiles = 2.5,
        nearLineTiles = 1.5,
        windowMs = 30000,
        friendlyBudget = 3,
        otherBudget = 2,
        shoveBudget = 3,
        volleyMs = 150,
        accidentMs = 1500,
        accidentCarefulMs = 300000,
        voiceGapMs = 4000,
        ledgerCap = 128,
        scanCap = 1000,
    },
    ledger = {},
    ledgerCount = 0,
    remote = nil,
    qaListed = false,
    metrics = { forgiven = 0, shoves = 0, budget = 0, noZombie = 0, hostile = 0, stomp = 0, accidents = 0, crewCareful = 0 },
}
ProjectALife.Crossfire = Crossfire

function Crossfire.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Crossfire.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Crossfire.isPlayer(player)
    return player ~= nil and type(instanceof) == "function" and instanceof(player, "IsoPlayer") == true
end

function Crossfire.xyz(body)
    if body == nil or type(body.getX) ~= "function" or type(body.getY) ~= "function" then return nil end
    local z = 0
    if type(body.getZ) == "function" then z = body:getZ() end
    return body:getX(), body:getY(), z
end

function Crossfire.alive(body)
    if body == nil then return false end
    if type(body.isDead) ~= "function" then return true end
    return body:isDead() ~= true
end

function Crossfire.keyOf(player)
    local act = ProjectALife.HostileAct
    if act ~= nil and type(act.keyOf) == "function" then return act.keyOf(player) end
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.playerKey) == "function" then return reputation.playerKey(player) end
    return nil
end

function Crossfire.actorOf(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil, nil end
    local data = shell:getModData()
    if type(data) ~= "table" or type(data.ProjectALifeUID) ~= "string" then return nil, nil end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil, data end
    local actor = registry.read(data.ProjectALifeUID)
    if type(actor) ~= "table" or actor.lifecycle ~= "active" then return nil, data end
    return actor, data
end

function Crossfire.calm(actor, player, key, now)
    local relations = ProjectALife.Relations
    if relations == nil or type(relations.playerStance) ~= "function" then return nil end
    local stance = relations.playerStance(actor, player)
    if stance ~= "friendly" and stance ~= "neutral" and stance ~= "careful" then return nil end
    if type(relations.hostileToPlayer) == "function" and relations.hostileToPlayer(actor, player) == true then return nil end
    local act = ProjectALife.HostileAct
    if act ~= nil then
        if type(act.live) == "function" and act.live(actor.memory, key, now) then return nil end
        if type(act.restraint) == "function" then
            local label = act.restraint(actor, key, now)
            if label ~= nil and label ~= "tolerated" then return nil end
        end
    end
    return stance
end

Crossfire.settings.recentDeadMs = 1500
Crossfire.settings.deathCap = 16
Crossfire.deaths = {}
Crossfire.deathAt = 0
Crossfire.noRows = {}

function Crossfire.recentOn()
    return Crossfire.on("postfixb_crossfire_recent_kill")
end

-- postfixb_crossfire_recent_kill: where and when each real zombie died (ring of deathCap rows)
function Crossfire.onZombieDead(zombie)
    if zombie == nil or not Crossfire.recentOn() then return end
    if type(zombie.getModData) == "function" then
        local data = zombie:getModData()
        if type(data) == "table" and type(data.ProjectALifeUID) == "string" then return end
    end
    local foreign, allies = ProjectALife.ForeignNpc, ProjectALife.ForeignAllies
    if foreign ~= nil and type(foreign.is) == "function" and foreign.is(zombie) then return end
    if allies ~= nil and type(allies.is) == "function" and allies.is(zombie) then return end
    local x, y, z = Crossfire.xyz(zombie)
    if x == nil then return end
    local at = Crossfire.deathAt % Crossfire.settings.deathCap + 1
    Crossfire.deathAt = at
    local row = Crossfire.deaths[at]
    if row == nil then
        row = {}
        Crossfire.deaths[at] = row
    end
    row.x, row.y, row.z, row.ms = x, y, z, Crossfire.now()
end

function Crossfire.deadHook(zombie)
    return ProjectALife.Crossfire.onZombieDead(zombie)
end

-- same near and line test as zombieClose, on the zombies that died in the last recentDeadMs
function Crossfire.recentClose(sx, sy, sz, px, py, lx, ly, length2, now)
    local s = Crossfire.settings
    now = tonumber(now) or Crossfire.now()
    local near, line = s.nearNpcTiles * s.nearNpcTiles, s.nearLineTiles * s.nearLineTiles
    local deaths = Crossfire.deaths
    for index = 1, #deaths do
        local row = deaths[index]
        if now >= row.ms and now - row.ms <= s.recentDeadMs and math.abs((tonumber(row.z) or sz) - sz) < 1.5 then
            local dx, dy = row.x - sx, row.y - sy
            if dx * dx + dy * dy <= near then return true end
            if length2 > 0.01 then
                local t = ((row.x - px) * lx + (row.y - py) * ly) / length2
                if t >= 0 and t <= 1.2 then
                    local cx, cy = px + lx * t - row.x, py + ly * t - row.y
                    if cx * cx + cy * cy <= line then return true end
                end
            end
        end
    end
    return false
end

function Crossfire.zombieClose(shell, player, ranged, now)
    local act = ProjectALife.HostileAct
    local recent = Crossfire.recentOn()
    if not recent and (act == nil or type(act.zombieBodies) ~= "function") then return false end
    local rows = nil
    if act ~= nil and type(act.zombieBodies) == "function" then rows = act.zombieBodies(now) end
    if type(rows) ~= "table" then rows = nil end
    if not recent and (rows == nil or #rows == 0) then return false end
    rows = rows or Crossfire.noRows
    local sx, sy, sz = Crossfire.xyz(shell)
    if sx == nil then return false end
    local px, py = Crossfire.xyz(player)
    local s = Crossfire.settings
    local near, line = s.nearNpcTiles * s.nearNpcTiles, s.nearLineTiles * s.nearLineTiles
    local lx, ly, length2 = 0, 0, 0
    if ranged == true and px ~= nil then
        lx, ly = sx - px, sy - py
        length2 = lx * lx + ly * ly
    end
    for index = 1, math.min(#rows, s.scanCap) do
        local row = rows[index]
        local close = false
        if math.abs((tonumber(row.z) or sz) - sz) < 1.5 then
            local dx, dy = row.x - sx, row.y - sy
            close = dx * dx + dy * dy <= near
            if not close and length2 > 0.01 then
                local t = ((row.x - px) * lx + (row.y - py) * ly) / length2
                if t >= 0 and t <= 1.2 then
                    local cx, cy = px + lx * t - row.x, py + ly * t - row.y
                    close = cx * cx + cy * cy <= line
                end
            end
        end
        if close and Crossfire.alive(row.body) then return true end
    end
    if recent then return Crossfire.recentClose(sx, sy, sz, px, py, lx, ly, length2, now) end
    return false
end

function Crossfire.prune(now)
    if Crossfire.ledgerCount < Crossfire.settings.ledgerCap then return end
    local keep = 0
    for id, entry in pairs(Crossfire.ledger) do
        if now < entry.lastMs or now - entry.lastMs >= Crossfire.settings.windowMs then
            Crossfire.ledger[id] = nil
        else
            keep = keep + 1
        end
    end
    Crossfire.ledgerCount = keep
end

function Crossfire.spend(id, kind, budget, now)
    local s = Crossfire.settings
    local entry = Crossfire.ledger[id]
    if entry == nil then
        Crossfire.prune(now)
        entry = { hitStart = now, hits = 0, shoveStart = now, shoves = 0, lastMs = -1, lastKind = nil, lastForgiven = false, voiceAt = -1 }
        Crossfire.ledger[id] = entry
        Crossfire.ledgerCount = Crossfire.ledgerCount + 1
    end
    if entry.lastKind == kind and entry.lastForgiven == true and now >= entry.lastMs and now - entry.lastMs < s.volleyMs then
        return true, false, entry
    end
    local start, used = entry.hitStart, entry.hits
    if kind == "shove" then start, used = entry.shoveStart, entry.shoves end
    if now < start or now - start >= s.windowMs then start, used = now, 0 end
    local ok = used < budget
    if ok then used = used + 1 end
    if kind == "shove" then
        entry.shoveStart, entry.shoves = start, used
    else
        entry.hitStart, entry.hits = start, used
    end
    entry.lastKind, entry.lastMs, entry.lastForgiven = kind, now, ok
    return ok, true, entry
end

function Crossfire.bark(shell, entry, now)
    if now >= entry.voiceAt and now - entry.voiceAt < Crossfire.settings.voiceGapMs then return end
    entry.voiceAt = now
    local voice = ProjectALife.Voice
    if voice ~= nil and type(voice.play) == "function" then pcall(voice.play, shell, "FRIENDLY_FIRE") end
end

function Crossfire.forgives(shell, player, now, context)
    local metrics = Crossfire.metrics
    if not Crossfire.isPlayer(player) then return false end
    local actor, data = Crossfire.actorOf(shell)
    if actor == nil then return false end
    data.ProjectALifeCrossfireAtMs = nil
    if context.stomp == true then
        metrics.stomp = metrics.stomp + 1
        return false
    end
    local key = Crossfire.keyOf(player)
    if key == nil then return false end
    local stance = Crossfire.calm(actor, player, key, now)
    if stance == nil then
        metrics.hostile = metrics.hostile + 1
        return false
    end
    local s = Crossfire.settings
    local id = tostring(actor.uid) .. "|" .. tostring(key)
    if context.shove == true then
        if not Crossfire.on("shove_no_turn") then return false end
        local shoved = Crossfire.spend(id, "shove", s.shoveBudget, now)
        if shoved then metrics.shoves = metrics.shoves + 1 else metrics.budget = metrics.budget + 1 end
        return shoved
    end
    if not Crossfire.on("ff_crossfire") then return false end
    if not Crossfire.zombieClose(shell, player, context.ranged == true, now) then
        metrics.noZombie = metrics.noZombie + 1
        return false
    end
    local budget = s.otherBudget
    if stance == "friendly" then budget = s.friendlyBudget end
    local ok, spent, entry = Crossfire.spend(id, "hit", budget, now)
    if not ok then
        metrics.budget = metrics.budget + 1
        return false
    end
    data.ProjectALifeCrossfireAtMs = now
    metrics.forgiven = metrics.forgiven + 1
    if spent then Crossfire.bark(shell, entry, now) end
    return true
end

function Crossfire.remoteBlow(shell, shove, stomp, ranged)
    Crossfire.remote = { shell = shell, shove = shove == true and stomp ~= true, stomp = stomp == true, ranged = ranged == true }
end

function Crossfire.contextFor(shell, player)
    local remote = Crossfire.remote
    Crossfire.remote = nil
    if type(remote) == "table" and remote.shell == shell then
        return { shove = remote.shove, stomp = remote.stomp, ranged = remote.ranged, remote = true }
    end
    local fence = ProjectALife.AIFence
    local shoving = fence ~= nil and type(fence.shoving) == "table" and fence.shoving[shell] == true
    local doStomp = false
    pcall(function()
        if player.isDoStomp ~= nil then doStomp = player:isDoStomp() == true end
    end)
    local grounded = false
    if (shoving or doStomp) and fence ~= nil and type(fence.grounded) == "function" then
        local okGround, answer = pcall(fence.grounded, shell)
        grounded = okGround and answer == true
    end
    local stomp = grounded and (doStomp or shoving)
    local ranged = false
    pcall(function()
        local item = player:getPrimaryHandItem()
        ranged = item ~= nil and item.isAimedFirearm ~= nil and item:isAimedFirearm() == true
    end)
    return { shove = shoving and not stomp, stomp = stomp, ranged = ranged, remote = false }
end

function Crossfire.registerQa()
    if Crossfire.qaListed == true then return end
    local service = ProjectALife.DebugService
    if service == nil or type(service.qaModuleNames) ~= "table" then return end
    for _, name in ipairs(service.qaModuleNames) do
        if name == "Crossfire" then
            Crossfire.qaListed = true
            return
        end
    end
    service.qaModuleNames[#service.qaModuleNames + 1] = "Crossfire"
    Crossfire.qaListed = true
end

function Crossfire.friendForgives(shell, player, now)
    local fence = ProjectALife.AIFence
    local base = nil
    if fence ~= nil then base = fence.crossfireBase end
    local forgiven = false
    if type(base) == "function" then forgiven = base(shell, player, now) == true end
    if not Crossfire.on("ff_crossfire") and not Crossfire.on("shove_no_turn") then
        Crossfire.remote = nil
        return forgiven
    end
    Crossfire.registerQa()
    local context = Crossfire.contextFor(shell, player)
    local ok, cross = pcall(Crossfire.forgives, shell, player, Crossfire.now(), context)
    if ok and cross == true then return true end
    if not forgiven then Crossfire.noteCause(shell, context) end
    return forgiven
end

function Crossfire.noteCause(shell, context)
    local careful = ProjectALife.ModuleCareful
    if careful == nil or type(careful.noteCause) ~= "function" then return end
    local cause = "hit"
    if context.shove == true then cause = "shove" end
    if context.remote == true then cause = "mp_" .. cause end
    careful.noteCause(shell, cause)
end

function Crossfire.hook(shell, player, now)
    return ProjectALife.Crossfire.friendForgives(shell, player, now)
end

function Crossfire.install()
    local fence = ProjectALife.AIFence
    if fence == nil or type(fence.friendForgives) ~= "function" then return false end
    if fence.crossfireHook == nil or fence.friendForgives ~= fence.crossfireHook then
        fence.crossfireBase = fence.friendForgives
    end
    fence.crossfireHook = Crossfire.hook
    fence.friendForgives = Crossfire.hook
    return true
end

function Crossfire.fresh(shell, now)
    if shell == nil or type(shell.getModData) ~= "function" then return false end
    local data = shell:getModData()
    if type(data) ~= "table" then return false end
    local at = tonumber(data.ProjectALifeCrossfireAtMs)
    if at == nil then return false end
    now = tonumber(now) or Crossfire.now()
    return now >= at and now - at <= Crossfire.settings.accidentMs
end

function Crossfire.accidentKill(actor, shell, key, killer)
    if not Crossfire.on("ff_crossfire") or not Crossfire.on("ff_accident_kill") then return false end
    if type(actor) ~= "table" or not Crossfire.fresh(shell) then return false end
    local personal = ProjectALife.PersonalRep
    if personal ~= nil and type(personal.classify) == "function" and type(key) == "string" then
        local now = Crossfire.now()
        if type(personal.nowMs) == "function" then now = personal.nowMs() end
        local ok, class = pcall(personal.classify, actor, shell, key, killer, nil, now)
        if not ok or class ~= "accident" then return false end
    end
    Crossfire.registerQa()
    Crossfire.metrics.accidents = Crossfire.metrics.accidents + 1
    return true
end

function Crossfire.accidentCrew(actor, shell, key, killer)
    local act, registry = ProjectALife.HostileAct, ProjectALife.ActorRegistry
    if type(actor) ~= "table" or act == nil or type(act.crewOf) ~= "function"
            or registry == nil or type(registry.update) ~= "function" then return 0 end
    local playerKey = key
    local reputation = ProjectALife.Reputation
    if killer ~= nil and reputation ~= nil and type(reputation.playerKey) == "function" then
        playerKey = reputation.playerKey(killer) or key
    end
    if playerKey == nil then return 0 end
    local untilMs = Crossfire.now() + Crossfire.settings.accidentCarefulMs
    local members = act.crewOf(actor, shell or killer)
    local count = 0
    for index = 1, #members do
        local record = members[index].record
        if type(record) == "table" and record.uid ~= actor.uid and record.lifecycle == "active" then
            registry.update(record.uid, record.revision, function(current)
                current.memory = type(current.memory) == "table" and current.memory or {}
                if type(current.memory.carefulPlayerKeys) ~= "table" then current.memory.carefulPlayerKeys = {} end
                local held = tonumber(current.memory.carefulPlayerKeys[playerKey]) or 0
                if held < untilMs then current.memory.carefulPlayerKeys[playerKey] = untilMs end
            end)
            count = count + 1
        end
    end
    Crossfire.metrics.crewCareful = Crossfire.metrics.crewCareful + count
    return count
end

Crossfire.install()
Crossfire.registerQa()

if type(Events) == "table" and Events.OnZombieDead ~= nil and type(Events.OnZombieDead.Add) == "function" then
    local safe = ProjectALife.SafeCall
    if safe ~= nil and type(safe.wrap) == "function" then
        Events.OnZombieDead.Add(safe.wrap("OnZombieDead:Crossfire.onZombieDead", Crossfire.deadHook))
    else
        Events.OnZombieDead.Add(Crossfire.deadHook)
    end
end

return Crossfire
