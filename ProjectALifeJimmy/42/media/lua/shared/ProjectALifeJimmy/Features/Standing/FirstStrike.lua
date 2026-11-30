-- Who started it: for each player and NPC group, who struck first in the last 60 s (FS.windowMs).
--   their side  one of the group hits or shoots at the player, raises a gun at them, hits one of the player's
--               residents or allies, holds them up (A-Life's robbery), or turns hostile after a careful warning
--   the player  hits one of the group first (Standing's F.enqueue), aims a gun at one of them (A-Life's ThreatWatch),
--               or one of their residents or allies hits one of them first
-- Whoever started it keeps it while the window lasts: their answering blows don't change it, and each new act by the
-- starter renews it. While their side started it, anything the player does to that group is self-defense
-- (Standing's F.hostileAtDeed), so no rumor of it spreads.
-- Where it's seen: an NPC's attacks and aims run where its AI runs (the owning client in MP), so a client sends
-- "firstStrike" to the server (at most every 5 s per NPC and player). The server takes it only from the player whose
-- client runs that NPC, at most every 4 s per NPC and player, and not while A-Life's Perception has that player as the
-- NPC's attacker. A player's hit can reach the server after the NPC's answer to it, so a player's act within 1.5 s of
-- a relayed start takes it over. Hits on NPCs (Perception.noteAttacker, which A-Life calls on the server for relayed
-- hits too), a player's aim (ThreatWatch), robberies and careful turns happen on the server already.
-- Kept in memory only: a minute's record isn't worth saving.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local FS = J.FirstStrike or { windowMs = 60000, relayEveryMs = 5000, relayTiles = 60, heardEveryMs = 4000,
    relayGraceMs = 1500 }
J.FirstStrike = FS
FS.pairs = FS.pairs or {}
FS.sent, FS.sentCount = FS.sent or {}, FS.sentCount or 0
FS.heard, FS.heardCount = FS.heard or {}, FS.heardCount or 0
FS.metrics = FS.metrics or { theirs = 0, players = 0, relayed = 0 }

local function enabled() return J.enabled("first_strike") end

-- The group a record belongs to, as Standing counts groups: its squad, its outpost, or itself alone.
function FS.groupOf(record)
    if type(record) ~= "table" then return nil end
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.groupId ~= nil then return tostring(memory.groupId) end
    if memory.outpostId ~= nil then return "outpost:" .. tostring(memory.outpostId) end
    if record.uid ~= nil then return "uid:" .. tostring(record.uid) end
    return nil
end

-- Record who acted: by = "them" (the group) or "player". Returns true when it counts (started or renewed).
-- relayed: told by an MP client, so a player's act arriving within relayGraceMs of that start takes it over.
-- striker: the uid of the player's resident or ally whose blow it was (kept with the record, see FS.struckBy).
function FS.note(key, record, by, why, now, relayed, striker)
    local group = FS.groupOf(record)
    if key == nil or group == nil or (by ~= "them" and by ~= "player") then return false end
    now = now or J.nowMs()
    local id = tostring(key) .. "|" .. group
    local entry = FS.pairs[id]
    if entry ~= nil and now - entry.atMs > FS.windowMs then entry = nil end
    if entry ~= nil and entry.by ~= by then
        if not (by == "player" and entry.relayed and now - entry.sinceMs <= FS.relayGraceMs) then return false end
        entry = nil   -- the player's act was first; it only reached the server after their answer
    end
    if entry == nil then
        for other, old in pairs(FS.pairs) do
            if now - old.atMs > FS.windowMs then FS.pairs[other] = nil end
        end
        if by == "them" then FS.metrics.theirs = FS.metrics.theirs + 1 else FS.metrics.players = FS.metrics.players + 1 end
        J.log(string.format("first strike: %s started it between %s and group %s (%s)",
            by == "them" and "the group" or tostring(key), tostring(key), group, tostring(why)))
    end
    local strikers = {}
    for uid in pairs(entry and entry.strikers or {}) do strikers[uid] = true end
    if striker ~= nil and by == "player" then strikers[tostring(striker)] = true end
    FS.pairs[id] = { by = by, atMs = now, why = why or (entry and entry.why), sinceMs = entry and entry.sinceMs or now,
        relayed = entry == nil and relayed == true or (entry ~= nil and entry.relayed), strikers = strikers }
    return true
end

-- The fight goes on: the answering blows of the group the player's side started it with keep the record alive (they
-- don't change who started it).
function FS.touch(key, record, now)
    local group = FS.groupOf(record)
    local entry = key ~= nil and group ~= nil and FS.pairs[tostring(key) .. "|" .. group] or nil
    now = now or J.nowMs()
    if entry == nil or entry.by ~= "player" or now - entry.atMs > FS.windowMs then return false end
    entry.atMs = now
    return true
end

-- Did the player's side start it with this record's group by one of its people (a resident or ally) striking first, and
-- was that person this one (uid)? Not for a player's own aim or blow, nor for another resident of the player's.
function FS.struckBy(key, record, uid, now)
    local group = FS.groupOf(record)
    if key == nil or group == nil or uid == nil then return false end
    local entry = FS.pairs[tostring(key) .. "|" .. group]
    now = now or J.nowMs()
    if entry == nil or entry.by ~= "player" or now - entry.atMs > FS.windowMs then return false end
    return type(entry.strikers) == "table" and entry.strikers[tostring(uid)] == true
end

-- Did this record's group start it with this player within the window? Not yet while a relayed start is new enough
-- for the player's act to take it over.
function FS.defending(key, record, now)
    local group = FS.groupOf(record)
    if key == nil or group == nil then return false end
    local entry = FS.pairs[tostring(key) .. "|" .. group]
    now = now or J.nowMs()
    if entry == nil or entry.by ~= "them" or now - entry.atMs > FS.windowMs then return false end
    return not (entry.relayed and now - entry.sinceMs <= FS.relayGraceMs)
end

-- Who started it between this player and this record's group within the window: "them", "player", or nil.
function FS.starter(key, record, now)
    local group = FS.groupOf(record)
    if key == nil or group == nil then return nil end
    local entry = FS.pairs[tostring(key) .. "|" .. group]
    now = now or J.nowMs()
    if entry == nil or now - entry.atMs > FS.windowMs then return nil end
    return entry.by
end

-- Players on this machine (single player, split screen) and online (server).
function FS.players()
    local out, seen = {}, {}
    local function add(p)
        if p ~= nil and not seen[p] then seen[p] = true out[#out + 1] = p end
    end
    if type(getSpecificPlayer) == "function" then
        for index = 0, 3 do
            local ok, p = pcall(getSpecificPlayer, index)
            if ok then add(p) end
        end
    end
    if J.isMultiplayer() and type(getOnlinePlayers) == "function" then
        local ok, list = pcall(getOnlinePlayers)
        local _, size = J.call(ok and list or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local _, p = J.call(list, "get", i)
            add(p)
        end
    end
    return out
end

function FS.playerByKey(key)
    for _, p in ipairs(FS.players()) do
        if J.playerKey(p) == key then return p end
    end
    return nil
end

-- A-Life's record for an NPC shell (the MP mirror on a client), or nil.
function FS.recordOfShell(shell)
    local safety = J.NpcSafety
    if safety and type(safety.recordOf) == "function" then
        local ok, record = pcall(safety.recordOf, shell)
        if ok and type(record) == "table" then return record end
    end
    local _, data = J.call(shell, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    local registry = ProjectALife and ProjectALife.ActorRegistry
    if uid == nil or registry == nil or type(registry.read) ~= "function" then return nil end
    return registry.read(tostring(uid))
end

-- The NPC (record) went for this player. Noted here on the server or in single player; an MP client tells the server.
function FS.report(record, player, why)
    local key = J.playerKey(player)
    if type(record) ~= "table" or key == nil or not enabled() then return false end
    if J.isAuthority() then return FS.note(key, record, "them", why) end
    if record.uid == nil or type(sendClientCommand) ~= "function" then return false end
    local id, now = tostring(record.uid) .. "|" .. key, J.nowMs()
    if FS.sent[id] ~= nil and now - FS.sent[id] < FS.relayEveryMs then return false end
    if FS.sentCount >= 256 then FS.sent, FS.sentCount = {}, 0 end
    if FS.sent[id] == nil then FS.sentCount = FS.sentCount + 1 end
    FS.sent[id] = now
    FS.metrics.relayed = FS.metrics.relayed + 1
    sendClientCommand(J.MODULE, "firstStrike", { uid = tostring(record.uid), player = key, why = why })
    return true
end

FS.relayReasons = { attack = true, shot = true, aim = true }

-- Is this player the NPC's attacker in A-Life's Perception right now (their hit was noted first)?
function FS.attackedBy(uid, key, now)
    local perception = ProjectALife and ProjectALife.Perception
    local held = perception and type(perception.attackers) == "table" and perception.attackers[uid] or nil
    if type(held) ~= "table" or held.kind ~= "player" or held.attacker == nil then return false end
    if now > (tonumber(held.untilMs) or 0) then return false end
    return J.playerKey(held.attacker) == key
end

-- Server: a client saw an NPC it runs go for a player. Only from the player running that NPC, within the rate, for a
-- living NPC near that player who hasn't just been hit by them.
function FS.onCommand(sender, args)
    if not enabled() or type(args) ~= "table" or type(args.uid) ~= "string" or type(args.player) ~= "string"
            or not FS.relayReasons[args.why] then return false end
    local acts = J.Acts
    if acts == nil or type(acts.senderOwns) ~= "function" or not acts.senderOwns(sender, args.uid) then return false end
    local id, now = args.uid .. "|" .. args.player, J.nowMs()
    if FS.heard[id] ~= nil and now - FS.heard[id] < FS.heardEveryMs then return false end
    if FS.heardCount >= 512 then FS.heard, FS.heardCount = {}, 0 end
    if FS.heard[id] == nil then FS.heardCount = FS.heardCount + 1 end
    FS.heard[id] = now
    if FS.attackedBy(args.uid, args.player, now) then return false end
    local registry = ProjectALife and ProjectALife.ActorRegistry
    local record = registry and type(registry.read) == "function" and registry.read(args.uid) or nil
    if type(record) ~= "table" or record.lifecycle == "dead" then return false end
    local target = FS.playerByKey(args.player)
    local nx, ny = J.xy(record.worldPosition)
    local okX, px = J.call(target, "getX")
    local okY, py = J.call(target, "getY")
    if nx == nil or not okX or not okY or (nx - px) ^ 2 + (ny - py) ^ 2 > FS.relayTiles ^ 2 then return false end
    return FS.note(args.player, record, "them", args.why, now, true)
end

-- Combat.resolveAttack(actor, shell, target, shove, reaction): a blow or shot landed on (or a shot fired at) a player.
function FS.onAttack(actor, target, hit, reaction)
    if not J.isa(target, "IsoPlayer") then return false end
    if reaction == "Shot" then return FS.report(actor, target, "shot") end
    if hit then return FS.report(actor, target, "attack") end
    return false
end

-- Combat.readyPresetFor(shell, weapon, target): an NPC raising a gun at a player.
function FS.onAim(shell, weapon, target)
    if not J.isa(target, "IsoPlayer") then return false end
    local _, gun = J.call(weapon, "isAimedFirearm")
    if gun ~= true then return false end
    return FS.report(FS.recordOfShell(shell), target, "aim")
end

-- Perception.noteAttacker(victimUid, attacker, holdMs, kind), kind "actor": an NPC hit another. A blow on a player's
-- resident or ally is the attacker's group starting it with that player; a blow by one of them, the player's side.
function FS.onActorHit(victimUid, attackerShell)
    local registry = ProjectALife and ProjectALife.ActorRegistry
    local safety = J.NpcSafety
    if registry == nil or type(registry.read) ~= "function" or safety == nil then return 0 end
    local victim = victimUid ~= nil and registry.read(tostring(victimUid)) or nil
    local attacker = FS.recordOfShell(attackerShell)
    if type(victim) ~= "table" or type(attacker) ~= "table" then return 0 end
    local n = 0
    for _, player in ipairs(FS.players()) do
        local key = J.playerKey(player)
        local function yours(record)
            local okR, resident = pcall(safety.yourResident, record, player)
            if okR and resident then return true end
            local okA, ally = pcall(safety.yourAlly, record, player)
            return okA and ally == true
        end
        if key ~= nil and yours(victim) and not yours(attacker) then
            if FS.note(key, attacker, "them", "hit your people") then n = n + 1
            elseif FS.touch(key, attacker) then n = n + 1 end   -- answering a resident who struck first: the fight goes on
        elseif key ~= nil and yours(attacker) and not yours(victim) then
            if FS.note(key, victim, "player", "your people hit first", nil, nil, attacker.uid) then n = n + 1 end
        end
    end
    return n
end

-- ModuleRobbery.start(crew, player, playerKey, ...): a crew holds the player up.
function FS.onRobbery(crew, player, playerKey)
    local key = playerKey or J.playerKey(player)
    if type(crew) ~= "table" or key == nil then return 0 end
    local n = 0
    for _, member in ipairs(type(crew.members) == "table" and crew.members or {}) do
        if type(member) == "table" and FS.note(key, member.record, "them", "hold-up") then n = n + 1 end
    end
    return n
end

-- ModuleCareful.writeTurned(registry, members, playerKey): a careful group turns on the player after its warnings.
-- (A player's hit or aim turns them through the same call, but the player is already noted as the starter by then.)
-- Members are a squad and its outpost's people together, so each group among them is noted. Returns how many.
function FS.onTurned(registry, members, playerKey)
    if playerKey == nil or type(members) ~= "table" or registry == nil or type(registry.read) ~= "function" then return 0 end
    local n, seen = 0, {}
    for _, uid in ipairs(members) do
        local record = registry.read(uid)
        local group = FS.groupOf(record)
        if group ~= nil and not seen[group] then
            seen[group] = true
            if FS.note(playerKey, record, "them", "careful warning ignored") then n = n + 1 end
        end
    end
    return n
end

-- ThreatWatch.react(record, shell, player, kind, now), kind "aim": the player has a gun on one of them. Not for a
-- group already hostile to the player (A-Life's own test), nor for the player's own side (their people, followers:
-- Core J.isOwnSide) or anyone A-Life counts as busy with a fight (ThreatWatch.fightingOther, which Aim calm extends to
-- allies in a fight): aiming past them isn't a first strike.
function FS.onAimedAt(record, player, kind, now)
    if kind ~= "aim" or type(record) ~= "table" then return false end
    if J.isOwnSide(record, player) then return false end
    local watch = ProjectALife and ProjectALife.ThreatWatch
    if watch and type(watch.fightingOther) == "function" then
        local okF, busy = pcall(watch.fightingOther, record, J.playerKey(player), tonumber(now) or J.nowMs())
        if okF and busy == true then return false end
    end
    local relations = ProjectALife and ProjectALife.Relations
    if relations and type(relations.hostileToPlayer) == "function" then
        local ok, hostile = pcall(relations.hostileToPlayer, record, player)
        if ok and hostile == true then return false end
    end
    return FS.note(J.playerKey(player), record, "player", "aimed at them")
end

J.feature{
    id = "first_strike", option = "Standing_Enabled", default = true,
    commands = { firstStrike = function(player, args) FS.onCommand(player, args) end },
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { first_strike_theirs = delta("first_strike_theirs", FS.metrics.theirs),
            first_strike_players = delta("first_strike_players", FS.metrics.players) }
    end,
    install = function()
        J.wrap("first_strike", "ProjectALife.Combat", "resolveAttack", function(original)
            return function(actor, shell, target, shove, reaction, ...)
                local hit = original(actor, shell, target, shove, reaction, ...)
                if enabled() then pcall(FS.onAttack, actor, target, hit, reaction) end
                return hit
            end
        end)
        J.wrap("first_strike", "ProjectALife.Combat", "readyPresetFor", function(original)
            return function(shell, weapon, target, ...)
                if enabled() then pcall(FS.onAim, shell, weapon, target) end
                return original(shell, weapon, target, ...)
            end
        end)
        J.wrap("first_strike", "ProjectALife.Perception", "noteAttacker", function(original)
            return function(victimUid, attacker, holdMs, kind, ...)
                local a, b = original(victimUid, attacker, holdMs, kind, ...)
                if kind == "actor" and enabled() and J.isAuthority() then pcall(FS.onActorHit, victimUid, attacker) end
                return a, b
            end
        end)
        J.wrap("first_strike", "ProjectALife.ModuleRobbery", "start", function(original)
            return function(crew, player, playerKey, ...)
                if enabled() and J.isAuthority() then pcall(FS.onRobbery, crew, player, playerKey) end
                return original(crew, player, playerKey, ...)
            end
        end)
        J.wrap("first_strike", "ProjectALife.ThreatWatch", "react", function(original)
            return function(record, shell, player, kind, now, ...)
                if enabled() and J.isAuthority() then pcall(FS.onAimedAt, record, player, kind, now) end   -- before it can turn them
                return original(record, shell, player, kind, now, ...)
            end
        end)
        J.wrap("first_strike", "ProjectALife.ModuleCareful", "writeTurned", function(original)
            return function(registry, members, playerKey, ...)
                if enabled() and J.isAuthority() then pcall(FS.onTurned, registry, members, playerKey) end
                return original(registry, members, playerKey, ...)
            end
        end)
    end,
}

return FS
