-- Intimidation (server): a player aiming a gun shouts at an NPC (the client picks who).
-- Their chance of giving in, in percent, from 40:
--   their attitude to you  hostile -10, careful 0, neutral +5, friendly +10
--   faction                peaceable +15, otherwise -5
--   their weapon           unarmed +25, melee +10, a gun 0
--   hurt                   under half health +15, under a quarter +25
--   numbers                +10 for each more on your side (players, your residents, followers)
--                          within 15 tiles, -10 for each more on theirs (at most +-30)
--   a squad leader -15; already fighting -10
--   you killed their crew-mates in the last 3 game hours, per death (their faction decides):
--     scared (peaceable, families, civilians, workers, rescue)  +15, at most +35
--     angry  (law, military, elite)                             -12, at most -30
--     shaken (raiders, gangs and the rest)                       +8, at most +20
--                                                        kept between 5 and 90
-- Given in: everyone of their crew within 10 tiles surrenders for a game hour: hands up,
-- holds still, won't attack you (A-Life's robbery truce, 10 real minutes). Holding up
-- people who weren't hostile costs 4 standing with their faction.
-- Refused: a crew that wasn't hostile now holds a grudge against you; that NPC can't be
-- tried again for a minute.
-- A-Life 1.4 has a hold-up of its own (TalkOrders: "Drop it and get your hands up", follow, get out, in the talk
-- window, memory.orderedTo). There Q gives its orders by default (Holdups14.lua, Intimidation_Mode14); this file's
-- hold-up runs in "ours" mode. One owner per NPC: someone it holds can't be held up by our Q,
-- and someone who gave up to us refuses its orders.
-- Then (right-click, near them): drop your weapon (it lands at their feet; they stay
-- unarmed until given another), empty your pockets (what they've scavenged), let them go
-- (+3 with their crew). Ordered to drop their weapon or empty their pockets, a captive may
-- refuse (S.defiance): run for it, or - still armed - fight. Left uncovered (the player not
-- aiming at them within 20 tiles) for 15 s (Intimidation_CoverSeconds), every 3 s they may try the same; 30+ tiles away,
-- they slip off. Kill one of a surrendered crew and the rest react by who they are:
-- terrified (they beg, stay down longer and hardly dare refuse) or - the law and military -
-- they may snap and fight. Letting them go also reports how they were treated (disarmed,
-- robbed, hurt while captive) as the event "captiveReleased"; Mercy decides what comes of it.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Intimidation/Intimidation"
require "ProjectALifeJimmy/Services/Armory"
local J = ProjectALifeJimmy
local I = J.Intimidation
local Armory = J.ArmoryService

local S = { reach = 15, crewRadius = 10, oddsRadius = 15, surrenderHours = 1, truceMs = 600000, retryMs = 60000,
    playerCooldownMs = 2000, leaveTiles = 30, leaveHours = 0.3, base = 40, holdUpCost = -4, mercy = 3,
    stance = { hostile = -10, careful = 0, neutral = 5, friendly = 10, allied = 10 },
    lossHours = 3, losses = {},
    reactions = { scared = { 15, 35 }, angry = { -12, -30 }, shaken = { 8, 20 } },
    angryBlocs = { law = true, military = true, elite = true },
    scaredBlocs = { family = true, civilian = true, worker = true, rescue = true },
    defyRules = { disarm = 15, pockets = 20, escape = 20, angry = 15, hostile = 10, perHead = 8, headMin = -16, headMax = 24, hurt = -10, meek = -8,
        leader = 10, min = 3, max = 60, fightBase = 40, fleeHours = 0.2 },
    cover = { range = 20, slack = 25, graceSeconds = 15, everyMs = 3000, farTiles = 30 }, uncovered = {}, nextCoverMs = 0,
    terror = { hours = 1, defy = -25, snap = 20 },
    lastTry = {}, refusedUntil = {}, metrics = { tries = 0, surrenders = 0, refusals = 0, disarmed = 0, defied = 0, escaped = 0, terrified = 0 } }
I.server = S

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function say(player, key, ...) J.notice(player, key, ...) end

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- Have them say a line from A-Life's own barks (SURRENDER, BEG, DONT_SHOOT).
local function bark(record, player, event)
    local talk, speech = ProjectALife and ProjectALife.Talk, ProjectALife and ProjectALife.Speech
    local shell = shellOf(record.uid)
    if talk == nil or type(talk.bark) ~= "function" or shell == nil then return nil end
    local context = speech and type(speech.contextFor) == "function" and select(2, pcall(speech.contextFor, record, player)) or {}
    local ok, said = pcall(talk.bark, record, shell, player, event, type(context) == "table" and context or {})
    return ok and said or nil
end
S.bark = bark

-- Their own words for each moment of a hold-up, by mood (a few ways to say each).
-- Keys: the text lives in Translate/EN (IGUI_ALJ_Holdup_*_1..n); S.lines reads it when used.
S.lineKeys = {
    run = "IGUI_ALJ_Holdup_Run", terrified = "IGUI_ALJ_Holdup_Terrified", snap = "IGUI_ALJ_Holdup_Snap", fight = "IGUI_ALJ_Holdup_Fight",
    refuse = { angry = "IGUI_ALJ_Holdup_RefuseAngry", defiant = "IGUI_ALJ_Holdup_RefuseDefiant", nervous = "IGUI_ALJ_Holdup_RefuseNervous" },
    give = { scared = "IGUI_ALJ_Holdup_GiveScared", shaken = "IGUI_ALJ_Holdup_GiveShaken", grudging = "IGUI_ALJ_Holdup_GiveGrudging" },
    disarm = "IGUI_ALJ_Holdup_Disarm", pockets = "IGUI_ALJ_Holdup_Pockets",
    release = { kind = "IGUI_ALJ_Holdup_ReleaseKind", harsh = "IGUI_ALJ_Holdup_ReleaseHarsh" },
}
local function lazyLines(spec)
    if type(spec) == "string" then return J.lines(spec) end
    return setmetatable({}, { __index = function(_, k) local s = spec[k] if s == nil then return nil end return lazyLines(s) end })
end
S.lines = setmetatable({}, { __index = function(_, k) local s = S.lineKeys[k] if s == nil then return nil end return lazyLines(s) end })

-- A line for this moment and mood, picked by a number.
function S.lineFor(kind, mood, pick)
    local set = S.lines[kind]
    if type(set) == "table" and mood ~= nil and type(set[mood]) == "table" then set = set[mood] end
    if type(set) ~= "table" or #set == 0 or type(set[1]) ~= "string" then return nil end
    return set[((tonumber(pick) or 0) % #set) + 1]
end

local function pickNumber()
    if type(ZombRand) == "function" then
        local ok, n = pcall(ZombRand, 1000)
        if ok and tonumber(n) then return n end
    end
    return math.random(0, 999)
end

-- Say it out loud (everyone nearby sees it), facing the player. Falls back to A-Life's bark.
function S.speak(record, player, kind, mood, fallback)
    local text = S.lineFor(kind, mood, pickNumber())
    local speech, shell = ProjectALife and ProjectALife.Speech, shellOf(record.uid)
    if text and shell and speech and type(speech.say) == "function" then
        local ok, done = pcall(speech.say, shell, text, { face = player, earshot = 20 })
        if ok and done ~= false then return text end
    end
    if fallback then return bark(record, player, fallback) end
    return nil
end

-- The mood of a refusal / of giving in, from the chance's reasons.
function S.refuseMood(why)
    if why.reaction == "angry" then return "angry" end
    if why.stance == "hostile" or why.armed == "gun" then return "defiant" end
    return "nervous"
end

function S.giveMood(record, why)
    if why.reaction == "angry" then return "grudging" end
    if why.reaction == "scared" or S.reactionOf(record.factionId) == "scared" then return "scared" end
    return "shaken"
end

local function positionOf(record)
    local shell = shellOf(record.uid)
    local okX, x = J.call(shell, "getX")
    local okY, y = J.call(shell, "getY")
    if okX and okY and tonumber(x) then return x, y end
    return J.xy(record.worldPosition)
end

-- (to the player: A-Life 1.4 mystery mode hides a stranger's name, J.nameArg)
local function nameOf(record, player)
    return J.nameArg(record, player, J.t("IGUI_ALJ_Holdup_They"))
end

-- "gun" | "melee" | "none" (from their shell if it's here, else what they were saved with).
function S.armedWith(record)
    local shell = shellOf(record.uid)
    local ok, item = J.call(shell, "getPrimaryHandItem")
    if ok then
        if item == nil or select(2, J.call(item, "getFullType")) == I.bareHands then return "none" end   -- (A-Life's unarmed fallback)
        if J.isa(item, "HandWeapon") then
            local _, ranged = J.call(item, "isRanged")
            return ranged == true and "gun" or "melee"
        end
        return "none"
    end
    local m = type(record.memory) == "table" and record.memory or {}
    if m.jimmyDisarmed == true then return "none" end
    return "gun"   -- unknown: assume the worst
end

function S.healthPercent(record)
    local s = type(record.memory) == "table" and type(record.memory.shellState) == "table" and record.memory.shellState or nil
    local shell = shellOf(record.uid)
    local okH, h = J.call(shell, "getHealth")
    local max = s and tonumber(s.maximumHealth) or 100
    if okH and tonumber(h) then
        local data = select(2, J.call(shell, "getModData"))
        max = type(data) == "table" and tonumber(data.ProjectALifeMaximumHealth) or max
        return 100 * h / (max > 0 and max or 100)
    end
    if s and tonumber(s.health) then return 100 * s.health / (max > 0 and max or 100) end
    return 100
end
local healthPercent = S.healthPercent

-- Their crew: same group (or outpost), alive, on screen, within radius of them.
function S.crew(record, radius)
    local out, reg = {}, actors()
    local m = type(record.memory) == "table" and record.memory or {}
    local group = m.groupId or (m.outpostId and ("outpost:" .. tostring(m.outpostId))) or nil
    local x, y = positionOf(record)
    if group == nil or x == nil then return { record } end
    pcall(reg.each, function(r)
        local rm = type(r.memory) == "table" and r.memory or {}
        local g = rm.groupId or (rm.outpostId and ("outpost:" .. tostring(rm.outpostId))) or nil
        if g == group and r.lifecycle == "active" then
            local rx, ry = positionOf(r)
            if rx and (rx - x) ^ 2 + (ry - y) ^ 2 <= radius * radius then out[#out + 1] = r end
        end
    end)
    if #out == 0 then out[1] = record end
    return out
end

-- Who's on your side near you: players, your residents, NPCs following you.
local function yourSide(player, key, px, py)
    local n = 0
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = players:get(i)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) and (x - px) ^ 2 + (y - py) ^ 2 <= S.oddsRadius ^ 2 then n = n + 1 end
    end
    n = math.max(1, n)
    pcall(actors().each, function(r)
        local m = type(r.memory) == "table" and r.memory or {}
        local following = type(m.jimmyOrder) == "table" and m.jimmyOrder.kind == "follow" and m.jimmyOrder.player == key
        local resident = type(m.jimmyResident) == "table"
        if r.lifecycle == "active" and (following or resident) then
            local x, y = positionOf(r)
            if x and (x - px) ^ 2 + (y - py) ^ 2 <= S.oddsRadius ^ 2 then n = n + 1 end
        end
    end)
    return n
end

local function peaceable(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    return ok and type(faction) == "table" and type(faction.spawn) == "table" and faction.spawn.peaceable == true
end

local function stanceOf(record, player)
    local relations = ProjectALife and ProjectALife.Relations
    if relations and type(relations.playerStance) == "function" then
        local ok, stance = pcall(relations.playerStance, record, player)
        if ok and stance then return stance end
    end
    return "neutral"
end

local function groupOf(memory)
    memory = type(memory) == "table" and memory or {}
    return memory.groupId or (memory.outpostId and ("outpost:" .. tostring(memory.outpostId))) or nil
end

-- A death, as A-Life attributes it: remember crew losses to players.
function S.noteDeath(actor, kind, key)
    if kind ~= "player" or key == nil or type(actor) ~= "table" then return false end
    local group = groupOf(actor.memory)
    if group == nil then return false end
    local list = S.losses[group] or {}
    list[#list + 1] = { key = key, atHours = J.worldHours() }
    S.losses[group] = list
    local s = type(actor.memory) == "table" and actor.memory.jimmySurrender or nil
    if type(s) == "table" and J.sameSide(s.by, key) then pcall(S.execution, actor, key) end
    return true
end

-- Who has this captive covered: their captor, or (multiplayer) anyone in the captor's faction.
-- Returns the one to answer to (covering, else the nearest), covered, distance.
function S.coverFor(key, record)
    local candidates, seen = {}, {}
    local captor = S.playerByKey(key)
    if captor ~= nil then candidates[1] = captor seen[key] = true end
    local online = J.isMultiplayer() and type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = online:get(i)
        local name = J.playerKey(p)
        if name ~= nil and not seen[name] and J.sameSide(key, name) then candidates[#candidates + 1] = p seen[name] = true end
    end
    local best, bestD = nil, math.huge
    for _, p in ipairs(candidates) do
        local covered, d = S.covered(p, record)
        if covered then return p, true, d end
        if (tonumber(d) or math.huge) < bestD then best, bestD = p, tonumber(d) end
    end
    return best, false, bestD
end

local function playerByKey(key)
    if type(getPlayerFromUsername) == "function" and J.isMultiplayer() then
        local ok, p = pcall(getPlayerFromUsername, key)
        if ok and p ~= nil then return p end
    end
    if type(getSpecificPlayer) == "function" then
        local p = getSpecificPlayer(0)
        if p ~= nil and J.playerKey(p) == key then return p end
    end
    return nil
end
S.playerByKey = playerByKey

-- The player killed one of a crew that had surrendered to them: the rest are terrified (they
-- beg and stay down longer), or - law and military - may snap and fight.
function S.execution(actor, key, rolls)
    local reg = actors()
    local group = groupOf(actor.memory)
    local player = S.playerByKey(key)
    local hours = J.worldHours()
    local n = 0
    pcall(reg.each, function(r)
        local m = type(r.memory) == "table" and r.memory or {}
        local sr = m.jimmySurrender
        if r.uid ~= actor.uid and groupOf(m) == group and r.lifecycle ~= "dead" and type(sr) == "table" and sr.by == key then
            n = n + 1
            if S.reactionOf(r.factionId) == "angry" and player ~= nil then
                local r1 = rolls and rolls[1] or S.roll100()
                if r1 <= S.defyRules.disarm + S.defyRules.angry + S.terror.snap then
                    local armed = m.jimmyDisarmed ~= true and S.armedWith(r) ~= "none"
                    S.speak(r, player, "snap", nil)
                    S.defy(r, player, armed and "fight" or "run")
                    return
                end
            end
            reg.update(r.uid, r.revision, function(x)
                if type(x.memory.jimmySurrender) == "table" then
                    x.memory.jimmySurrender.untilHours = math.max(tonumber(x.memory.jimmySurrender.untilHours) or hours, hours + S.terror.hours)
                end
                x.memory.jimmyTerrified = hours + S.terror.hours
            end)
            S.metrics.terrified = S.metrics.terrified + 1
            if player ~= nil and n == 1 then S.speak(r, player, "terrified", nil, "PLEAD") end
        end
    end)
    return n
end

-- How many of this crew the player killed lately.
function S.lossesTo(record, key, hours)
    local list = S.losses[groupOf(record.memory)] or {}
    local n, keep = 0, {}
    for _, loss in ipairs(list) do
        if hours - loss.atHours <= S.lossHours then
            keep[#keep + 1] = loss
            if loss.key == key then n = n + 1 end
        end
    end
    if #list > 0 then S.losses[groupOf(record.memory)] = keep end
    return n
end

-- How a faction takes losing people to you: "scared", "angry" or "shaken".
function S.reactionOf(factionId)
    if peaceable(factionId) then return "scared" end
    local catalog, rules = ProjectALife and ProjectALife.Catalog, ProjectALife and ProjectALife.FactionSpawnRules
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    local bloc
    if ok and type(faction) == "table" then
        if rules and type(rules.blocOf) == "function" then
            local okBloc, b = pcall(rules.blocOf, faction)
            if okBloc then bloc = b end
        end
        bloc = bloc or (type(faction.relations) == "table" and faction.relations.bloc) or nil
    end
    if S.angryBlocs[tostring(bloc)] then return "angry" end
    if S.scaredBlocs[tostring(bloc)] then return "scared" end
    return "shaken"
end

-- The parts of the odds that only we know about (A-Life 1.4's TalkOrders weighs the rest its own way, Holdups14.lua):
-- hurt, frightened or in pain (Needs, Injuries), and crew-mates this player killed lately. Percent, and the reasons.
function S.ownOdds(record, key)
    local m = type(record.memory) == "table" and record.memory or {}
    local health = healthPercent(record)
    local shift = health < 25 and 25 or health < 50 and 15 or 0
    local needs = type(m.jimmyNeeds) == "table" and m.jimmyNeeds or {}
    local stress = tonumber(needs.stress) or 0
    shift = shift + (stress >= 75 and 15 or stress >= 40 and 8 or 0)
    local pain = 0
    for _, i in ipairs(type(m.jimmyBody) == "table" and type(m.jimmyBody.injuries) == "table" and m.jimmyBody.injuries or {}) do
        if not i.bandaged and not i.splinted then pain = pain + (tonumber(i.severity) or 0) end
    end
    shift = shift + (pain >= 100 and 10 or pain >= 50 and 5 or 0)
    local losses = S.lossesTo(record, key, J.worldHours())
    local reaction
    if losses > 0 then
        reaction = S.reactionOf(record.factionId)
        local r = S.reactions[reaction]
        local loss = losses * r[1]
        shift = shift + (r[1] > 0 and math.min(r[2], loss) or math.max(r[2], loss))
    end
    return shift, { health = health, stress = stress, pain = pain, losses = losses, reaction = reaction }
end

-- Percent chance, and the reasons (for the log and tests).
function S.chance(record, player)
    local key = J.playerKey(player)
    local stance = stanceOf(record, player)
    local chance = S.base + (S.stance[stance] or 0)
    chance = chance + (peaceable(record.factionId) and 15 or -5)
    local armed = S.armedWith(record)
    chance = chance + (armed == "none" and 25 or armed == "melee" and 10 or 0)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local theirs = #S.crew(record, S.oddsRadius)
    local ours = yourSide(player, key, tonumber(px) or 0, tonumber(py) or 0)
    chance = chance + math.max(-30, math.min(30, (ours - theirs) * 10))
    local m = type(record.memory) == "table" and record.memory or {}
    if m.conduct == "leader" then chance = chance - 15 end
    local talk = ProjectALife and ProjectALife.Talk
    if talk and type(talk.inCombat) == "function" and talk.inCombat(record) then chance = chance - 10 end
    -- Hurt, frightened or in pain: more likely to give in; crew-mates killed: by who they are.
    local own, why = S.ownOdds(record, key)
    chance = chance + own
    return math.max(5, math.min(90, chance)), { stance = stance, armed = armed, health = math.floor(why.health), ours = ours, theirs = theirs,
        losses = why.losses, reaction = why.reaction }
end

local function roll100()
    if type(ZombRand) == "function" then return ZombRand(100) + 1 end
    return math.random(1, 100)
end
S.roll100 = roll100

-- The player (aiming) shouted at NPC uid. Returns "surrendered" | "refused" | nil, why.
function S.try(player, uid, rolled)
    if not I.ours() then return nil, "off" end
    local key = J.playerKey(player)
    local now = J.nowMs()
    if key == nil then return nil, "unknown" end
    if now - (S.lastTry[key] or -1e12) < S.playerCooldownMs then return nil, "too_soon" end
    S.lastTry[key] = now
    local reg = actors()
    local record = reg and reg.read(uid)
    if record == nil or record.lifecycle ~= "active" then return nil, "gone" end
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(memory.jimmyResident) == "table" then return nil, "yours" end
    if I.surrendered(memory) then return nil, "already" end
    if J.alifeOrderOf(memory, now) ~= nil then return nil, "alife_order" end   -- (A-Life 1.4's talk orders hold them)
    if now < (S.refusedUntil[uid] or 0) then return nil, "refused_recently" end
    local x, y = positionOf(record)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    if x == nil or not tonumber(px) or (x - px) ^ 2 + (y - py) ^ 2 > S.reach * S.reach then return nil, "too_far" end
    S.metrics.tries = S.metrics.tries + 1
    local chance, why = S.chance(record, player)
    local r = rolled or roll100()
    local hostile = why.stance == "hostile"
    local crew = S.crew(record, S.crewRadius)
    J.log(string.format("intimidation: %s held up %s (%s): %d percent (stance %s, %s, health %d, %d vs %d%s), rolled %d",
        key, tostring(uid), tostring(record.factionId), chance, why.stance, why.armed, why.health, why.ours, why.theirs,
        why.losses > 0 and string.format(", %d crew killed: %s", why.losses, why.reaction) or "", r))
    if r > chance then
        S.metrics.refusals = S.metrics.refusals + 1
        S.refusedUntil[uid] = now + S.retryMs
        if not hostile then
            for _, member in ipairs(crew) do
                reg.update(member.uid, member.revision, function(m)
                    m.memory.hostileToPlayerKeys = type(m.memory.hostileToPlayerKeys) == "table" and m.memory.hostileToPlayerKeys or {}
                    m.memory.hostileToPlayerKeys[key] = true
                end)
            end
        end
        S.speak(record, player, "refuse", S.refuseMood(why))
        say(player, why.reaction == "angry" and "IGUI_ALJ_Holdup_WontBackDownAngry" or "IGUI_ALJ_Holdup_WontBackDown", nameOf(record, player))
        return "refused", chance
    end
    local hours = J.worldHours()
    for _, member in ipairs(crew) do
        local mx, my = positionOf(member)
        local health = healthPercent(member)
        reg.update(member.uid, member.revision, function(m)
            m.memory.jimmySurrender = { by = key, untilHours = hours + S.surrenderHours, health = health }
            m.memory.robberyTruce = type(m.memory.robberyTruce) == "table" and m.memory.robberyTruce or {}
            m.memory.robberyTruce[key] = now + S.truceMs
            m.memory.jimmyOrder = { kind = "hold", player = key, untilHours = hours + S.surrenderHours,
                anchor = { x = mx or 0, y = my or 0, z = 0 }, source = "surrender" }
        end)
    end
    if not hostile then
        J.emit("standingDeed", { key = key, factionId = record.factionId, points = S.holdUpCost, kind = "intimidate", x = x, y = y })
    end
    S.speak(record, player, "give", S.giveMood(record, why), "SURRENDER")
    S.metrics.surrenders = S.metrics.surrenders + 1
    if J.isMultiplayer() then   -- the client may not see their memory: tell it who gave up
        local uids = {}
        for _, member in ipairs(crew) do uids[#uids + 1] = member.uid end
        J.reply(player, "captives", { uids = uids, seconds = S.truceMs / 1000 })
    end
    if #crew > 1 then say(player, "IGUI_ALJ_Holdup_GiveUpCrew", nameOf(record, player), #crew - 1)
    else say(player, "IGUI_ALJ_Holdup_GiveUp", nameOf(record, player)) end
    return "surrendered", chance
end

-- The surrendered NPC uid, if it gave up to this player.
local function captive(player, uid)
    local reg = actors()
    local record = reg and reg.read(uid)
    local s = record and type(record.memory) == "table" and record.memory.jimmySurrender or nil
    if type(s) ~= "table" or not I.heldBy(record.memory, J.playerKey(player)) then return nil end
    return record
end

-- Percent chance a captive refuses an order ("disarm" or "pockets"), and whether they'd
-- fight or run. rolls = { refuse (1-100), fight (1-100) } for tests.
function S.defiance(record, player, step, rolls)
    if J.opt("Intimidation_Defiance", true) ~= true then return 0, nil end
    local d = S.defyRules
    local _, why = S.chance(record, player)
    local chance = d[step] or 15   -- disarm, pockets, escape
    if why.reaction == "angry" then chance = chance + d.angry end
    if why.stance == "hostile" then chance = chance + d.hostile end
    chance = chance + math.max(d.headMin, math.min(d.headMax, (why.theirs - why.ours) * d.perHead))
    if why.health < 50 then chance = chance + d.hurt end
    if why.reaction == "scared" then chance = chance + d.meek end
    local m = type(record.memory) == "table" and record.memory or {}
    if m.conduct == "leader" then chance = chance + d.leader end
    if (tonumber(m.jimmyTerrified) or 0) > J.worldHours() then chance = chance + S.terror.defy end
    chance = math.max(d.min, math.min(d.max, chance))
    local r1 = rolls and rolls[1] or roll100()
    if r1 > chance then return chance, nil end
    local armed = m.jimmyDisarmed ~= true and S.armedWith(record) ~= "none"
    local fightChance = d.fightBase + (why.reaction == "angry" and 30 or 0) + (why.stance == "hostile" and 20 or 0)
        + (why.theirs > why.ours and 20 or 0) - (why.reaction == "scared" and 30 or 0)
    local r2 = rolls and rolls[2] or roll100()
    return chance, (armed and r2 <= fightChance) and "fight" or "run"
end

-- They won't: end their surrender and run from the player, or turn on them.
function S.defy(record, player, how)
    local key = J.playerKey(player)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local hours = J.worldHours()
    actors().update(record.uid, record.revision, function(r)
        r.memory.jimmySurrender = nil
        if type(r.memory.jimmyOrder) == "table" and r.memory.jimmyOrder.source == "surrender" then r.memory.jimmyOrder = nil end
        if type(r.memory.robberyTruce) == "table" then r.memory.robberyTruce[key] = nil end
        if how == "fight" then
            r.memory.hostileToPlayerKeys = type(r.memory.hostileToPlayerKeys) == "table" and r.memory.hostileToPlayerKeys or {}
            r.memory.hostileToPlayerKeys[key] = true
        else
            r.memory.jimmyFlee = { x = tonumber(px) or 0, y = tonumber(py) or 0, untilHours = hours + S.defyRules.fleeHours }
        end
    end)
    S.metrics.defied = S.metrics.defied + 1
    if J.isMultiplayer() then J.reply(player, "captiveFree", { uid = record.uid }) end   -- the client stops treating them as a captive
    S.speak(record, player, how, nil)
    say(player, how == "fight" and "IGUI_ALJ_Holdup_DefyFight" or "IGUI_ALJ_Holdup_DefyRun", nameOf(record, player))
    J.log(string.format("intimidation: %s refused %s's order and chose to %s", tostring(record.uid), tostring(key), how))
end

local function dropAt(record, fullType)
    local x, y = positionOf(record)
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", math.floor(x or 0), math.floor(y or 0), 0)
    if square == nil then return false end
    local rx = type(ZombRandFloat) == "function" and ZombRandFloat(0.2, 0.8) or 0.5
    local ry = type(ZombRandFloat) == "function" and ZombRandFloat(0.2, 0.8) or 0.5
    return (J.call(square, "AddWorldInventoryItem", fullType, rx, ry, 0))
end

-- What they're armed with, as a full type (their shell's, or what they were saved or issued with).
function S.weaponOf(record)
    local shell = shellOf(record.uid)
    local _, item = J.call(shell, "getPrimaryHandItem")
    local _, t = J.call(item, "getFullType")
    if J.isa(item, "HandWeapon") and type(t) == "string" then return t end
    local m = type(record.memory) == "table" and record.memory or {}
    local state = type(m.shellState) == "table" and m.shellState or {}
    if type(state.weapons) == "table" and type(state.weapons[1]) == "table" and state.weapons[1].type then return state.weapons[1].type end
    if type(m.jimmyWeapon) == "table" then return m.jimmyWeapon.fullType end
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, profile = false, nil
    if catalog and type(catalog.npc) == "function" then ok, profile = pcall(catalog.npc, record.profileId) end
    local primary = ok and type(profile) == "table" and type(profile.weapons) == "table" and profile.weapons.primary or nil
    if type(primary) == "string" and primary ~= "" then return (string.match(primary, "^[^|]+")) end
    return nil
end

-- Every weapon they carry, off their shell and onto the ground (the real items: nothing is
-- copied, so nothing doubles). Returns the full types dropped.
function S.dropCarried(record, shell)
    local _, inventory = J.call(shell, "getInventory")
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local weapons = {}
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        local _, t = J.call(item, "getFullType")
        if J.isa(item, "HandWeapon") and t ~= "Base.BareHands" then weapons[#weapons + 1] = item end
    end
    if #weapons == 0 then return {} end
    J.call(shell, "setPrimaryHandItem", nil)
    J.call(shell, "setSecondaryHandItem", nil)
    local x, y = positionOf(record)
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", math.floor(x or 0), math.floor(y or 0), 0)
    local types = {}
    for _, item in ipairs(weapons) do
        local _, t = J.call(item, "getFullType")
        J.removeItem(inventory, item)
        if square ~= nil then J.call(square, "AddWorldInventoryItem", item, 0.3 + 0.1 * (#types % 5), 0.5, 0) end
        types[#types + 1] = t
    end
    I.giveBareHands(shell)   -- (they can still fight a zombie off: Intimidation.lua)
    return types
end

-- Without their shell here (MP: a player's game runs them): one of each weapon they're known
-- to carry goes on the ground; that game strips the real ones (Intimidation.lua). Gifts still
-- waiting to go into their saved weapons (Armory.pendGift) aren't on them anywhere: each of
-- those goes on the ground too (S.disarm, which also clears them).
function S.knownWeapons(record)
    local m = type(record.memory) == "table" and record.memory or {}
    local out, seen = {}, {}
    local function add(t) if type(t) == "string" and t ~= "" and not seen[t] then seen[t] = true out[#out + 1] = t end end
    local state = type(m.shellState) == "table" and m.shellState or {}
    for _, w in ipairs(type(state.weapons) == "table" and state.weapons or {}) do if type(w) == "table" then add(w.type or w.fullType) end end
    if #out == 0 then
        local r = record
        if Armory and Armory.oursWaiting(m) then   -- (ours is a waiting gift: their profile's then)
            r = { uid = record.uid, profileId = record.profileId, memory = { shellState = m.shellState } }
        end
        add(S.weaponOf(r))
    end
    -- (a gift already in their hands, 0.4.4: not in what A-Life last saved for them until they go off screen)
    local ours = type(m.jimmyWeapon) == "table" and m.jimmyWeapon.fullType or nil
    if ours ~= nil and not (Armory and Armory.oursWaiting(m)) then add(ours) end
    return out
end

-- Gifts handed over that are still waiting to go into their saved weapons (Armory.pendGift): full types, oldest first.
function S.waitingGifts(record)
    local out = {}
    for _, g in ipairs(Armory and Armory.pendingGifts(type(record) == "table" and record.memory or nil) or {}) do out[#out + 1] = g.fullType end
    return out
end

-- Disarmed already, a gift handed over since that's still waiting (Armory.pendGift keeps the flag until it goes in) is
-- all they have to drop: nothing of theirs again (without their shell, knownWeapons would name their profile's weapon).
function S.disarm(player, uid)
    local record = captive(player, uid)
    if record == nil then return nil, "not_captive" end
    local disarmed = record.memory.jimmyDisarmed == true
    if disarmed and #S.waitingGifts(record) == 0 then return nil, "unarmed" end
    local _, how = S.defiance(record, player, "disarm", S.testRolls)
    if how then S.defy(record, player, how) return nil, "defied" end
    local shell = shellOf(record.uid)
    local dropped
    if shell ~= nil then
        dropped = S.dropCarried(record, shell)
    elseif disarmed then
        dropped = {}
    else
        dropped = S.knownWeapons(record)
        for _, t in ipairs(dropped) do dropAt(record, t) end
    end
    local carried = {}
    for _, t in ipairs(dropped) do carried[#carried + 1] = t end
    for _, t in ipairs(S.waitingGifts(record)) do   -- (handed over, not yet on them: taken all the same, not destroyed)
        dropAt(record, t)
        dropped[#dropped + 1] = t
    end
    if #dropped == 0 then return nil, "unarmed" end
    local weapon = dropped[1]
    S.speak(record, player, "disarm", nil, "DONT_SHOOT")
    S.markDisarmed(record, carried)
    S.metrics.disarmed = S.metrics.disarmed + 1
    J.emit("alifeDeed", { key = J.playerKey(player), factionId = record.factionId, uid = record.uid, act = "rob" })
    return weapon
end

-- Disarmed for good: no weapon in what A-Life saves for them or what we gave them, bare hands at every spawn (I.plan) and
-- on the machine running them (I.keepDisarmed). carried: the full types that came off their body. (Holdups14.lua too.)
function S.markDisarmed(record, carried)
    carried = type(carried) == "table" and carried or {}
    return actors().update(record.uid, record.revision, function(r)
        r.memory.jimmyDisarmed = true
        -- (a store weapon a waiting gift would have replaced is dropped with the rest unless a body gave it up already:
        -- that one still goes back to the store, Armory.resolveReturns)
        if Armory and Armory.dropUnapplied then Armory.dropUnapplied(r.memory, carried) end
        r.memory.jimmyWeapon, r.memory.jimmyGiftPending = nil, nil
        if type(r.memory.shellState) == "table" then r.memory.shellState.weapons, r.memory.shellState.reserve = nil, nil end
    end)
end

-- What they've scavenged (A-Life saves it as carried items when they go off screen).
function S.pockets(player, uid)
    local record = captive(player, uid)
    if record == nil then return nil, "not_captive" end
    local state = type(record.memory.shellState) == "table" and record.memory.shellState or {}
    local carried = type(state.carried) == "table" and state.carried or {}
    if #carried == 0 then return nil, "empty" end
    local _, how = S.defiance(record, player, "pockets", S.testRolls)
    if how then S.defy(record, player, how) return nil, "defied" end
    for _, item in ipairs(carried) do if item.type then dropAt(record, item.type) end end
    S.speak(record, player, "pockets", nil, "BEG")
    actors().update(record.uid, record.revision, function(r)
        if type(r.memory.shellState) == "table" then r.memory.shellState.carried = {} end
        r.memory.jimmyRobbed = true
    end)
    J.emit("alifeDeed", { key = J.playerKey(player), factionId = record.factionId, uid = record.uid, act = "rob" })
    return #carried
end

function S.release(player, uid)
    local record = captive(player, uid)
    if record == nil then return nil, "not_captive" end
    local key = J.playerKey(player)
    local reg = actors()
    local s0 = record.memory.jimmySurrender
    local hurt = type(s0) == "table" and tonumber(s0.health) ~= nil and healthPercent(record) < tonumber(s0.health) - 10
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local hours, now = J.worldHours(), J.nowMs()
    for _, member in ipairs(S.crew(record, S.crewRadius)) do
        local fresh = reg.read(member.uid)
        local s = fresh and fresh.memory.jimmySurrender
        if type(s) == "table" and J.sameSide(s.by, key) then
            reg.update(fresh.uid, fresh.revision, function(r)
                r.memory.jimmySurrender = nil
                if type(r.memory.jimmyOrder) == "table" and r.memory.jimmyOrder.source == "surrender" then r.memory.jimmyOrder = nil end
                -- Let go means leave: they walk off from you, and the truce starts again now.
                r.memory.robberyTruce = type(r.memory.robberyTruce) == "table" and r.memory.robberyTruce or {}
                r.memory.robberyTruce[key] = now + S.truceMs
                r.memory.jimmyFlee = { x = tonumber(px) or 0, y = tonumber(py) or 0, untilHours = hours + S.leaveHours, tiles = S.leaveTiles }
            end)
        end
    end
    local m = record.memory
    local group = m.groupId or (m.outpostId and ("outpost:" .. tostring(m.outpostId))) or nil
    local x, y = positionOf(record)
    if group then
        J.emit("standingDeed", { key = key, factionId = record.factionId, points = 0, groupId = group, groupPoints = S.mercy,
            kind = "mercy", x = x, y = y })
    end
    S.speak(record, player, "release", (m.jimmyRobbed == true or hurt == true) and "harsh" or "kind")
    J.emit("captiveReleased", { key = key, uid = record.uid, factionId = record.factionId, groupId = group, squadId = m.squadId,
        name = J.nameOf(record, J.t("IGUI_ALJ_Holdup_They")), disarmed = m.jimmyDisarmed == true, robbed = m.jimmyRobbed == true, hurt = hurt == true, x = x, y = y })
    return true
end

-- Surrenders past their hour end (the hold order ends with them).
function S.expire()
    local reg, hours, done = actors(), J.worldHours(), {}
    if reg == nil or type(reg.each) ~= "function" then return end
    pcall(reg.each, function(r)
        local s = type(r.memory) == "table" and r.memory.jimmySurrender or nil
        if type(s) == "table" and hours >= (tonumber(s.untilHours) or 0) then done[#done + 1] = r.uid end
    end)
    for _, uid in ipairs(done) do
        local r = reg.read(uid)
        if r then reg.update(uid, r.revision, function(x) x.memory.jimmySurrender = nil end) end
    end
end

-- Ours isn't running (the feature off, or A-Life 1.4 outside "ours" mode): let go of everyone still surrendered to us,
-- a save from 0.6 too. No flight and no "captiveReleased" (nobody let them go): the surrender, its hold order and any
-- flight just end, and the machine running them puts their hands down and their routines back (I.standDown). The truce
-- is A-Life's own and runs out by itself. jimmyDisarmed stays. Returns how many.
function S.standDown()
    local reg, held = actors(), {}
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    pcall(reg.each, function(r)
        local m = type(r.memory) == "table" and r.memory or nil
        if m and (m.jimmySurrender ~= nil or m.jimmyFlee ~= nil
            or (type(m.jimmyOrder) == "table" and m.jimmyOrder.source == "surrender")) then held[#held + 1] = r.uid end
    end)
    local n = 0
    for _, uid in ipairs(held) do
        local r = reg.read(uid)
        if r then
            reg.update(uid, r.revision, function(x)
                x.memory.jimmySurrender, x.memory.jimmyFlee = nil, nil
                if type(x.memory.jimmyOrder) == "table" and x.memory.jimmyOrder.source == "surrender" then x.memory.jimmyOrder = nil end
            end)
            n = n + 1
        end
    end
    if n > 0 then
        S.metrics.stoodDown = (S.metrics.stoodDown or 0) + n
        J.log(string.format("intimidation is off: let %d captive(s) go", n))
    end
    S.uncovered = {}
    return n
end

local messages = {
    too_far = "IGUI_ALJ_Holdup_TooFar", gone = "IGUI_ALJ_Holdup_Gone", yours = "IGUI_ALJ_Holdup_Yours",
    already = "IGUI_ALJ_Holdup_Already", refused_recently = "IGUI_ALJ_Holdup_RefusedRecently", not_captive = "IGUI_ALJ_Holdup_NotCaptive",
    unarmed = "IGUI_ALJ_Holdup_Unarmed", empty = "IGUI_ALJ_Holdup_Empty", off = "IGUI_ALJ_Holdup_Off",
    alife_order = "IGUI_ALJ_Holdup_AlifeOrder",
}
S.messages = messages
local function refusal(player, why)
    if messages[why] then say(player, messages[why]) else say(player, "IGUI_ALJ_Holdup_Other", tostring(why)) end
end

-- Talking to someone who gave up to you: they beg instead of chatting.
J.on("actorDied", function(e) if e then S.noteDeath(e.actor, e.kind, e.key) end end)

J.addInstaller("intimidation", function()
    -- A-Life 1.4's talk orders (hands up, surrender, rob, follow...) to someone who gave up to us: one owner per NPC, so
    -- they refuse it (its own soft refusal), whoever asks. Their captor's other words get the beg below.
    J.talkAnswer("intimidation_alife_orders", 9, function(ctx)
        local memory = type(ctx.record) == "table" and ctx.record.memory or nil
        if I.ours() and J.isAlifeOrder(ctx.intent) and I.surrendered(memory) then
            S.metrics.alifeOrdersRefused = (S.metrics.alifeOrdersRefused or 0) + 1
            return J.refuseAlifeOrder(ctx)
        end
        return nil
    end)
    J.talkAnswer("intimidation_beg", 10, function(ctx)
        local record = ctx.record
        local memory = type(record) == "table" and record.memory or nil
        local s = memory and memory.jimmySurrender
        if I.ours() and type(s) == "table" and I.heldBy(memory, J.playerKey(ctx.player)) then
            local said = bark(record, ctx.player, "BEG") or bark(record, ctx.player, "SURRENDER")
            if said then return said, "answered" end
        end
        return nil
    end)
end)

-- Q at an NPC: the step the player shouted for (Client.lua). A captive who's already been
-- dealt with just stays put; someone who hasn't given up gets the hold-up roll.
J.command("intimidate", function(player, args)
    if type(args) ~= "table" or type(args.uid) ~= "string" then return end
    if not I.ours() then refusal(player, "off") return end
    local result, why
    if args.step == "disarm" then
        result, why = S.disarm(player, args.uid)
        if result then say(player, "IGUI_ALJ_Holdup_DropWeapons") end
        if why == "unarmed" then say(player, messages.unarmed) return end
    elseif args.step == "pockets" then
        result, why = S.pockets(player, args.uid)
        if result then say(player, "IGUI_ALJ_Holdup_EmptyPockets", result) end
        if why == "empty" then say(player, messages.empty) return end
    else
        result, why = S.try(player, args.uid)
    end
    if result == nil and why ~= "too_soon" and why ~= "already" and why ~= "defied" then refusal(player, why) end
end)

J.command("captive", function(player, args)
    if type(args) ~= "table" or type(args.uid) ~= "string" then return end
    if not I.ours() then refusal(player, "off") return end
    local result, why
    if args.op == "disarm" then
        result, why = S.disarm(player, args.uid)
        if result then say(player, "IGUI_ALJ_Holdup_DropItem", (tostring(result):gsub("^Base%.", ""))) end
    elseif args.op == "pockets" then
        result, why = S.pockets(player, args.uid)
        if result then say(player, "IGUI_ALJ_Holdup_EmptyPockets", result) end
    elseif args.op == "release" then
        result, why = S.release(player, args.uid)
        if result then say(player, "IGUI_ALJ_Holdup_LetGo") end
    end
    if result == nil and why ~= "defied" then refusal(player, why) end
end)

-- Is the captor covering them: close enough, aiming a gun their way?
function S.covered(player, record)
    local x, y = positionOf(record)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    if x == nil or not tonumber(px) then return false, math.huge end
    local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
    if d > S.cover.range then return false, d end
    local _, aiming = J.call(player, "isAiming")
    local _, weapon = J.call(player, "getPrimaryHandItem")
    local _, firearm = J.call(weapon, "isAimedFirearm")
    if aiming ~= true or firearm ~= true then return false, d end
    local _, dir = J.call(player, "getForwardDirection")
    local _, fx = J.call(dir, "getX")
    local _, fy = J.call(dir, "getY")
    if not tonumber(fx) or d < 1.5 then return true, d end
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.001 then return true, d end
    return ((x - px) * fx + (y - py) * fy) / (d * len) >= math.cos(math.rad(S.cover.slack)), d
end

-- Every couple of seconds: captives nobody is covering may make a break for it.
function S.watchCaptives(now, rolls)
    if J.opt("Intimidation_Defiance", true) ~= true then return 0 end
    local reg, hours, n = actors(), J.worldHours(), 0
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    local held = {}
    pcall(reg.each, function(r)
        local s = type(r.memory) == "table" and r.memory.jimmySurrender or nil
        if type(s) == "table" and hours < (tonumber(s.untilHours) or 0) and r.lifecycle == "active" then held[#held + 1] = r end
    end)
    local live = {}
    for _, record in ipairs(held) do
        live[record.uid] = true
        local key = record.memory.jimmySurrender.by
        local player, covered, d = S.coverFor(key, record)
        if covered then
            S.uncovered[record.uid] = nil
        else
            local since = S.uncovered[record.uid] or now
            S.uncovered[record.uid] = since
            local grace = (tonumber(J.opt("Intimidation_CoverSeconds", S.cover.graceSeconds)) or S.cover.graceSeconds) * 1000
            if now - since >= grace and player ~= nil then
                local how
                if d >= S.cover.farTiles then how = "run"
                else local _, h = S.defiance(record, player, "escape", rolls) how = h end
                if how then
                    S.defy(record, player, how)
                    S.uncovered[record.uid] = nil
                    S.metrics.escaped = S.metrics.escaped + 1
                    n = n + 1
                end
            end
        end
    end
    for uid in pairs(S.uncovered) do if not live[uid] then S.uncovered[uid] = nil end end
    return n
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() then return end
        if I.ours() then pcall(S.expire) else pcall(S.standDown) end
    end)
end

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if not I.ours() or not J.isAuthority() then return end
        local now = J.nowMs()
        if now < S.nextCoverMs then return end
        S.nextCoverMs = now + S.cover.everyMs
        pcall(S.watchCaptives, now)
    end)
end

return S
