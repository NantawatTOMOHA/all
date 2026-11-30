-- Standing: reputation that can go up as well as down.
-- A-Life's reputation is a label that only ever drops (attack/kill -> permanent
-- hostile). Here deeds move points (Services/Standing) and the label follows the
-- faction's default by thresholds; we write it into A-Life's reputation store
-- (cause "jimmy_standing"), which A-Life consults everywhere and syncs to clients.
--
--   Harm      an attack or kill is judged 1.5 s later:
--               accident  you hit a real zombie in the same moment (NPCs are
--                         zombies to the engine, so swings and shots can catch them)
--               doubt     they were mid-fight and not fighting you
--               rescue    saving them from zombies (F.rescueAt): 2+ real zombies within 4 tiles of them (or one
--                         on them), a hit on a zombie of yours in the last 5 s and your aim on one of those zombies
--                         when it landed: a hit costs nothing, a kill a little, nobody turns, and A-Life's own
--                         opinion hit, kill points and killed-one-of-ours are kept light too (Opinions.lua). One per
--                         player, NPC and deed in 10 game minutes (a rescue hit leaves the kill its own); the
--                         next ones there are judged as below, and so is a blow that will make them reckless.
--               reckless  3 accidents on the same group within a minute = deliberate (rescues count)
--             Deliberate harm (and any kill) turns the victim's group on you at
--             once. A-Life's careful module waits for the same verdict.
--             A resident's death in your name counts only with a real hit on them
--             just before it (Services/NpcHits.lua): else an accident that turns
--             nobody and can't go reckless, and a fire or turning is no deed at all.
--   Witnesses the faction-wide points wait for a report: a witness (their faction,
--             within 30 tiles) gets away (goes off-screen alive), is an outpost
--             member, runs 60+ tiles, or lives 5 minutes. No witnesses, or all of
--             them dead first: the faction never learns. The group itself always knows.
--   Rates     gains and losses scale by faction (default stance and bloc, e.g.
--             raiders are slow to trust and shrug off violence; law and military
--             don't forgive it), and by the Standing_GainRate / LossRate options.
--   Help      killing a zombie near people (A-Life's Talk.onHelped, within 12 tiles)
--             earns points, reported by them: more if they were fighting, a little
--             if you just cleared it near them. A faction that's hostile to you only
--             counts it while they're fighting. Capped per faction per day.
--   Who started it  whatever you do within 60 s of their group going for you or your people (a blow, a shot, a
--             gun raised at you, a hold-up, a careful warning turned hostile) is self-defense: no rumor of it
--             spreads (FirstStrike.lua). Your own first blow doesn't become theirs when they hit back.
--   Old grudges are converted to points once, so they can be worked off.
--   Revenge  A-Life 1.3.14 forgives a squad's revenge unless the faction is hostile to you,
--             which a kill no longer makes it (we replace A-Life's escalate): only earned
--             peace forgives here. Revenge stands unless you've raised your standing with
--             them to friendly or allied (above their default), and their revenge squad
--             comes with a grudge (it only chases the hostile).
--   A-Life 1.4  its self-defence verdict stands (no deed when they opened the fight), the default a faction's label moves
--             from is 1.4's first-contact stance for your personal reputation (Services/Standing S.personalLabel14), and
--             a new character's standing is reset when A-Life forgets their reputation. Our deeds also go into its own
--             reputation (AlifeDeeds.lua). The first load on 1.4 carries a save's standing over (F.migrate14): every
--             player's rows rewritten from their points (its NPCs' opinions start from those rows), and its faction
--             standing, when on, seeded from the points once. An admin's Reset A-Life reputation forgets A-Life's own
--             reputation of a player (rows, faction standing, personal, opinions) and keeps ours (F.resetAlife).
--             One reputation (0.7.2): a faction's standing is what its people think of you, what it remembers (our points,
--             with what members who are gone felt folded in) and rumours; hits, kills and help count through the people
--             only. The rows and the hostility vote stay, written from that standing (Services/Standing S.oneRep).
--   Own people  never a reputation row against your own faction, A-Life's own escalate included, and on 1.4 the opinion
--             spread of a kill among them kept to those who saw it; the admin bar's level also sets its people's opinions
--             (Opinions.lua).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Standing"
require "ProjectALifeJimmy/Services/ZombieHits"
require "ProjectALifeJimmy/Services/NpcHits"
require "ProjectALifeJimmy/Services/ZombieCrowd"
require "ProjectALifeJimmy/Features/Standing/FirstStrike"
require "ProjectALifeJimmy/Features/Standing/AlifeDeeds"
require "ProjectALifeJimmy/Features/Standing/Opinions"
local J = ProjectALifeJimmy
local S = J.StandingService

local F = { CAUSE = "jimmy_standing",
    deeds = { attack = -15, kill = -60, provoked = -5 },
    accident = { attack = -2, kill = -30 },
    doubt = { attack = -5, kill = -40 },
    rescue = { attack = 0, kill = -10, tiles = 4, crowd = 2, graspTiles = 1.5, zombieHitMs = 5000, aimSlack = 25, aimReach = 20,
        everyHours = 1 / 6, sameBlowMs = 250, noteMs = 1000 },
    rescued = {}, rescueNow = {}, recent = {}, recentMax = 10,
    judgeAfterMs = 1500, recklessCount = 3, recklessMs = 60000,
    witness = { radius = 30, fledTiles = 60, reportAfterMs = 300000, forgetHours = 24 },
    groupFactor = 2, help = { faction = 2.5, group = 5, nearbyFaction = 1, nearbyGroup = 2, cooldownMs = 60000, dailyCap = 30 },
    helpToday = {},
    rates = {
        byDefault = { hostile = 0.5, careful = 0.75, neutral = 1, friendly = 1.25, allied = 1.25 },   -- gains
        byBloc = {
            law = { gain = 0.75, loss = 1.5 }, military = { gain = 0.75, loss = 1.5 }, elite = { gain = 0.75, loss = 1.5 },
            raider = { gain = 0.75, loss = 0.75 }, gang = { gain = 0.75, loss = 0.75 }, club = { gain = 0.75, loss = 0.75 },
            crime = { gain = 0.75, loss = 0.75 }, prison = { gain = 0.75, loss = 0.75 },
            family = { gain = 1.25, loss = 1.25 }, civilian = { gain = 1.25, loss = 1.25 },
            worker = { gain = 1.25, loss = 1.25 }, rescue = { gain = 1.25, loss = 1.25 },
        },
    },
    queue = {}, helped = {}, careless = {},
    refreshPerTick = 20,   -- labels re-checked per tick by the periodic refresh (it continues next tick)
    batchDepth = 0, syncPending = {},
    forgivingLabels = { friendly = true, allied = true },   -- the only standing that forgives a revenge (F.revengeStands)
    metrics = { ownDropped = 0, syncs = 0, deeds = 0, accidents = 0, doubts = 0, reckless = 0, rescues = 0, rescueRefused = 0,
        helped = 0, raised = 0, lowered = 0,
        seeded = 0, reported = 0, unwitnessed = 0, silenced = 0, revengeKept = 0, selfDefence = 0, forgotten = 0,
        migratedPairs = 0, migratedRows = 0, standingSeeded = 0 },
    -- A-Life 1.4's faction standing score (-100..100) for our first-hand points: our step edges (S.thresholds) land on its
    -- tier edges from the faction's default (Standing.tierFor: friendly at +20, allied +60; careful below -14, hostile
    -- below -44, hated at -80), straight lines between, capped at its 100.
    standingScale = { up = { 20, 60, 80, 100 }, down = { 15, 45, 80, 100 } },
    migrateDue = true }
J.Standing = F

local function enabled() return J.enabled("standing") end

local function pending()
    local data = S.data()
    data.pending = type(data.pending) == "table" and data.pending or {}
    return data.pending
end

local function reputationStore()
    local reputation = ProjectALife and ProjectALife.Reputation
    if reputation == nil or reputation.TAG == nil or ModData == nil then return nil end
    local store = ModData.getOrCreate(reputation.TAG)
    store.players = type(store.players) == "table" and store.players or {}
    return store, reputation
end

local function livePlayer(key)
    if type(getPlayerFromUsername) == "function" then
        local ok, p = pcall(getPlayerFromUsername, key)
        if ok and p ~= nil then return p end
    end
    if type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            if p ~= nil and J.playerKey(p) == key then return p end
        end
    end
    return nil
end

-- How easily this faction's opinion of key moves: gains/losses by default stance and bloc.
function F.rate(factionId, delta, key)
    local gain = (tonumber(delta) or 0) > 0
    local rate = gain and (F.rates.byDefault[S.defaultLabel(factionId, key)] or 1) or 1
    local catalog, rules = ProjectALife and ProjectALife.Catalog, ProjectALife and ProjectALife.FactionSpawnRules
    if catalog and rules and type(catalog.faction) == "function" and type(rules.blocOf) == "function" then
        local okF, faction = pcall(catalog.faction, factionId)
        local okB, bloc = false, nil
        if okF and faction then okB, bloc = pcall(rules.blocOf, faction) end
        local row = okB and F.rates.byBloc[tostring(bloc)] or nil
        if row then rate = rate * (gain and row.gain or row.loss) end
    end
    local option = gain and "Standing_GainRate" or "Standing_LossRate"
    return rate * (tonumber(J.opt(option, 100)) or 100) / 100
end

-- An A-Life grudge from before (or from A-Life itself) becomes points, once.
function F.seed(key, factionId)
    if S.points(key, factionId) ~= nil then return end
    local store = reputationStore()
    local entry = store and type(store.players[key]) == "table" and store.players[key][factionId] or nil
    if type(entry) ~= "table" or entry.cause == F.CAUSE or entry.status ~= "hostile" or entry.cause == "provoked" then
        S.set(key, factionId, 0)
        return
    end
    local drop = S.index.hostile - S.index[S.defaultLabel(factionId, key)]
    S.set(key, factionId, drop < 0 and -S.thresholds[-drop] or 0)
    F.metrics.seeded = F.metrics.seeded + 1
end

-- A-Life's reputation sync sends (in single player: rebuilds) the player's whole snapshot, so it's costly: only after a
-- change, and inside a batch (F.batch) once per player when the batch ends.
local function syncNow(key, reputation)
    local player = livePlayer(key)
    if player ~= nil and type(reputation.sync) == "function" then
        F.metrics.syncs = F.metrics.syncs + 1
        pcall(reputation.sync, player)
    end
end

local function changed(key, reputation)
    reputation.dirty = true
    if F.batchDepth > 0 then F.syncPending[key] = true else syncNow(key, reputation) end
    J.emit("standingApplied", { key = key })   -- CrewStanding sends the labels to clients running NPCs
end

function F.flushSync()
    local keys = F.syncPending
    F.syncPending = {}
    local _, reputation = reputationStore()
    if reputation == nil then return end
    for key in pairs(keys) do syncNow(key, reputation) end
end

