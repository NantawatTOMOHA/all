-- Standing service: points per player per faction (and per group), the labels they
-- give, and a short event memory. Features add points (gifts, help, harm); the
-- Standing feature turns labels into A-Life reputation overrides.
--   players[key] = { factions = { [factionId] = points },
--                    groups = { [groupId] = { factionId, points } },
--                    events = { [factionId] = { {kind, points, place, x, y, hours, groupId}, ... } },
--                    rumors = { [factionId] = { points, hours } } }
-- Label = the faction's default (A-Life) moved one step per threshold crossed. Rumored points (what a faction
-- only heard) are kept apart: they fade (half-life rumorHalfLifeDays) and can't take a label below careful on
-- their own; only first-hand points can make a faction hostile.
-- On A-Life 1.4 (one reputation) what the faction's people think of you counts as first-hand too: see S.oneRep below.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/PlayerFactions"
local J = ProjectALifeJimmy

local S = { KEY = "ProjectALifeJimmy.Standing",
    ladder = { "hostile", "careful", "neutral", "friendly", "allied" },
    thresholds = { 25, 75, 150, 250 },   -- points for 1, 2, 3, 4 steps (either way)
    clamp = 400, eventsKept = 12,
    poolShare = 0.5,    -- what your faction-mates' deeds count for you
    rumorHalfLifeDays = 5, rumorFloor = "careful" }
J.StandingService = S

local index = {}
for i, name in ipairs(S.ladder) do index[name] = i end
S.index = index

function S.data()
    local data = ModData.getOrCreate(S.KEY)
    data.players = type(data.players) == "table" and data.players or {}
    data.pools = type(data.pools) == "table" and data.pools or {}   -- vanilla player faction name -> pool
    return data
end

-- ---------------------------------------------------------------- player-faction pools
-- A vanilla faction shares standing: every member's deeds go into its pool, and each
-- member's label counts poolShare of what the *others* put in.
local function pool(name)
    local pools = S.data().pools
    local p = type(pools[name]) == "table" and pools[name] or { factions = {}, contrib = {} }
    p.factions = type(p.factions) == "table" and p.factions or {}
    p.contrib = type(p.contrib) == "table" and p.contrib or {}
    pools[name] = p
    return p
end

-- Memo for a batch of label reads (the standing refresh): a player's vanilla faction and a faction's default stance
-- toward them can't change within one batch, and each costs a call into the game or A-Life. Nested begin/end pairs
-- share one memo; outside a batch nothing is cached.
S.memoDepth = 0
function S.beginMemo()
    if S.memoDepth == 0 then S.memo = { pool = {}, default = {} } end
    S.memoDepth = S.memoDepth + 1
end

function S.endMemo()
    S.memoDepth = math.max(0, S.memoDepth - 1)
    if S.memoDepth == 0 then S.memo = nil end
end

local function vanillaOf(key)
    local factions = J.PlayerFactions
    if factions == nil or type(factions.of) ~= "function" then return nil end
    local memo = S.memo
    if memo and key ~= nil and memo.pool[key] ~= nil then return memo.pool[key] or nil end
    local ok, name = pcall(factions.of, key)
    name = ok and name or nil
    if memo and key ~= nil then memo.pool[key] = name or false end
    return name
end

function S.poolOf(key)
    return vanillaOf(key)
end

-- Points this player gets from their faction-mates with factionId.
function S.poolBonus(key, factionId)
    local name = S.poolOf(key)
    if name == nil then return 0, nil end
    local p = pool(name)
    local mine = type(p.contrib[key]) == "table" and tonumber(p.contrib[key][factionId]) or 0
    return S.poolShare * ((tonumber(p.factions[factionId]) or 0) - mine), name
end

local function addToPool(key, factionId, delta)
    local name = S.poolOf(key)
    if name == nil then return nil end
    local p = pool(name)
    p.factions[factionId] = math.max(-S.clamp, math.min(S.clamp, (tonumber(p.factions[factionId]) or 0) + delta))
    p.contrib[key] = type(p.contrib[key]) == "table" and p.contrib[key] or {}
    p.contrib[key][factionId] = (tonumber(p.contrib[key][factionId]) or 0) + delta
    return name
end

