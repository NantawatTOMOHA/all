-- Opinions: your own people, and the admin's say over how a faction's people feel about you.
--
--   Own faction   The A-Life faction our residents join for a player (jimmy_pp_<key>) or their vanilla faction (jimmy_pf_<name>)
--                 is that player's own side. A-Life's escalate turns an attack, a kill or a provoked mark into a "hostile"
--                 reputation row for the victim's faction (Reputation.escalate -> setHostile). Our factions meet players as
--                 neutral, so a hit or a kill on one of your own people wrote { hostile, cause "attack" }, a row that never
--                 lapses: Relations.hostileToPlayer / playerStance then answered hostile for every one of them (only
--                 residents of a base you belong to are spared by the Residents wraps), and on 1.4 each one's opinion of you
--                 started from -40. That row is never kept for your own people (escalate answers false, "own_people", on
--                 1.3 and 1.4 alike, Standing on or off, once the wraps inside it have seen the deed), and one left from before is cleared (O.sweep, every ten minutes).
--   Spread (1.4)  A-Life's NpcOpinion.noteKill gives every member of the victim's group "killed one of their own" (-45), then
--                 spreads the same deed to that group again (half) and to up to 16 more of the faction (a fifth). A base's
--                 residents are one group (jimmybase:<id>), so one kill left the whole base near -68 ("Resents you"). When
--                 the dead are your own people and you killed them, only crewmates who saw it (within witnessRadius tiles of
--                 the body, same floor) take the full blow; the rest of the crew hear of it at wordShare percent; nobody else.
--                 Any other bad deed against your own people (a hit) spreads only to crewmates who saw it, at A-Life's group
--                 share. Good deeds spread as A-Life spreads them. Killing someone who was against you (O.wasAgainst)
--                 costs each of their crew A-Life's killed_mate once, and nothing spreads (O.enemyKill).
--   Kills (1.4)   A-Life's PersonalRep judged a kill by the victim's faction default and whether they were fighting at that
--                 moment, so killing a crew that was shooting at your residents read as killing someone who meant no harm.
--                 Personal.classify's neutral / careful / friendly / unknown become hostile (crime for its crime and raider
--                 blocs, as A-Life has it) when they were against you; surrendered stays.
--   Rescues (1.4) A kill Standing judged a rescue (you were fighting the zombies on them: Standing F.rescueAt) costs no
--                 personal reputation (classify answers "unknown", 0 points, no deed; a hands-up surrender stays one), and each crewmate takes rescueShare
--                 percent of A-Life's killed_mate, with no spread (O.rescueKill). Its opinion hit for a rescue hit is skipped
--                 (Standing F.noteWrap).
--   Admin (1.4)   The Reputation admin bar's Set my standing also sets how each living member of that faction feels about the
--                 admin: the middle of the A-Life label band that matches the level (O.levelValue, from NpcOpinion.labels),
--                 with no remembered reason. Clear opinions removes the admin's opinion rows from that faction's people (A-Life
--                 then falls back to its baseline), and an admin's Reset standing removes that player's rows everywhere. The
--                 admin's own faction ("Your people") is in the bar's list, so a save's residents can be put right. In the
--                 list of a faction's people, an admin's right-click sets how one person sees the player (one of A-Life's
--                 seven labels, the band's middle: O.setPerson) or forgets it; Reset A-Life reputation (Standing.lua)
--                 removes that player's rows everywhere.
-- Server and single player only (NpcOpinion and the reputation store are written there). Numbers: docs/tuning.md.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Standing"
local J = ProjectALifeJimmy
local S = J.StandingService

local O = { witnessRadius = 15, wordShare = 20, rescueShare = 25,
    -- NpcOpinion.labels index for each standing level (1 "Hates you" .. 7 "Would stand by you")
    bands = { hostile = 2, careful = 3, neutral = 4, friendly = 5, allied = 6 },
    metrics = { blocked = 0, swept = 0, damped = 0, unspread = 0, rejudged = 0, aligned = 0, cleared = 0, rescued = 0 } }
J.StandingOpinions = O

local function opinion()
    local o = ProjectALife and ProjectALife.NpcOpinion
    return type(o) == "table" and o or nil
end

local function livePlayer(key)
    if type(getPlayerFromUsername) == "function" and J.isMultiplayer() then
        local ok, p = pcall(getPlayerFromUsername, key)
        if ok and p ~= nil then return p end
    end
    if type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local ok, p = pcall(getSpecificPlayer, i)
            if ok and p ~= nil and J.playerKey(p) == key then return p end
        end
    end
    return nil
end

-- ---------------------------------------------------------------- the own faction's reputation row
-- The faction of what escalate was handed: a faction id, an actor record, or a body (its mod data, as A-Life finds it).
function O.factionOf(ref)
    if type(ref) == "string" then return ref end
    if type(ref) == "table" and type(ref.factionId) == "string" then return ref.factionId end
    local ok, data = J.call(ref, "getModData")
    if not ok or type(data) ~= "table" then return nil end
    if type(data.ProjectALifeFactionId) == "string" then return data.ProjectALifeFactionId end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if type(data.ProjectALifeUID) == "string" and actors and type(actors.read) == "function" then
        local okR, record = pcall(actors.read, data.ProjectALifeUID)
        if okR and type(record) == "table" then return record.factionId end
    end
    return nil
end

local function reputationStore()
    local reputation = ProjectALife and ProjectALife.Reputation
    if type(reputation) ~= "table" or reputation.TAG == nil or ModData == nil then return nil end
    local store = ModData.getOrCreate(reputation.TAG)
    if type(store) ~= "table" or type(store.players) ~= "table" then return nil end
    return store, reputation
end

local function synced(keys, reputation)
    for key in pairs(keys) do
        local player = livePlayer(key)
        if player ~= nil and type(reputation.sync) == "function" then pcall(reputation.sync, player) end
    end
end

-- Remove hostile rows of players against their own factions: just key's with factionId, or (both nil) everyone's.
-- Returns how many went.
function O.clearRows(key, factionId)
    local store, reputation = reputationStore()
    if store == nil or not J.isAuthority() then return 0 end
    local gone, keys = {}, {}
    for k, rows in pairs(store.players) do
        if (key == nil or k == key) and type(rows) == "table" then
            for id, entry in pairs(rows) do
                if (factionId == nil or id == factionId) and type(id) == "string" and string.sub(id, 1, 7) == "jimmy_p"
                        and type(entry) == "table" and entry.status == "hostile" and S.isOwn(k, id) then
                    gone[#gone + 1] = { k, id }
                end
            end
        end
    end
    for _, pair in ipairs(gone) do
        store.players[pair[1]][pair[2]] = nil
        keys[pair[1]] = true
    end
    if #gone > 0 then
        reputation.dirty = true
        synced(keys, reputation)
    end
    return #gone
end

function O.sweep()
    local n = O.clearRows(nil, nil)
    if n > 0 then
        O.metrics.swept = O.metrics.swept + n
        J.log(string.format("own people: cleared %d hostile reputation rows players had against their own people", n))
    end
    return n
end

-- Reputation.escalate: never a row against a player's own people. The call still goes through (the wraps inside it see
-- the deed: Residents counts a hit on a resident against the crew's patience there), and the row it wrote is taken out.
function O.escalateWrap(original)
    return function(player, actorOrFaction, deed, ...)
        if J.isAuthority() and player ~= nil then
            local key = J.playerKey(player)
            local factionId = key ~= nil and O.factionOf(actorOrFaction) or nil
            if factionId ~= nil and S.isOwn(key, factionId) then
                O.metrics.blocked = O.metrics.blocked + 1
                pcall(original, player, actorOrFaction, deed, ...)
                O.clearRows(key, factionId)
                return false, "own_people"
            end
        end
        return original(player, actorOrFaction, deed, ...)
    end
end

-- ---------------------------------------------------------------- opinion spread among your own people (A-Life 1.4)
-- One of this player's own people? (player: what A-Life hands its opinion code, a player or a key)
function O.ownOf(record, player)
    if type(record) ~= "table" or type(record.factionId) ~= "string" or player == nil then return false end
    local key = J.playerKey(player)
    return key ~= nil and S.isOwn(key, record.factionId)
end

local function position(record)
    local x, y = J.xy(type(record) == "table" and record.worldPosition or nil)
    local z = x ~= nil and tonumber(record.worldPosition.z) or nil
    return x, y, z
end

-- The victim's living crewmates (same A-Life group), each { record, saw }: saw = within witnessRadius tiles of the victim,
-- on the same floor.
function O.crew(record)
    local out = {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    if memory.groupId == nil or actors == nil or type(actors.each) ~= "function" then return out end
    local x, y, z = position(record)
    local r2 = O.witnessRadius * O.witnessRadius
    pcall(actors.each, function(other)
        if type(other) == "table" and other.uid ~= record.uid and other.lifecycle ~= "dead" and type(other.memory) == "table"
                and other.memory.groupId == memory.groupId then
            local ox, oy, oz = position(other)
            local saw = x ~= nil and ox ~= nil and (ox - x) ^ 2 + (oy - y) ^ 2 <= r2
                and (z == nil or oz == nil or math.floor(z) == math.floor(oz))
            out[#out + 1] = { other, saw == true }
        end
        return false
    end)
    return out
end

local function rounded(o, value)
    if type(o.rounded) == "function" then
        local ok, n = pcall(o.rounded, value)
        if ok and tonumber(n) then return tonumber(n) end
    end
    return value >= 0 and math.max(1, math.floor(value + 0.5)) or math.min(-1, -math.floor(-value + 0.5))
end

-- A deed as word of it reaches someone who wasn't there, in A-Life's own words (its spread's reason).
function O.heard(why)
    why = tostring(why or "")
    return "Word reached them: " .. string.lower(string.sub(why, 1, 1)) .. string.sub(why, 2)
end

-- Your own person killed by you: the full "killed one of their own" for crewmates who saw it, wordShare of it for the rest
-- of the crew. Returns whether anyone heard.
function O.ownKill(o, victim, player)
    local event = type(o.events) == "table" and o.events.killed_mate or nil
    if type(event) ~= "table" or tonumber(event[1]) == nil then return false end
    local scale = 1
    if type(o.scale) == "function" then
        local ok, s = pcall(o.scale)
        if ok and tonumber(s) then scale = tonumber(s) end
    end
    local delta = rounded(o, tonumber(event[1]) * scale)
    local share = rounded(o, delta * O.wordShare / 100)
    local n = 0
    for _, entry in ipairs(O.crew(victim)) do
        local ok, done
        if entry[2] then ok, done = pcall(o.adjust, entry[1], player, delta, event[2]) else ok, done = pcall(o.adjust, entry[1], player, share, O.heard(event[2])) end
        if ok and done then n = n + 1 end
    end
    O.metrics.damped = O.metrics.damped + 1
    return n > 0
end

-- Someone who was against you when you killed them: each of their own crew takes A-Life's killed_mate once (-45), and
-- that's all. A-Life's noteKill gives the crew that and then its spread on top (the group again at half, up to 16 of the
-- faction at a fifth); the spread is word of a wrong, and this wasn't one, so none of it runs: not the crew's second
-- share, not the faction's. Returns whether anyone's opinion changed.
function O.enemyKill(o, victim, player)
    local event = type(o.events) == "table" and o.events.killed_mate or nil
    if type(event) ~= "table" or tonumber(event[1]) == nil then return false end
    local scale = 1
    if type(o.scale) == "function" then
        local ok, s = pcall(o.scale)
        if ok and tonumber(s) then scale = tonumber(s) end
    end
    local delta = rounded(o, tonumber(event[1]) * scale)
    local n = 0
    for _, entry in ipairs(O.crew(victim)) do
        local ok, done = pcall(o.adjust, entry[1], player, delta, event[2])
        if ok and done then n = n + 1 end
    end
    O.metrics.unspread = O.metrics.unspread + 1
    return n > 0
end

-- Was this kill judged a rescue (Standing F.rescueOf, asked within a second of its reputation hook)?
function O.rescue(victim, key)
    local F = J.Standing
    return type(F) == "table" and type(F.rescueOf) == "function" and type(victim) == "table" and key ~= nil
        and F.rescueOf(victim.uid, key, "kill") == true
end

-- Killed while you fought the zombies on them: each of their crew takes rescueShare percent of A-Life's killed_mate, and
-- nothing spreads. Returns whether anyone's opinion changed.
function O.rescueKill(o, victim, player)
    local event = type(o.events) == "table" and o.events.killed_mate or nil
    if type(event) ~= "table" or tonumber(event[1]) == nil then return false end
    local scale = 1
    if type(o.scale) == "function" then
        local ok, s = pcall(o.scale)
        if ok and tonumber(s) then scale = tonumber(s) end
    end
    local delta = rounded(o, tonumber(event[1]) * scale * O.rescueShare / 100)
    local n = 0
    for _, entry in ipairs(O.crew(victim)) do
        local ok, done = pcall(o.adjust, entry[1], player, delta, event[2])
        if ok and done then n = n + 1 end
    end
    return n > 0
end

function O.noteKillWrap(original)
    return function(victim, killerKey, killer, ...)
        local o, player = opinion(), killer or killerKey
        if not J.isAuthority() or o == nil or type(o.adjust) ~= "function" or type(victim) ~= "table" then
            return original(victim, killerKey, killer, ...)
        end
        local key = type(killerKey) == "string" and killerKey or (killer ~= nil and J.playerKey(killer) or nil)
        local own = O.ownOf(victim, player)
        local rescue = not own and O.rescue(victim, key)
        local against = not own and not rescue and O.againstAtKill(victim, type(killerKey) == "string" and killerKey or nil, killer)
        if not own and not against and not rescue then return original(victim, killerKey, killer, ...) end
        if type(o.enabled) == "function" then
            local okOn, on = pcall(o.enabled)
            if not okOn or on ~= true then return false end
        end
        local ok, heard = pcall((own and O.ownKill) or (rescue and O.rescueKill) or O.enemyKill, o, victim, player)
        return ok and heard == true
    end
end

-- ---------------------------------------------------------------- killing someone who was against you (A-Life 1.4)
-- A-Life's PersonalRep judges a kill by the victim's faction default toward the killer (Personal.preStance reads
-- Relations.baselineStance) and by whether they were fighting at that moment, so the crew you spawned or met that was
-- shooting at your residents, a grudge holder or a raider counted as "someone who meant no harm".
-- Was this NPC against the killer before the killer's own attack? Only what that attack didn't cause counts. A-Life
-- escalates every hit (Health.afterWound -> onPlayerDamagedActor) and the kill itself (fanOutAttributedDeath calls
-- onPlayerKilledActor before PersonalRep and NpcOpinion) into a hostile reputation row, so Relations.hostileToPlayer is
-- true for every unprovoked murder by then, and a victim who fights back is "fighting you" for NpcSafety. Neither is
-- asked. What is:
--   they started it      A-Life's aggression window (Relations.isSelfDefence: the player is the defender), or
--                        FirstStrike's "their side started it" (their group hit you, your residents or allies first)
--   marked hostile       our standing label hostile (Standing books a deed only once its witnesses get word out, so
--                        the kill hasn't moved it), A-Life's hostile override (raiders, a holdout that turned), an ordered
--                        hunt (Relations.orderedHostile), a revenge squad after this player, a hostile baseline
--   a grudge             memory.hostileToPlayerKeys: A-Life writes it only for what their side holds against you (a
--                        careful warning ignored, theft, a safehouse visit), never for a hit, so it predates the fight
--   your people          attacking one of your residents (NpcSafety.attackingYours: not "fighting you"), unless your
--                        side started it with their group (FirstStrike), when that was them fighting back
-- Stateless, rather than a snapshot taken at the player's first hit on them: a kill in one blow, a hit relayed late in
-- MP, a restart mid-fight or a hit A-Life forgave (no escalate) all leave nothing to read, and these facts are there at
-- the kill whatever happened before it.
function O.wasAgainst(record, key, player)
    if type(record) ~= "table" then return false end
    if player == nil or type(player) == "string" then player = key ~= nil and livePlayer(key) or nil end
    if key == nil and player ~= nil then key = J.playerKey(player) end
    if key == nil then return false end
    local memory = type(record.memory) == "table" and record.memory or {}
    local relations = ProjectALife and ProjectALife.Relations
    local who = player or key
    if type(relations) == "table" and type(relations.isSelfDefence) == "function" then
        local ok, yes = pcall(relations.isSelfDefence, who, record)
        if ok and yes == true then return true end
    end
    local first = J.FirstStrike
    local firstOn = type(first) == "table" and J.enabled("first_strike")
    if firstOn and first.defending(key, record) then return true end
    if type(record.factionId) == "string" then
        local ok, label = pcall(S.labelFor, key, record.factionId)
        if ok and label == "hostile" then return true end
    end
    if memory.hostileOverride == true or memory.revengeKey == key then return true end
    if type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true then return true end
    if type(relations) == "table" and type(relations.orderedHostile) == "function" and player ~= nil then
        local ok, yes = pcall(relations.orderedHostile, record, player)
        if ok and yes == true then return true end
    end
    if type(relations) == "table" and type(relations.baselineStance) == "function" and type(record.factionId) == "string" then
        local ok, stance = pcall(relations.baselineStance, record, player)
        if ok and stance == "hostile" then return true end
    end
    local safety = J.NpcSafety
    if player ~= nil and type(safety) == "table" and type(safety.attackingYours) == "function"
            and not (firstOn and type(first.starter) == "function" and first.starter(key, record) == "player") then
        local ok, yes = pcall(safety.attackingYours, record, player)
        if ok and yes == true then return true end
    end
    return false
end

-- The same kill's answer for NpcOpinion.noteKill as PersonalRep.classify got: A-Life asks classify first and noteKill just
-- after (fanOutAttributedDeath), and the kill can move the killer's personal reputation level in between, which moves
-- our standing's default label. Kept judgedMs; asked afresh when classify wasn't (a surrendered victim, PersonalRep off).
O.judged, O.judgedMs = {}, 5000

local function remember(record, key, against)
    if type(record) ~= "table" or record.uid == nil or key == nil then return end
    local now = J.nowMs()
    for uid, entry in pairs(O.judged) do
        if now - entry.atMs > O.judgedMs then O.judged[uid] = nil end
    end
    O.judged[tostring(record.uid)] = { key = key, against = against == true, atMs = now }
end

function O.againstAtKill(record, key, player)
    if key == nil and player ~= nil and type(player) ~= "string" then key = J.playerKey(player) end
    local uid = type(record) == "table" and record.uid ~= nil and tostring(record.uid) or nil
    local entry = uid and O.judged[uid] or nil
    if entry ~= nil then
        O.judged[uid] = nil
        if entry.key == key and J.nowMs() - entry.atMs <= O.judgedMs then return entry.against end
    end
    return O.wasAgainst(record, key, player)
end

-- The kinds of kill A-Life counts against you that are re-judged (not "surrendered", which stays whatever they were).
O.rejudged = { neutral = true, careful = true, friendly = true, unknown = true }
-- ... and those a rescue takes back to "unknown" (0 points, no deed): surrendered too, which an unarmed victim not in a
-- fight of their own counts as (Personal.classify's idleUnarmed), unless their hands were up (O.handsUp).
O.rescued = { neutral = true, careful = true, friendly = true, surrendered = true }

-- Were their hands up: a real surrender (A-Life 1.5's PersonalRep.handsUp(shell))? Without the function, or on an error,
-- yes: a surrender stays one.
function O.handsUp(shell)
    local personal = ProjectALife and ProjectALife.PersonalRep
    if type(personal) ~= "table" or type(personal.handsUp) ~= "function" then return true end
    local ok, up = pcall(personal.handsUp, shell)
    return not ok or up == true
end

-- A-Life 1.5 returns a second value, why ("robber", "opened", "aggressor_<basis>"), which its onActorKilled books the kill
-- by (a robber's kill is noteKill "robber", not a hostile one): it goes back as it came unless the class is ours.
function O.classifyWrap(original)
    return function(actor, shell, killerKey, killer, row, nowMs, ...)
        local class, why = original(actor, shell, killerKey, killer, row, nowMs, ...)
        if not J.isAuthority() then return class, why end
        local key = type(killerKey) == "string" and killerKey or (killer ~= nil and J.playerKey(killer) or nil)
        if O.rescued[class] and O.rescue(actor, key) and not (class == "surrendered" and O.handsUp(shell)) then
            O.metrics.rescued = O.metrics.rescued + 1
            return "unknown", why
        end
        if not O.rejudged[class] then return class, why end
        local ok, against = pcall(O.wasAgainst, actor, key, killer)
        remember(actor, key, ok and against)
        if not ok or against ~= true then return class, why end
        local personal, bloc = ProjectALife and ProjectALife.PersonalRep, nil
        if type(personal) == "table" and type(personal.repBlocOf) == "function" then
            local okB, found = pcall(personal.repBlocOf, actor)
            if okB then bloc = found end
        end
        O.metrics.rejudged = O.metrics.rejudged + 1
        return (bloc == "crime" or bloc == "raider") and "crime" or "hostile"
    end
end

-- A bad deed against your own people reaches only the crewmates who saw it (A-Life's group share), nobody beyond the crew.
function O.ownSpread(o, record, player, delta, why)
    local share = rounded(o, delta * (tonumber(o.groupShare) or 50) / 100)
    local n = 0
    for _, entry in ipairs(O.crew(record)) do
        if entry[2] then
            local ok, done = pcall(o.adjust, entry[1], player, share, O.heard(why))
            if ok and done then n = n + 1 end
        end
    end
    return n
end

function O.spreadWrap(original)
    return function(record, player, delta, why, wide, ...)
        local o = opinion()
        if not J.isAuthority() or o == nil or type(o.adjust) ~= "function" or (tonumber(delta) or 0) >= 0
                or not O.ownOf(record, player) then
            return original(record, player, delta, why, wide, ...)
        end
        local ok, n = pcall(O.ownSpread, o, record, player, tonumber(delta), why)
        return ok and n or 0
    end
end

-- ---------------------------------------------------------------- the admin bar (A-Life 1.4)
-- Is A-Life 1.4's per-person opinion there, on, and written here?
function O.on()
    if not J.isAuthority() then return nil end
    local o = opinion()
    if o == nil or type(o.labels) ~= "table" then return nil end
    if type(o.enabled) == "function" then
        local ok, on = pcall(o.enabled)
        if not ok or on ~= true then return nil end
    end
    return o
end

-- The value in the middle of A-Life's label band i (1 "Hates you" .. 7 "Would stand by you"). Its labels are { bound, text },
-- worst first: a value below the bound and at or above the one before (its minimum for the first) gets the text.
function O.bandValue(o, i)
    local labels = type(o) == "table" and type(o.labels) == "table" and o.labels or nil
    i = tonumber(i)
    if labels == nil or i == nil or type(labels[i]) ~= "table" then return nil end
    local upper = tonumber(labels[i][1])
    local lower = i == 1 and tonumber(o.minimum) or (type(labels[i - 1]) == "table" and tonumber(labels[i - 1][1]) or nil)
    if upper == nil or lower == nil or upper <= lower then return nil end
    return math.floor((lower + upper - 1) / 2 + 0.5)
end

-- The same for a standing level (hostile .. allied: its band in O.bands).
function O.levelValue(o, label) return O.bandValue(o, O.bands[label]) end

-- Living members of factionId (every living NPC when nil) that pass keep(record).
local function members(factionId, keep)
    local out = {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" then return out end
    pcall(actors.each, function(record)
        if type(record) == "table" and record.uid ~= nil and record.lifecycle ~= "dead"
                and (factionId == nil or record.factionId == factionId) and keep(record) then
            out[#out + 1] = record.uid
        end
        return false
    end)
    return out
end

-- Apply mutate(memory) to each uid's record: one save through Registry.updateMany where A-Life has it, else NpcOpinion.write
-- one by one. Returns how many were written.
local function writeAll(o, uids, mutate)
    if #uids == 0 then return 0 end
    local actors = ProjectALife.ActorRegistry
    if type(actors.updateMany) == "function" then
        local ok, n = pcall(actors.updateMany, uids, function(record)
            record.memory = type(record.memory) == "table" and record.memory or {}
            mutate(record.memory)
        end)
        return ok and tonumber(n) or 0
    end
    local n = 0
    for _, uid in ipairs(uids) do
        local ok, done = pcall(o.write, uid, mutate)
        if ok and done then n = n + 1 end
    end
    return n
end

-- Each living member of factionId now feels about key as the level says. Returns how many, or nil when there's no opinion.
function O.alignOpinions(key, factionId, label)
    local o = O.on()
    if o == nil or type(key) ~= "string" or type(factionId) ~= "string" then return nil end
    local value = O.levelValue(o, label)
    if value == nil or type(o.store) ~= "function" then return nil end
    local now = 0
    if type(o.hours) == "function" then
        local ok, h = pcall(o.hours)
        if ok and tonumber(h) then now = tonumber(h) end
    end
    local n = writeAll(o, members(factionId, function() return true end), function(memory)
        local row = o.store(memory, key, value, now)
        row.v, row.at, row.why, row.w = value, now, nil, nil
    end)
    O.metrics.aligned = O.metrics.aligned + n
    J.log(string.format("standing debug: %d of %s now feel %s about %s (%d)", n, factionId, tostring(label), key, value))
    return n
end

-- key's opinion rows removed from factionId's living people (everyone's when nil): A-Life's baseline again. Returns how
-- many, or nil when there's no opinion.
function O.clearOpinions(key, factionId)
    local o = O.on()
    if o == nil or type(key) ~= "string" or type(o.rowOf) ~= "function" then return nil end
    local uids = members(factionId, function(record)
        local ok, row = pcall(o.rowOf, record, key)
        return ok and row ~= nil
    end)
    local n = writeAll(o, uids, function(memory)
        if type(memory.opinion) == "table" then memory.opinion[key] = nil end
    end)
    O.metrics.cleared = O.metrics.cleared + n
    J.log(string.format("standing debug: %s's opinion cleared for %d people of %s", key, n, tostring(factionId or "every faction")))
    return n
end

-- One person (uid, alive) and how they see key: set to the middle of label band `rank` (reason cleared), or forgotten
-- (rank nil: their row removed, A-Life's baseline again). Returns true, or nil and why ("off", "gone", "rank").
function O.setPerson(key, uid, rank)
    local o = O.on()
    if o == nil or type(o.store) ~= "function" then return nil, "off" end
    if type(key) ~= "string" or uid == nil then return nil, "gone" end
    local value
    if rank ~= nil then
        value = O.bandValue(o, rank)
        if value == nil then return nil, "rank" end
    end
    local actors = ProjectALife.ActorRegistry
    if type(actors) ~= "table" or type(actors.read) ~= "function" then return nil, "gone" end
    local okR, record = pcall(actors.read, uid)
    if not okR or type(record) ~= "table" or record.uid == nil or record.lifecycle == "dead" then return nil, "gone" end
    local now = 0
    if type(o.hours) == "function" then
        local ok, h = pcall(o.hours)
        if ok and tonumber(h) then now = tonumber(h) end
    end
    local n = writeAll(o, { record.uid }, function(memory)
        if value == nil then
            if type(memory.opinion) == "table" then memory.opinion[key] = nil end
        else
            local row = o.store(memory, key, value, now)
            row.v, row.at, row.why, row.w = value, now, nil, nil
        end
    end)
    if n < 1 then return nil, "gone" end
    O.metrics[value == nil and "cleared" or "aligned"] = O.metrics[value == nil and "cleared" or "aligned"] + 1
    J.log(string.format("standing debug: %s's opinion of %s %s", tostring(record.uid), key, value == nil and "forgotten" or ("set to " .. value)))
    return true
end

O.personWhy = { off = "IGUI_ALJ_Standing_OpinionsOff", gone = "IGUI_ALJ_Standing_PersonGone", rank = "IGUI_ALJ_Standing_PickLevel" }

J.on("standingSetByAdmin", function(event)
    if type(event) ~= "table" then return end
    local ok, err = pcall(O.alignOpinions, event.key, event.factionId, event.label)
    if not ok then J.log("standing: aligning opinions failed: " .. tostring(err)) end
end)

J.on("standingResetByAdmin", function(event)
    if type(event) ~= "table" then return end
    local ok, err = pcall(O.clearOpinions, event.key, nil)
    if not ok then J.log("standing: clearing opinions failed: " .. tostring(err)) end
end)

-- The Reset A-Life reputation button (Standing.lua): that player's opinion rows go from every living NPC as well.
J.on("alifeReputationReset", function(event)
    if type(event) ~= "table" then return end
    local ok, err = pcall(O.clearOpinions, event.key, nil)
    if not ok then J.log("standing: clearing opinions failed: " .. tostring(err)) end
end)

J.feature{
    id = "standing_opinions",
    commands = {
        -- The Reputation list's person menu: { uid, rank (1..7, A-Life's labels worst first) or forget = true, key (the page's
        -- player; the admin's own when missing) }.
        repPersonOpinion = function(player, args)
            if not J.isAdminPlayer(player) then J.notice(player, "IGUI_ALJ_Standing_AdminsOnly") return end
            if type(args) ~= "table" then return end
            local key = type(args.key) == "string" and args.key or J.playerKey(player)
            local rank = args.forget ~= true and tonumber(args.rank) or nil
            if args.forget ~= true and rank == nil then return end
            local ok, why = O.setPerson(key, args.uid, rank)
            if ok then J.notice(player, rank == nil and "IGUI_ALJ_Standing_PersonForgot" or "IGUI_ALJ_Standing_PersonSet")
            else J.notice(player, O.personWhy[why] or "IGUI_ALJ_Standing_PersonGone") end
        end,
        -- The admin bar's Clear opinions: { factionId }, for the admin's own key.
        standingClearOpinions = function(player, args)
            if not J.isAdminPlayer(player) then J.notice(player, "IGUI_ALJ_Standing_AdminsOnly") return end
            local factionId = type(args) == "table" and args.factionId or nil
            local key = J.playerKey(player)
            if type(factionId) ~= "string" or key == nil then return end
            O.clearRows(key, factionId)
            local n = O.clearOpinions(key, factionId)
            if n == nil then J.notice(player, "IGUI_ALJ_Standing_OpinionsOff") else J.notice(player, "IGUI_ALJ_Standing_OpinionsCleared", n) end
        end,
    },
    install = function()
        J.wrap("standing_opinions", "ProjectALife.Reputation", "escalate", O.escalateWrap)
        J.wrap("standing_opinions", "ProjectALife.NpcOpinion", "noteKill", O.noteKillWrap)
        J.wrap("standing_opinions", "ProjectALife.NpcOpinion", "spreadTo", O.spreadWrap)
        J.wrap("standing_opinions", "ProjectALife.PersonalRep", "classify", O.classifyWrap)
    end,
}

if Events ~= nil and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(function()
        if J.isAuthority() then pcall(O.sweep) end
    end)
end

return O