-- Run fn(...) with syncs held until it returns (nested batches flush at the outermost), and label reads memoized.
function F.batch(fn, ...)
    F.batchDepth = F.batchDepth + 1
    S.beginMemo()
    local ok, a, b = pcall(fn, ...)
    S.endMemo()
    F.batchDepth = F.batchDepth - 1
    if F.batchDepth == 0 then F.flushSync() end
    if not ok then error(a, 0) end
    return a, b
end

-- Run fn(...) with syncs held for the next tick's flush (onTick): another feature's deeds come in loops (Rumors
-- delivers a day's rumors at once), and each player is synced once for them all.
function F.hold(fn, ...)
    F.batchDepth = F.batchDepth + 1
    local ok, err = pcall(fn, ...)
    F.batchDepth = F.batchDepth - 1
    if not ok then error(err, 0) end
end

-- A-Life's "provoked" mark lapses after provokedForgetHours (it then ignores the entry but never deletes it).
local function liveProvoked(entry, reputation)
    if type(entry) ~= "table" or entry.cause ~= "provoked" then return false end
    local forget = tonumber(reputation and reputation.provokedForgetHours) or 24
    return J.worldHours() - (tonumber(entry.atHours) or 0) <= forget
end

-- Write the label into A-Life's reputation store (or remove ours at the default). Only a change to the stored entry
-- marks the store dirty and syncs the player. Returns whether it changed.
function F.apply(key, factionId)
    local store, reputation = reputationStore()
    if store == nil then return false end
    store.players[key] = type(store.players[key]) == "table" and store.players[key] or {}
    local entry = store.players[key][factionId]
    if S.isOwn(key, factionId) then
        -- Your own people: clear any grudge (A-Life's "provoked" included) and the points.
        if S.points(key, factionId) ~= nil and S.points(key, factionId) < 0 then S.set(key, factionId, 0) end
        if type(entry) == "table" and entry.cause == F.CAUSE and entry.status == "allied" then return false end
        store.players[key][factionId] = { status = "allied", cause = F.CAUSE, atHours = J.worldHours() }
        changed(key, reputation)
        return true
    end
    local label, default = S.labelFor(key, factionId), S.defaultLabel(factionId, key)
    if type(entry) == "table" and entry.cause == "provoked" and not liveProvoked(entry, reputation) then entry = nil end
    if label == default then
        if not (type(entry) == "table" and (entry.cause == F.CAUSE or entry.status == "hostile") and entry.cause ~= "provoked") then
            return false
        end
        store.players[key][factionId] = nil
    else
        if type(entry) == "table" and entry.cause == "provoked" and label ~= "hostile" then return false end
        if type(entry) == "table" and entry.cause == F.CAUSE and entry.status == label then return false end
        store.players[key][factionId] = { status = label, cause = F.CAUSE, atHours = J.worldHours() }
    end
    changed(key, reputation)
    return true
end

-- Does a revenge factionId swore on key stand? A-Life 1.3.14 keeps one only while the faction is hostile to them
-- (Revenge.owed); with Standing a kill costs points instead of turning the faction hostile, so every revenge would be
-- forgiven. Here only earned peace forgives: it stands unless their standing is friendly or allied *above the faction's
-- default* (their own people: allied, over our factions' neutral). A faction friendly by default is friendly to a
-- stranger, and a kill counts only once a survivor reports it: the squad going off screen takes its survivors' records
-- with it, so most never are.
function F.revengeStands(factionId, key)
    if factionId == nil or key == nil then return false end
    local label = S.labelFor(key, factionId)
    return not (F.forgivingLabels[label] and S.index[label] > S.index[S.defaultLabel(factionId, key)])
end

-- A standing level (hostile, careful, neutral, friendly, allied) in the player's language.
F.levelKeys = { hostile = "IGUI_ALJ_Standing_Level_hostile", careful = "IGUI_ALJ_Standing_Level_careful",
    neutral = "IGUI_ALJ_Standing_Level_neutral", friendly = "IGUI_ALJ_Standing_Level_friendly", allied = "IGUI_ALJ_Standing_Level_allied" }
function F.word(label)
    local key = F.levelKeys[label]
    return key and J.t(key) or tostring(label)
end

-- Debug (admins): set this player's standing with a faction to a label outright: the
-- points for that label (from the faction's default), A-Life's own "provoked" mark cleared.
function F.debugSet(player, factionId, label)
    local key = J.playerKey(player)
    if not J.isAdminPlayer(player) then return nil, "IGUI_ALJ_Standing_AdminsOnly" end
    if key == nil or factionId == nil or S.index[label] == nil then return nil, "IGUI_ALJ_Standing_PickLevel" end
    local steps = S.index[label] - S.index[S.defaultLabel(factionId, key)]
    local points = steps == 0 and 0 or (steps > 0 and S.thresholds[steps] or -S.thresholds[-steps])
    S.set(key, factionId, points - S.poolBonus(key, factionId))
    local store = reputationStore()
    if store and type(store.players[key]) == "table" then store.players[key][factionId] = nil end
    J.emit("standingSetByAdmin", { key = key, factionId = factionId, label = label })   -- (1.4: its people's opinions, Opinions.lua)
    -- One reputation: what its people feel now (just set to the level's band) is part of the level, not on top of it.
    if S.oneRep() then S.rebasePeople(key, livePlayer(key) or player, factionId) end
    F.apply(key, factionId)
    J.log(string.format("standing debug: %s set to %s with %s (%d points)", tostring(key), label, tostring(factionId), points))
    return S.labelFor(key, factionId)
end

-- Debug (admins): nudge this player's standing with a faction by some points (clamped like
-- any other change). Not a deed: nothing is logged, pooled or heard about by rumors.
function F.debugAdd(player, factionId, delta)
    local key = J.playerKey(player)
    delta = tonumber(delta)
    if not J.isAdminPlayer(player) then return nil, "IGUI_ALJ_Standing_AdminsOnly" end
    if key == nil or factionId == nil or delta == nil or delta == 0 or math.abs(delta) > S.clamp then return nil, "IGUI_ALJ_Standing_PickAmount" end
    F.seed(key, factionId)
    S.set(key, factionId, (tonumber(S.points(key, factionId)) or 0) + delta)
    F.apply(key, factionId)
    J.log(string.format("standing debug: %s %+d with %s", tostring(key), delta, tostring(factionId)))
    return S.labelFor(key, factionId)
end

J.command("standingAdd", function(player, args)
    if type(args) ~= "table" then return end
    local label, why = F.debugAdd(player, args.factionId, args.points)
    if label then J.notice(player, "IGUI_ALJ_Standing_Nudged", string.format("%+d", tonumber(args.points)), F.word(label))
    else J.notice(player, why) end
end)

J.command("standingSet", function(player, args)
    if type(args) ~= "table" then return end
    local label, why = F.debugSet(player, args.factionId, args.label)
    if label then J.notice(player, "IGUI_ALJ_Standing_NowLevel", F.word(label))
    else J.notice(player, why) end
end)

-- Reset key's standing: points with every faction and crew, deeds still waiting for a report, their share of any
-- faction pool, and every label we wrote into A-Life's store, so A-Life falls back to its own. A-Life's own entries
-- (provoked marks, old grudges) and NPCs' grudges stay. Faction-mates' labels follow the smaller pool, and key keeps
-- what their faction-mates' share still earns them. Returns how many store entries went.
local function reset(key)
    local data = S.data()
    data.players[key] = nil
    -- One reputation: a fresh start from what people feel now (an admin's reset also clears their opinions, Opinions.lua).
    -- From the last look, not a new one: a new look would fold whoever left since into the clean slate.
    if S.oneRep() then S.rebasePeople(key, nil, nil) end
    local keep = {}
    for _, item in ipairs(pending()) do if item.key ~= key then keep[#keep + 1] = item end end
    data.pending = keep
    keep = {}
    for _, item in ipairs(F.queue) do if item.key ~= key then keep[#keep + 1] = item end end
    F.queue = keep   -- hits still waiting for a verdict would land on the clean slate
    local poolName, faction = nil, nil
    if J.PlayerFactions then poolName, faction = J.PlayerFactions.of(key) end
    local touched, mates = {}, {}   -- factionIds whose pool total moved; whose labels may follow
    for name, p in pairs(data.pools) do
        local given = type(p) == "table" and type(p.contrib) == "table" and p.contrib[key] or nil
        if type(given) == "table" then
            p.factions = type(p.factions) == "table" and p.factions or {}
            for factionId, points in pairs(given) do
                local left = (tonumber(p.factions[factionId]) or 0) - (tonumber(points) or 0)
                p.factions[factionId] = math.max(-S.clamp, math.min(S.clamp, left))
                touched[factionId] = true
            end
            p.contrib[key] = nil
            for member in pairs(p.contrib) do mates[member] = true end
            if name == poolName and faction ~= nil then
                for _, member in ipairs(J.PlayerFactions.members(faction)) do mates[member] = true end
            end
        end
    end
    local removed = 0
    local store, reputation = reputationStore()
    local mine = store and store.players[key]
    if type(mine) == "table" then
        local ours = {}
        for factionId, entry in pairs(mine) do
            if type(entry) == "table" and entry.cause == F.CAUSE then ours[#ours + 1] = factionId end
        end
        for _, factionId in ipairs(ours) do mine[factionId] = nil end
        removed = #ours
        if removed > 0 then changed(key, reputation) end
    end
    for member in pairs(mates) do
        if member ~= key then for factionId in pairs(touched) do F.seed(member, factionId) F.apply(member, factionId) end end
    end
    local p = poolName and data.pools[poolName]
    for factionId in pairs(type(p) == "table" and type(p.factions) == "table" and p.factions or {}) do F.apply(key, factionId) end
    J.emit("standingReset", { key = key, removed = removed })   -- Rumors, CrewStanding
    return removed
end
function F.reset(key) return F.batch(reset, key) end

-- ---------------------------------------------------------------- A-Life 1.4
-- Self-defence: 1.4's escalate answers "self_defence" and changes nothing when the victim opened the fight
-- (Relations.isSelfDefence, from the aggression its Health notes just before the hit reaches escalate). Asked the same
-- way here, so the verdict is 1.4's own: its escalate runs and its answer passes back, and no deed of ours is queued (no
-- points, no group turned, nothing for witnesses to report). The same for its careful factions' turn.
function F.selfDefence14(player, actorOrFaction)
    local relations = ProjectALife and ProjectALife.Relations
    if type(relations) ~= "table" or type(relations.actorRecord) ~= "function" or type(relations.isSelfDefence) ~= "function" then
        return false
    end
    local ok, victim = pcall(relations.actorRecord, actorOrFaction)
    if not ok or type(victim) ~= "table" then return false end
    local okD, yes = pcall(relations.isSelfDefence, player, victim)
    return okD and yes == true
end

-- A new character (1.4's CharacterReset, Reputation_ResetOnNewCharacter) has A-Life forget the player's reputation
-- (Reputation.forgetPlayer, with their key). A-Life decides it on login from its own marker: no character id on the
-- player and fewer hours survived than it stored. That also reads a lost or copied player save as a new character, so
-- ours goes only when we saw that player die (F.noteDeath, Events.OnPlayerDeath, as A-Life's own death row): then a
-- fresh start doesn't inherit a dead character's points, and A-Life's rows we wrote are gone already; our standing
-- goes as the Reset standing button does (F.reset). Without a death A-Life's forget is its own: our standing stays and
-- its rows are written back a minute later (F.minute), so it still decides who is hostile. The death is used up by the
-- reset, or dropped two minutes after the player's next character is made (F.noteCreated; A-Life checks at that moment).
-- Both verdicts are logged. Not while the admin's Reset A-Life reputation forgets them (F.keepStanding): that one keeps
-- our standing.
F.deathWaitMinutes = 2
F.rewriteLater = F.rewriteLater or {}

local function deaths()
    local data = S.data()
    data.deaths = type(data.deaths) == "table" and data.deaths or {}   -- key -> { at = clock, created = true once the next character exists, waited }
    return data.deaths
end

function F.noteDeath(player)
    if not J.isAuthority() then return false end
    local key = type(player) == "string" and player or J.playerKey(player)
    if key == nil then return false end
    local d = deaths()[key]
    if d == nil or d.created then deaths()[key] = { at = J.worldHours() } end   -- (OnPlayerDeath and OnCharacterDeath both report one death)
    return true
end

function F.noteCreated(player)
    if not J.isAuthority() then return false end
    local key = type(player) == "string" and player or J.playerKey(player)
    local d = key and deaths()[key]
    if d == nil then return false end
    d.created, d.waited = true, 0
    return true
end

-- Every game minute (server): a death whose next character has been checked is dropped; a standing kept through a new-
-- character verdict gets its A-Life rows back.
function F.minute()
    if not J.isAuthority() then return end
    local list = deaths()
    for key, d in pairs(list) do
        if type(d) == "table" and not d.created then
            -- (a living player of that key is the next character, whether or not OnCreatePlayer reached this machine)
            local live = J.playerByKey(key)
            local _, dead = J.call(live, "isDead")
            if live ~= nil and dead ~= true then d.created, d.waited = true, 0 end
        end
        if type(d) ~= "table" then
            list[key] = nil
        elseif d.created then
            d.waited = (tonumber(d.waited) or 0) + 1
            if d.waited >= F.deathWaitMinutes then
                list[key] = nil
                J.log(string.format("standing: %s's death is used up (their next character was checked, A-Life did not forget them)", tostring(key)))
            end
        end
    end
    local keys = {}
    for key in pairs(F.rewriteLater) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do
        F.rewriteLater[key] = nil
        if enabled() then
            local ok, rows = pcall(F.batch, F.rewriteStored, key)
            J.log(string.format("standing: %s's standing kept; %s A-Life rows written back", tostring(key), ok and tostring(rows) or "no (" .. tostring(rows) .. ")"))
        end
    end
end

function F.forgetWrap(original)
    return function(player, ...)
        local a, b = original(player, ...)
        if enabled() and not F.keepStanding and J.isAuthority() then
            local key = type(player) == "string" and player or J.playerKey(player)
            local state = key and S.data().players[key]
            local d = key and deaths()[key]
            if d ~= nil then
                deaths()[key] = nil
                if state ~= nil then
                    local ok, err = pcall(F.reset, key)
                    if ok then
                        F.metrics.forgotten = F.metrics.forgotten + 1
                        J.log(string.format("standing: A-Life forgot %s as a new character and their death was seen (at hour %s): their standing reset",
                            tostring(key), tostring(d.at)))
                    else
                        J.log("standing reset on a new character failed: " .. tostring(err))
                    end
                else
                    J.log(string.format("standing: A-Life forgot %s as a new character and their death was seen: no standing of ours to reset", tostring(key)))
                end
            elseif state ~= nil then
                F.metrics.keptOnForget = (F.metrics.keptOnForget or 0) + 1
                F.rewriteLater[key] = true
                J.log(string.format("standing: WARNING: A-Life forgot %s as a new character but no death of theirs was seen here: "
                    .. "their standing is KEPT (a lost, copied or restored player save reads that way; if they really died, use Reset standing)", tostring(key)))
            end
        end
        return a, b
    end
end

function F.install14()
    J.wrap("standing", "ProjectALife.Reputation", "forgetPlayer", F.forgetWrap)
end

-- ---------------------------------------------------------------- one reputation (A-Life 1.4)
-- A faction's standing is built from what its people think of you, what it remembers (our points) and rumours
-- (Services/Standing S.oneRep, S.scanPeople). The people are looked at with every refresh (online players, every 10
-- minutes), a couple of seconds after a deed A-Life's opinions carry (a hit, a kill, help in a fight: F.peopleSoon), and
-- when the faction window asks; a part that moved re-writes that faction's row (standingPeopleChanged).
--
-- A person's opinion is counted beyond their baseline, and A-Life's baseline starts from the stance our reputation rows
-- give (NpcOpinion.baseline asks Relations.playerStance). Those rows come from the standing the people are part of, so
-- counted that way a friendly label would make everyone who meets you like you a little more, which keeps it friendly.
-- While one reputation is on, a person's baseline is A-Life's without our rows (F.baselineWrap: Reputation.recordedStatus
-- answers nil for a row of ours while it is asked; CrewStanding leaves a crew's label out the same way): their own
-- default stance for you, your personal reputation and their temperament.
F.peopleSoonMs = 2000
F.peopleDue = {}
F.hiding = 0

-- A deed counts through people only when A-Life's opinions really took it: its hit note is skipped for a target already
-- dead (a one-shot kill), a forgiven hit or within its 5 s per-person limit, and its kill note spreads nothing for a
-- victim with no crew (groupId). F.noteWrap / F.noteKillWrap stamp F.landed[key|factionId|kind] when one landed; a deed
-- that finds none within F.landedMs (A-Life's 5 s limit and a second) goes to the remembered points as before.
F.landed = {}
F.landedMs = 6000

local function landedKey(key, factionId, kind) return tostring(key) .. "|" .. tostring(factionId) .. "|" .. tostring(kind) end

function F.noteLanded(kind, record, player)
    local key = player ~= nil and J.playerKey(player) or nil
    if key == nil or type(record) ~= "table" or record.factionId == nil then return end
    F.landed[landedKey(key, record.factionId, kind)] = J.nowMs()
end

-- Did an opinion note of kind about key reach factionId's people at or after atMs - F.landedMs?
function F.carried(key, factionId, kind, atMs)
    local at = F.landed[landedKey(key, factionId, kind)]
    return at ~= nil and at >= (tonumber(atMs) or J.nowMs()) - F.landedMs
end

function F.noteWrap(original)
    return function(kind, ref, player, ...)
        if kind == "hit" and player ~= nil and enabled() and J.isAuthority() then
            local o = ProjectALife and ProjectALife.NpcOpinion
            local okR, record = pcall(function()
                return type(ref) == "table" and ref.uid ~= nil and ref or (o and type(o.recordOf) == "function" and o.recordOf(ref)) or nil
            end)
            if okR and type(record) == "table" and F.rescueOf(record.uid, J.playerKey(player), "attack") then return false end   -- (they knew)
        end
        local res = original(kind, ref, player, ...)
        if res ~= nil and res ~= false and J.isAuthority() then
            pcall(function()
                local o = ProjectALife and ProjectALife.NpcOpinion
                local record = type(ref) == "table" and ref.uid ~= nil and ref or (o and type(o.recordOf) == "function" and o.recordOf(ref)) or nil
                F.noteLanded(kind, record, player)
            end)
        end
        return res
    end
end

function F.noteKillWrap(original)
    return function(victim, killerKey, killer, ...)
        local res = original(victim, killerKey, killer, ...)
        local memory = type(victim) == "table" and type(victim.memory) == "table" and victim.memory or nil
        -- (with a crew it spread to them and the faction, even with no mates left to adjust)
        if (res == true or (memory ~= nil and memory.groupId ~= nil)) and J.isAuthority() then
            pcall(F.noteLanded, "killed_mate", victim, killerKey or killer)
        end
        return res
    end
end

function F.peopleSoon(key)
    if key ~= nil then F.peopleDue[key] = J.nowMs() + F.peopleSoonMs end
end

function F.baselineWrap(original)
    return function(record, player, ...)
        if not enabled() or not S.oneRep() then return original(record, player, ...) end
        F.hiding = F.hiding + 1
        J.standingRowsHidden = true
        local ok, a, b = pcall(original, record, player, ...)
        F.hiding = math.max(0, F.hiding - 1)
        if F.hiding == 0 then J.standingRowsHidden = nil end
        if not ok then error(a, 0) end
        return a, b
    end
end

-- Is the reputation row A-Life is reading for this player and faction one of ours?
local function ourRow(player, actorOrFaction)
    local factionId = type(actorOrFaction) == "string" and actorOrFaction or (type(actorOrFaction) == "table" and actorOrFaction.factionId) or nil
    local key = type(player) == "string" and player or (player ~= nil and J.playerKey(player)) or nil
    local store = factionId ~= nil and key ~= nil and reputationStore() or nil
    local rows = store and store.players[key]
    local entry = type(rows) == "table" and rows[factionId] or nil
    return type(entry) == "table" and entry.cause == F.CAUSE
end

-- Your own faction's row stays in: "allied" is what they are to you whatever anyone thinks (S.labelFor), not a standing
-- built from them, so their own baseline starts there and not from A-Life's neutral default for our factions.
local function ownRow(player, actorOrFaction)
    local factionId = type(actorOrFaction) == "string" and actorOrFaction or (type(actorOrFaction) == "table" and actorOrFaction.factionId) or nil
    local key = type(player) == "string" and player or (player ~= nil and J.playerKey(player)) or nil
    return factionId ~= nil and key ~= nil and S.isOwn(key, factionId)
end

function F.recordedWrap(original)
    return function(player, actorOrFaction, ...)
        local status = original(player, actorOrFaction, ...)
        if F.hiding > 0 and status ~= nil and ourRow(player, actorOrFaction) and not ownRow(player, actorOrFaction) then return nil end
        return status
    end
end

-- Online players by key (single player: the local one).
function F.onlinePlayers()
    local out = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = players:get(i)
        local key = p ~= nil and J.playerKey(p) or nil
        if key ~= nil then out[key] = p end
    end
    if J.isEmpty(out) and type(getSpecificPlayer) == "function" then
        local p = getSpecificPlayer(0)
        local key = p ~= nil and J.playerKey(p) or nil
        if key ~= nil then out[key] = p end
    end
    return out
end

-- Look at what people think of these players (a map key -> player; everyone online when nil). With one reputation off,
-- what people felt is folded into the remembered points once (S.peopleOff). Returns what S.scanPeople does.
function F.peopleLook(players)
    if not J.isAuthority() then return nil end
    if not S.oneRep() then
        S.peopleOff()
        return nil
    end
    return S.scanPeople(players or F.onlinePlayers())
end

-- A faction's people part moved: its row follows.
J.on("standingPeopleChanged", function(event)
    if type(event) ~= "table" or event.key == nil or type(event.factions) ~= "table" or not enabled() or not J.isAuthority() then return end
    F.batch(function()
        for factionId in pairs(event.factions) do
            F.seed(event.key, factionId)
            F.apply(event.key, factionId)
        end
    end)
end)

local function peopleDue(now)
    local due = {}
    for key, at in pairs(F.peopleDue) do if now >= at then due[#due + 1] = key end end
    if #due == 0 then return end
    local players = {}
    for _, key in ipairs(due) do
        F.peopleDue[key] = nil
        local p = livePlayer(key)
        if p ~= nil then players[key] = p end
    end
    if not J.isEmpty(players) then F.peopleLook(players) end
end

-- Our first-hand points (pool share included, rumours not) as a 1.4 faction standing score.
function F.alifeStandingScore(points)
    points = tonumber(points) or 0
    local edges = F.standingScale[points < 0 and "down" or "up"]
    local size, from, to = math.abs(points), 0, 0
    for i, t in ipairs(S.thresholds) do
        local edge = edges[i]
        if size <= t then
            local before = i == 1 and 0 or S.thresholds[i - 1]
            local score = from + (edge - from) * (size - before) / (t - before)
            return (points < 0 and -1 or 1) * math.floor(score + 0.5)
        end
        from, to = edge, edge
    end
    return (points < 0 and -1 or 1) * math.min(100, to)
end

-- Every (player, faction) our store holds (only that player's with onlyKey): their own points' factions and their vanilla
-- faction pool's.
function F.storedPairs(onlyKey)
    local data, work = S.data(), {}
    local players = onlyKey ~= nil and { [onlyKey] = data.players[onlyKey] } or data.players
    for key, state in pairs(players) do
        local seen = {}
        for factionId in pairs(type(state) == "table" and type(state.factions) == "table" and state.factions or {}) do seen[factionId] = true end
        local poolName = S.poolOf(key)
        local p = poolName and data.pools[poolName]
        for factionId in pairs(type(p) == "table" and type(p.factions) == "table" and p.factions or {}) do seen[factionId] = true end
        for factionId in pairs(seen) do work[#work + 1] = { key = key, factionId = factionId } end
    end
    return work
end

-- A-Life 1.4's own faction standing (Reputation_Mode 2), when on: seeded once per player and faction from our points,
-- added to whatever it holds already, marked on its row (jimmySeeded). Runs again on a later load if it was off. Server
-- and single player only (its store is the authority's). Returns how many rows were seeded, or nil when it's off.
function F.seedStanding14()
    local standing = ProjectALife and ProjectALife.Standing
    if not J.isAuthority() or type(standing) ~= "table" or type(standing.row) ~= "function"
            or type(standing.enabledHere) ~= "function" then
        return nil
    end
    local okOn, on = pcall(standing.enabledHere)
    if not okOn or on ~= true then return nil end
    if type(standing.authoritative) == "function" then
        local okA, yes = pcall(standing.authoritative)
        if not okA or yes ~= true then return nil end
    end
    local data, n = S.data(), 0
    data.alife14 = type(data.alife14) == "table" and data.alife14 or {}
    if data.alife14.seeded ~= nil then return 0 end
    for _, pair in ipairs(F.storedPairs()) do
        local points = (S.points(pair.key, pair.factionId) or 0) + S.poolBonus(pair.key, pair.factionId)
        local score = F.alifeStandingScore(points)
        if score ~= 0 and not S.isOwn(pair.key, pair.factionId) then
            local okR, row = pcall(standing.row, pair.key, pair.factionId, true)
            if okR and type(row) == "table" and row.jimmySeeded == nil then
                row.score = math.max(-100, math.min(100, (tonumber(row.score) or 0) + score))
                row.jimmySeeded = true
                standing.dirty = true
                n = n + 1
            end
        end
    end
    data.alife14.seeded = J.worldHours()
    F.metrics.standingSeeded = F.metrics.standingSeeded + n
    J.log(string.format("standing: A-Life 1.4's faction standing seeded from ours: %d rows", n))
    return n
end

-- The first load on A-Life 1.4: our store is read as it was (same tag and shape), and the rows we write into its
-- reputation store are rewritten for every player and faction we hold, online or not, since the default a label moves
-- from is now 1.4's first-contact stance (S.personalLabel14). Its NPCs' opinions start from those rows
-- (NpcOpinion.baseline reads Relations.playerStance), so they reflect our standing from the start. Done a few pairs a
-- tick (F.migrateStep), once per world (data.alife14.applied).
function F.startMigrate14()
    if not J.isAuthority() then return false end
    pcall(F.seedStanding14)
    local data = S.data()
    data.alife14 = type(data.alife14) == "table" and data.alife14 or {}
    if data.alife14.applied ~= nil or F.migrateWork ~= nil then return false end
    F.migrateWork, F.migrateAt, F.migrateChanged = F.storedPairs(), 1, 0
    return true
end

-- One (player, faction) pair's row in A-Life's reputation store written again from our points (the carry-over's step).
-- Returns whether the row changed.
local function rewritePair(item)
    F.seed(item.key, item.factionId)
    return F.apply(item.key, item.factionId)
end

-- Every row of ours for key written again (inside F.batch). Returns how many changed.
function F.rewriteStored(key)
    local rows = 0
    for _, item in ipairs(F.storedPairs(key)) do
        if rewritePair(item) then rows = rows + 1 end
    end
    if S.oneRep() then S.forgetPeople(key) end   -- (A-Life's forget took their opinion rows: nothing left to count or fold)
    return rows
end

local function migrateSome(budget)
    local work = F.migrateWork or {}
    local at, last = F.migrateAt or 1, math.min(#work, (F.migrateAt or 1) + budget - 1)
    F.migrateAt = last + 1
    for i = at, last do
        if rewritePair(work[i]) then F.migrateChanged = (F.migrateChanged or 0) + 1 end
    end
    if F.migrateAt > #work then
        local data = S.data()
        data.alife14 = type(data.alife14) == "table" and data.alife14 or {}
        data.alife14.applied = J.worldHours()
        F.metrics.migratedPairs = F.metrics.migratedPairs + #work
        F.metrics.migratedRows = F.metrics.migratedRows + (F.migrateChanged or 0)
        J.log(string.format("standing: first load on A-Life 1.4: %d standings carried over, %d rows rewritten", #work,
            F.migrateChanged or 0))
        F.migrateWork, F.migrateAt, F.migrateChanged = nil, nil, nil
    end
end

-- Up to budget pairs of the carry-over; true when it's finished (or none is under way).
function F.migrateStep(budget)
    if F.migrateWork == nil then return true end
    F.batch(migrateSome, math.max(1, tonumber(budget) or F.refreshPerTick))
    return F.migrateWork == nil
end

-- The faction window's Reset standing button: { key } (the page's player; yourself if missing).
J.command("standingReset", function(player, args)
    local by = J.playerKey(player)
    local key = type(args) == "table" and type(args.key) == "string" and args.key or by
    if not S.mayReset(player, key) then J.notice(player, "IGUI_ALJ_Standing_ResetRefused") return end
    local removed = F.reset(key)
    J.log(string.format("standing reset: %s by %s (%d A-Life entries removed)", tostring(key), tostring(by), removed))
    if J.isAdminPlayer(player) then J.emit("standingResetByAdmin", { key = key }) end   -- (1.4: opinions too, Opinions.lua)
    J.notice(player, "IGUI_ALJ_Standing_ResetDone", key)
    local target = key ~= by and livePlayer(key) or nil
    if target ~= nil then J.notice(target, "IGUI_ALJ_Standing_ResetByAdmin") end
end)

-- ---------------------------------------------------------------- Reset A-Life reputation (an admin, A-Life 1.4)
-- A-Life's own reputation of key, as its new-character reset forgets it (CharacterReset.forget): its reputation rows
-- (Reputation.forgetPlayer, without our forgetWrap's standing reset), its faction standing (Standing.forgetPlayer) and
-- the personal reputation, renewed at the next look (PersonalRep.forgetPlayer); every living NPC's opinion of them
-- (Opinions.lua, alifeReputationReset). Our standing stays, and its rows are written back at once (the carry-over's
-- rewrite, for this player only) so it still decides who is hostile. Returns { rep, standing, personal, rows }, or nil
-- off 1.4 or off the authority.
local function resetAlife(key)
    local alife = ProjectALife or {}
    local out = { rows = 0 }
    local function forget(module, field)
        local m = alife[module]
        if type(m) ~= "table" or type(m.forgetPlayer) ~= "function" then return end
        local ok, done = pcall(m.forgetPlayer, key)
        out[field] = ok and done == true
    end
    F.keepStanding = true
    forget("Reputation", "rep")
    F.keepStanding = nil
    forget("Standing", "standing")
    forget("PersonalRep", "personal")
    J.emit("alifeReputationReset", { key = key })
    if S.oneRep() then S.forgetPeople(key) end   -- (their opinion rows went with it: nothing left to count or fold)
    if enabled() then
        for _, item in ipairs(F.storedPairs(key)) do
            if rewritePair(item) then out.rows = out.rows + 1 end
        end
    end
    return out
end
function F.resetAlife(key)
    if type(key) ~= "string" or not J.isAuthority() then return nil end
    return F.batch(resetAlife, key)
end

-- The admin bar's Reset A-Life reputation: { key } (the page's player; yourself if missing). Admins only.
J.command("standingResetAlife", function(player, args)
    if not J.isAdminPlayer(player) then J.notice(player, "IGUI_ALJ_Standing_AdminsOnly") return end
    local by = J.playerKey(player)
    local key = type(args) == "table" and type(args.key) == "string" and args.key or by
    local done = F.resetAlife(key)
    if done == nil then J.notice(player, "IGUI_ALJ_Standing_AlifeResetOff") return end
    J.log(string.format("A-Life reputation reset: %s by %s (reputation %s, faction standing %s, personal %s, %d rows rewritten)",
        tostring(key), tostring(by), tostring(done.rep == true), tostring(done.standing == true), tostring(done.personal == true), done.rows))
    J.notice(player, "IGUI_ALJ_Standing_AlifeResetDone", key)
    local target = key ~= by and livePlayer(key) or nil
    if target ~= nil then J.notice(target, "IGUI_ALJ_Standing_AlifeResetByAdmin") end
end)

-- Apply already-scaled faction points now, and the label.
local function add(key, factionId, delta, info)
    if not enabled() or key == nil or factionId == nil then return nil end
    F.seed(key, factionId)
    local before, after = S.add(key, factionId, delta, info)
    if before ~= after then
        if S.index[after] > S.index[before] then F.metrics.raised = F.metrics.raised + 1 else F.metrics.lowered = F.metrics.lowered + 1 end
        J.log(string.format("standing: %s is now %s with %s (was %s)", tostring(key), tostring(after), tostring(factionId), tostring(before)))
    end
    F.apply(key, factionId)
    -- Faction-mates' labels move too (their share of the pool changed).
    local name, faction = nil, nil
    if J.PlayerFactions then name, faction = J.PlayerFactions.of(key) end
    if faction ~= nil then
        for _, member in ipairs(J.PlayerFactions.members(faction)) do
            if member ~= key then F.seed(member, factionId) F.apply(member, factionId) end
        end
    end
    return before, after
end
function F.add(key, factionId, delta, info) return F.batch(add, key, factionId, delta, info) end

-- Labels follow faction joins and leaves, and fading rumors: re-apply for everyone online now and then. The work is
-- a list of (key, factionId) pairs, done F.refreshPerTick at a time (F.refreshStep, from onTick) so a player who has
-- dealt with dozens of factions never makes one long tick; only changed labels are written and synced.
function F.refreshList()
    local list, work = {}, {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    for i = 0, (tonumber(size) or 0) - 1 do list[#list + 1] = players:get(i) end
    if #list == 0 and type(getSpecificPlayer) == "function" then list[1] = getSpecificPlayer(0) end   -- single player (the list is empty)
    for _, player in ipairs(list) do
        local key = player ~= nil and J.playerKey(player) or nil
        local state = key and S.data().players[key] or nil
        local seen = {}
        for factionId in pairs(type(state) == "table" and state.factions or {}) do seen[factionId] = true end
        local poolName = key and S.poolOf(key)
        local p = poolName and S.data().pools[poolName]
        for factionId in pairs(type(p) == "table" and p.factions or {}) do seen[factionId] = true end
        if key ~= nil and S.oneRep() then
            for _, factionId in ipairs(S.knownFactions(key)) do seen[factionId] = true end   -- (factions only its people know you by)
        end
        for factionId in pairs(seen) do work[#work + 1] = { key = key, factionId = factionId } end
    end
    return work
end

local function refreshSome(budget)
    local work = F.refreshWork or {}
    local at, last = F.refreshAt or 1, math.min(#work, (F.refreshAt or 1) + budget - 1)
    F.refreshAt = last + 1
    local online = {}   -- key -> still here (a player who left since the list was made is skipped)
    for i = at, last do
        local item = work[i]
        if online[item.key] == nil then online[item.key] = livePlayer(item.key) ~= nil end
        if online[item.key] then
            F.seed(item.key, item.factionId)
            F.apply(item.key, item.factionId)
        end
    end
    if F.refreshAt > #work then F.refreshWork, F.refreshAt = nil, nil end
end

-- Up to budget pairs of the refresh under way; true when it's finished (or none was started).
function F.refreshStep(budget)
    if F.refreshWork == nil then return true end
    F.batch(refreshSome, math.max(1, tonumber(budget) or F.refreshPerTick))
    return F.refreshWork == nil
end

-- Start a refresh (spread over ticks); one already under way carries on instead.
function F.startRefresh()
    if F.refreshWork ~= nil then return false end
    local ok, err = pcall(F.peopleLook)
    if not ok then J.log("standing: looking at people's opinions failed: " .. tostring(err)) end
    F.refreshWork, F.refreshAt = F.refreshList(), 1
    return true
end

-- The whole refresh, now.
function F.refresh()
    F.refreshWork, F.refreshAt = F.refreshList(), 1
    F.refreshStep(math.huge)
end

-- ---------------------------------------------------------------- witnesses
-- Living members of factionId within radius of (x, y), except `except` (e.g. the dead).
function F.witnesses(factionId, x, y, except)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local result = {}
    if actors == nil or type(actors.each) ~= "function" or x == nil then return result end
    local r2 = F.witness.radius * F.witness.radius
    pcall(actors.each, function(record)
        local px, py = J.xy(record.worldPosition)
        if record.factionId == factionId and record.lifecycle ~= "dead" and record.uid ~= except and px ~= nil
                and (px - x) ^ 2 + (py - y) ^ 2 <= r2 then
            result[#result + 1] = record.uid
        end
    end)
    return result
end

-- Was the victim against this player when it happened: the faction hostile to them, a grudge, their group started it
-- within the last minute (FirstStrike), or attacking them or their people (NpcSafety's test, when that feature is
-- loaded)? Harm to such people never becomes a rumor.
function F.hostileAtDeed(record, key, player)
    if type(record) ~= "table" or key == nil then return false end
    if record.factionId ~= nil and S.labelFor(key, record.factionId) == "hostile" then return true end
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true then return true end
    local first = J.FirstStrike
    if first and J.enabled("first_strike") and first.defending(key, record) then return true end
    local safety = J.NpcSafety
    if player ~= nil and safety and type(safety.attacking) == "function" then
        local ok, yes = pcall(safety.attacking, record, player)
        if ok and yes then return true end
    end
    return false
end

-- A deed the faction learns of only once a witness reports it. No witnesses: never.
-- info.againstHostile: see F.hostileAtDeed; when not given, harm counts as against the hostile if the faction's
-- label for the player is hostile right now.
function F.witnessed(key, factionId, points, info, witnesses)
    if #witnesses == 0 then
        F.metrics.unwitnessed = F.metrics.unwitnessed + 1
        J.log(string.format("standing: nobody saw %s's %s against %s", tostring(key), tostring(info.kind), tostring(factionId)))
        return
    end
    local list = pending()
    local againstHostile = info.againstHostile
    if againstHostile == nil then againstHostile = (tonumber(points) or 0) < 0 and S.labelFor(key, factionId) == "hostile" end
    list[#list + 1] = { key = key, factionId = factionId, points = points, kind = info.kind, x = info.x, y = info.y,
        place = info.place, witnesses = witnesses, atMs = J.nowMs(), atHours = J.worldHours(), againstHostile = againstHostile == true,
        people = info.people and true or nil }
end

-- Has any witness got word out? Returns the reason, false (still pending) or nil (all dead).
function F.reportOf(item, now)
    local actors = ProjectALife.ActorRegistry
    local alive = 0
    for _, uid in ipairs(item.witnesses or {}) do
        local record = actors and actors.read and actors.read(uid) or nil
        if record ~= nil and record.lifecycle ~= "dead" then
            alive = alive + 1
            local memory = type(record.memory) == "table" and record.memory or {}
            local px, py = J.xy(record.worldPosition)
            if record.lifecycle == "dormant" then return "got away" end
            if memory.outpostId ~= nil or (type(memory.encounter) == "string" and string.sub(memory.encounter, 1, 8) == "outpost:") then
                return "told the outpost"
            end
            if px ~= nil and tonumber(item.x) and tonumber(item.y) and (px - item.x) ^ 2 + (py - item.y) ^ 2 >= F.witness.fledTiles ^ 2 then
                return "ran to tell the others"
            end
        end
    end
    if alive == 0 then return nil end
    if now - (tonumber(item.atMs) or now) >= F.witness.reportAfterMs then return "word got around" end
    return false
end

local function checkReports(now)
    local list, keep = pending(), {}
    for _, item in ipairs(list) do
        local own = S.isOwn(item.key, item.factionId)
        local reason = false
        if not own then reason = F.reportOf(item, now) end
        if own then
            -- (a deed against your own people, queued by an older version: never reported, dropped)
            F.metrics.ownDropped = F.metrics.ownDropped + 1
        elseif reason == nil then
            F.metrics.silenced = F.metrics.silenced + 1
            J.log(string.format("standing: every witness to %s's %s against %s is dead; they'll never know",
                tostring(item.key), tostring(item.kind), tostring(item.factionId)))
        elseif reason then
            F.metrics.reported = F.metrics.reported + 1
            F.add(item.key, item.factionId, item.points, { kind = item.kind, x = item.x, y = item.y, place = item.place, reported = reason,
                people = item.people })
            J.emit("standingReported", { key = item.key, factionId = item.factionId, points = item.points, kind = item.kind,
                againstHostile = item.againstHostile == true })   -- Rumors
            J.log(string.format("standing: %s's %s against %s was reported (%s)", tostring(item.key), tostring(item.kind),
                tostring(item.factionId), reason))
        elseif J.worldHours() - (tonumber(item.atHours) or 0) <= F.witness.forgetHours then
            keep[#keep + 1] = item
        end
    end
    S.data().pending = keep
end
function F.checkReports(now) return F.batch(checkReports, now) end

-- ---------------------------------------------------------------- deeds
local function recordOf(actorOrFaction)
    if type(actorOrFaction) == "table" and actorOrFaction.uid ~= nil then return actorOrFaction end
    local policy = ProjectALife and ProjectALife.DoorPolicy
    if policy ~= nil and type(policy.actorOf) == "function" and type(actorOrFaction) ~= "string" then
        local ok, record = pcall(policy.actorOf, actorOrFaction)
        if ok and type(record) == "table" then return record end
    end
    return nil
end

local function positionOf(record, shell)
    local okX, x = J.call(shell, "getX")
    local okY, y = J.call(shell, "getY")
    if okX and okY then return x, y end
    local p = type(record) == "table" and record.worldPosition or nil
    return p and p.x, p and p.y
end

-- The victim's group turns on this player now.
function F.turnGroup(record, key)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" or type(record) ~= "table" then return 0 end
    local memory = type(record.memory) == "table" and record.memory or {}
    local members = {}
    pcall(actors.each, function(r)
        local m = type(r.memory) == "table" and r.memory or {}
        if r.lifecycle ~= "dead" and (r.uid == record.uid or (memory.groupId ~= nil and m.groupId == memory.groupId)
                or (memory.outpostId ~= nil and m.outpostId == memory.outpostId)) then
            members[#members + 1] = r.uid
        end
    end)
    for _, uid in ipairs(members) do
        local current = actors.read(uid)
        if current ~= nil then
            actors.update(uid, current.revision, function(r)
                r.memory = type(r.memory) == "table" and r.memory or {}
                r.memory.hostileToPlayerKeys = type(r.memory.hostileToPlayerKeys) == "table" and r.memory.hostileToPlayerKeys or {}
                r.memory.hostileToPlayerKeys[key] = true
            end)
        end
    end
    return #members
end

-- A resident's death in key's name: how it stands now ("real", "accident", "none": Services/NpcHits.lua). nil: not one.
function F.residentKill(record, key, deed, atMs)
    local memory = type(record.memory) == "table" and record.memory or {}
    if deed ~= "kill" or type(memory.jimmyResident) ~= "table" then return nil end
    local deaths = J.Deaths
    local cause = deaths and type(deaths.settledCause) == "function" and deaths.settledCause(record.uid, atMs) or nil
    return J.NpcHits.blame(record.uid, key, atMs, cause)
end

-- A hit or kill on someone being mauled while this player fought the zombies on them: at the moment it lands, 2+ real
-- zombies within rescue.tiles of the victim (or one within graspTiles: on them), the player's last hit on a real zombie
-- within zombieHitMs, and the player facing one of those zombies (not the victim alone: Services/ZombieCrowd, the same
-- test as A-Life's aim with aimSlack degrees). Never someone against them (hostile label, a grudge, fighting them, or
-- F.hostileAtDeed's against). Measured here, on the server or in single player: the server has the zombies round its
-- players loaded (A-Life's own zombie cover reads the same list there). Returns whether it is one, and why not (a word,
-- with the zombies counted for "crowd").
function F.rescueAt(record, key, player, now)
    if type(record) ~= "table" or key == nil or record.factionId == nil then return false, "unknown" end
    if S.labelFor(key, record.factionId) == "hostile" then return false, "hostile" end
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true then return false, "grudge" end
    if memory.combatTargetKind == "player" and memory.combatTargetPlayerKey ~= nil and J.sameSide(memory.combatTargetPlayerKey, key) then
        return false, "fighting you"
    end
    local R = F.rescue
    if not J.ZombieHits.near(key, now, R.zombieHitMs) then return false, "no zombie hit" end
    local C = J.ZombieCrowd
    local x, y, z = C.xyz(J.shellOf(record.uid))
    if x == nil then
        x, y = J.xy(record.worldPosition)
        z = x ~= nil and tonumber(record.worldPosition.z) or 0
    end
    if x == nil then return false, "nowhere" end
    local n, nearest, rows = C.near(x, y, z, R.tiles, now)
    if n < R.crowd and not (nearest ~= nil and nearest <= R.graspTiles) then return false, "crowd " .. n end
    local body = type(player) ~= "string" and player or livePlayer(key)
    if body == nil or not C.inLine(body, rows, R.aimSlack, R.aimReach, x, y) then return false, "aim" end
    return true, "zombies " .. n
end

-- One rescue per player, NPC and deed in rescue.everyHours (game time): true takes it. A hit and the killing that follows
-- are one rescue, so a rescue hit leaves the kill its own. The same blow asked about again within sameBlowMs is the same.
function F.takeRescue(key, uid, deed, now)
    local id = tostring(key) .. "|" .. tostring(uid) .. "|" .. tostring(deed)
    local hours, last = J.worldHours(), F.rescued[id]
    if last ~= nil then
        if now >= last.atMs and now - last.atMs <= F.rescue.sameBlowMs then return true end
        if hours >= last.hours and hours - last.hours < F.rescue.everyHours then
            F.metrics.rescueRefused = F.metrics.rescueRefused + 1
            return false
        end
    end
    for other, entry in pairs(F.rescued) do
        if hours < entry.hours or hours - entry.hours >= F.rescue.everyHours then F.rescued[other] = nil end
    end
    F.rescued[id] = { hours = hours, atMs = now }
    return true
end

-- The careless tally a deed on this record counts toward: the player and the victim's group (else outpost, else them).
function F.tallyKey(key, memory, uid)
    memory = type(memory) == "table" and memory or {}
    local groupId = memory.groupId or (memory.outpostId and ("outpost:" .. tostring(memory.outpostId))) or nil
    return tostring(key) .. ":" .. tostring(groupId or uid)
end

-- How many careless deeds (accident, doubt, rescue) key has on this tally now: those judged within recklessMs, and those
-- still waiting to be judged that will count (a rescue, a zombie hit with them, benefit of the doubt).
function F.carelessCount(key, tallyKey, now)
    local tally = F.careless[tallyKey]
    local n = (tally ~= nil and now <= tally.untilMs) and tally.n or 0
    for _, item in ipairs(F.queue) do
        if item.key == key and not item.careOnly and item.tallyKey == tallyKey
                and (item.rescue or item.busy or J.ZombieHits.near(key, item.atMs, F.judgeAfterMs)) then
            n = n + 1
        end
    end
    return n
end

-- Was this deed (kind "attack" / "kill") on uid by key judged a rescue just now? A-Life books its own opinion hit and kill
-- points right after its reputation hook queued the deed (Health.afterWound, Lifecycle's fan-out of a death), so these
-- ask within rescue.noteMs.
function F.rescueOf(uid, key, deed, now)
    local entry = uid ~= nil and F.rescueNow[tostring(uid)] or nil
    now = tonumber(now) or J.nowMs()
    return entry ~= nil and not entry.refused and entry.key == key and (deed == nil or entry.deed == deed) and now >= entry.atMs
        and now - entry.atMs <= F.rescue.noteMs
end

-- The words after a rescue: the one hit says it was the dead they were after (A-Life's Speech, everyone in earshot),
-- the player who killed them is told it was taken for the accident it was.
function F.rescueWords(item)
    if item.deed == "kill" then
        local player = livePlayer(item.key)
        if player ~= nil then J.notice(player, "IGUI_ALJ_Standing_RescueKill") end
        return
    end
    local speech, shell = ProjectALife and ProjectALife.Speech, J.shellOf(item.uid)
    local lines = J.lines("IGUI_ALJ_Standing_RescueHit")
    local _, dead = J.call(shell, "isDead")
    if shell ~= nil and dead ~= true and #lines > 0 and speech ~= nil and type(speech.say) == "function" then
        local pick = type(ZombRand) == "function" and ZombRand(#lines) + 1 or 1
        pcall(speech.say, shell, lines[pick] or lines[1], { earshot = 15 })
    end
end

-- Queue a hit/kill for judging (1.5 s later: accident / doubt / deliberate).
function F.enqueue(player, actorOrFaction, deed, onDeliberate)
    local record = recordOf(actorOrFaction)
    local key = J.playerKey(player)
    if key == nil or record == nil or record.factionId == nil then return false end
    if S.isOwn(key, record.factionId) then
        F.apply(key, record.factionId)   -- and undo any grudge A-Life itself just recorded
        return false
    end
    local blame = F.residentKill(record, key, deed, J.nowMs())
    if blame == "none" then
        J.log(string.format("standing: %s not blamed for %s's death (nobody's doing)", tostring(key), tostring(record.uid)))
        return true
    end
    local x, y = positionOf(record, type(actorOrFaction) ~= "string" and actorOrFaction or nil)
    local memory = type(record.memory) == "table" and record.memory or {}
    local againstHostile = F.hostileAtDeed(record, key, player)
    local now = J.nowMs()
    local tallyKey = F.tallyKey(key, memory, record.uid)
    local rescue, why = false, againstHostile and "against" or "resident"
    local blow = F.rescueNow[tostring(record.uid)]
    if blow ~= nil and blow.key == key and blow.deed == deed and now >= blow.atMs and now - blow.atMs <= F.rescue.sameBlowMs then
        -- (the same blow again: A-Life's careful module after its reputation hook gets the same answer)
        rescue, why = not blow.refused, blow.why
    elseif blame == nil and not againstHostile then
        local ok, yes, reason = pcall(F.rescueAt, record, key, player, now)
        why = ok and reason or "error"
        if ok and yes == true then
            -- A blow that will make them reckless isn't a rescue: A-Life's own side has to book it in full.
            if F.carelessCount(key, tallyKey, now) + 1 >= F.recklessCount then why = "reckless"
            elseif F.takeRescue(key, record.uid, deed, now) then rescue = true
            else why = "again" end
            F.rescueNow[tostring(record.uid)] = { key = key, deed = deed, atMs = now, refused = not rescue or nil, why = why }
        end
    end
    if J.FirstStrike and J.enabled("first_strike") and blame ~= "accident" and not rescue then J.FirstStrike.note(key, record, "player", deed) end   -- after the check
    F.queue[#F.queue + 1] = { key = key, deed = deed, atMs = now, x = x, y = y, uid = record.uid,
        factionId = record.factionId, record = { uid = record.uid, memory = { groupId = memory.groupId, outpostId = memory.outpostId } },
        busy = F.busyNotWithYou(record, key), onDeliberate = onDeliberate, againstHostile = againstHostile,
        residentKill = blame ~= nil, rescue = rescue or nil, rescueWhy = why, tallyKey = tallyKey }
    return true
end

-- Were they mid-fight with something other than you (benefit of the doubt)?
function F.busyNotWithYou(record, key)
    local talk = ProjectALife and ProjectALife.Talk
    if talk == nil or type(talk.inCombat) ~= "function" then return false end
    local ok, fighting = pcall(talk.inCombat, record)
    if not ok or fighting ~= true then return false end
    local memory = type(record.memory) == "table" and record.memory or {}
    local grudge = type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true
    return not grudge and S.labelFor(key, record.factionId) ~= "hostile"
end

function F.judge(item)
    local groupId = item.record.memory.groupId or (item.record.memory.outpostId and ("outpost:" .. tostring(item.record.memory.outpostId))) or nil
    -- (asked again now: from another client the hit can reach the server just after the death)
    local stale = item.residentKill == true and J.NpcHits.blame(item.uid, item.key, item.atMs) ~= "real"
    local verdict = "deliberate"
    if stale then
        verdict = "accident"
    elseif item.rescue then
        verdict = "rescue"
    elseif J.ZombieHits.near(item.key, item.atMs, F.judgeAfterMs) and S.labelFor(item.key, item.factionId) ~= "hostile" then
        verdict = "accident"
    elseif item.busy then
        verdict = "doubt"
    end
    if verdict ~= "deliberate" and not stale then
        local tallyKey = item.tallyKey or F.tallyKey(item.key, item.record.memory, item.uid)
        local tally = F.careless[tallyKey]
        if tally == nil or item.atMs > tally.untilMs then tally = { n = 0, untilMs = item.atMs + F.recklessMs } end
        if not item.careOnly then tally.n = tally.n + 1 end   -- the careful hook sees the same hit
        F.careless[tallyKey] = tally
        if tally.n >= F.recklessCount then verdict = "reckless" end
    end
    if item.careOnly then
        -- Only decides whether A-Life's careful faction turns; points come from the reputation hook.
        if verdict == "deliberate" or verdict == "reckless" then
            if item.onDeliberate then pcall(item.onDeliberate) end
        end
        return verdict
    end
    local table_ = (verdict == "accident" and F.accident) or (verdict == "doubt" and F.doubt) or (verdict == "rescue" and F.rescue) or F.deeds
    local points = table_[item.deed] or F.deeds[item.deed] or 0
    points = points * F.rate(item.factionId, points, item.key)
    F.metrics.deeds = F.metrics.deeds + 1
    if verdict == "accident" then F.metrics.accidents = F.metrics.accidents + 1
    elseif verdict == "doubt" then F.metrics.doubts = F.metrics.doubts + 1
    elseif verdict == "rescue" then F.metrics.rescues = F.metrics.rescues + 1
    elseif verdict == "reckless" then F.metrics.reckless = F.metrics.reckless + 1 end
    local hostile = (item.deed == "kill" and not stale and verdict ~= "rescue") or verdict == "deliberate" or verdict == "reckless"
    if hostile then
        F.turnGroup(item.record, item.key)
        if item.onDeliberate then pcall(item.onDeliberate) end
    end
    F.seed(item.key, item.factionId)
    -- (a rescue shows as an accident wherever the deed is read: the Reputation table, Memories)
    local kind = (verdict == "deliberate" or verdict == "reckless") and item.deed or (item.deed .. " (" .. (verdict == "rescue" and "accident" or verdict) .. ")")
    if verdict ~= "rescue" or points ~= 0 then   -- (a rescue hit is nothing to report)
        if groupId ~= nil then S.addGroup(item.key, groupId, item.factionId, points * F.groupFactor) end
        local except = item.deed == "kill" and item.uid or nil
        -- (A-Life's hit and killed_mate notes carry it when they landed: F.peopleSoon looks again)
        local people = (S.oneRep() and F.carried(item.key, item.factionId, item.deed == "kill" and "killed_mate" or "hit", item.atMs)) or nil
        F.witnessed(item.key, item.factionId, points, { kind = kind, x = item.x, y = item.y, againstHostile = item.againstHostile == true,
            people = people }, F.witnesses(item.factionId, item.x, item.y, except))
        if people then F.peopleSoon(item.key) end
    end
    if verdict == "rescue" then pcall(F.rescueWords, item) end
    -- (the last few verdicts, for the release check: ReleaseCheckServer rc_rescue)
    F.recent[#F.recent + 1] = { key = item.key, uid = item.uid, deed = item.deed, verdict = verdict, atMs = item.atMs, turned = hostile,
        why = item.rescueWhy }
    if #F.recent > F.recentMax then table.remove(F.recent, 1) end
    J.log(string.format("standing: %s %s a %s member (%s): %+d", tostring(item.key), item.deed == "kill" and "killed" or "hit",
        tostring(item.factionId), verdict, math.floor(points)))
    J.emit("npcHarmed", { key = item.key, uid = item.uid, deed = item.deed, verdict = verdict, factionId = item.factionId })
    return verdict
end

local function processQueue(now)
    local keep = {}
    for _, item in ipairs(F.queue) do
        if now - item.atMs >= F.judgeAfterMs then
            local ok, err = pcall(F.judge, item)
            if not ok then J.log("standing judge failed: " .. tostring(err)) end
        else
            keep[#keep + 1] = item
        end
    end
    F.queue = keep
end
function F.processQueue(now) return F.batch(processQueue, now) end

-- Helping members of a faction in a fight (A-Life thanked someone near x, y).
function F.onHelped(player, x, y)
    local key = J.playerKey(player)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local talk = ProjectALife and ProjectALife.Talk
    if key == nil or actors == nil or talk == nil then return end
    local radius = tonumber(talk.settings and talk.settings.helpRadius) or 12
    local now, byFaction = J.nowMs(), {}
    pcall(actors.each, function(record)
        local px, py = J.xy(record.worldPosition)
        local memory = type(record.memory) == "table" and record.memory or {}
        local grudge = type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true
        local fighting = type(talk.inCombat) == "function" and select(2, pcall(talk.inCombat, record)) == true
        -- People near the dead zombie who aren't against you (a hostile faction only
        -- notices while they're busy fighting too).
        if record.lifecycle == "active" and px ~= nil and record.factionId and not grudge
                and (fighting or S.labelFor(key, record.factionId) ~= "hostile")
                and (px - x) ^ 2 + (py - y) ^ 2 <= radius * radius then
            local row = byFaction[record.factionId] or { witnesses = {}, groupId = memory.groupId }
            row.witnesses[#row.witnesses + 1] = record.uid
            row.fighting = row.fighting or fighting
            byFaction[record.factionId] = row
        end
    end)
    for factionId, row in pairs(byFaction) do
        local cooldownKey = key .. ":" .. factionId
        local dayKey = cooldownKey .. ":" .. math.floor(J.worldHours() / 24)
        local base = row.fighting and F.help.faction or F.help.nearbyFaction
        local give = math.min(base, F.help.dailyCap - (F.helpToday[dayKey] or 0))
        if now >= (F.helped[cooldownKey] or 0) and give > 0 then
            F.helped[cooldownKey] = now + F.help.cooldownMs
            F.helpToday[dayKey] = (F.helpToday[dayKey] or 0) + give
            F.metrics.helped = F.metrics.helped + 1
            local points = give * F.rate(factionId, give, key)
            local groupBase = (row.fighting and F.help.group or F.help.nearbyGroup) * give / base
            F.seed(key, factionId)
            if row.groupId ~= nil then S.addGroup(key, row.groupId, factionId, groupBase * F.rate(factionId, groupBase, key)) end
            -- (A-Life's onHelped noted help_fight for whoever thanked you, when its daily limit let it)
            local people = (S.oneRep() and F.carried(key, factionId, "help_fight", now)) or nil
            F.witnessed(key, factionId, points, { kind = "helped", x = x, y = y, people = people }, row.witnesses)
            if people then F.peopleSoon(key) end
        end
    end
end

-- Another feature's deed: { key, factionId, points (unscaled), kind, x, y, witnesses?, groupId?, groupPoints? }.
-- The group (if any) knows at once; the faction on report (witnesses) or now.
local function onDeed(event)
    local points = (tonumber(event.points) or 0) * F.rate(event.factionId, event.points, event.key)
    if event.groupId ~= nil then
        local groupPoints = tonumber(event.groupPoints) or (tonumber(event.points) or 0) * F.groupFactor
        F.seed(event.key, event.factionId)
        S.addGroup(event.key, event.groupId, event.factionId, groupPoints * F.rate(event.factionId, groupPoints, event.key))
    end
    if type(event.witnesses) == "table" then
        F.seed(event.key, event.factionId)
        F.witnessed(event.key, event.factionId, points, event, event.witnesses)
    else
        F.add(event.key, event.factionId, points, event)
    end
end
J.on("standingDeed", function(event)
    if type(event) ~= "table" or not enabled() then return end
    F.hold(onDeed, event)
end)

-- ---------------------------------------------------------------- status
-- One reputation's parts as a line: "(from people +30, remembered +45, rumours +5)".
function F.partsText(split)
    local function n(v) return string.format("%+d", math.floor((tonumber(v) or 0) + 0.5)) end
    return J.t("IGUI_ALJ_Standing_Parts", n(split.people), n(split.kept), n(split.rumor))
end

local function standingLines(key)
    local state = S.data().players[key]
    local lines = {}
    local parts = S.oneRep()
    local ids = {}
    if parts then ids = S.knownFactions(key)
    elseif type(state) == "table" and type(state.factions) == "table" then
        for factionId in pairs(state.factions) do ids[#ids + 1] = factionId end
    end
    if #ids == 0 then
        return { J.t("IGUI_ALJ_Standing_None") }
    end
    state = type(state) == "table" and state or {}
    state.factions = type(state.factions) == "table" and state.factions or {}
    local poolName = S.poolOf(key)
    if poolName then lines[#lines + 1] = J.t("IGUI_ALJ_Standing_Pool", poolName) end
    local catalog = ProjectALife and ProjectALife.Catalog
    local waiting = {}
    for _, item in ipairs(pending()) do
        if item.key == key then waiting[item.factionId] = (waiting[item.factionId] or 0) + 1 end
    end
    for _, factionId in ipairs(ids) do
        local points = tonumber(state.factions[factionId]) or 0
        local ok, faction = false, nil
        if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
        local name = ok and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or factionId
        local toNext = S.toNext(key, factionId)
        local recent = S.events(key, factionId)
        local last = recent[#recent]
        local bonus = S.poolBonus(key, factionId)
        local shown = points + S.rumorPoints(key, factionId)
        local split = parts and S.breakdown(key, factionId) or nil
        if split then shown = split.total end
        local line = J.t("IGUI_ALJ_Standing_Line", tostring(name), F.word(S.labelFor(key, factionId)), string.format("%+d", math.floor(shown)),
            math.abs(bonus) >= 1 and J.t("IGUI_ALJ_Standing_FromFaction", string.format("%+d", math.floor(bonus))) or "",
            toNext and J.t("IGUI_ALJ_Standing_ToNext", math.ceil(toNext)) or "",
            last and J.t("IGUI_ALJ_Standing_Last", tostring(last.kind), last.place and J.t("IGUI_ALJ_Standing_Near", tostring(last.place)) or "") or "",
            waiting[factionId] and J.t("IGUI_ALJ_Standing_NotReported", waiting[factionId]) or "")
        if split then line = line .. " " .. F.partsText(split) end
        lines[#lines + 1] = line
    end
    table.sort(lines)
    return lines
end

-- Debug: everything about one player's standing - every faction they've met (points,
-- A-Life's own entry, or people of theirs loaded within 150 tiles), and every crew.
local function factionName(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    return ok and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or tostring(factionId)
end

function F.debugLines(key, player)
    local state = S.playerState(key)
    local met, lines = {}, {}
    for factionId in pairs(state.factions) do met[factionId] = true end
    for _, group in pairs(state.groups) do if type(group) == "table" and group.factionId then met[group.factionId] = true end end
    local okStore, store = pcall(function() return ModData.getOrCreate("ProjectALife.Reputation.v1") end)
    local raw = okStore and type(store) == "table" and type(store.players) == "table" and store.players[key] or {}
    for factionId in pairs(type(raw) == "table" and raw or {}) do met[factionId] = true end
    local px, py = nil, nil
    if player ~= nil then
        local okX, x = J.call(player, "getX")
        local okY, y = J.call(player, "getY")
        if okX and okY then px, py = x, y end
    end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local near = {}
    if px ~= nil and actors and type(actors.each) == "function" then
        pcall(actors.each, function(record)
            local x, y = J.xy(record.worldPosition)
            if record.factionId and record.lifecycle == "active" and x and (x - px) ^ 2 + (y - py) ^ 2 <= 150 * 150 then
                met[record.factionId] = true
                near[record.factionId] = (near[record.factionId] or 0) + 1
            end
        end)
    end
    local ids = {}
    for factionId in pairs(met) do ids[#ids + 1] = factionId end
    table.sort(ids, function(a, b) return factionName(a) < factionName(b) end)
    if #ids == 0 then return { J.t("IGUI_ALJ_Standing_MetNobody") } end
    for _, factionId in ipairs(ids) do
        local entry = type(raw) == "table" and raw[factionId] or nil
        local toNext = S.toNext(key, factionId)
        lines[#lines + 1] = "<LINE> " .. J.t("IGUI_ALJ_Standing_DebugFaction", factionName(factionId), tostring(factionId),
            F.word(S.labelFor(key, factionId)), string.format("%+d", math.floor(S.points(key, factionId) or 0)), F.word(S.defaultLabel(factionId, key)),
            toNext and J.t("IGUI_ALJ_Standing_DebugToNext", math.ceil(toNext)) or "",
            near[factionId] and J.t("IGUI_ALJ_Standing_DebugNear", near[factionId]) or "")
        if S.oneRep() then lines[#lines + 1] = "   " .. F.partsText(S.breakdown(key, factionId)) end
        lines[#lines + 1] = "   " .. J.t("IGUI_ALJ_Standing_DebugAlife", tostring(entry and entry.status or J.t("IGUI_ALJ_Standing_NoEntry")),
            entry and entry.cause and (" (" .. tostring(entry.cause) .. ")") or "", string.format("%.2f", F.rate(factionId, 1, key)),
            string.format("%.2f", F.rate(factionId, -1, key)))
        for _, e in ipairs(S.events(key, factionId)) do
            lines[#lines + 1] = string.format("   %s %+d%s", tostring(e.kind), math.floor(tonumber(e.points) or 0),
                e.place and J.t("IGUI_ALJ_Standing_Near", tostring(e.place)) or "")
        end
    end
    local squads = ProjectALife and ProjectALife.SquadLedger
    local crews = {}
    for groupId, group in pairs(state.groups) do
        if type(group) == "table" then
            local q = squads and type(squads.read) == "function" and squads.read(groupId) or nil
            crews[#crews + 1] = string.format("   %s (%s): %+d%s", q and q.name or tostring(groupId), factionName(group.factionId),
                math.floor(tonumber(group.points) or 0), q and J.t("IGUI_ALJ_Standing_Alive", #(q.members or {})) or "")
        end
    end
    if #crews > 0 then
        table.sort(crews)
        lines[#lines + 1] = "<LINE> " .. J.t("IGUI_ALJ_Standing_Crews")
        for _, line in ipairs(crews) do lines[#lines + 1] = line end
    end
    return lines
end

-- Reputation.escalate: a hit or a kill is judged before it counts (F.enqueue); a provoked mark (warnings ignored) costs a
-- small, witnessed loss on top of A-Life's own 24 h hostility.
function F.escalateWrap(original)
    return function(player, actorOrFaction, deed, ...)
        if not enabled() or not J.isAuthority() or (deed ~= "attack" and deed ~= "kill" and deed ~= "provoked") then
            return original(player, actorOrFaction, deed, ...)
        end
        if F.selfDefence14(player, actorOrFaction) then
            F.metrics.selfDefence = F.metrics.selfDefence + 1
            return original(player, actorOrFaction, deed, ...)   -- 1.4: false, "self_defence"
        end
        if deed == "provoked" then
            -- Ignoring warnings: A-Life's own 24 h hostility, plus a small, witnessed loss. Never against your own
            -- people (Opinions.lua takes A-Life's row out; no loss is queued for them to report either).
            local record = recordOf(actorOrFaction)
            if record and record.factionId and not S.isOwn(J.playerKey(player), record.factionId) then
                local x, y = positionOf(record, type(actorOrFaction) ~= "string" and actorOrFaction or nil)
                local points = F.deeds.provoked * F.rate(record.factionId, F.deeds.provoked, J.playerKey(player))
                F.seed(J.playerKey(player), record.factionId)
                F.witnessed(J.playerKey(player), record.factionId, points, { kind = "provoked", x = x, y = y,
                    againstHostile = F.hostileAtDeed(record, J.playerKey(player), player) },
                    F.witnesses(record.factionId, x, y))
            end
            return original(player, actorOrFaction, deed, ...)
        end
        local ok, queued = pcall(F.enqueue, player, actorOrFaction, deed)
        if ok and queued then return true end
        return original(player, actorOrFaction, deed, ...)
    end
end

J.feature{
    id = "standing_debug",
    status = function(ctx)
        if ctx.player == nil or not enabled() then return nil end
        local player = type(getPlayerFromUsername) == "function" and J.isMultiplayer() and getPlayerFromUsername(ctx.player)
            or (type(getSpecificPlayer) == "function" and getSpecificPlayer(0)) or nil
        return { title = J.t("IGUI_ALJ_Standing_DebugTitle"), adminOnly = true, order = 12, lines = F.debugLines(ctx.player, player) }
    end,
}

J.feature{
    id = "standing", option = "Standing_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local m = F.metrics
        return { standing_deeds = delta("standing_deeds", m.deeds), standing_accidents = delta("standing_accidents", m.accidents),
            standing_doubts = delta("standing_doubts", m.doubts), standing_reported = delta("standing_reported", m.reported),
            standing_silenced = delta("standing_silenced", m.silenced), standing_pending = #pending(),
            standing_revenge_kept = delta("standing_revenge_kept", m.revengeKept),
            standing_people_scans = delta("standing_people_scans", S.peopleMetrics.scans),
            standing_people_folded = delta("standing_people_folded", S.peopleMetrics.folded) }
    end,
    status = function(ctx)
        if ctx.player == nil then return nil end
        return { title = J.t("IGUI_ALJ_Standing_Title", tostring(ctx.player)), order = 11, lines = standingLines(ctx.player) }
    end,
    install = function()
        J.wrap("standing", "ProjectALife.Reputation", "escalate", F.escalateWrap)
        -- A-Life's careful factions turn on a hit at once; wait for the verdict first.
        J.wrap("standing", "ProjectALife.ModuleCareful", "onHitByPlayer", function(original)
            return function(player, shell, actor, ...)
                if not enabled() or not J.isAuthority() then return original(player, shell, actor, ...) end
                if F.selfDefence14(player, actor or shell) then
                    F.metrics.selfDefence = F.metrics.selfDefence + 1
                    return original(player, shell, actor, ...)   -- (1.4's own turn stands down in self-defence)
                end
                local extra = { ... }
                local ok, queued = pcall(F.enqueue, player, actor or shell, "attack", function()
                    original(player, shell, actor, unpack(extra))
                end)
                if ok and queued then
                    -- The Reputation hook queues the same hit; drop this duplicate's points.
                    F.queue[#F.queue].careOnly = true
                    return true
                end
                return original(player, shell, actor, ...)
            end
        end)
        -- A-Life 1.3.14's revenge forgiveness (asked as the squad goes off screen and every tick while it's sworn): it
        -- stands unless you've earned peace (F.revengeStands); then A-Life's own answer.
        J.wrap("standing", "ProjectALife.Revenge", "owed", function(original)
            return function(factionId, playerKey, ...)
                if enabled() and J.isAuthority() then
                    local ok, stands = pcall(F.revengeStands, factionId, playerKey)
                    if ok and stands then
                        F.metrics.revengeKept = F.metrics.revengeKept + 1
                        return true
                    end
                end
                return original(factionId, playerKey, ...)
            end
        end)
        -- The squad that comes: A-Life's revenge squads only chase a target they're hostile to (Programs.grudgeStands
        -- asks Relations.hostileToPlayer), and your standing with them may not be hostile. Each member gets a grudge
        -- against you as it's rendered (server), which A-Life carries to the machine running them.
        J.wrap("standing", "ProjectALife.RenderProtocol", "memoryFor", function(original)
            return function(squad, ...)
                local memory = original(squad, ...)
                local key = enabled() and J.isAuthority() and J.revengeTarget(squad) or nil
                if key ~= nil then
                    local ok, stands = pcall(F.revengeStands, squad.factionId, key)
                    if ok and stands then J.grudge(memory, key) end
                end
                return memory
            end
        end)
        J.wrap("standing", "ProjectALife.Talk", "onHelped", function(original)
            return function(player, x, y, ...)
                local thanked = original(player, x, y, ...)
                if enabled() and J.isAuthority() and (tonumber(thanked) or 0) > 0 then
                    local ok, err = pcall(F.onHelped, player, x, y)
                    if not ok then J.log("standing help failed: " .. tostring(err)) end
                end
                return thanked
            end
        end)
        F.install14()
    end,
}

-- One reputation's wraps (A-Life 1.4 only): their own feature, so one A-Life no longer has leaves Standing working.
J.feature{
    id = "standing_onerep",
    install = function()
        J.wrap("standing_onerep", "ProjectALife.NpcOpinion", "baseline", F.baselineWrap)
        J.wrap("standing_onerep", "ProjectALife.Reputation", "recordedStatus", F.recordedWrap)
        J.wrap("standing_onerep", "ProjectALife.NpcOpinion", "note", F.noteWrap)
        J.wrap("standing_onerep", "ProjectALife.NpcOpinion", "noteKill", F.noteKillWrap)
    end,
}

if Events ~= nil and Events.OnPlayerDeath then Events.OnPlayerDeath.Add(function(player) pcall(F.noteDeath, player) end) end
-- (A-Life hooks OnCharacterDeath as well: on a dedicated server OnPlayerDeath may not reach a remote player. The write is the
-- same either way, so both firing is harmless.)
if Events ~= nil and Events.OnCharacterDeath then
    Events.OnCharacterDeath.Add(function(character) if J.isa(character, "IsoPlayer") then pcall(F.noteDeath, character) end end)
end
if Events ~= nil and Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function(first, second) pcall(F.noteCreated, second or first) end)
end
if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        local ok, err = pcall(F.minute)
        if not ok then J.log("standing: minute failed: " .. tostring(err)) end
    end)
end

if Events ~= nil and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(function()
        if enabled() and J.isAuthority() then
            pcall(F.startRefresh)
            pcall(F.seedStanding14)   -- (once, whenever its faction standing is on)
        end
    end)
end

local nextReportMs = 0
local function onTick()
    if #F.queue == 0 and F.refreshWork == nil and F.migrateWork == nil and not F.migrateDue and J.nowMs() < nextReportMs
            and J.isEmpty(F.syncPending) and J.isEmpty(F.peopleDue) then
        return
    end
    local on = enabled() and J.isAuthority()
    if F.batchDepth == 0 and not J.isEmpty(F.syncPending) then
        if on then F.flushSync() else F.syncPending = {} end
    end
    if not on then
        F.peopleDue = {}
        return
    end
    if F.migrateDue then
        F.migrateDue = false
        local ok, err = pcall(F.startMigrate14)
        if not ok then J.log("standing carry-over to A-Life 1.4 failed to start: " .. tostring(err)) end
    end
    if F.migrateWork ~= nil then
        local ok, err = pcall(F.migrateStep, F.refreshPerTick)
        if not ok then F.migrateWork = nil J.log("standing carry-over to A-Life 1.4 failed: " .. tostring(err)) end
    end
    local now = J.nowMs()
    if #F.queue > 0 then F.processQueue(now) end
    if not J.isEmpty(F.peopleDue) then
        local ok, err = pcall(peopleDue, now)
        if not ok then F.peopleDue = {} J.log("standing: looking at people's opinions failed: " .. tostring(err)) end
    end
    if F.refreshWork ~= nil then
        local ok, err = pcall(F.refreshStep, F.refreshPerTick)
        if not ok then F.refreshWork, F.refreshAt = nil, nil J.log("standing refresh failed: " .. tostring(err)) end
    end
    if now >= nextReportMs then
        nextReportMs = now + 5000
        local ok, err = pcall(F.checkReports, now)
        if not ok then J.log("standing reports failed: " .. tostring(err)) end
    end
end

if Events ~= nil and Events.OnTick then Events.OnTick.Add(onTick) end

return F
