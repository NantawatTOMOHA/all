-- Sieges: hostile squads attack enemy outposts off-screen.
-- A-Life fights squad-vs-squad off-screen but never touches garrisons, so an
-- outpost only falls when players are around. Here, once a game hour, an
-- off-screen squad near an enemy outpost may attack it, if:
--   * its faction isn't peaceable (families, workers, rescue don't go to war), and
--   * A-Life's own stance from its faction to the defender is "hostile" (not just
--     "careful") - Relations.status, which also honours A-Life's warfare setting,
--   * no player is within 110 tiles, and every defender is dormant (off-screen).
-- Resolved with A-Life's own power formula (health x weapon x morale x 0.82-1.18);
-- defenders get a fortification bonus (building, then growth stage). Casualties
-- as in A-Life's squad fights. Dead defenders' records are removed and they (and
-- dead attackers) leave bodies at the gate (event "warDead"); each dead defender's
-- record also goes out as "siegeKilled" (Grief: a base mourns residents lost in a raid). A garrison that
-- loses everyone falls (A-Life's garrison_dead), leaving ruins; the attackers
-- then want to move in (event "siegeConquered", Homes handles it).
-- Player bases with residents (the hidden jimmy_player_base sites) are raided too, only
-- while no player is within 110 tiles: by factions that aren't peaceable and are hostile
-- to players by default or to the residents' faction; from day 7, at most every 3 days a
-- base; a defence bonus from guard posts; a hungry crew fights worse; nobody takes a
-- base over. The result is written on the base (base.lastRaid) for the faction window.
-- A-Life 1.4 raids a player's own house itself (its safehouse events, sandbox Safehouse_Attacks: warned, then fought
-- on screen). While those are on, ours back off from a base within 10 tiles of one of its houses (S.alifeRaids), so
-- one base isn't raided by both; bases it doesn't know as a house keep ours. Outpost sieges are unchanged.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Ruins"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
local J = ProjectALifeJimmy

local S = { KEY = "ProjectALifeJimmy.Sieges", ready = false, reach = 80, playerKeepOut = 110,
    siteCooldownHours = 48, squadCooldownHours = 24,
    walls = { building = 1.25, clearing = 1.1, perStage = { [1] = 0.1, [2] = 0.35, [3] = 0.35 } },
    liked = { friendly = 15, allied = 30 },
    base = { preset = "jimmy_player_base", bonus = 1.2, perPost = 0.05, postsMax = 0.3, hungry = 0.8,
        cooldownHours = 72, minDay = 7, alifeMargin = 10 },   -- percent; a faction players are close to holds out better (Sieges_Friendly/AlliedBonus)
    mourningMorale = 0.45, loserMorale = -0.2, winnerMorale = 0.08, moraleFloor = 0.1,
    metrics = { sieges = 0, held = 0, broken = 0, defendersKilled = 0, attackersKilled = 0, conquered = 0, alifeBackOff = 0 } }
J.Sieges = S

local function enabled() return S.ready and J.enabled("sieges") end

function S.data()
    local data = ModData.getOrCreate(S.KEY)
    for _, key in ipairs({ "siteUntil", "squadUntil", "conquerors", "today" }) do
        data[key] = type(data[key]) == "table" and data[key] or {}
    end
    return data
end

local function roll()
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return math.random()
end