local function playerState(key)
    local players = S.data().players
    local state = players[key]
    if type(state) ~= "table" then
        state = { factions = {}, groups = {}, events = {} }
        players[key] = state
    end
    state.factions = type(state.factions) == "table" and state.factions or {}
    state.groups = type(state.groups) == "table" and state.groups or {}
    state.events = type(state.events) == "table" and state.events or {}
    state.rumors = type(state.rumors) == "table" and state.rumors or {}
    return state
end
S.playerState = playerState

-- A-Life's default stance of a faction toward this player (allied .. hostile). A-Life layers the player's
-- profession over the faction's stance to strangers (Layers.towardPlayer), and finds an online player from the key;
-- without a key (or offline) it's the stance to strangers.
function S.defaultLabel(factionId, key)
    local memo, slot = S.memo, nil
    if memo then
        slot = tostring(factionId) .. "|" .. tostring(key)
        if memo.default[slot] then return memo.default[slot] end
    end
    local label = "hostile"
    local reputation = ProjectALife and ProjectALife.Reputation
    if reputation and type(reputation.escalationBaseline) == "function" then
        local ok, found = pcall(reputation.escalationBaseline, factionId, key)
        if ok and index[found] then label = found end
    end
    label = S.personalLabel14(factionId, key, label)
    if slot then memo.default[slot] = label end
    return label
end

