-- Discretion: NPCs read the situation before they fight.
-- A-Life decides whether to *start* a fight on temperament alone (Risk.mayInitiate:
-- "fresh" won't, veterans always will, hostile factions always do; and anyone hostile
-- to the player may, fresh or not, which the user accepted: our patience below is the brake) and readies the
-- gun whenever it has ammo (Weapons.ensureReady). Here, on the machine running the AI:
--   Picking fights  unless attacked or holding a grudge, an NPC scores it (D.score):
--                   how aggressive their faction and temperament are, whether they're
--                   mourning someone this target killed, the odds (their side's firepower
--                   against yours: a gun in hand counts fully, one slung or holstered less,
--                   your residents too), how close you are (cornered, they fight), low on
--                   ammo against an armed target, lots of zombies in sight (a gunfight would
--                   draw them - the "Louisville effect"). Score >= D.fightAt: they fight.
--   Up close        hostile to you and within hostileFightTiles: no weighing, they fight (D.hostileClose).
--   Keeping away    otherwise they don't just stand there: they back off out of sight
--                   (module jimmy_keep_distance) and watch; come close and they fight.
--                   (They used to stand around, skull on, doing nothing.)
--   Defending       someone defending (a resident against an NPC out to get their base, anyone
--                   Defenders marks as stepping in for a player) scores with a bonus, and counts
--                   the other residents and friendly players near them. Still not worth it: they
--                   don't back off, they stand their ground and call for help (module
--                   jimmy_hold_for_help), and the base's other residents come running. Each time
--                   A-Life asks again they re-weigh, so once help is there they go in together.
--                   Only when help can come (D.helperFor) and nothing is on them or on one of their
--                   people: otherwise they go in (D.noCall), and a hold ends at once (D.holdBroken).
--   Zombies         against a zombie, with zombies thick around or ammo low, they use
--                   melee instead of shooting; against people, the gun again.
-- Hardened temperaments (veteran, predator) are bolder, not suicidal. Self-defence
-- is always allowed. Zombies that don't concern them are already skipped (ZombieFocus).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local D = { zombieRadius = 25, crewRadius = 20, cacheMs = 3000, zombieScanCap = 600, sightChecks = 40, closeRadius = 3,
    lowAmmo = 6, gunScore = 8, meleeScore = 3,
    thresholds = {   -- by temperament: outgunned ratio, zombies for "too loud", zombies for melee
        default = { outgunned = 0.8, loud = 15, melee = 8 },
        hardened = { outgunned = 0.5, loud = 30, melee = 15 },
    },
    cache = {}, metrics = { weighed = 0, heldOff = 0, outgunned = 0, lowAmmo = 0, tooLoud = 0, melee = 0, rearmed = 0, fought = 0, keptAway = 0 },
    -- The fight score (see D.score): fight at fightAt or more.
    fightAt = 0.5, carriedScore = 5, unarmedScore = 1,
    factionAggression = { hostile = 0.6, careful = 0.35, neutral = 0.25, friendly = 0.15, allied = 0.1 },
    temper = { predator = 0.3, veteran = 0.15, seasoned = 0, fresh = -0.15 },
    near = { { 8, 0.35 }, { 15, 0.15 } }, oddsWeight = 0.4, oddsMin = -0.6, oddsMax = 0.4,
    lowAmmoCost = 0.35, loudCost = 0.6, mourning = 0.3,
    keep = { tiles = 20, holdMs = 20000 }, holding = {}, logged = {}, logMs = 30000,
    defendBonus = 0.25, togetherBonus = 0.1, defendMs = 3000, defending = {},
    patienceMs = 20000, waiting = {}, commitMs = 120000, committed = {}, sweepMs = 1000, unsaid = {}, attackNoted = {},
    attackEncounters = { raid = true, fullscale_raid = true, assassination = true },
    huntIntents = { hunt_nearby = true, manhunt_player = true, assault_player = true, full_raid = true },
    standing = {}, rallies = {}, rally = { radius = 40, holdMs = 20000, keepMs = 60000, afterFightMs = 15000, arrive = 5 },
    onTiles = 4, onFriendTiles = 2 }
J.Discretion = D

local function enabled() return J.enabled("discretion") end

local function isa(object, class)
    if object == nil or type(instanceof) ~= "function" then return false end
    local ok, yes = pcall(instanceof, object, class)
    return ok and yes == true
end

local function uidOfShell(shell)
    local ok, data = J.call(shell, "getModData")
    local uid = ok and type(data) == "table" and data.ProjectALifeUID or nil
    return type(uid) == "string" and uid ~= "" and uid or nil
end

local function isNpcShell(object) return uidOfShell(object) ~= nil end
local function isZombie(object) return isa(object, "IsoZombie") and not isNpcShell(object) end