local function distance(ax, ay, bx, by)
    local dx, dy = (tonumber(ax) or 0) - (tonumber(bx) or 0), (tonumber(ay) or 0) - (tonumber(by) or 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function faction(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    if catalog == nil or type(catalog.faction) ~= "function" then return nil end
    local ok, f = pcall(catalog.faction, factionId)
    return ok and type(f) == "table" and f or nil
end

-- Would attackerFaction go and besiege defenderFaction?
function S.wouldBesiege(attackerFaction, defenderFaction)
    if attackerFaction == nil or defenderFaction == nil or attackerFaction == defenderFaction then return false end
    local attacker = faction(attackerFaction)
    if attacker == nil or (type(attacker.spawn) == "table" and attacker.spawn.peaceable == true) then return false end
    local relations = ProjectALife and ProjectALife.Relations
    if relations == nil or type(relations.status) ~= "function" then return false end
    local ok, stance = pcall(relations.status, { uid = "jimmy:siege:a", factionId = attackerFaction, memory = {} },
        { uid = "jimmy:siege:d", factionId = defenderFaction, memory = {} })
    return ok and stance == "hostile"
end

local function presetOf(site)
    local presets = ProjectALife and ProjectALife.OutpostPresets
    if presets == nil or type(presets.get) ~= "function" then return nil end
    local ok, preset = pcall(presets.get, site.presetId)
    return ok and type(preset) == "table" and preset or nil
end

function S.isBase(site) return type(site) == "table" and site.presetId == S.base.preset end

-- Would this faction raid a player base (residents of faction defenderFaction)?
function S.wouldRaidBase(attackerFaction, defenderFaction)
    local attacker = faction(attackerFaction)
    if attacker == nil or (type(attacker.spawn) == "table" and attacker.spawn.peaceable == true) then return false end
    local reputation = ProjectALife and ProjectALife.Reputation
    if reputation and type(reputation.escalationBaseline) == "function" then
        local ok, baseline = pcall(reputation.escalationBaseline, attackerFaction)
        if ok and baseline == "hostile" then return true end
    end
    return S.wouldBesiege(attackerFaction, defenderFaction)
end

-- The player base a site belongs to.
function S.baseOf(site)
    local B = J.BaseAreas
    if B == nil then return nil end
    for _, base in pairs(B.data().bases) do if base.siteId == site.id then return base end end
    return nil
end

-- A-Life 1.4 raids this player base's site itself: its safehouse attacks are on (Safehouse_Attacks, events on here:
-- SafehouseDirector.enabledHere) and one of its houses lies within alifeMargin tiles of the base's areas.
function S.alifeRaids(site)
    local director = ProjectALife.SafehouseDirector
    if type(director) ~= "table" or type(director.settings) ~= "table" or director.settings.attacks ~= true then return false end
    if type(director.enabledHere) == "function" then
        local ok, on = pcall(director.enabledHere)
        if not ok or on ~= true then return false end
    end
    local base = S.baseOf(site)
    if base == nil then return false end
    for _, a in ipairs(J.BaseAreas.areasOf(base.id)) do
        if #J.alifeHousesNear(a.x1, a.y1, a.x2, a.y2, S.base.alifeMargin) > 0 then return true end
    end
    return false
end

-- A player base's defence: guard posts help; a crew out of food fights worse.
function S.baseDefence(site)
    local base = S.baseOf(site)
    local f = S.base.bonus + math.min(S.base.postsMax, #((base and base.posts) or {}) * S.base.perPost)
    if base and base.hungry == true and J.opt("Residents_NeedFood", false) == true then f = f * S.base.hungry end
    return f
end

-- Outposts that can be besieged: not crewed/scripted, garrisoned.
local function besiegeable(site)
    if type(site) ~= "table" or site.state ~= "garrisoned" then return nil end
    local preset = presetOf(site)
    if preset == nil or preset.fixedSite == true or (type(preset.garrison) == "table" and preset.garrison.crew == true) then return nil end
    return preset
end

-- The garrison as a squad-like table, or nil if anyone is on screen.
function S.defenders(site)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" then return nil end
    local tag, members, onScreen, mourning = "outpost:" .. tostring(site.id), {}, false, false
    local hours = J.worldHours()
    pcall(actors.each, function(record)
        local memory = type(record.memory) == "table" and record.memory or nil
        if memory and memory.encounter == tag and record.lifecycle ~= "dead" then
            if record.lifecycle ~= "dormant" then onScreen = true end
            local state = type(memory.shellState) == "table" and memory.shellState or nil
            local health = state and tonumber(state.health) or 100
            if state and tonumber(state.maximumHealth) and state.maximumHealth > 0 then health = health * 100 / state.maximumHealth end
            if type(memory.jimmyGrief) == "table" and hours < (tonumber(memory.jimmyGrief.untilHours) or 0) then mourning = true end
            members[#members + 1] = { uid = record.uid, revision = record.revision, profileId = record.profileId,
                identitySeed = memory.identitySeed or tostring(record.uid), health = health }   -- (A-Life's own fallback: the uid)
        end
    end)
    if onScreen or #members == 0 then return nil end
    return { members = members, morale = mourning and S.mourningMorale or 0.65 }   -- residents who lost someone fight worse
end

-- Fortification multiplier: the building (or camp walls), plus growth stages.
function S.fortification(site, preset)
    if S.isBase(site) then return S.baseDefence(site) end
    local f = S.walls
    local bonus = (preset and preset.class == "building") and f.building or f.clearing
    local stage = tonumber(J.RuinsService and J.RuinsService.data().stage[site.id]) or 0
    for index = 1, stage do bonus = bonus + (f.perStage[index] or 0) end
    return bonus + S.goodwill(site.factionId)
end

-- The best standing any player has with this faction, as a defence bonus.
function S.goodwill(factionId)
    local standing = J.StandingService
    if standing == nil or factionId == nil then return 0 end
    local best = 0
    for key in pairs(standing.data().players) do
        local label = standing.labelFor(key, factionId)
        local option = label == "friendly" and "Sieges_FriendlyBonus" or label == "allied" and "Sieges_AlliedBonus" or nil
        local percent = option and tonumber(J.opt(option, S.liked[label])) or 0
        best = math.max(best, percent / 100)
    end
    return best
end

local WEAPON = "jimmy:weapon:"

local function scorer(profileId)
    local combat, catalog = ProjectALife.OfflineCombat, ProjectALife.Catalog
    local primary
    if string.sub(tostring(profileId), 1, #WEAPON) == WEAPON then
        primary = string.sub(profileId, #WEAPON + 1)   -- a defender armed from the outpost armory
    elseif catalog and type(catalog.npc) == "function" then
        local ok, profile = pcall(catalog.npc, profileId)
        primary = ok and type(profile) == "table" and type(profile.weapons) == "table" and profile.weapons.primary or nil
    end
    if combat and type(combat.weaponScore) == "function" then
        local ok, score = pcall(combat.weaponScore, primary)
        if ok and tonumber(score) then return score end
    end
    return 3
end

local function power(group, wobble)
    local combat = ProjectALife.OfflineCombat
    if combat and type(combat.power) == "function" then
        local ok, value = pcall(combat.power, group, wobble, scorer)
        if ok and tonumber(value) then return value end
    end
    return 0
end

local function gateOf(site, squad)
    local entrance = type(site.mainEntrance) == "table" and site.mainEntrance or nil
    if entrance then return entrance.x, entrance.y end
    local b = type(site.bounds) == "table" and site.bounds or nil
    if b and squad and tonumber(squad.x) then
        -- A player base: the edge of the grounds facing the attackers.
        return math.max(b.x1, math.min(b.x2, squad.x)), math.max(b.y1, math.min(b.y2, squad.y))
    end
    return site.x, site.y
end

-- Fight it out. Returns the outcome table.
function S.resolve(squad, site, preset, hours, rolls)
    rolls = rolls or { roll(), roll() }
    local defenders = S.defenders(site)
    if defenders == nil then return nil end
    local wobble = function(r) return 0.82 + 0.36 * r end
    -- Donated weapons: each goes to a defender who'd fight better with it.
    local issued = {}
    for _, weapon in ipairs(J.ArmoryService.issue(site.id, #defenders.members)) do
        for _, member in ipairs(defenders.members) do
            if member.weapon == nil and weapon.score > scorer(member.profileId) then
                member.weapon, member.realProfileId, member.profileId = weapon, member.profileId, WEAPON .. weapon.fullType
                issued[#issued + 1] = weapon
                break
            end
        end
    end
    local attack = power(squad, wobble(rolls[1]))
    local defend = power(defenders, wobble(rolls[2])) * S.fortification(site, preset)
    local attackersWin = attack > defend
    local ratio = attackersWin and attack / math.max(0.01, defend) or defend / math.max(0.01, attack)
    local loserCount = attackersWin and #defenders.members or #(squad.members or {})
    local winnerCount = attackersWin and #(squad.members or {}) or #defenders.members
    local outcome = { attackersWin = attackersWin, ratio = ratio,
        loserCasualties = math.min(loserCount, ratio > 2 and 2 or 1),
        winnerCasualties = (ratio < 1.3 and winnerCount > 1) and 1 or 0, defenders = defenders, issued = issued }
    outcome.defenderCasualties = attackersWin and outcome.loserCasualties or outcome.winnerCasualties
    outcome.attackerCasualties = attackersWin and outcome.winnerCasualties or outcome.loserCasualties
    return outcome
end

-- Apply an outcome: remove dead defenders (weakest first), shed attackers, bodies at the gate.
function S.apply(squad, site, outcome, hours)
    local actors, ledger = ProjectALife.ActorRegistry, ProjectALife.SquadLedger
    local gx, gy = gateOf(site, squad)
    local defenders = outcome.defenders.members
    table.sort(defenders, function(a, b) return (a.health or 100) < (b.health or 100) end)
    local killed, lostWeapons = 0, {}
    for index = 1, outcome.defenderCasualties do
        local dead = defenders[index]
        local fresh = dead and actors.read and actors.read(dead.uid) or nil
        if fresh ~= nil and fresh.lifecycle == "dormant" and actors.remove(fresh.uid, fresh.revision, "siege") then
            killed = killed + 1
            if dead.weapon then lostWeapons[#lostWeapons + 1] = dead.weapon end
            J.emit("warDead", { x = gx, y = gy, factionId = site.factionId or site.jimmyFactionId, profileId = dead.realProfileId or dead.profileId,
                identitySeed = dead.identitySeed, squadName = tostring(site.id) .. " garrison", hours = hours })
            -- (the record is removed with no death A-Life knows of: a base's residents mourn them through this)
            J.emit("siegeKilled", { actor = fresh, siteId = site.id, squadId = squad.id, factionId = squad.factionId, hours = hours })
        end
    end
    J.ArmoryService.settle(site.id, outcome.issued, lostWeapons)
    local lostAttackers = {}
    ledger.update(squad.id, squad.revision, function(q)
        for _ = 1, outcome.attackerCasualties do
            if #q.members == 0 then break end
            lostAttackers[#lostAttackers + 1] = table.remove(q.members)
        end
        if #q.members == 0 then q.state = "wiped"; q.wipedHours = hours end
        local delta = outcome.attackersWin and S.winnerMorale or S.loserMorale
        q.morale = math.max(S.moraleFloor, math.min(1, (tonumber(q.morale) or 0.65) + delta))
    end)
    for _, member in ipairs(lostAttackers) do
        J.emit("warDead", { x = gx, y = gy, factionId = squad.factionId, profileId = member.profileId,
            identitySeed = member.identitySeed, squadName = squad.name, hours = hours })
    end
    S.metrics.sieges = S.metrics.sieges + 1
    S.metrics.defendersKilled = S.metrics.defendersKilled + killed
    S.metrics.attackersKilled = S.metrics.attackersKilled + #lostAttackers
    local left = #outcome.defenders.members - killed
    if outcome.attackersWin then S.metrics.broken = S.metrics.broken + 1 else S.metrics.held = S.metrics.held + 1 end
    if S.isBase(site) then
        local base = S.baseOf(site)
        if base then
            base.lastRaid = { hours = hours, by = tostring(squad.name), factionId = squad.factionId, held = not outcome.attackersWin,
                lost = killed, killed = #lostAttackers, left = left }
            J.BaseAreas.transmit()
        end
    end
    if left <= 0 and not S.isBase(site) then
        S.data().conquerors[site.id] = { squadId = squad.id, factionId = squad.factionId, hours = hours }
        -- A-Life only refreshes garrisonCount while records exist; with none left it
        -- would never notice. Zero it so its garrison_dead rule runs (falls in 24 h).
        local registry = ProjectALife.OutpostRegistry
        local current = registry.read(site.id) or site
        registry.update(current.id, current.revision, function(s) s.garrisonCount = 0 end)
    end
    J.log(string.format("sieges: %s (%s) attacked outpost %s (%s, %s): %s; %d defenders and %d attackers died, %d defenders left",
        tostring(squad.name), tostring(squad.factionId), tostring(site.id), tostring(site.presetId), tostring(site.factionId),
        outcome.attackersWin and "the defences broke" or "the outpost held", killed, #lostAttackers, left))
    J.emit("siege", { siteId = site.id, squadId = squad.id, attackersWin = outcome.attackersWin, defendersLeft = left })
end

local function playerPositions()
    local list = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(players, "size")
    if okSize and size > 0 then
        for i = 0, size - 1 do list[#list + 1] = players:get(i) end
    elseif type(getSpecificPlayer) == "function" then
        for i = 0, 3 do local p = getSpecificPlayer(i); if p then list[#list + 1] = p end end
    end
    local result = {}
    for _, p in ipairs(list) do
        local okX, x = J.call(p, "getX")
        local okY, y = J.call(p, "getY")
        if okX and okY then result[#result + 1] = { x = x, y = y } end
    end
    return result
end

local function playerNear(x, y, players, radius)
    for _, p in ipairs(players) do if distance(x, y, p.x, p.y) <= radius then return true end end
    return false
end

function S.tick(hours)
    local data = S.data()
    local sites, ledger, actors = ProjectALife.OutpostRegistry, ProjectALife.SquadLedger, ProjectALife.ActorRegistry
    if sites == nil or ledger == nil or actors == nil or type(sites.list) ~= "function" or type(ledger.list) ~= "function"
            or type(actors.remove) ~= "function" or type(actors.read) ~= "function" then return end
    local day = math.floor(hours / 24)
    if data.today.day ~= day then data.today = { day = day, count = 0 } end
    local perDay = tonumber(J.opt("Sieges_PerDay", 3)) or 3
    local chance = (tonumber(J.opt("Sieges_Chance", 15)) or 15) / 100
    local baseChance = (tonumber(J.opt("Bases_RaidChance", 5)) or 5) / 100
    local okSites, siteList = pcall(sites.list)
    local okSquads, squads = pcall(ledger.list, true)
    if not okSites or not okSquads then return end
    local players = playerPositions()
    for _, squad in ipairs(squads or {}) do
        if data.today.count >= perDay then return end
        if squad.state == "offline" and #(squad.members or {}) > 0 and hours >= (tonumber(data.squadUntil[squad.id]) or 0) then
            for _, site in ipairs(siteList or {}) do
                local isBase = S.isBase(site) and site.state == "garrisoned"
                local backOff = isBase and S.alifeRaids(site)   -- (A-Life 1.4 raids this base itself)
                if backOff then S.metrics.alifeBackOff = S.metrics.alifeBackOff + 1 end
                local preset = nil
                if not backOff then preset = isBase and { class = "base" } or besiegeable(site) end
                local would = preset and (isBase and J.opt("Bases_Raids", true) == true and day >= S.base.minDay
                    and S.wouldRaidBase(squad.factionId, site.jimmyFactionId) or (not isBase and S.wouldBesiege(squad.factionId, site.factionId)))
                if preset and would and hours >= (tonumber(data.siteUntil[site.id]) or 0)
                        and distance(squad.x, squad.y, site.x, site.y) <= S.reach
                        and not playerNear(site.x, site.y, players, S.playerKeepOut)
                        and roll() < (isBase and baseChance or chance) then
                    local fresh = ledger.read(squad.id)
                    local outcome = fresh and S.resolve(fresh, site, preset, hours)
                    if outcome ~= nil then
                        S.apply(fresh, site, outcome, hours)
                        data.siteUntil[site.id] = hours + (isBase and S.base.cooldownHours or S.siteCooldownHours)
                        data.squadUntil[squad.id] = hours + S.squadCooldownHours
                        data.today.count = data.today.count + 1
                        break
                    end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------- debug (admin)
-- A debug answer to the admin (key, arguments): in their language, and in the log.
local function say(player, key, ...)
    J.notice(player, key, ...)
    J.log("sieges debug: " .. J.t(key, ...))
end

S.debug = {
    -- The nearest off-screen squad that would besiege the nearest outpost attacks it now
    -- (ignores chance, cooldowns and distance; defenders must still be off-screen).
    now = function(player)
        local okX, x = J.call(player, "getX")
        local okY, y = J.call(player, "getY")
        local sites, ledger = ProjectALife.OutpostRegistry, ProjectALife.SquadLedger
        if not (okX and okY) or sites == nil or ledger == nil then return end
        local site, best
        for _, s in ipairs(sites.list() or {}) do
            if besiegeable(s) and (best == nil or distance(x, y, s.x, s.y) < best) then site, best = s, distance(x, y, s.x, s.y) end
        end
        if site == nil then return say(player, "IGUI_ALJ_Sieges_NoOutpost") end
        local attacker, bestD
        for _, q in ipairs(ledger.list(true) or {}) do
            if q.state == "offline" and #(q.members or {}) > 0 and S.wouldBesiege(q.factionId, site.factionId) then
                local d = distance(q.x, q.y, site.x, site.y)
                if bestD == nil or d < bestD then attacker, bestD = q, d end
            end
        end
        if attacker == nil then return say(player, "IGUI_ALJ_Sieges_NoAttacker", site.id, tostring(site.factionId)) end
        local actors = ProjectALife.ActorRegistry
        if actors == nil or type(actors.remove) ~= "function" then return say(player, "IGUI_ALJ_Sieges_NoRegistry") end
        local outcome = S.resolve(ledger.read(attacker.id), site, besiegeable(site), J.worldHours())
        if outcome == nil then return say(player, "IGUI_ALJ_Sieges_DefendersOnScreen") end
        S.apply(ledger.read(attacker.id), site, outcome, J.worldHours())
        say(player, "IGUI_ALJ_Sieges_Attacked", tostring(attacker.name), site.id,
            J.t(outcome.attackersWin and "IGUI_ALJ_Sieges_Broke" or "IGUI_ALJ_Sieges_OutpostHeld"))
    end,
    -- The nearest off-screen squad that would raid a player base raids the nearest base
    -- with residents now (ignores day, chance, cooldowns and distance).
    base = function(player)
        local okX, x = J.call(player, "getX")
        local okY, y = J.call(player, "getY")
        local sites, ledger = ProjectALife.OutpostRegistry, ProjectALife.SquadLedger
        if not (okX and okY) or sites == nil or ledger == nil then return end
        local site, best
        for _, s in ipairs(sites.list() or {}) do
            if S.isBase(s) and s.state == "garrisoned" and (best == nil or distance(x, y, s.x, s.y) < best) then site, best = s, distance(x, y, s.x, s.y) end
        end
        if site == nil then return say(player, "IGUI_ALJ_Sieges_NoBase") end
        local attacker, bestD
        for _, q in ipairs(ledger.list(true) or {}) do
            if q.state == "offline" and #(q.members or {}) > 0 and S.wouldRaidBase(q.factionId, site.jimmyFactionId) then
                local d = distance(q.x, q.y, site.x, site.y)
                if bestD == nil or d < bestD then attacker, bestD = q, d end
            end
        end
        if attacker == nil then return say(player, "IGUI_ALJ_Sieges_NoRaider") end
        local outcome = S.resolve(ledger.read(attacker.id), site, { class = "base" }, J.worldHours())
        if outcome == nil then return say(player, "IGUI_ALJ_Sieges_ResidentsOnScreen") end
        S.apply(ledger.read(attacker.id), site, outcome, J.worldHours())
        local base = S.baseOf(site)
        say(player, "IGUI_ALJ_Sieges_Raided", tostring(attacker.name), tostring(base and base.name or site.id),
            J.t(outcome.attackersWin and "IGUI_ALJ_Sieges_Broke" or "IGUI_ALJ_Sieges_BaseHeld"))
    end,
}

local commands = {}
for name, fn in pairs(S.debug) do
    commands["sieges_" .. name] = function(player, args)
        if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
        fn(player, args)
    end
end

J.feature{
    id = "sieges", option = "Sieges_Enabled", default = true,
    commands = commands,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { sieges = delta("sieges", S.metrics.sieges), sieges_broken = delta("sieges_broken", S.metrics.broken),
            sieges_conquered = delta("sieges_conquered", S.metrics.conquered) }
    end,
    status = function(ctx)
        local m = S.metrics
        return { title = J.t("IGUI_ALJ_Sieges_Title"), adminOnly = true, order = 77, lines = {
            J.t("IGUI_ALJ_Sieges_Status", enabled() and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "Sieges_Enabled"),
                m.sieges, m.held, m.broken, m.defendersKilled, m.attackersKilled, m.conquered) } }
    end,
}

-- A besieged outpost fell: the attackers want to move in.
J.on("outpostFell", function(event)
    if type(event) ~= "table" or event.siteId == nil then return end
    local data = S.data()
    local conqueror = data.conquerors[event.siteId]
    data.conquerors[event.siteId] = nil
    if conqueror == nil then return end
    S.metrics.conquered = S.metrics.conquered + 1
    J.log(string.format("sieges: %s took outpost %s", tostring(conqueror.factionId), tostring(event.siteId)))
    J.emit("siegeConquered", { siteId = event.siteId, squadId = conqueror.squadId, factionId = conqueror.factionId,
        x = event.x, y = event.y })
end)

if Events ~= nil then
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(function() S.ready = true end) end
    if Events.EveryHours then
        Events.EveryHours.Add(function()
            if not enabled() or not J.isAuthority() then return end
            local ok, err = pcall(S.tick, J.worldHours())
            if not ok then J.log("sieges tick failed: " .. tostring(err)) end
        end)
    end
end

return S