-- A-Life 1.4's personal reputation (PersonalRep: one score per player, 11 levels from The Villain to The Legend) sets how a
-- faction's bloc meets that player when no reputation row says otherwise (Relations.baselineStance: its RepLevels cell for
-- the player's level and the faction's bloc). Rows we write would hide it, so the default our points move from is that
-- first-contact stance: at our default no row is written and 1.4 decides live; off it, the row we write carries the
-- personal level too. Read only: its score is never written. A faction hostile by default stays hostile (1.4 doesn't ask
-- its cell there); one allied by default stays allied where its cell says friendly (1.4 has no allied for players).
-- The bloc is found as 1.4 finds it for a faction (FactionSpawnRules.blocOf, then RepLevels.repBlocOf).
function S.personalLabel14(factionId, key, base)
    local personal, levels = ProjectALife.PersonalRep, ProjectALife.RepLevels
    if key == nil or base == "hostile" or type(personal) ~= "table" or personal.enabled == false or type(levels) ~= "table"
            or type(personal.levelId) ~= "function" or type(levels.cell) ~= "function" or type(levels.repBlocOf) ~= "function" then
        return base
    end
    local okL, level = pcall(personal.levelId, key)
    if not okL or level == nil then return base end
    local bloc
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    if catalog and rules and type(catalog.faction) == "function" and type(rules.blocOf) == "function" then
        local okF, faction = pcall(catalog.faction, factionId)
        if okF and faction ~= nil then
            local okB, found = pcall(rules.blocOf, faction)
            if okB then bloc = found end
        end
    end
    local okR, repBloc = pcall(levels.repBlocOf, bloc, factionId)
    if not okR or repBloc == nil then return base end
    local okC, cell = pcall(levels.cell, level, repBloc)
    local stance = okC and type(cell) == "table" and cell.stance or nil
    if index[stance] == nil then return base end
    if base == "allied" then return stance == "friendly" and "allied" or "neutral" end   -- (1.4: an allied faction's careful cell meets as neutral)
    return stance
end

function S.steps(points)
    points = tonumber(points) or 0
    local n = 0
    for _, threshold in ipairs(S.thresholds) do if math.abs(points) >= threshold then n = n + 1 end end
    return points < 0 and -n or n
end

function S.points(key, factionId)
    local state = S.data().players[key]
    return type(state) == "table" and type(state.factions) == "table" and tonumber(state.factions[factionId]) or nil
end

-- Is this the player's own faction (the one their residents join)?
function S.isOwn(key, factionId)
    if key == nil or type(factionId) ~= "string" or string.sub(factionId, 1, 6) ~= "jimmy_" then return false end
    for _, id in ipairs(J.ownFactionIds(key, vanillaOf(key))) do
        if id == factionId then return true end
    end
    return false
end

-- A rumor entry's points faded to `hours` (halved every rumorHalfLifeDays).
local function faded(entry, hours)
    if type(entry) ~= "table" then return 0 end
    local points = tonumber(entry.points) or 0
    local age = hours - (tonumber(entry.hours) or hours)
    if age <= 0 then return points end
    return points * 0.5 ^ (age / (S.rumorHalfLifeDays * 24))
end

-- Rumored points with factionId, faded to now (0 when there are none).
function S.rumorPoints(key, factionId, hours)
    local state = S.data().players[key]
    local entry = type(state) == "table" and type(state.rumors) == "table" and state.rumors[factionId] or nil
    return faded(entry, tonumber(hours) or J.worldHours())
end

local function addRumor(state, factionId, delta)
    local now = J.worldHours()
    local points = faded(state.rumors[factionId], now) + delta
    state.rumors[factionId] = { points = math.max(-S.clamp, math.min(S.clamp, points)), hours = now }
end

-- ---------------------------------------------------------------- one reputation (A-Life 1.4)
-- On 1.4 a faction's standing is built from three parts: what its people think of you (each member's NpcOpinion beyond
-- their own baseline, an eighth of a point per opinion point), what the faction remembers (our points: everything no
-- living member holds - a save's points carried over, deeds with nobody to carry them, and what members who are gone
-- felt, folded in when A-Life drops or loses them), and rumours (as before). Off with the sandbox option
-- Standing_OneReputation off, or with A-Life's per-person opinion off: then the points alone, as in 0.7.
--   people[key] = { migrated = hours, at = hours, sum = { [factionId] = points },
--                   uids = { [uid] = { f = factionId, e = points now, o = points already counted, at = hours of o }
--                          | { f, gone = hours } } }
-- `o` is what a person already felt when we started counting them (the first look, an admin's level, a reset, a
-- return after being folded); it fades as their opinion does (A-Life's drift), so only what changes after counts.
S.peopleShare = 0.125      -- our points per opinion point beyond the person's baseline
S.peopleTiny = 0.05        -- an entry worth less than this (points) isn't kept
S.goneKeepHours = 168      -- a folded entry is kept this long, so a record that comes back isn't counted twice
S.peopleMetrics = { scans = 0, folded = 0, counted = 0, carried = 0, off = 0 }

-- A-Life 1.4's NpcOpinion with what the people part needs, switched on (its Reputation_NpcOpinion); nil otherwise.
function S.opinion14()
    local o = ProjectALife and ProjectALife.NpcOpinion
    if type(o) ~= "table" or type(o.valueOf) ~= "function" or type(o.baseline) ~= "function" then return nil end
    if type(o.enabled) == "function" then
        local ok, on = pcall(o.enabled)
        if not ok or on ~= true then return nil end
    end
    return o
end

-- Is the standing built from the three parts here?
function S.oneRep()
    if J.opt("Standing_OneReputation", true) ~= true then return false end
    return S.opinion14() ~= nil
end

function S.peopleData()
    local data = S.data()
    data.people = type(data.people) == "table" and data.people or {}
    return data.people
end

local function peopleOf(key)
    local all = S.peopleData()
    local p = type(all[key]) == "table" and all[key] or {}
    p.uids = type(p.uids) == "table" and p.uids or {}
    p.sum = type(p.sum) == "table" and p.sum or {}
    all[key] = p
    return p
end

-- How much of an opinion fades in a day, in our points (A-Life's Reputation_NpcOpinionDecay, 3 by default).
function S.decayPoints()
    local o = ProjectALife and ProjectALife.NpcOpinion
    local decay = 3
    if type(o) == "table" and type(o.decay) == "function" then
        local ok, d = pcall(o.decay)
        if ok and tonumber(d) then decay = tonumber(d) end
    end
    return decay * S.peopleShare
end

-- The part of an entry counted before (o), faded to `hours`.
function S.oldPart(entry, hours)
    local o = type(entry) == "table" and tonumber(entry.o) or nil
    if o == nil or o == 0 then return 0 end
    local days = math.max(0, (tonumber(hours) or 0) - (tonumber(entry.at) or hours)) / 24
    local left = math.max(0, math.abs(o) - S.decayPoints() * days)
    return o < 0 and -left or left
end

-- What one person adds now.
function S.entryPoints(entry, hours)
    if type(entry) ~= "table" or entry.gone ~= nil then return 0 end
    return (tonumber(entry.e) or 0) - S.oldPart(entry, hours)
end

-- What factionId's people think of key, in points (0 when the standing isn't built from parts).
function S.peoplePoints(key, factionId)
    if key == nil or factionId == nil or not S.oneRep() then return 0 end
    local p = S.peopleData()[key]
    return type(p) == "table" and type(p.sum) == "table" and tonumber(p.sum[factionId]) or 0
end

local function clampPoints(v) return math.max(-S.clamp, math.min(S.clamp, v)) end

-- Someone who felt something is gone (dropped, dead, or now of another faction): the faction remembers it.
local function fold(key, factionId, points)
    local state = playerState(key)
    state.factions[factionId] = clampPoints((tonumber(state.factions[factionId]) or 0) + points)
    S.peopleMetrics.folded = S.peopleMetrics.folded + 1
end

local function sums(p, hours)
    local out, drop = {}, {}
    for uid, entry in pairs(p.uids) do
        if entry.gone == nil then
            if math.abs(tonumber(entry.e) or 0) < S.peopleTiny and math.abs(S.oldPart(entry, hours)) < S.peopleTiny then
                drop[#drop + 1] = uid
            else
                out[entry.f] = (out[entry.f] or 0) + S.entryPoints(entry, hours)
            end
        end
    end
    for _, uid in ipairs(drop) do p.uids[uid] = nil end
    local clamped = {}
    for f, v in pairs(out) do clamped[f] = clampPoints(v) end
    return clamped
end

-- One player's look merged in: found = { [uid] = { f, e } } (everyone of theirs with an opinion row), rebase = true (all
-- counted from now) or a faction id (that faction's). Returns the factions whose part changed.
local function merge(key, found, rebase, hours, actors)
    local p = peopleOf(key)
    local first = p.migrated == nil
    local before = p.sum
    for uid, got in pairs(found) do
        local entry = p.uids[uid]
        local fresh = first or rebase == true or (rebase ~= nil and rebase == got.f)
        if entry ~= nil and entry.gone == nil and entry.f ~= got.f then
            -- now of another faction: the old one remembers what they felt, the new one counts from here
            local c = S.entryPoints(entry, hours)
            if math.abs(c) >= S.peopleTiny then fold(key, entry.f, c) end
            entry = nil
            fresh = true
        end
        if entry == nil or entry.gone ~= nil then
            fresh = fresh or entry ~= nil   -- (back after being folded: already remembered)
            entry = { f = got.f, e = got.e }
            p.uids[uid] = entry
        end
        entry.e = got.e
        if fresh then entry.o, entry.at = got.e, hours end
    end
    local drop, gone = {}, {}
    for uid, entry in pairs(p.uids) do
        if found[uid] == nil then
            if entry.gone ~= nil then
                if hours - (tonumber(entry.gone) or hours) >= S.goneKeepHours then drop[#drop + 1] = uid end
            else
                local okR, record = pcall(actors.read, uid)
                if okR then
                    if record == nil or record.lifecycle == "dead" or record.factionId ~= entry.f then
                        gone[#gone + 1] = uid
                    else
                        drop[#drop + 1] = uid   -- still here with no row (forgotten, cleared by an admin): nothing kept
                    end
                end
            end
        end
    end
    for _, uid in ipairs(gone) do
        local entry = p.uids[uid]
        local c = S.entryPoints(entry, hours)
        if math.abs(c) >= S.peopleTiny then fold(key, entry.f, c) end
        p.uids[uid] = { f = entry.f, gone = hours }
    end
    for _, uid in ipairs(drop) do p.uids[uid] = nil end
    p.sum, p.at = sums(p, hours), hours
    if first then
        p.migrated = hours
        S.peopleMetrics.carried = S.peopleMetrics.carried + 1
        local n = 0
        for _ in pairs(found) do n = n + 1 end
        J.log(string.format("standing: one reputation for %s: points carried over as what factions remember, %d people counted from now",
            tostring(key), n))
    end
    local changed = {}
    for f, v in pairs(p.sum) do if math.abs(v - (tonumber(before[f]) or 0)) >= 0.5 then changed[f] = true end end
    for f, v in pairs(before) do if p.sum[f] == nil and math.abs(tonumber(v) or 0) >= 0.5 then changed[f] = true end end
    return changed
end

-- The record as its baseline is measured for key: without the stance A-Life gives this one person for what key did to
-- them (a grudge, hostileToPlayerKeys; wary, carefulPlayerKeys; tolerated, tolerateUntil). A grudge written after an
-- opinion note would lower the baseline by up to 40 and so raise what that person counts; the opinion itself carries the
-- deed. The record itself when it holds none of those for key.
local function without(map, key)
    if type(map) ~= "table" or map[key] == nil then return map, false end
    local out = {}
    for k, v in pairs(map) do if k ~= key then out[k] = v end end
    return out, true
end
function S.baselineRecord(record, key)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return record end
    local hostile, a = without(memory.hostileToPlayerKeys, key)
    local careful, b = without(memory.carefulPlayerKeys, key)
    local tolerated, c = without(memory.tolerateUntil, key)
    if not (a or b or c) then return record end
    local m = {}
    for k, v in pairs(memory) do m[k] = v end
    m.hostileToPlayerKeys, m.carefulPlayerKeys, m.tolerateUntil = hostile, careful, tolerated
    local r = {}
    for k, v in pairs(record) do r[k] = v end
    r.memory = m
    return r
end

-- Look at what everyone thinks of these players (players = { [key] = player object or key }) and update the people part,
-- folding in whoever is gone. opts = { rebase = { [key] = true or factionId } }. One registry pass for them all; a pass
-- that fails part way changes nothing. Returns { [key] = { [factionId] = true } } for parts that moved (also emitted as
-- standingPeopleChanged), or nil when the standing isn't built from parts here.
function S.scanPeople(players, opts)
    local o = S.opinion14()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if o == nil or not S.oneRep() or type(players) ~= "table" or type(actors) ~= "table" or type(actors.each) ~= "function"
            or type(actors.read) ~= "function" then
        return nil
    end
    local keys, found = {}, {}
    for key, player in pairs(players) do
        if type(key) == "string" and player ~= nil then keys[#keys + 1] = key found[key] = {} end
    end
    if #keys == 0 then return {} end
    S.beginMemo()
    local ok = pcall(actors.each, function(record)
        local memory = type(record) == "table" and record.memory or nil
        local map = type(memory) == "table" and memory.opinion or nil
        if type(map) ~= "table" or record.uid == nil or record.factionId == nil or record.lifecycle == "dead" then return false end
        for _, key in ipairs(keys) do
            if type(map[key]) == "table" and not S.isOwn(key, record.factionId) then
                local okV, value, _, base = pcall(o.valueOf, record, players[key])
                local clean = S.baselineRecord(record, key)
                if okV and clean ~= record then
                    local okB, b = pcall(o.baseline, clean, players[key])
                    base = okB and b or nil
                end
                if okV and tonumber(value) and tonumber(base) then
                    found[key][record.uid] = { f = record.factionId, e = (tonumber(value) - tonumber(base)) * S.peopleShare }
                end
            end
        end
        return false
    end)
    S.endMemo()
    if not ok then return nil end
    S.peopleMetrics.scans = S.peopleMetrics.scans + 1
    local hours = J.worldHours()
    local rebase = type(opts) == "table" and type(opts.rebase) == "table" and opts.rebase or {}
    local out = {}
    for _, key in ipairs(keys) do
        local changed = merge(key, found[key], rebase[key], hours, actors)
        if not J.isEmpty(changed) then
            out[key] = changed
            J.emit("standingPeopleChanged", { key = key, factions = changed })
        end
    end
    return out
end

-- Count key's people (factionId's only, or all) from now: what they feel already is part of the standing as it stands.
-- With a player object they're looked at first; without, the last look is used.
function S.rebasePeople(key, player, factionId)
    if key == nil or not S.oneRep() then return false end
    if player ~= nil and S.scanPeople({ [key] = player }, { rebase = { [key] = factionId or true } }) ~= nil then return true end
    local p, hours = peopleOf(key), J.worldHours()
    for _, entry in pairs(p.uids) do
        if entry.gone == nil and (factionId == nil or entry.f == factionId) then entry.o, entry.at = entry.e, hours end
    end
    p.sum = sums(p, hours)
    return true
end

-- key's people part dropped (their rows are gone: A-Life's reputation of them was reset). Nothing is folded.
function S.forgetPeople(key)
    if key == nil then return end
    S.peopleData()[key] = { uids = {}, sum = {}, migrated = J.worldHours() }
end

-- The standing went back to points alone (the option off, or A-Life's opinion off): what people felt is folded into what
-- each faction remembers, so nobody's standing jumps, and the next time it's on everyone is counted from then. Returns how
-- many players.
function S.peopleOff()
    local data = S.data()
    if type(data.people) ~= "table" or J.isEmpty(data.people) then return 0 end
    local hours, n = J.worldHours(), 0
    for key, p in pairs(data.people) do
        if type(p) == "table" and type(p.uids) == "table" then
            for _, entry in pairs(p.uids) do
                local c = S.entryPoints(entry, hours)
                if entry.gone == nil and math.abs(c) >= S.peopleTiny then fold(key, entry.f, c) end
            end
            n = n + 1
        end
    end
    data.people = {}
    S.peopleMetrics.off = S.peopleMetrics.off + 1
    J.log(string.format("standing: one reputation off: what people felt is now remembered by their factions (%d players)", n))
    return n
end

-- The parts of key's standing with factionId: { total, people, kept (points and the faction-mates' share), rumor }. people
-- is nil when the standing isn't built from parts.
function S.breakdown(key, factionId)
    local kept = (S.points(key, factionId) or 0) + S.poolBonus(key, factionId)
    local rumor = S.rumorPoints(key, factionId)
    local people = S.oneRep() and S.peoplePoints(key, factionId) or nil
    return { total = kept + rumor + (people or 0), people = people, kept = kept, rumor = rumor }
end

-- Every faction key has a standing with: points, the faction-mates' pool, rumours, or (one reputation) people.
function S.knownFactions(key)
    local seen, out = {}, {}
    local state = S.data().players[key]
    local function add(t) for f in pairs(type(t) == "table" and t or {}) do if not seen[f] then seen[f] = true out[#out + 1] = f end end end
    if type(state) == "table" then add(state.factions) add(state.rumors) end
    local name = key and S.poolOf(key)
    local p = name and S.data().pools[name]
    if type(p) == "table" then add(p.factions) end
    if S.oneRep() then
        local mine = S.peopleData()[key]
        if type(mine) == "table" and type(mine.sum) == "table" then
            for f, v in pairs(mine.sum) do if math.abs(tonumber(v) or 0) >= 0.5 and not seen[f] then seen[f] = true out[#out + 1] = f end end
        end
    end
    table.sort(out)
    return out
end

-- Your own people are always allied with you: hurting them is between you and them
-- (residents leave after three strikes), not a standing matter.
function S.labelFor(key, factionId, extraPoints)
    if S.isOwn(key, factionId) then return "allied" end
    local base = index[S.defaultLabel(factionId, key)]
    local firstHand = (S.points(key, factionId) or 0) + S.poolBonus(key, factionId) + S.peoplePoints(key, factionId)
        + (tonumber(extraPoints) or 0)
    local at = base + S.steps(firstHand + S.rumorPoints(key, factionId))
    -- Rumors alone stop at careful: below it only as far as first-hand points already go.
    at = math.max(at, math.min(index[S.rumorFloor], base + S.steps(firstHand)))
    return S.ladder[math.max(1, math.min(#S.ladder, at))]
end

-- Points needed to move one step up (nil at the top of the ladder). Measured against the label itself, so
-- the careful floor and the ends of the ladder count: the label can only change where first-hand points, or
-- first-hand plus rumored points, cross a step edge.
function S.toNext(key, factionId)
    local current = S.labelFor(key, factionId)
    if current == S.ladder[#S.ladder] then return nil end
    local firstHand = (S.points(key, factionId) or 0) + S.poolBonus(key, factionId) + S.peoplePoints(key, factionId)
    local total = firstHand + S.rumorPoints(key, factionId)
    local deltas = {}
    for _, t in ipairs(S.thresholds) do
        for _, edge in ipairs({ t, -t + 1 }) do
            for _, from in ipairs({ firstHand, total }) do
                if edge > from then deltas[#deltas + 1] = edge - from end
            end
        end
    end
    table.sort(deltas)
    for _, d in ipairs(deltas) do
        if index[S.labelFor(key, factionId, d)] > index[current] then return d end
    end
    return nil
end

local function placeName(x, y)
    local speech = ProjectALife and ProjectALife.Speech
    if x == nil or speech == nil or type(speech.nearestTown) ~= "function" then return nil end
    local ok, town = pcall(speech.nearestTown, x, y)
    return ok and town or nil
end

-- Set points outright (e.g. seeding from an old A-Life grudge).
function S.set(key, factionId, points)
    playerState(key).factions[factionId] = math.max(-S.clamp, math.min(S.clamp, tonumber(points) or 0))
end

-- Add points for a deed. info = { kind, x, y, groupId, groupPoints, rumor, people }. A rumor's points go to the
-- rumor bucket (not the faction pool); a deed A-Life's opinions carry (people) only goes on the list. Returns before,
-- after labels.
function S.add(key, factionId, delta, info)
    if key == nil or factionId == nil or tonumber(delta) == nil then return nil end
    info = type(info) == "table" and info or {}
    local state = playerState(key)
    local before = S.labelFor(key, factionId)
    local poolName
    if info.rumor then
        addRumor(state, factionId, delta)
    elseif info.people then
        -- (one reputation: A-Life's own opinions carry this deed - its hit, killed_mate and help_fight notes - so the
        -- faction's people part moves, not its remembered points; the deed is still listed)
    else
        local points = (tonumber(state.factions[factionId]) or 0) + delta
        state.factions[factionId] = math.max(-S.clamp, math.min(S.clamp, points))
        poolName = addToPool(key, factionId, delta)
    end
    if info.groupId ~= nil then
        local group = type(state.groups[info.groupId]) == "table" and state.groups[info.groupId] or { factionId = factionId, points = 0 }
        group.points = math.max(-S.clamp, math.min(S.clamp, (tonumber(group.points) or 0) + (tonumber(info.groupPoints) or delta)))
        group.factionId = factionId
        state.groups[info.groupId] = group
    end
    local list = type(state.events[factionId]) == "table" and state.events[factionId] or {}
    list[#list + 1] = { kind = info.kind or "deed", points = delta, x = info.x and math.floor(info.x) or nil,
        y = info.y and math.floor(info.y) or nil, place = info.place or placeName(info.x, info.y),
        hours = J.worldHours(), groupId = info.groupId, people = info.people and true or nil }
    while #list > S.eventsKept do table.remove(list, 1) end
    state.events[factionId] = list
    local after = S.labelFor(key, factionId)
    J.emit("standingChanged", { key = key, factionId = factionId, delta = delta, before = before, after = after,
        kind = info.kind, pool = poolName })
    return before, after
end

-- Only a group's own points (what that crew saw first-hand).
function S.addGroup(key, groupId, factionId, delta)
    if key == nil or groupId == nil or tonumber(delta) == nil then return end
    local state = playerState(key)
    local group = type(state.groups[groupId]) == "table" and state.groups[groupId] or { factionId = factionId, points = 0 }
    group.points = math.max(-S.clamp, math.min(S.clamp, (tonumber(group.points) or 0) + delta))
    group.factionId = factionId
    state.groups[groupId] = group
end

-- A group's opinion: its faction's points plus its own.
function S.groupPoints(key, groupId)
    local state = S.data().players[key]
    local group = type(state) == "table" and type(state.groups) == "table" and state.groups[groupId] or nil
    return type(group) == "table" and tonumber(group.points) or 0
end

-- May this player reset key's standing? Admins anyone's; a player only their own, and only
-- when the server allows it (Standing_PlayersMayReset).
function S.mayReset(player, key)
    if player == nil or type(key) ~= "string" then return false end
    if J.isAdminPlayer(player) then return true end
    return key == J.playerKey(player) and J.opt("Standing_PlayersMayReset", false) == true
end

function S.events(key, factionId)
    local state = S.data().players[key]
    local list = type(state) == "table" and type(state.events) == "table" and state.events[factionId] or nil
    return type(list) == "table" and list or {}
end

return S