-- Every NPC this machine runs with its shell (Executor in MP; Watchdog bindings in single player, where the
-- Executor isn't used). fn(uid, record, shell).
local function eachShell(fn)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local executor = ProjectALife and ProjectALife.Executor
    if actors == nil or type(actors.read) ~= "function" then return end
    local uids, seen = {}, {}
    for _, uid in ipairs(J.aiUids()) do if not seen[uid] then seen[uid] = true uids[#uids + 1] = uid end end
    if executor and type(executor.executed) == "table" then
        for uid in pairs(executor.executed) do if not seen[uid] then seen[uid] = true uids[#uids + 1] = uid end end
    end
    for _, uid in ipairs(uids) do
        local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
        local entry = executor and type(executor.executed) == "table" and executor.executed[uid] or nil
        local shell = (type(binding) == "table" and binding.shell) or (type(entry) == "table" and entry.shell) or nil
        local record = shell and actors.read(uid)
        if record ~= nil then fn(uid, record, shell) end
    end
end
D.eachShell = eachShell

-- Rounds left for the gun in hand: loaded + A-Life's reserve for its slot (J.reserveKey). It used to read the primary
-- reserve always, so a pistol in the secondary slot was judged by the rifle's spare rounds.
function D.rounds(shell)
    local _, item = J.call(shell, "getPrimaryHandItem")
    local _, ranged = J.call(item, "isRanged")
    if ranged ~= true then return nil end
    local magazines = ProjectALife and ProjectALife.MagazineState
    local loaded = 0
    if magazines and type(magazines.current) == "function" then
        local ok, n = pcall(magazines.current, item)
        loaded = ok and tonumber(n) or 0
    end
    local _, data = J.call(shell, "getModData")
    local reserve = type(data) == "table" and tonumber(data[J.reserveKey(data, item)]) or 0
    return loaded + reserve
end

-- A gun slung or holstered on a character (visible, but not in hand).
function D.carriesGun(character)
    local okA, attached = J.call(character, "getAttachedItems")
    local _, size = J.call(okA and attached or nil, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, entry = J.call(attached, "get", i)
        local _, item = J.call(entry, "getItem")
        local _, ranged = J.call(item, "isRanged")
        if ranged == true then return true end
    end
    return false
end

-- How dangerous a character looks in a fight: a gun in hand (with ammo) most, a gun slung or
-- holstered less, melee less again, empty hands least.
function D.firepower(character)
    local _, item = J.call(character, "getPrimaryHandItem")
    local _, ranged = J.call(item, "isRanged")
    if ranged ~= true then
        if D.carriesGun(character) then return D.carriedScore end
        local _, fullType = J.call(item, "getFullType")
        return (item ~= nil and fullType ~= "Base.BareHands") and D.meleeScore or D.unarmedScore   -- (A-Life's unarmed fallback is empty hands)
    end
    if isNpcShell(character) then
        local rounds = D.rounds(character)
        if rounds ~= nil and rounds < D.lowAmmo then return D.meleeScore end
    end
    return D.gunScore
end

-- Zombies the NPC can see within radius of (x, y): line of sight (the engine's
-- CanSee), plus any within a few tiles (heard, or right on top of them). Capped
-- scan; NPC shells are zombies to the engine. Without a viewer, every zombie in range.
-- cacheKey: reuse the count for a few seconds (per NPC).
function D.zombiesNear(x, y, cacheKey, viewer)
    local now = J.nowMs()
    local hit = cacheKey and D.cache["z:" .. cacheKey]
    if hit and now < hit.untilMs then return hit.n end
    local n = D.countZombies(x, y, viewer)
    if cacheKey then D.cache["z:" .. cacheKey] = { n = n, untilMs = now + D.cacheMs } end
    return n
end

function D.countZombies(x, y, viewer)
    local okCell, cell = pcall(getCell)
    local okList, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(okList and list or nil, "size")
    local n, checks, r2, close2 = 0, 0, D.zombieRadius * D.zombieRadius, D.closeRadius * D.closeRadius
    local sight = viewer ~= nil and J.has(viewer, "CanSee")
    for i = 0, math.min((tonumber(size) or 0), D.zombieScanCap) - 1 do
        local z = list:get(i)
        local _, zx = J.call(z, "getX")
        local _, zy = J.call(z, "getY")
        local d2 = (tonumber(zx) and tonumber(zy)) and (zx - x) ^ 2 + (zy - y) ^ 2 or nil
        if d2 ~= nil and d2 <= r2 and z ~= viewer and not isNpcShell(z) then
            if not sight or d2 <= close2 then
                n = n + 1
            elseif checks < D.sightChecks then
                checks = checks + 1
                local _, seen = J.call(viewer, "CanSee", z)
                if seen == true then n = n + 1 end
            end
        end
    end
    return n
end

-- Firepower of a character's side: them plus their crew (NPCs) or nearby players.
local function sidePower(center, groupId)
    local okX, cx = J.call(center, "getX")
    local okY, cy = J.call(center, "getY")
    if not (okX and okY) then return D.firepower(center) end
    local total = D.firepower(center)
    local player = isa(center, "IsoPlayer")
    local function near(shell)
        local _, sx = J.call(shell, "getX")
        local _, sy = J.call(shell, "getY")
        return tonumber(sx) and (sx - cx) ^ 2 + (sy - cy) ^ 2 <= D.crewRadius ^ 2
    end
    eachShell(function(uid, record, shell)
        if shell == center then return end
        local m = type(record.memory) == "table" and record.memory or {}
        -- their own crew; around a player, residents (they fight for them)
        if ((groupId ~= nil and m.groupId == groupId) or (player and type(m.jimmyResident) == "table")) and near(shell) then
            total = total + D.firepower(shell)
        end
    end)
    if isa(center, "IsoPlayer") then
        local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
        local okSize, size = J.call(players, "size")
        for i = 0, (okSize and size or 0) - 1 do
            local p = players:get(i)
            local _, px = J.call(p, "getX")
            local _, py = J.call(p, "getY")
            if p ~= center and tonumber(px) and (px - cx) ^ 2 + (py - cy) ^ 2 <= D.crewRadius ^ 2 then total = total + D.firepower(p) end
        end
    end
    return total
end

-- A defender's side beyond their own crew: the other residents of their base, and players near them who
-- they're friendly with (their base's people, the player they're protecting).
function D.alliesOf(actor, shell)
    local okX, cx = J.call(shell, "getX")
    local okY, cy = J.call(shell, "getY")
    if not (okX and okY) then return 0 end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local home = type(memory.jimmyResident) == "table" and memory.jimmyResident.baseId or nil
    local total, r2 = 0, D.crewRadius ^ 2
    local function near(obj)
        local _, x = J.call(obj, "getX")
        local _, y = J.call(obj, "getY")
        return tonumber(x) and (x - cx) ^ 2 + (y - cy) ^ 2 <= r2
    end
    if home ~= nil then
        eachShell(function(uid, record, other)
            local m = type(record.memory) == "table" and record.memory or {}
            if other ~= shell and not (memory.groupId ~= nil and m.groupId == memory.groupId)   -- (their crew is counted already)
                    and type(m.jimmyResident) == "table" and m.jimmyResident.baseId == home and near(other) then
                total = total + D.firepower(other)
            end
        end)
    end
    local relations = ProjectALife and ProjectALife.Relations
    local players, seen = {}, {}
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(online, "size")
    for i = 0, (okSize and size or 0) - 1 do players[#players + 1] = online:get(i) end
    for i = 0, 3 do
        local p = type(getSpecificPlayer) == "function" and getSpecificPlayer(i) or nil
        if p ~= nil then players[#players + 1] = p end
    end
    for _, p in ipairs(players) do
        if not seen[p] and near(p) and relations and type(relations.playerStance) == "function" then
            seen[p] = true
            local ok, stance = pcall(relations.playerStance, actor, p)
            if ok and (stance == "friendly" or stance == "allied") then total = total + D.firepower(p) end
        end
    end
    return total
end

-- Grouped up: another resident of their base within reach of them (they've gathered, or were side by side).
function D.together(actor, shell)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local home = type(memory.jimmyResident) == "table" and memory.jimmyResident.baseId or nil
    local okX, cx = J.call(shell, "getX")
    local okY, cy = J.call(shell, "getY")
    if home == nil or not (okX and okY) then return false end
    local r2, found = (D.rally.arrive + 1) ^ 2, false
    eachShell(function(uid, record, other)
        if found or other == shell then return end
        local m = type(record.memory) == "table" and record.memory or {}
        if type(m.jimmyResident) == "table" and m.jimmyResident.baseId == home then
            local _, x = J.call(other, "getX")
            local _, y = J.call(other, "getY")
            if tonumber(x) and (x - cx) ^ 2 + (y - cy) ^ 2 <= r2 then found = true end
        end
    end)
    return found
end

-- Fighting for someone: a resident against another NPC (they only turn on ones out to get their base's
-- people), or anyone Defenders just marked as stepping in.
J.on("npcDefends", function(uid) D.defending[uid] = J.nowMs() + D.defendMs end)
function D.defender(actor, kind)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    if kind == "actor" and type(memory.jimmyResident) == "table" then return true end
    return J.nowMs() < (D.defending[actor.uid] or 0)
end

local function temperamentOf(actor)
    local risk = ProjectALife and ProjectALife.Risk
    if risk and type(risk.temperament) == "function" then
        local ok, t = pcall(risk.temperament, actor, J.nowMs())
        if ok then return t end
    end
    return "seasoned"
end

local function limits(actor)
    local t = temperamentOf(actor)
    return (t == "veteran" or t == "predator") and D.thresholds.hardened or D.thresholds.default
end

-- Attacked lately, or holding a grudge against this target: A-Life's own reasons stand.
local function provoked(actor, target, kind)
    local risk = ProjectALife and ProjectALife.Risk
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local key = risk and type(risk.keyOf) == "function" and risk.keyOf(target) or nil
    local group = tostring(memory.groupId or memory.outpostId or actor.uid)
    if key ~= nil and risk and type(risk.attacked) == "table" and type(risk.attacked[group]) == "table"
            and J.nowMs() < (tonumber(risk.attacked[group][key]) or 0) then
        return true
    end
    if kind == "player" and type(memory.hostileToPlayerKeys) == "table" and key ~= nil then
        return memory.hostileToPlayerKeys[string.sub(key, 8)] == true
    end
    if kind == "actor" and type(memory.hostileToActorKeys) == "table" and key ~= nil then
        return memory.hostileToActorKeys[string.sub(key, 5)] == true
    end
    return false
end

-- How aggressive this NPC is by nature: their faction's attitude to strangers (to this player, profession and all,
-- when one is given) and their temperament.
function D.aggression(actor, player)
    local rep = ProjectALife and ProjectALife.Reputation
    local baseline
    if rep and type(rep.escalationBaseline) == "function" then
        local ok, b = pcall(rep.escalationBaseline, actor, player)
        if ok then baseline = b end
    end
    return (D.factionAggression[baseline] or D.factionAggression.careful) + (D.temper[temperamentOf(actor)] or 0), baseline
end

local function targetKey(target)
    local risk = ProjectALife and ProjectALife.Risk
    return risk and type(risk.keyOf) == "function" and risk.keyOf(target) or nil
end

-- The fight score for actor starting on target, and its parts (for the log). Fight at D.fightAt or more.
function D.score(actor, shell, target, kind)
    local parts = {}
    local lim = limits(actor)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local aggression, baseline = D.aggression(actor, kind == "player" and target or nil)
    parts.aggression, parts.faction = aggression, baseline
    -- mourning someone this target killed (Residents' grief records the killer's key)
    local grief = memory.jimmyGrief
    local key = targetKey(target)
    if type(grief) == "table" and grief.killer ~= nil and key ~= nil and string.find(key, tostring(grief.killer), 1, true) then
        parts.mourning = D.mourning
    end
    local ours = sidePower(shell, memory.groupId)
    if D.defender(actor, kind) then
        ours = ours + D.alliesOf(actor, shell)
        parts.defending = D.defendBonus
        if D.together(actor, shell) then parts.together = D.togetherBonus end
    end
    local theirGroup
    if kind == "actor" then
        local policy = ProjectALife.DoorPolicy
        local ok, other = false, nil
        if policy and type(policy.actorOf) == "function" then ok, other = pcall(policy.actorOf, target) end
        theirGroup = ok and type(other) == "table" and type(other.memory) == "table" and other.memory.groupId or nil
    end
    local theirs = sidePower(target, theirGroup)
    local ratio = ours / math.max(0.5, theirs)
    parts.odds = math.max(D.oddsMin, math.min(D.oddsMax, (ratio - 1) * D.oddsWeight))
    parts.ratio = ratio
    local okX, x = J.call(shell, "getX")
    local okY, y = J.call(shell, "getY")
    local _, tx = J.call(target, "getX")
    local _, ty = J.call(target, "getY")
    local d = (okX and okY and tonumber(tx) and tonumber(ty)) and math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2) or math.huge
    parts.distance = d
    for _, band in ipairs(D.near) do if d <= band[1] then parts.near = band[2] break end end
    local rounds = D.rounds(shell)
    if rounds ~= nil and rounds < D.lowAmmo and D.firepower(target) >= D.gunScore then
        parts.lowAmmo = -D.lowAmmoCost
        D.metrics.lowAmmo = D.metrics.lowAmmo + 1
    end
    if okX and okY and rounds ~= nil and D.zombiesNear(x, y, actor.uid, shell) >= lim.loud then
        parts.loud = -D.loudCost
        D.metrics.tooLoud = D.metrics.tooLoud + 1
    end
    if ratio < lim.outgunned then D.metrics.outgunned = D.metrics.outgunned + 1 end
    local total = aggression + (parts.mourning or 0) + (parts.defending or 0) + (parts.together or 0) + parts.odds + (parts.near or 0) + (parts.lowAmmo or 0) + (parts.loud or 0)
    return total, parts
end

-- Out to attack: a raid, an assault or a manhunt, or on a hunt (A-Life's own programme). They came for a fight.
-- true and why ("encounter raid", "hostile override", "intent hunt_nearby", "programme hunt"), or false.
function D.attacker(actor)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    if D.attackEncounters[memory.encounter] then return true, "encounter " .. tostring(memory.encounter) end
    if memory.hostileOverride == true then return true, "hostile override" end
    if D.huntIntents[actor.intent] then return true, "intent " .. tostring(actor.intent) end
    local programs, catalog = ProjectALife and ProjectALife.Programs, ProjectALife and ProjectALife.Catalog
    if programs and type(programs.mode) == "function" then
        local okF, faction = false, nil
        if catalog and type(catalog.faction) == "function" then okF, faction = pcall(catalog.faction, actor.factionId) end
        local program = okF and type(faction) == "table" and type(faction.spawn) == "table" and string.lower(tostring(faction.spawn.program or "patrol")) or "patrol"
        local ok, mode = pcall(programs.mode, actor, program)
        if ok and (mode == "hunt" or mode == "manhunt") then return true, "programme " .. mode end
    end
    return false
end

-- The key of this NPC's wait on this target (D.waiting, D.committed).
function D.waitKey(actor, target)
    return tostring(type(actor) == "table" and actor.uid) .. ">" .. tostring(targetKey(target) or target)
end

-- When a wait on this key runs out of patience (ms), or nil when nobody is waiting.
function D.patienceEnds(waitKey)
    local since = D.waiting[waitKey]
    return since ~= nil and since + D.patienceMs or nil
end

-- Waits past patienceMs are decided here, whether or not A-Life asks again: it only asks (Risk.mayInitiate) while
-- the NPC notices the target, and one keeping away backs off out of notice, so the wait stayed open until they
-- happened to see you again (full test 2026-09-28: 25 s for a patience of 20). Decided: committed (the next ask
-- fights), the keep-away and a hold for help end, their cached "no" goes. Quietly: "it's on now" (npcFightDecided:
-- Intent says "You had your chance." to anyone within 20 tiles) waits for that next ask, when they have you in sight
-- (D.unsaid; npcs2 review: said by someone out of sight who then didn't come). Returns how many.
function D.sweepWaits(now)
    local done = {}
    for key, since in pairs(D.waiting) do
        if now - (tonumber(since) or now) >= D.patienceMs then done[#done + 1] = key end
    end
    for _, key in ipairs(done) do
        D.waiting[key] = nil
        D.committed[key] = now + D.commitMs
        D.metrics.patience = (D.metrics.patience or 0) + 1
        local uid = string.match(key, "^(.-)>") or key
        local target = string.sub(key, #uid + 2)
        local who = string.sub(target, 1, 7) == "player:" and string.sub(target, 8) or nil
        if D.holding[uid] ~= nil or D.standing[uid] ~= nil then D.unsaid[uid] = { who = who, untilMs = now + D.commitMs } end
        D.holding[uid], D.standing[uid] = nil, nil
        local prefix = uid .. ":"
        for k in pairs(D.cache) do if string.sub(k, 1, #prefix) == prefix then D.cache[k] = nil end end
    end
    local spent = {}   -- (commitments run out: nothing left to keep)
    for key, untilMs in pairs(D.committed) do if now >= (tonumber(untilMs) or 0) then spent[#spent + 1] = key end end
    for _, key in ipairs(spent) do D.committed[key] = nil end
    spent = {}
    for uid, u in pairs(D.unsaid) do if now >= (tonumber(u.untilMs) or 0) then spent[#spent + 1] = uid end end
    for _, uid in ipairs(spent) do D.unsaid[uid] = nil end
    return #done
end

-- Should this NPC start a fight with target now? false (and why) to hold off and keep away.
-- Only where A-Life would have them start one on temperament alone: against players, and for our defenders.
-- NPCs at war with each other fight as A-Life has them (weighing those too left two crews staring at each
-- other while zombies ate them); attackers who came for you commit; and nobody holds off one target for more
-- than patienceMs (a standoff that lasts forever looks exactly like a frozen NPC).
-- Did this target hit them lately? A-Life notes the attacker of every hit (Perception.noteAttacker, held a few seconds).
-- Someone you are hitting fights back: weighing the odds then left them standing and calling, then dressing the wound
-- while you kept swinging.
function D.hitBy(actor, target, now, kind)
    local perception = ProjectALife and ProjectALife.Perception
    local held = perception and type(perception.attackers) == "table" and perception.attackers[actor.uid] or nil
    if type(held) ~= "table" or held.attacker == nil then return false end
    if (tonumber(now) or J.nowMs()) >= (tonumber(held.untilMs) or 0) then return false end
    if held.attacker == target then return true end
    if kind ~= "player" or held.kind ~= "player" then return false end
    local a, b = J.playerKey(held.attacker), J.playerKey(target)
    return a ~= nil and a == b
end

-- Hostile to this player and within hostileFightTiles: they start the fight, as A-Life alone has hostile NPCs do. Weighing
-- the odds is for hostile ones further off: weighed up close, a lone hostile who judged the odds against it walked around
-- next to the player, or warned them off, turned hostile and still never swung.
-- Never for someone who is ours or under an arrangement with a player, whatever their hostility says: a resident, a captive
-- of our hold-ups or one let go and leaving (jimmySurrender, jimmyFlee), anyone under one of A-Life's talk orders
-- (orderedTo: its hold-ups' surrender, follow), in its robbery, or a guest or visitor. They are weighed as before.
D.hostileFightTiles = 15
function D.hostileCloseExempt(actor)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    return type(memory.jimmyResident) == "table" or type(memory.jimmySurrender) == "table" or type(memory.jimmyFlee) == "table"
        or type(memory.orderedTo) == "table" or type(memory.robbery) == "table"
        or type(memory.guest) == "table" or type(memory.visit) == "table"
end

function D.hostileClose(actor, shell, target, kind)
    if kind ~= "player" or type(actor) ~= "table" or D.hostileCloseExempt(actor) then return false end
    local relations = ProjectALife and ProjectALife.Relations
    if relations == nil or type(relations.hostileToPlayer) ~= "function" then return false end
    local ok, hostile = pcall(relations.hostileToPlayer, actor, target)
    if not ok or hostile ~= true then return false end
    local okX, x = J.call(shell, "getX")
    local okY, y = J.call(shell, "getY")
    local _, tx = J.call(target, "getX")
    local _, ty = J.call(target, "getY")
    if not (okX and okY and tonumber(x) and tonumber(y) and tonumber(tx) and tonumber(ty)) then return false end
    return (tx - x) ^ 2 + (ty - y) ^ 2 <= D.hostileFightTiles * D.hostileFightTiles
end

function D.weigh(actor, shell, target, kind)
    if type(actor) ~= "table" or shell == nil or target == nil or provoked(actor, target, kind) then return true end
    if D.hitBy(actor, target, J.nowMs(), kind) then
        D.metrics.hitBack = (D.metrics.hitBack or 0) + 1
        D.committed[D.waitKey(actor, target)] = J.nowMs() + D.commitMs
        return true
    end
    if D.hostileClose(actor, shell, target, kind) then
        -- (as a fight decided by the score: the wait ends, a keep-away or hold stops and says it's on)
        local key, now = D.waitKey(actor, target), J.nowMs()
        D.metrics.hostileClose = (D.metrics.hostileClose or 0) + 1
        D.waiting[key], D.committed[key] = nil, now + D.commitMs
        if D.holding[actor.uid] ~= nil or D.standing[actor.uid] ~= nil then J.emit("npcFightDecided", actor.uid, J.playerKey(target)) end
        D.holding[actor.uid], D.standing[actor.uid] = nil, nil
        return true
    end
    if kind == "actor" and not D.defender(actor, kind) then return true end
    local attacking, attackWhy = false, nil
    if kind == "player" then attacking, attackWhy = D.attacker(actor) end
    if attacking then
        D.metrics.committed = (D.metrics.committed or 0) + 1
        -- (once per NPC: whether an attacker that never fought was ever weighed at all - full test 2026-09-28; not every
        -- logMs, which in a raid was a line per raider every 30 s)
        if actor.uid ~= nil and not D.attackNoted[actor.uid] then
            D.attackNoted[actor.uid] = true
            J.log(string.format("discretion: %s came to attack %s (%s): no holding back", J.nameOf(actor, tostring(actor.uid)),
                tostring(targetKey(target) or "?"), tostring(attackWhy)))
        end
        return true
    end
    local waitKey = D.waitKey(actor, target)
    local nowMs = J.nowMs()
    -- Once it's on, it stays on for a while: re-weighing every few seconds flipped them back to waiting whenever
    -- the target stepped out of sight or out of the "close" band.
    if nowMs < (D.committed[waitKey] or 0) then
        local unsaid = D.unsaid[actor.uid]   -- (decided by the sweep, out of sight: now they have the target in sight)
        if unsaid ~= nil then
            D.unsaid[actor.uid] = nil
            J.emit("npcFightDecided", actor.uid, unsaid.who)
        end
        return true
    end
    if kind == "actor" then   -- a defender, and the other one came to attack: no waiting for help
        local policy = ProjectALife and ProjectALife.DoorPolicy
        local okA, other = false, nil
        if policy and type(policy.actorOf) == "function" then okA, other = pcall(policy.actorOf, target) end
        if okA and type(other) == "table" and D.attacker(other) then
            D.committed[waitKey] = nowMs + D.commitMs
            return true
        end
    end
    local since = D.waiting[waitKey]
    if since ~= nil and nowMs - since >= D.patienceMs then
        D.waiting[waitKey] = nil
        D.committed[waitKey] = nowMs + D.commitMs
        D.metrics.patience = (D.metrics.patience or 0) + 1
        if D.holding[actor.uid] ~= nil or D.standing[actor.uid] ~= nil then J.emit("npcFightDecided", actor.uid, kind == "player" and J.playerKey(target) or nil) end
        D.holding[actor.uid], D.standing[actor.uid] = nil, nil
        return true
    end
    D.metrics.weighed = D.metrics.weighed + 1
    local total, parts = D.score(actor, shell, target, kind)
    local fight = total >= D.fightAt
    -- Calling for help only when help can come, and never with it on them or on one of their people: the base's
    -- last resident held and called with nobody left alive until he was shot (2026-09-28 full test).
    if not fight and parts.defending then parts.noCall = D.noCall(actor, shell, target, parts.distance) end
    D.note(actor, target, total, parts, fight)
    local who = kind == "player" and J.playerKey(target) or nil
    local now = J.nowMs()
    if fight then D.waiting[waitKey], D.committed[waitKey] = nil, now + D.commitMs else D.waiting[waitKey] = D.waiting[waitKey] or now end
    if fight then
        D.metrics.fought = D.metrics.fought + 1
        if D.holding[actor.uid] ~= nil or D.standing[actor.uid] ~= nil then J.emit("npcFightDecided", actor.uid, who) end   -- now it's on
        D.holding[actor.uid] = nil
        local stood = D.standing[actor.uid]
        D.standing[actor.uid] = nil
        local rally = stood and D.rallies[stood.baseId]
        if rally then rally.untilMs = math.min(rally.untilMs, now + D.rally.afterFightMs) end   -- the rest still come
        return true
    end
    local why = parts.loud and "too_loud" or parts.lowAmmo and "low_ammo" or "odds"
    if parts.defending then
        if parts.noCall ~= nil then return D.goIn(actor, target, kind, waitKey, now, parts.noCall) end
        return D.standAndCall(actor, shell, target, why, now)
    end
    local _, tx = J.call(target, "getX")
    local _, ty = J.call(target, "getY")
    if tonumber(tx) then   -- (never past their patience: then it's decided, D.sweepWaits)
        local ends = D.patienceEnds(waitKey) or math.huge
        D.holding[actor.uid] = { x = tx, y = ty, untilMs = math.min(J.nowMs() + D.keep.holdMs, ends) }
        -- (their tag a moment longer, sweepMs: A-Life's first ask after the patience still finds them keeping away, and
        -- they say it's on, "You had your chance.", as when the keep-away ran on past it; Intent looks every 500 ms)
        J.emit("npcKeepAway", actor.uid, who, why, math.min(J.nowMs() + D.keep.holdMs, ends + D.sweepMs))
    end
    return false, why
end

-- ---------------------------------------------------------------- is calling for help any use?
-- Someone who could answer: another living resident of their base whose AI runs here (the rally is this machine's:
-- it only moves NPCs this machine runs), within rally.radius, not pinned to a post, surrendered, away on a mission or
-- in a fight of their own. Their uid, or nil.
function D.helperFor(actor, shell)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local home = type(memory.jimmyResident) == "table" and memory.jimmyResident.baseId or nil
    local okX, cx = J.call(shell, "getX")
    local okY, cy = J.call(shell, "getY")
    if home == nil or not (okX and okY and tonumber(cx) and tonumber(cy)) then return nil end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local found
    eachShell(function(uid, record, other)
        if found ~= nil or other == shell or uid == actor.uid or record.lifecycle == "dead" then return end
        local m = type(record.memory) == "table" and record.memory or {}
        if type(m.jimmyResident) ~= "table" or m.jimmyResident.baseId ~= home then return end
        if m.jimmyTargetHold == true or type(m.jimmySurrender) == "table" or m.jimmyMission ~= nil then return end
        local _, dead = J.call(other, "isDead")
        local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
        if dead == true or (type(state) == "table" and state.kind == "combat") then return end
        local _, x = J.call(other, "getX")
        local _, y = J.call(other, "getY")
        if tonumber(x) and tonumber(y) and (x - cx) ^ 2 + (y - cy) ^ 2 <= D.rally.radius ^ 2 then found = uid end
    end)
    return found
end

-- The players they're friendly with (their base's people, the player they're protecting) within radius of (x, y).
function D.friendsNear(actor, x, y, radius)
    local out, seen, list = {}, {}, {}
    local relations = ProjectALife and ProjectALife.Relations
    if relations == nil or type(relations.playerStance) ~= "function" then return out end
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do local _, p = J.call(online, "get", i) list[#list + 1] = p end
    for i = 0, 3 do list[#list + 1] = type(getSpecificPlayer) == "function" and getSpecificPlayer(i) or nil end
    for _, p in pairs(list) do
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        if p ~= nil and not seen[p] and tonumber(px) and tonumber(py) and (px - x) ^ 2 + (py - y) ^ 2 <= radius * radius then
            seen[p] = true
            local ok, stance = pcall(relations.playerStance, actor, p)
            if ok and (stance == "friendly" or stance == "allied") then out[#out + 1] = p end
        end
    end
    return out
end

local function near(obj, x, y, tiles)
    local _, ox = J.call(obj, "getX")
    local _, oy = J.call(obj, "getY")
    return tonumber(ox) ~= nil and tonumber(oy) ~= nil and (ox - x) ^ 2 + (oy - y) ^ 2 <= tiles * tiles
end

local function onAFriend(friends, obj)
    for _, p in ipairs(friends) do
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        if tonumber(px) and near(obj, px, py, D.onFriendTiles) then return true end
    end
    return false
end

-- Why calling for help is no use against target (distance d), or nil: it's on them (within onTiles), on one of their
-- people (within onFriendTiles of a player they're friendly with), anything that would end a hold at once (a zombie
-- or another hostile on them or their people: calling then only to drop the hold flipped them between the two until
-- patienceMs), or nobody can come.
function D.noCall(actor, shell, target, d)
    if (tonumber(d) or math.huge) <= D.onTiles then return "on_them" end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local friends = tonumber(x) and tonumber(y) and D.friendsNear(actor, x, y, D.crewRadius) or {}
    if onAFriend(friends, target) then return "on_your_people" end
    return D.threatOn(actor, shell, friends) or (D.helperFor(actor, shell) == nil and "no_help" or nil)
end

-- A zombie or a hostile NPC on them (within onTiles) or on one of their people (friends: D.friendsNear): why, or nil.
function D.threatOn(actor, shell, friends)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if not (tonumber(x) and tonumber(y)) then return nil end
    local floor = J.floorOf(z)
    local okCell, cell = pcall(getCell)
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    for i = 0, math.min(tonumber(size) or 0, D.zombieScanCap) - 1 do
        local _, zed = J.call(list, "get", i)
        local _, dead = J.call(zed, "isDead")
        local _, zz = J.call(zed, "getZ")
        if zed ~= nil and zed ~= shell and dead ~= true and not isNpcShell(zed) and J.floorOf(zz) == floor then
            if near(zed, x, y, D.onTiles) then return "zombie_on_them" end
            if onAFriend(friends, zed) then return "zombie_on_your_people" end
        end
    end
    local perception = ProjectALife and ProjectALife.Perception
    if perception and type(perception.nearbyActors) == "function" then
        local ok, found = pcall(perception.nearbyActors, actor, shell, D.crewRadius)
        for _, entry in ipairs(ok and type(found) == "table" and found or {}) do
            if near(entry.body, x, y, D.onTiles) then return "hostile_on_them" end
            if onAFriend(friends, entry.body) then return "hostile_on_your_people" end
        end
    end
    return nil
end

-- While holding: a zombie or a hostile NPC on them or on one of their people, or nobody left to come. Why, or nil.
function D.holdBroken(actor, shell)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if not (tonumber(x) and tonumber(y)) then return nil end
    local why = D.threatOn(actor, shell, D.friendsNear(actor, x, y, D.crewRadius))
    if why ~= nil then return why end
    if D.helperFor(actor, shell) == nil then return "no_help" end
    return nil
end

-- One line of a kind per NPC every logMs.
local function noteOnce(uid, kind, text)
    local key, now = kind .. ":" .. tostring(uid), J.nowMs()
    if now < (D.logged[key] or 0) then return end
    D.logged[key] = now + D.logMs
    J.log(text)
end

-- A defender who can't win yet but for whom calling is no use: they go in (committed, like after patienceMs).
function D.goIn(actor, target, kind, waitKey, now, reason)
    D.waiting[waitKey] = nil
    D.committed[waitKey] = now + D.commitMs
    D.metrics.noCall = (D.metrics.noCall or 0) + 1
    if D.holding[actor.uid] ~= nil or D.standing[actor.uid] ~= nil then
        J.emit("npcFightDecided", actor.uid, kind == "player" and J.playerKey(target) or nil)
    end
    D.holding[actor.uid], D.standing[actor.uid] = nil, nil
    noteOnce(actor.uid, "nocall", string.format("discretion: %s can't win yet, but calling for help is no use (%s): they fight",
        J.nameOf(actor, tostring(actor.uid)), tostring(reason)))
    return true
end

-- Stop holding (the hold module steps aside; A-Life's own threat pick and our weighing take over at once).
function D.dropHold(actor, reason)
    local uid = actor.uid
    D.standing[uid] = nil
    local prefix = tostring(uid) .. ":"
    for key in pairs(D.cache) do if string.sub(key, 1, #prefix) == prefix then D.cache[key] = nil end end
    D.metrics.holdDropped = (D.metrics.holdDropped or 0) + 1
    J.emit("npcFightDecided", uid, nil)
    noteOnce(uid, "drop", string.format("discretion: %s stops holding for help (%s)", J.nameOf(actor, tostring(uid)), tostring(reason)))
end

-- A defender who can't win yet: stand their ground where they are, and call the base's other residents over.
function D.standAndCall(actor, shell, target, why, now)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if not tonumber(x) then return false, why end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local baseId = type(memory.jimmyResident) == "table" and memory.jimmyResident.baseId or nil
    local fresh = D.standing[actor.uid] == nil
    D.standing[actor.uid] = { x = x, y = y, z = tonumber(z) or 0, baseId = baseId, untilMs = now + D.rally.holdMs }
    if baseId ~= nil then
        local rally = D.rallies[baseId]
        if rally == nil or now >= rally.untilMs then
            rally = { x = x, y = y, z = tonumber(z) or 0, by = actor.uid }
            D.rallies[baseId] = rally
            J.log(string.format("discretion: %s holds and calls for help at %d,%d (%s)", J.nameOf(actor, tostring(actor.uid)), math.floor(x), math.floor(y), why))
        end
        rally.untilMs = now + D.rally.keepMs
    end
    D.metrics.calledHelp = (D.metrics.calledHelp or 0) + (fresh and 1 or 0)
    J.emit("npcHoldsForHelp", actor.uid, why, D.standing[actor.uid].untilMs)
    return false, "waiting_for_help"
end

-- What a defender does while help is on the way (module jimmy_hold_for_help): the caller stands their
-- ground; the base's other residents not pinned to a post head for the caller. nil: nothing to do.
-- Never a hold with a zombie or a hostile on them or on one of their people, nor once nobody can come (D.holdBroken).
function D.holdOrRally(actor, shell, now)
    local plan = D.rallyPlan(actor, shell, now)
    if type(plan) == "table" and plan.hold then
        local broken = D.holdBroken(actor, shell)
        if broken ~= nil then D.dropHold(actor, broken) return nil end
    end
    return plan
end

function D.rallyPlan(actor, shell, now)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local stood = D.standing[actor.uid]
    if stood ~= nil and now >= stood.untilMs then D.standing[actor.uid], stood = nil, nil end
    local resident = type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    local rally = resident and D.rallies[resident.baseId] or nil
    if rally ~= nil and now >= rally.untilMs then D.rallies[resident.baseId], rally = nil, nil end
    -- The first to call is where everyone gathers; the others who called too go to them rather than
    -- each holding alone (scenario test: all four called, nobody moved, none ever had the numbers).
    local anchor = rally == nil or rally.by == actor.uid
    if stood ~= nil and anchor then return { hold = true } end
    if rally == nil then return nil end
    if memory.jimmyTargetHold or type(memory.jimmySurrender) == "table" then return stood and { hold = true } or nil end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if not tonumber(x) then return nil end
    local d2 = (x - rally.x) ^ 2 + (y - rally.y) ^ 2
    if d2 <= D.rally.arrive ^ 2 then return stood and { hold = true } or nil end   -- there: hold with them
    if d2 > D.rally.radius ^ 2 then return stood and { hold = true } or nil end
    return { spot = { x = rally.x, y = rally.y, z = rally.z } }
end

-- One log line per NPC and target every D.logMs: the score and why.
function D.note(actor, target, total, parts, fight)
    local key, now = tostring(actor.uid) .. ":" .. tostring(targetKey(target) or target), J.nowMs()
    if now < (D.logged[key] or 0) then return end
    D.logged[key] = now + D.logMs
    local function f(v) return v and string.format("%+.2f", v) or "0" end
    J.log(string.format("discretion: %s (%s) vs %s at %.0f tiles: score %.2f [aggression %s (%s), defending %s, together %s, odds %s (%.1f:1), close %s, mourning %s, low ammo %s, zombies %s] -> %s",
        J.nameOf(actor, tostring(actor.uid)), tostring(parts.faction or "?"), tostring(targetKey(target) or "?"),
        math.min(999, parts.distance or 999), total, f(parts.aggression), tostring(temperamentOf(actor)), f(parts.defending), f(parts.together), f(parts.odds), parts.ratio or 0,
        f(parts.near), f(parts.mourning), f(parts.lowAmmo), f(parts.loud),
        fight and "fight" or (parts.defending and (parts.noCall and ("fight (no use calling: " .. parts.noCall .. ")") or "hold, call for help") or "keep away")))
end

-- Where to back off to: keep.tiles from the target, straight away from it; nil once far enough.
function D.keepAwaySpot(uid, shell, now)
    local h = D.holding[uid]
    if h == nil or now >= h.untilMs then D.holding[uid] = nil return nil end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if not tonumber(x) then return nil end
    local dx, dy = x - h.x, y - h.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d >= D.keep.tiles then return nil end
    if d < 0.5 then dx, dy, d = 1, 0, 1 end
    local ax, ay, az = h.x + dx / d * (D.keep.tiles + 2), h.y + dy / d * (D.keep.tiles + 2), J.floorOf(z)
    -- not a wall, a tree or water (the walk there failed), and still clear of them once there (a walk ends 0.8 short);
    -- upstairs, a tile with no floor is open air: then on the ground
    local function clear(cx, cy) return (cx + 0.5 - h.x) ^ 2 + (cy + 0.5 - h.y) ^ 2 >= (D.keep.tiles + 1) ^ 2 end
    return J.nearestStandable(ax, ay, az, 2, clear, az ~= 0) or (az ~= 0 and J.nearestStandable(ax, ay, 0, 2, clear))
        or { x = ax, y = ay, z = az }
end

D.module = "jimmy_keep_distance"
function D.registerModule()
    return J.registerModule({ id = D.module, kind = "upkeep", priority = 42, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_KeepDistance"), summary = J.t("IGUI_ALJ_Module_KeepDistanceHelp"),
        evaluate = function(actor, shell, context)
            if not enabled() or type(actor) ~= "table" then return nil end
            local now = (context and context.now) or J.nowMs()
            local spot = D.keepAwaySpot(actor.uid, shell, now)
            if spot == nil or context == nil or type(context.startMovement) ~= "function" then return nil end
            local ok, state = pcall(context.startMovement, actor, shell, spot, "keep_distance", { timeoutMs = 8000 })
            if ok and state ~= nil then D.metrics.keptAway = D.metrics.keptAway + 1 return state end
            return nil
        end })
end

D.holdModule = "jimmy_hold_for_help"
function D.registerHoldModule()
    -- priority 8: ahead of resting at a post (9), A-Life's standing orders (10) and the resident routine (12)
    return J.registerModule({ id = D.holdModule, kind = "upkeep", priority = 8, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_HoldForHelp"), summary = J.t("IGUI_ALJ_Module_HoldForHelpHelp"),
        evaluate = function(actor, shell, context)
            -- (A-Life 1.5's companions stay with their player: no holding still or rallying to their group's call)
            if not enabled() or type(actor) ~= "table" or J.alifeCompanion(actor.memory) then return nil end
            local now = (context and context.now) or J.nowMs()
            local plan = D.holdOrRally(actor, shell, now)
            if plan == nil then return nil end
            if plan.hold then return { kind = "idle", intent = "hold_for_help", cooldownUntilMs = now + 1000 } end
            if context == nil or type(context.startMovement) ~= "function" then return nil end
            local ok, state = pcall(context.startMovement, actor, shell, plan.spot, "rally", { timeoutMs = 15000 })
            if ok and state ~= nil then
                D.metrics.rallied = (D.metrics.rallied or 0) + 1
                J.emit("npcRallying", actor.uid, now + 5000)
                return state
            end
            return nil
        end })
end

-- Gun or melee for what they're fighting now.
function D.readyFor(shell)
    local uid = uidOfShell(shell)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = uid and decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    local threat = type(state) == "table" and state.kind == "combat" and state.threat or nil
    local weapons = ProjectALife and ProjectALife.Weapons
    if threat == nil or weapons == nil then return end
    local _, item = J.call(shell, "getPrimaryHandItem")
    local _, ranged = J.call(item, "isRanged")
    local actors = ProjectALife.ActorRegistry
    local actor = actors and actors.read and actors.read(uid) or nil
    if isZombie(threat) then
        if ranged ~= true then return end
        local rounds = D.rounds(shell) or 0
        local okX, x = J.call(shell, "getX")
        local okY, y = J.call(shell, "getY")
        local crowd = (okX and okY) and D.zombiesNear(x, y, uid, shell) or 0
        if rounds < D.lowAmmo or crowd >= limits(actor or {}).melee then
            local melee = type(weapons.bestMelee) == "function" and weapons.bestMelee(shell) or nil
            local _, meleeType = J.call(melee, "getFullType")
            if melee ~= nil and meleeType ~= "Base.BareHands" and type(weapons.select) == "function" then
                weapons.select(shell, melee, type(weapons.slot) == "function" and weapons.slot(melee) or "melee")
                D.metrics.melee = D.metrics.melee + 1
            end
        end
    elseif ranged ~= true and (isa(threat, "IsoPlayer") or isNpcShell(threat)) then
        local gun = type(weapons.bestReloadableRanged) == "function" and weapons.bestReloadableRanged(shell) or nil
        if gun ~= nil and type(weapons.select) == "function" then
            weapons.select(shell, gun, type(weapons.slot) == "function" and weapons.slot(gun) or "primary")
            D.metrics.rearmed = D.metrics.rearmed + 1
        end
    end
end

J.feature{
    id = "discretion", option = "Discretion_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        local m = D.metrics
        return { held_off = delta("held_off", m.heldOff), held_fought = delta("held_fought", m.fought), held_kept_away = delta("held_kept_away", m.keptAway),
            held_outgunned = delta("held_outgunned", m.outgunned),
            held_low_ammo = delta("held_low_ammo", m.lowAmmo), held_too_loud = delta("held_too_loud", m.tooLoud),
            melee_vs_zombies = delta("melee_vs_zombies", m.melee),
            held_called_help = delta("held_called_help", m.calledHelp or 0), held_rallied = delta("held_rallied", m.rallied or 0),
            held_committed = delta("held_committed", m.committed or 0), held_patience = delta("held_patience", m.patience or 0),
            held_no_call = delta("held_no_call", m.noCall or 0), held_hold_dropped = delta("held_hold_dropped", m.holdDropped or 0),
            held_hostile_close = delta("held_hostile_close", m.hostileClose or 0) }
    end,
    install = function()
        pcall(D.registerModule)
        pcall(D.registerHoldModule)
        J.wrap("discretion", "ProjectALife.Risk", "mayInitiate", function(original)
            return function(actor, shell, target, kind, ...)
                if enabled() and (kind == "player" or kind == "actor") and type(actor) == "table" then
                    local key, now = tostring(actor.uid) .. ":" .. tostring(target), J.nowMs()
                    local hit = D.cache[key]
                    local ok, may = true, true
                    if hit and now < hit.untilMs then may = hit.may
                    else
                        ok, may = pcall(D.weigh, actor, shell, target, kind)
                        -- (a cached "no" never outlasts their patience: the first ask after it fights)
                        local untilMs = now + D.cacheMs
                        if ok and may == false then untilMs = math.min(untilMs, D.patienceEnds(D.waitKey(actor, target)) or untilMs) end
                        if ok then D.cache[key] = { may = may, untilMs = untilMs } end
                    end
                    if ok and may == false then
                        D.metrics.heldOff = D.metrics.heldOff + 1
                        return false
                    end
                end
                return original(actor, shell, target, kind, ...)
            end
        end)
        J.wrap("discretion", "ProjectALife.Weapons", "ensureReady", function(original)
            return function(shell, ...)
                if enabled() then
                    local ok, err = pcall(D.readyFor, shell)
                    if not ok then J.log("discretion weapon choice failed: " .. tostring(err)) end
                end
                return original(shell, ...)
            end
        end)
    end,
}

-- Waits past their patience are decided even when A-Life doesn't ask again (D.sweepWaits): every sweepMs while any
-- wait or commitment is open, on the machine running the NPC (where the weighing happens).
D.nextSweepMs = 0
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if not enabled() or (J.isEmpty(D.waiting) and J.isEmpty(D.committed)) then return end
        local now = J.nowMs()
        if now < D.nextSweepMs then return end
        D.nextSweepMs = now + D.sweepMs
        pcall(D.sweepWaits, now)
    end)
end

return D
