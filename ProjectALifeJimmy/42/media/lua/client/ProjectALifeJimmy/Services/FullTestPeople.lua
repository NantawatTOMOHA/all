-- Full test stations (part 3): people.
--   captives  at open ground: a hold-up that works (a forced roll), staying put, disarmed and pockets emptied, still
--             defending themselves from a zombie, let go and walking off, what Mercy makes of it, a hold-up refused
--             (a forced roll: their crew holds a grudge), your grudges.
--   social    at open ground, then the base: a crew made allied steps in against someone hunting you (Defenders), the
--             crew's own standing, following and waiting (Friendlies), a "follow me" emote, a hostile stranger who doesn't
--             freeze in a standoff (Discretion's patience) and keeps its distance, an attacker that commits, an NPC that
--             reacts to a zombie closing in (ZombieFocus), and a raid on the base: the residents fight and rally.
--   safety    NPC safety on synthetic records: your resident, an ally, a neutral stranger and a hostile one, for each
--             NpcSafety_Who setting; safety off protects nobody.
-- The framework is Services/FullTest.lua; shared helpers FullTestMoves.lua. Every number is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
require "ProjectALifeJimmy/Services/FullTestTrips"
require "ProjectALifeJimmy/Services/FullTestLife"
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv = F.W, F.Mv

local Pe = F.people or {}
F.people = Pe
Pe.captiveNear = 6
Pe.surrenderPoseMs = 10000
Pe.stayMs = 20000
Pe.zombieNear = 5
Pe.zombieMs = 20000
Pe.fleeTiles = 20
Pe.fleeMs = 60000
Pe.allySpawn = 6           -- the allied crew spawns this far from you (not Pe.allyNear: that's the "an ally within N" helper below)
Pe.hunterFar = 18          -- inside Defenders' allied radius (25), well outside the friendly one (6)
Pe.defendMs = 60000
Pe.standoffFar = 10        -- well inside A-Life's perception (16 + 5 x awareness tiles, findThreat): Discretion is only asked about a
                           -- player A-Life offers, and at 16 (run 5: it came 16.4 out and walked off) nothing was ever weighed
Pe.standoffJudgeMs = 30000
Pe.patienceMax = 25000     -- Discretion's patience is 20 s: waiting longer than this is a frozen standoff
Pe.keepAwayGrow = 8
Pe.keepAwayMs = 25000
Pe.attackerFar = 20
Pe.commitWithinMs = 30000
Pe.commitWatchMs = 60000
Pe.focusZombie = 13
Pe.focusMs = 30000
Pe.raidOut = 33            -- from the building: the grounds (8) + A-Life's no-spawn margin (8) + 25, i.e. 25 past the grounds' edge: outside the
                           -- day plan's 25-tile alarm box, and past a 31-tile sight (awareness 3) for anyone inside the grounds
Pe.raidIn = 10             -- the party is ordered to open ground this far out from the grounds' edge (18 from the building: inside the alarm
                           -- box, within 16 tiles of a resident near that edge); A-Life's own hunt program left the 2026-10-02 party where it spawned
Pe.raidOrderMs = 60000     -- the order's life: the walk in; after it A-Life's own program (hunt: pursue the nearest hostile player within 90)
Pe.raidMs = 150000
Pe.followOut = 15
Pe.followNear = 5
Pe.waitMs = 10000
Pe.waitDrift = 2.5

local function R() return J.Residents end
local function S(ctx) return Mv.state(ctx) end
local function I() return J.Intimidation and J.Intimidation.server end

-- ---------------------------------------------------------------- places and people
function Pe.fieldTarget(ctx, i)
    local f = ctx.ft.sites.field and ctx.ft.sites.field[i]
    if f == nil then return nil, "no open ground was found round the base (see choose sites)" end
    return { x = f.x, y = f.y, z = 0, label = "open ground " .. tostring(f.dir or "") .. " " .. f.x .. "," .. f.y,
        validate = function(c, t)
            local bad = 0
            for dx = -2, 2 do
                for dy = -2, 2 do
                    local sq = W.square(t.x + dx, t.y + dy, 0)
                    if sq == nil or not W.outdoor(sq) or W.water(sq) or not W.standable(t.x + dx, t.y + dy, 0) then bad = bad + 1 end
                end
            end
            if bad > 5 then return false, bad .. " of the middle 25 tiles are blocked, indoors or water" end
            local hostile = F.Sites.fieldHostile(c, t, i, F.maxTries)
            if hostile then return false, hostile end
            return true
        end,
        next = function(c) return Pe.fieldTarget(c, i + 1) end }
end

function Pe.toField(id)
    return F.travel{ id = id, sectionRequired = true, to = function(ctx) return Pe.fieldTarget(ctx, 1) end }
end

-- Spawn args dist tiles from you (open ground; east first, then west, south, north).
function Pe.near(ctx, dist, args)
    dist = tonumber(dist)
    if dist == nil then return nil, "no spawn distance" end   -- (a clear SKIP / FAIL, not an error in the maths below)
    local px, py = W.playerPos(ctx.player)
    if px == nil then return nil, "no position" end
    px, py = math.floor(px), math.floor(py)
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local spot = Mv.spawnSpot(px + d[1] * dist, py + d[2] * dist, 4)
        if spot then
            local a = {}
            for k, v in pairs(args or {}) do a[k] = v end
            a.x, a.y, a.z = spot.x, spot.y, 0
            return a
        end
    end
    return nil, "no open ground " .. dist .. " tiles from you"
end

function Pe.dist(uid, ctx)
    local x, y = W.pos(uid)
    local px, py = W.playerPos(ctx.player)
    if x == nil or px == nil then return nil end
    return W.dist(x, y, px, py)
end

-- A faction whose standing with you is hostile (a stranger hostile without a grudge or an override: not an attacker).
function Pe.hostileFaction(ctx)
    local catalog = ProjectALife and ProjectALife.Catalog
    local current = catalog and type(catalog.current) == "table" and catalog.current or nil
    local factions = current and type(current.factions) == "table" and current.factions or {}
    local standing, key = J.StandingService, J.playerKey(ctx.player)
    local ids = {}
    for id in pairs(factions) do
        if type(id) == "string" and string.sub(id, 1, 6) ~= "jimmy_" then
            local label = standing and standing.labelFor(key, id) or nil
            if label == "hostile" then ids[#ids + 1] = id end
        end
    end
    table.sort(ids)
    return ids[1]
end

-- Our own hold-ups don't run on A-Life 1.4 outside "Ours" (Intimidation_Mode14: Q gives its orders there).
function Pe.notOurs()
    local I = J.Intimidation
    if I ~= nil and type(I.ours) == "function" and J.enabled("intimidation") and not I.ours() then
        return "A-Life 1.4: Q gives its own hold-ups (Intimidation_Mode14)"
    end
    return nil
end

-- Standing changes the test makes are put back by the tidy step (once per faction or crew and station).
Pe.keepStanding = function(ctx, factionId) return F.life.keepStanding(ctx, factionId) end

function Pe.keepGroup(ctx, groupId, factionId)
    local s, standing = S(ctx), J.StandingService
    if groupId == nil or standing == nil then return end
    s.kept = s.kept or {}
    if s.kept["g:" .. groupId] then return end
    s.kept["g:" .. groupId] = true
    local key = J.playerKey(ctx.player)
    local state = standing.data().players[key]
    local g = type(state) == "table" and type(state.groups) == "table" and state.groups[groupId] or nil
    F.undo(ctx, { kind = "groupStanding", key = key, groupId = groupId, factionId = factionId, points = type(g) == "table" and tonumber(g.points) or false })
end

-- A pistol in your hands (Discretion counts a gun in hand fully): it goes again with the tidy step.
function Pe.armPlayer(ctx)
    local s = S(ctx)
    if s.armed then return true end
    local item = F.life.give(ctx, "Base.Pistol")
    if item == nil then return false end
    J.call(ctx.player, "setPrimaryHandItem", item)
    s.armed = true
    return true
end

-- Is anyone waiting on this NPC's fight decision (Discretion.waiting "uid>target")? Returns how long (ms), or nil.
function Pe.waiting(uid)
    local D = J.Discretion
    local prefix, now, most = tostring(uid) .. ">", J.nowMs(), nil
    for k, since in pairs(D and D.waiting or {}) do
        if string.sub(tostring(k), 1, #prefix) == prefix and tonumber(since) then
            local ms = now - since
            if most == nil or ms > most then most = ms end
        end
    end
    return most
end

function Pe.fighting(uid)
    local st = W.stateOf(uid)
    return type(st) == "table" and st.kind == "combat"
end

-- In a fight with that NPC: combat whose threat (A-Life's state.threat) is its shell; a combat state with no threat
-- recorded counts too (it's the only threat near).
function Pe.fightingWith(uid, targetUid)
    local st = W.stateOf(uid)
    if type(st) ~= "table" or st.kind ~= "combat" then return false end
    local threat = st.threat
    if threat == nil then return true end
    if threat == W.shell(targetUid) then return true end
    local _, data = J.call(threat, "getModData")
    return type(data) == "table" and data.ProjectALifeUID == targetUid
end

-- ---------------------------------------------------------------- the raid
-- The uid behind a decision state's threat (an NPC shell's ModData), or nil (a player, a zombie, nothing).
function Pe.threatUid(threat)
    if threat == nil then return nil end
    local _, data = J.call(threat, "getModData")
    return type(data) == "table" and data.ProjectALifeUID or nil
end

-- The spawn: as A-Life's RaidDirector sends its scouts (ALifeRaidDirector.lua sendScouts), less its distance roll:
-- mode assault, profile seek_destroy, you named, the grounds' centre as the objective, a leader, atomicGroup, support off.
-- Only supportPolicy changes what the party does: no backup party the test can't account for (their radioman called one in
-- the 2026-10-02 run, and it did the fighting). The rest is parity with A-Life's own call, not an approach: Routines maps
-- "assault" to the same "hunt" program the old spawn ran, whose pursuitTarget already offered the party the nearest
-- hostile player within 90 tiles (targetUsername only skips the hostility judge, which hostileOverride passes anyway),
-- and memory.objective is read only by a backup (Routines.supportDestination). The 2026-10-02 party moved 5 tiles in
-- 150 s even so, so the step orders them in itself (Pe.raidGoal, W.order) once they're placed.
function Pe.raidArgs(ctx, spot)
    local g = Mv.grounds(ctx)
    local cx, cy = F.Sites.centre(g)
    return { mode = "assault", profile = "seek_destroy", count = 3, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = "hostile",
        encounterId = "raid", encounterPersistent = true, targetUsername = J.username(ctx.player), objectiveX = cx, objectiveY = cy,
        conducts = { "leader" }, atomicGroup = true, supportPolicy = "disabled" }
end

-- Where the party is sent: open ground Pe.raidIn tiles out from the grounds' edge on the side it spawned (inside the day
-- plan's 25-tile alarm box, and within the 16 tiles anybody sees of a resident near that edge); the point itself when
-- there's no open tile there (A-Life walks them as near as it can).
function Pe.raidGoal(ctx, side)
    local x, y = Mv.sidePoint(Mv.grounds(ctx), side or "E", Pe.raidIn)
    local spot = Mv.spawnSpot(x, y, 4)
    return spot and { x = spot.x, y = spot.y, z = 0 } or { x = x, y = y, z = 0 }
end

-- On the raid's side: one of the party, or (by its record) one of the party's group or a backup sent for it.
function Pe.raidSide(r, uid)
    if type(uid) ~= "string" then return false end
    if (r.set and r.set[uid]) or r.side[uid] then return true end
    if r.group == nil then return false end
    local rec = W.record(uid)
    local m = type(rec) == "table" and rec.memory or nil
    if type(m) ~= "table" then return false end
    if m.groupId == r.group or m.supportForGroupId == r.group then r.side[uid] = true return true end
    return false
end

-- How far an NPC sees a hostile (A-Life's Perception.findThreat: 16 + 5 x awareness, 16 at least), and the awareness.
function Pe.sightOf(record)
    local catalog = ProjectALife and ProjectALife.Catalog
    local profile
    if type(record) == "table" and record.profileId ~= nil and catalog and type(catalog.npc) == "function" then
        local ok, p = pcall(catalog.npc, record.profileId)
        if ok then profile = p end
    end
    local general = type(profile) == "table" and profile.general or nil
    local awareness = tonumber(type(general) == "table" and general.awareness or nil)
    if awareness == nil then
        local custom = ProjectALife and ProjectALife.CustomProfiles
        awareness = tonumber(type(custom) == "table" and type(custom.newcomer) == "table" and custom.newcomer.awareness or nil) or 0
    end
    return math.max(16, 16 + awareness * 5), awareness
end

-- Distance from a point to a rectangle (0 inside).
function Pe.rectDist(rect, x, y)
    local dx = math.max(rect.x1 - x, 0, x - rect.x2)
    local dy = math.max(rect.y1 - y, 0, y - rect.y2)
    return math.sqrt(dx * dx + dy * dy)
end

-- Who fought whom, both sides, the whole raid side (the party, and any backup sent for it even so). Engaged (r.engaged,
-- what the PASS needs): a resident whose own combat threat is on the raid side, or who killed one of them (F.deathLog
-- kills: A-Life's attribution of an NPC's death, key = the killer's uid). Fought (r.fought, the wider count for the text)
-- adds a resident a raid-side NPC has as its combat threat, and a resident killed by one. Until 2026-10-02 only a
-- resident's threat among the three spawned uids counted, so Roy fighting (and dying to) the Kettle Works backup scored 0;
-- and until the review of that fix a resident shot dead from beyond his sight plus a raider the zombies got made a PASS.
-- Also kept: each resident's nearest living raider over time (r.near, against their own sight), how near the raid side
-- came to the grounds (r.nearest), whether anyone was hit (r.hit), and whether their group called support.
function Pe.raidTally(ctx, r)
    local residents = F.residents(ctx)
    local isResident = {}
    for _, res in ipairs(residents) do isResident[res.uid] = true end
    r.engaged, r.near = r.engaged or {}, r.near or {}
    local reg = ProjectALife and ProjectALife.ActorRegistry
    if r.group ~= nil and reg and type(reg.each) == "function" then
        pcall(reg.each, function(rec)
            if type(rec) == "table" and type(rec.uid) == "string" and not r.side[rec.uid] then
                local m = rec.memory
                if type(m) == "table" and (m.groupId == r.group or m.supportForGroupId == r.group) then r.side[rec.uid] = true end
            end
        end)
    end
    local at = {}
    for _, res in ipairs(residents) do
        local st = W.stateOf(res.uid)
        if type(st) == "table" and st.kind == "combat" and Pe.raidSide(r, Pe.threatUid(st.threat)) then r.engaged[res.uid], r.fought[res.uid] = true, true end
        local x, y = W.pos(res.uid)
        if x ~= nil then at[res.uid] = { x = x, y = y } end
    end
    local log = F.deathLog(ctx)
    local dead, byResidents, backups = 0, 0, 0
    for uid in pairs(r.side) do
        if not (r.set and r.set[uid]) then backups = backups + 1 end
        local rec = W.record(uid)
        if rec == nil or rec.lifecycle == "dead" then
            dead = dead + 1
            local k = type(log.kills) == "table" and log.kills[uid] or nil
            if type(k) == "table" and isResident[k.key] then
                byResidents = byResidents + 1
                r.engaged[k.key], r.fought[k.key] = true, true
            end
        else
            local x, y = J.xy(rec.worldPosition)
            local sx, sy = W.pos(uid)
            x, y = sx or x, sy or y
            if x ~= nil then
                if r.grounds then r.nearest = math.min(r.nearest or math.huge, Pe.rectDist(r.grounds, x, y)) end
                for ruid, p in pairs(at) do r.near[ruid] = math.min(r.near[ruid] or math.huge, W.dist(p.x, p.y, x, y)) end
            end
        end
        local st = W.stateOf(uid)
        if type(st) == "table" and st.kind == "combat" then
            local tuid = Pe.threatUid(st.threat)
            if tuid ~= nil and isResident[tuid] then r.fought[tuid] = true end
        end
    end
    for _, d in ipairs(log.list) do
        if d.step == "raid" then
            r.hit = true   -- (one of the base's people died during the raid, whoever did it: never a WARN)
            if d.kind == "actor" and Pe.raidSide(r, d.key) then r.fought[d.uid] = true end
        end
    end
    local Sup = ProjectALife and ProjectALife.Support
    if r.group ~= nil and type(Sup) == "table" and type(Sup.ledger) == "table" then
        local entry = Sup.ledger[r.group]
        if type(entry) == "table" and (tonumber(entry.calls) or 0) > 0 then r.support = true end
    end
    local fighters, engaged = 0, 0
    for _ in pairs(r.fought) do fighters = fighters + 1 end
    for _ in pairs(r.engaged) do engaged = engaged + 1 end
    if fighters > 0 then r.hit = true end
    r.info = { fighters = fighters, engaged = engaged, dead = dead, byResidents = byResidents, backups = backups }
    return r.info
end

-- The PASS: a resident who engaged (their own combat, or a kill), and a raider down or a second resident drawn in.
function Pe.raidPassed(i)
    return i.engaged > 0 and (i.dead >= 1 or i.fighters >= 2)
end

-- The verdict when nobody fought in time: what each resident was doing and how near a raider came to them against their
-- own sight; WARN, not FAIL, when no resident ever had a raider within their sight and nobody was hit (the test couldn't
-- have shown a fight), FAIL otherwise. Not the raid side's distance from the grounds against the crew's shortest sight:
-- the party stands 19-31 tiles from the grounds' edge where it spawns, under any sight from awareness 2 up, while the
-- residents are inside the grounds and at posts 30+ tiles from it (the 2026-10-02 run), so that gate never said WARN.
function Pe.raidVerdict(ctx, r)
    local i = r.info or Pe.raidTally(ctx, r)
    local nearest = r.nearest ~= nil and r.nearest < math.huge and r.nearest or nil
    local seen, parts = false, {}
    for _, res in ipairs(F.residents(ctx)) do
        local rec = W.record(res.uid)
        local sight, awareness = Pe.sightOf(rec)
        local near = r.near and r.near[res.uid]
        near = near ~= nil and near < math.huge and near or nil
        local within = near ~= nil and near <= sight
        if within then seen = true end
        parts[#parts + 1] = string.format("%s sees %d tiles (awareness %s), nearest raider %s%s: %s", Mv.name(res.uid), sight, tostring(awareness),
            near and string.format("%.0f", near) or "never placed", near and (within and " (within sight)" or " (out of sight)") or "", W.explain(res.uid))
    end
    local goal = r.goal and string.format("%d,%d", math.floor(r.goal.x), math.floor(r.goal.y)) or "nowhere (never placed)"
    local head = string.format("%d resident(s) fought (%d engaged), %d raider(s) down (%d by residents) in %d s; ordered to %s (%s of %s took it); the raid side came %s of the grounds (within 25: %s); support for their group: %s",
        i.fighters, i.engaged, i.dead, i.byResidents, math.floor(Pe.raidMs / 1000), goal, tostring(r.ordered or 0), tostring(r.uids and #r.uids or 0),
        nearest and string.format("within %.0f tiles", nearest) or "nowhere near (never placed)",
        nearest and nearest <= 25 and "yes" or "no", r.support and "called" or "none")
    local status = (not seen and not r.hit) and "WARN" or "FAIL"
    local why = (status == "WARN" and "no resident ever had a raider within their sight and nobody was hit: nothing to judge; " or "") .. head
    return status, why .. ". Residents: " .. table.concat(parts, " | ")
end

-- ---------------------------------------------------------------- safety (pure)
-- What NpcSafety should say about each kind of NPC for each NpcSafety_Who (1 residents, 2 and allies, 3 anyone not hostile).
function Pe.safetyExpected(kind, who)
    if kind == "hostile" then return false end
    if kind == "resident" then return true end
    if kind == "ally" then return who >= 2 end
    return who >= 3
end

Pe.safetyKinds = { "resident", "ally", "neutral", "hostile" }

-- Synthetic records (NpcSafety.protects is plain Lua: no NPC needed, none spawned that could itself turn hostile). Each
-- has a faction id, as every A-Life record does, so NpcSafety asks A-Life's relations the way it does for a real one
-- (without one A-Life's factionIdOf raised inside its pcall: 45 dumps in the 20:00 run). A faction nobody has a
-- standing with: A-Life decides by each record's hostileOverride, as intended.
Pe.safetyFaction = "jimmy_fulltest_nobody"
function Pe.safetyRecords(ctx)
    local key = J.playerKey(ctx.player)
    local resFaction
    if R() and R().adoption and ctx.base then
        local ok, f = pcall(R().adoption.factionOf, ctx.base)
        resFaction = ok and f or nil
    end
    return {
        resident = { uid = "jimmy_fulltest_safety_resident", lifecycle = "active", factionId = type(resFaction) == "string" and resFaction or Pe.safetyFaction,
            memory = { jimmyResident = { baseId = ctx.base and ctx.base.id }, hostileOverride = false } },
        ally = { uid = "jimmy_fulltest_safety_ally", lifecycle = "active", factionId = Pe.safetyFaction, memory = { hostileOverride = false, jimmyOrder = { kind = "follow", ally = true, player = key } } },
        neutral = { uid = "jimmy_fulltest_safety_neutral", lifecycle = "active", factionId = Pe.safetyFaction, memory = { hostileOverride = false } },
        hostile = { uid = "jimmy_fulltest_safety_hostile", lifecycle = "active", factionId = Pe.safetyFaction, recordedHostile = true, memory = { hostileOverride = true } },
    }
end

-- Each Who setting against each record. Returns rows ("who 2: ally yes (your ally)"), and the mismatches.
function Pe.safetyMatrix(player, records, setWho)
    local rows, wrong = {}, {}
    local NS = J.NpcSafety
    for who = 1, 3 do
        setWho(who)
        local parts = {}
        for _, kind in ipairs(Pe.safetyKinds) do
            local yes, why = NS.protects(records[kind], player)
            local want = Pe.safetyExpected(kind, who)
            parts[#parts + 1] = kind .. " " .. (yes and "yes" or "no")
            if (yes == true) ~= want then wrong[#wrong + 1] = string.format("who %d: %s %s (%s), should be %s", who, kind, yes and "protected" or "not", tostring(why), want and "protected" or "not") end
        end
        rows[#rows + 1] = "who " .. who .. ": " .. table.concat(parts, ", ")
    end
    return rows, wrong
end

-- ---------------------------------------------------------------- captives
local function captivesSteps()
    local steps = {}
    steps[#steps + 1] = Pe.toField("travel field")

    -- A15: the uncovered-captive watcher and orders roll their defiance: off for this station (the hold-ups are forced).
    steps[#steps + 1] = { id = "no defiance", needs = "intimidation", skipIf = Pe.notOurs, start = function(ctx)
        local vars = SandboxVars and SandboxVars.ALifeJimmy
        if type(vars) ~= "table" then return "SKIP", "no sandbox options here" end
        F.undo(ctx, { kind = "sandbox", key = "Intimidation_Defiance", value = vars.Intimidation_Defiance })
        vars.Intimidation_Defiance = false
        W.snap(ctx, "captives", I() and I().metrics)
        return "INFO", "Intimidation_Defiance off for the station (captives never defy or slip away on a roll)"
    end }

    steps[#steps + 1] = Mv.npcStep{ id = "surrender", key = "captive", friendly = "you", needs = "intimidation", skipIf = Pe.notOurs, watchMs = 30000,
        args = function(ctx) return Pe.near(ctx, Pe.captiveNear, { mode = "patrol", count = 1, radius = 6, hostileOverride = false }) end,
        ready = function(ctx, s, uid)
            Pe.keepStanding(ctx, W.record(uid).factionId)   -- (holding up someone not hostile costs standing)
            s.captive, s.tries = uid, 0
        end,
        watch = function(ctx, s, uid, t)
            local srv = I()
            if s.result == nil then
                local key = J.playerKey(ctx.player)
                if J.nowMs() - (srv.lastTry[key] or -1e12) < srv.playerCooldownMs then return nil end
                s.tries = s.tries + 1
                local result, detail = srv.try(ctx.player, uid, 1)
                if result == nil then
                    if (detail == "too_far" or detail == "too_soon") and s.tries < 4 then return nil end
                    return "FAIL", "the hold-up was refused before any roll: " .. tostring(detail)
                end
                if result ~= "surrendered" then return "FAIL", "a forced roll of 1 was " .. tostring(result) .. " (chance " .. tostring(detail) .. ")" end
                s.result, s.chance, s.at = result, detail, t
                return nil
            end
            local record = W.record(uid)
            if record == nil or type(record.memory.jimmySurrender) ~= "table" then return "FAIL", "they surrendered but nothing was written on them" end
            local shell = W.shell(uid)
            local anim = ProjectALife and ProjectALife.Animations
            local posed = (anim and type(anim.current) == "table" and shell and anim.current[shell] == "surrender")
                or (J.Intimidation.shellSurrendered and J.Intimidation.shellSurrendered(record, shell))
            if posed then return "PASS", string.format("%s gave up (chance %s percent, forced roll 1) and has their hands up", Mv.name(uid), tostring(s.chance)) end
            if t - s.at > Pe.surrenderPoseMs then return "WARN", Mv.name(uid) .. " surrendered (on record) but no surrender pose in 10 s" end
        end,
        onTimeout = function(ctx, s, uid) return "no surrender: " .. tostring(s.result) .. " after " .. tostring(s.tries) .. " tries; " .. W.explain(uid) end }

    steps[#steps + 1] = { id = "stays put", needs = "intimidation", timeoutMs = Pe.stayMs,
        skipIf = function(ctx) if S(ctx).result ~= "surrendered" then return "nobody surrendered" end end,
        check = function() return nil end,
        sample = function(ctx) local s = S(ctx) local x, y = W.pos(s.captive) Mv.track(s, "stay", x, y, J.nowMs()) end,
        report = function(ctx)
            local s = S(ctx)
            local drift = Mv.drift(s, "stay", Pe.stayMs - 1000, J.nowMs())
            if drift == nil then return "SKIP", "not watched (off screen?)" end
            local limit = J.Intimidation.drift or 1.5
            if drift < limit then return "PASS", string.format("%s held still (%.1f tiles in 20 s)", Mv.name(s.captive), drift) end
            return "WARN", string.format("%s moved %.1f tiles while held (hold drift is %.1f)", Mv.name(s.captive), drift, limit)
        end }

    steps[#steps + 1] = { id = "disarm, pockets", needs = "intimidation",
        skipIf = function(ctx) if S(ctx).result ~= "surrendered" then return "nobody surrendered" end end,
        start = function(ctx)
            local s, srv = S(ctx), I()
            local weapon, why = srv.disarm(ctx.player, s.captive)
            local n, whyP = srv.pockets(ctx.player, s.captive)
            local record = W.record(s.captive)
            local parts = { weapon and ("dropped their " .. tostring(weapon)) or ("disarm: " .. tostring(why)), n and ("emptied " .. n .. " things") or ("pockets: " .. tostring(whyP)) }
            if why == "not_captive" or whyP == "not_captive" then return "FAIL", "not your captive any more: " .. table.concat(parts, "; ") end
            if why == "defied" or whyP == "defied" then return "FAIL", "defied with defiance off: " .. table.concat(parts, "; ") end
            if weapon and not (record and record.memory.jimmyDisarmed == true) then return "FAIL", "dropped a weapon but isn't marked unarmed" end
            if weapon == nil and why == "unarmed" and n == nil then return "SKIP", "unarmed, pockets empty: " .. table.concat(parts, "; ") end
            return "PASS", table.concat(parts, "; ")
        end }

    -- F9: a captive's hands-up pose yields to a zombie within 8 tiles: they fight it.
    steps[#steps + 1] = { id = "defends from zombies", needs = "intimidation", zombies = true, timeoutMs = Pe.zombieMs, timeoutStatus = "WARN",
        skipIf = function(ctx)
            if ctx.ft.noZombies then return "no zombies can be made in this world" end
            if S(ctx).result ~= "surrendered" or W.shell(S(ctx).captive) == nil then return "no captive on screen" end
        end,
        start = function(ctx)
            local s = S(ctx)
            local x, y = W.pos(s.captive)
            local spot = W.outdoorTileNear(math.floor(x) - Pe.zombieNear, math.floor(y), 3, { allowBase = true })
            local list = spot and W.testZombies(ctx, spot.x, spot.y, 0, 1) or {}
            if #list == 0 then return "SKIP", "no zombie could be made" end
            s.zombie = list[1]
        end,
        check = function(ctx)
            local s = S(ctx)
            local _, dead = J.call(s.zombie, "isDead")
            if Pe.fighting(s.captive) or dead == true then
                if dead ~= true then J.call(s.zombie, "removeFromWorld") J.call(s.zombie, "removeFromSquare") end
                return "PASS", Mv.name(s.captive) .. (dead == true and " (hands up) saw the zombie off" or " dropped the pose and fought the zombie")
            end
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            J.call(s.zombie, "removeFromWorld")
            J.call(s.zombie, "removeFromSquare")
            return Mv.name(s.captive) .. " didn't fight the zombie in 20 s: " .. W.explain(s.captive)
        end }

    -- PF-39: let go, they walk off from you.
    steps[#steps + 1] = { id = "release and flee", needs = "intimidation", timeoutMs = Pe.fleeMs, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).result ~= "surrendered" then return "nobody surrendered" end end,
        start = function(ctx)
            local s = S(ctx)
            local M = J.Mercy
            s.mercy0 = M and M.metrics.released or nil
            local ok, why = I().release(ctx.player, s.captive)
            if not ok then return "FAIL", "couldn't let them go: " .. tostring(why) end
            -- (a "nothing" outcome is delivered on the next game minute and forgotten on the one after: keep what
            -- Mercy recorded now, the mercy step comes too late to read it)
            local entry = M and M.data().list[s.captive]
            if type(entry) == "table" then s.mercyEntry = { treatment = entry.treatment, outcome = entry.outcome } end
            local record = W.record(s.captive)
            if record == nil or type(record.memory.jimmyFlee) ~= "table" then return "FAIL", "let go, but no flee written on them" end
            s.released = true
        end,
        check = function(ctx)
            local s = S(ctx)
            local d = Pe.dist(s.captive, ctx)
            if d and d >= Pe.fleeTiles then return "PASS", string.format("%s walked off: %.0f tiles from you", Mv.name(s.captive), d) end
        end,
        onTimeout = function(ctx) local s = S(ctx) return string.format("%s only %.0f tiles away after 60 s: %s", Mv.name(s.captive), Pe.dist(s.captive, ctx) or -1, W.explain(s.captive)) end }

    steps[#steps + 1] = { id = "mercy", needs = "mercy",
        skipIf = function(ctx) if not S(ctx).released then return "nobody was let go" end end,
        start = function(ctx)
            local s = S(ctx)
            local M = J.Mercy
            local live = M and M.data().list[s.captive]
            local entry = type(live) == "table" and live or s.mercyEntry
            local released = (M and s.mercy0) and (M.metrics.released - s.mercy0) or 0
            if entry == nil and released < 1 then return "FAIL", "letting them go wasn't recorded (captiveReleased)" end
            if live ~= nil then F.undo(ctx, { kind = "mercyEntry", uid = s.captive }) end
            if entry == nil then return "PASS", string.format("Mercy counted the release (+%d), and its entry is already delivered and gone", released) end
            return "PASS", string.format("Mercy recorded it: treated %s, outcome %s%s", tostring(entry.treatment), tostring(entry.outcome),
                live ~= nil and " (put back by the tidy step)" or " (read right after the release; delivered since)")
        end }

    -- A hold-up refused (a forced roll of 100): their crew holds a grudge.
    steps[#steps + 1] = Mv.npcStep{ id = "refusal", key = "refuser", friendly = "you", needs = "intimidation", skipIf = Pe.notOurs, watchMs = 15000,
        args = function(ctx) return Pe.near(ctx, Pe.captiveNear, { mode = "patrol", count = 1, radius = 6, hostileOverride = false }) end,
        ready = function(ctx, s, uid) Pe.keepStanding(ctx, W.record(uid).factionId) s.refuser, s.rtries = uid, 0 end,
        watch = function(ctx, s, uid)
            local srv = I()
            local key = J.playerKey(ctx.player)
            if J.nowMs() - (srv.lastTry[key] or -1e12) < srv.playerCooldownMs then return nil end
            s.rtries = s.rtries + 1
            local result, detail = srv.try(ctx.player, uid, 100)
            if result == nil then
                if (detail == "too_far" or detail == "too_soon") and s.rtries < 4 then return nil end
                W.purge(uid)
                return "FAIL", "the hold-up was refused before any roll: " .. tostring(detail)
            end
            local record = W.record(uid)
            local grudge = record and type(record.memory.hostileToPlayerKeys) == "table" and record.memory.hostileToPlayerKeys[key] == true
            W.purge(uid)
            if result == "refused" and grudge then return "PASS", "a forced roll of 100 was refused (chance " .. tostring(detail) .. " percent) and their crew holds a grudge (removed)" end
            return "FAIL", string.format("result %s, grudge %s", tostring(result), tostring(grudge))
        end,
        onTimeout = function(ctx, s, uid) W.purge(uid) return "no answer to the hold-up" end }

    steps[#steps + 1] = { id = "grudge", needs = "grudges", start = function(ctx)
        local G = J.Grudges
        if G == nil or type(G.summary) ~= "function" then return "SKIP", "grudges aren't loaded" end
        local ok, s = pcall(G.summary, J.playerKey(ctx.player))
        if not ok or type(s) ~= "table" then return "SKIP", "no summary: " .. tostring(s) end
        return "INFO", string.format("your grudges: %d faction(s), %s NPC grudge(s), %d theft(s)", #(s.factions or {}), tostring(s.npcGrudges), #(s.thefts or {}))
    end }
    return steps
end

F.station{ id = "captives", nameKey = "IGUI_ALJ_FullTest_Station_Captives", order = 75, part = 3, minutes = 5, player = "visible",
    build = function() return captivesSteps() end }

-- ---------------------------------------------------------------- social
function Pe.allyRecords(ctx)
    local s = S(ctx)
    local out = {}
    for _, uid in ipairs(s.allies and s.allies.uids or {}) do
        local r = W.record(uid)
        if r then out[#out + 1] = r end
    end
    return out
end

-- Why the steps that need allies can't run, or nil: only once the allies step PASSed (a.ready). Its FAILs after the crew
-- spawned leave records behind ("couldn't make X allied", "the crew never got ready"), and a crew that isn't allied made
-- defenders, follow, wait and emotes FAIL as knock-ons.
function Pe.noAllies(ctx)
    local a = S(ctx).allies
    if a == nil or a.ready ~= true then return "no allied crew (see allies)" end
    if #Pe.allyRecords(ctx) == 0 then return "no allies left" end
    return nil
end

function Pe.allyNear(ctx, near)
    for _, r in ipairs(Pe.allyRecords(ctx)) do
        local d = Pe.dist(r.uid, ctx)
        if d and d <= near then return r.uid, d end
    end
    return nil
end

local function alliesStep()
    -- (not sectionRequired: most of the station doesn't need allies; the steps that do skip on their own)
    return { id = "allies", needs = "friendlies", timeoutMs = Mv.spawnMs + Mv.presentMs + 20000,
        start = function(ctx)
            local s = S(ctx)
            local args, why = Pe.near(ctx, Pe.allySpawn, { mode = "guard", count = 2, radius = 6, hostileOverride = false })
            if args == nil then return "FAIL", why end
            local ok, whyS = W.spawn(ctx, "allies", args)
            if not ok then return "FAIL", whyS end
            s.allies = { phase = "spawning", tries = 1, args = args }
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local a = s.allies
            if a.phase == "spawning" then
                local uids, why = W.spawned(ctx, "allies", 2)
                if uids == nil then
                    if why then return "FAIL", "the crew didn't spawn: " .. why end
                    if elapsed > Mv.spawnMs then return "FAIL", "the crew never turned up" end
                    return nil
                end
                a.uids, a.phase = uids, "present"
            end
            for _, uid in ipairs(a.uids) do if W.shell(uid) == nil then return nil end end
            for _, uid in ipairs(a.uids) do
                if Mv.hostile(ctx, uid) then
                    for _, u in ipairs(a.uids) do W.purge(u) end
                    if a.tries >= 2 then return "FAIL", "the crew came hostile to you twice (their faction's standing)" end
                    a.tries, a.phase = a.tries + 1, "spawning"
                    local ok, whyS = W.spawn(ctx, "allies", a.args)
                    if not ok then return "FAIL", whyS end
                    return nil
                end
            end
            local first = W.record(a.uids[1])
            if first == nil then return "FAIL", "the crew vanished before it could be made allied" end
            Pe.keepStanding(ctx, first.factionId)
            Pe.keepGroup(ctx, type(first.memory) == "table" and first.memory.groupId or nil, first.factionId)
            local label, whyL = J.Standing.debugSet(ctx.player, first.factionId, "allied")
            -- (befriend answers nil and why: an "and ... or" would keep only one of them)
            local groupId, whyG
            if R() then groupId, whyG = R().befriend(ctx.player, a.uids[1]) end
            if J.CrewStanding and type(J.CrewStanding.publish) == "function" then pcall(J.CrewStanding.publish) end
            a.factionId, a.groupId, a.groupWhy = first.factionId, groupId, whyG
            if label ~= "allied" then return "FAIL", "couldn't make " .. tostring(first.factionId) .. " allied: " .. tostring(label or whyL) end
            a.ready = true
            return "PASS", string.format("%s and %s (%s) near you: their faction allied with you, their crew %s", Mv.name(a.uids[1]), Mv.name(a.uids[2] or a.uids[1]),
                tostring(first.factionId), groupId and "allied too (60 points)" or ("has no crew id (" .. tostring(whyG or "no reason given") .. ")"))
        end,
        onTimeout = function(ctx) local a = S(ctx).allies or {} return "the crew never got ready (phase " .. tostring(a.phase) .. ")" end }
end

-- Defenders: someone hunting you comes within the allied radius (25) but not the friendly one (6): allies step in.
local function defendersStep()
    return { id = "defenders", needs = "defenders", timeoutMs = Mv.spawnMs + Mv.presentMs + Pe.defendMs + 10000,
        skipIf = function(ctx) return Pe.noAllies(ctx) end,
        start = function(ctx)
            local s = S(ctx)
            local args, why = Pe.near(ctx, Pe.hunterFar, { mode = "hunt", count = 1, radius = 6, hostileOverride = "hostile" })
            if args == nil then return "SKIP", why end
            local ok, whyS = W.spawn(ctx, "hunter", args)
            if not ok then return "SKIP", "couldn't spawn the hunter: " .. tostring(whyS) end
            W.snap(ctx, "defenders", J.Defenders.metrics)
            s.def = {}
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local d = s.def
            if d.uid == nil then
                local uids, why = W.spawned(ctx, "hunter", 1)
                if uids == nil then
                    if why then return "SKIP", "the hunter didn't spawn: " .. why end
                    if elapsed > Mv.spawnMs then return "SKIP", "the hunter never turned up" end
                    return nil
                end
                d.uid = uids[1]
            end
            if W.shell(d.uid) == nil then
                if elapsed > Mv.spawnMs + Mv.presentMs then return "SKIP", "the hunter never came on screen" end
                return nil
            end
            d.since = d.since or elapsed
            local hunter = W.record(d.uid)
            local dist = Pe.dist(d.uid, ctx)
            local relations = ProjectALife and ProjectALife.Relations
            -- A-Life's own answer (through the Defenders wrap on Relations.status), then an ally actually fighting the
            -- hunter: the predicate alone would pass even if A-Life's target choice never acted on it.
            d.hostile = d.hostile or {}
            for _, ally in ipairs(Pe.allyRecords(ctx)) do
                if d.hostile[ally.uid] == nil and hunter then
                    local okT, status = pcall(relations.status, ally, hunter)
                    if okT and status == "hostile" then d.hostile[ally.uid] = { dist = dist, at = elapsed } end
                end
                local first = d.hostile[ally.uid]
                if first and Pe.fightingWith(ally.uid, d.uid) then
                    local okS, stance = pcall(relations.playerStance, ally, ctx.player)
                    W.purge(d.uid)
                    local detail = string.format("%s fought the hunter; A-Life status hostile since it was %.0f tiles from you (stance to you %s, stepped in +%d)", Mv.name(ally.uid),
                        first.dist or -1, tostring(okS and stance), W.delta(ctx, "defenders", J.Defenders.metrics, "stepped_in"))
                    if first.dist and first.dist > J.Defenders.friendlyRadius + 1 then return "PASS", detail end
                    return "WARN", "known risk: only once it was on you (friendly radius): A-Life's playerStance never says 'allied' (an allied crew reads as friendly), "
                        .. "so Defenders' 25-tile allied radius doesn't apply; " .. detail
                end
            end
            if elapsed - d.since > Pe.defendMs then
                local stances = {}
                for _, ally in ipairs(Pe.allyRecords(ctx)) do
                    local okS, stance = pcall(relations.playerStance, ally, ctx.player)
                    stances[#stances + 1] = Mv.name(ally.uid) .. " " .. tostring(okS and stance) .. (d.hostile[ally.uid] and ", status hostile" or "")
                end
                W.purge(d.uid)
                if not J.isEmpty(d.hostile) then
                    return "FAIL", "A-Life's status turned hostile (the wrap works) but no ally fought the hunter in 60 s (" .. table.concat(stances, "; ") .. ")"
                end
                return "FAIL", "no ally sided against the hunter in 60 s (stances to you: " .. table.concat(stances, ", ") .. ")"
            end
        end,
        onTimeout = function(ctx) local d = S(ctx).def or {} if d.uid then W.purge(d.uid) end return "the hunter never got going" end }
end

-- F7 setup (attackers commit): the spawn args, with the standoff step's pistol put away first.
function Pe.attackerArgs(ctx)
    -- (the standoff step put a pistol in your hands: an NPC without a gun runs from one, A-Life's flee module,
    -- and in the 20:00 run the attacker ran 29 tiles off and was put away; it stays in your inventory)
    if S(ctx).armed then J.call(ctx.player, "setPrimaryHandItem", nil) S(ctx).armed = false end
    return Pe.near(ctx, Pe.attackerFar, { mode = "hunt", count = 1, radius = 6, hostileOverride = "hostile" })
end

-- F7 watch: a fight within 30 s that doesn't go back to waiting; where it was last seen if it goes off screen.
function Pe.attackerWatch(ctx, s, uid, t)
    local ac = s.ac
    if W.shell(uid) ~= nil and t - (ac.seenAt or -1e9) >= 1000 then ac.lastSeen, ac.seenAt = W.explain(uid), t end
    if ac.combatAt == nil and Pe.fighting(uid) then ac.combatAt = t end
    if ac.combatAt and Pe.waiting(uid) then ac.waited = true end
    if ac.combatAt == nil and t > Pe.commitWithinMs then
        local now = W.shell(uid) ~= nil and W.explain(uid) or ("off screen now; last seen " .. math.floor((t - (ac.seenAt or t)) / 1000) .. " s before: " .. tostring(ac.lastSeen or "never"))
        local noted = J.Discretion and J.Discretion.attackNoted and J.Discretion.attackNoted[uid] and " (Discretion noted it came to attack)" or ""
        W.purge(uid)
        return "WARN", "no fight within 30 s" .. noted .. ": " .. now
    end
    if ac.combatAt and t - ac.combatAt >= Pe.commitWatchMs then
        W.purge(uid)
        if ac.waited then return "WARN", "fought after " .. math.floor(ac.combatAt / 1000) .. " s, then went back to waiting" end
        return "PASS", "fought after " .. math.floor(ac.combatAt / 1000) .. " s and never went back to waiting in 60 s"
    end
end

local function socialSteps()
    local steps = {}
    steps[#steps + 1] = Pe.toField("travel field")
    steps[#steps + 1] = alliesStep()
    steps[#steps + 1] = defendersStep()

    steps[#steps + 1] = { id = "crew standing", needs = "crew_standing", timeoutMs = 15000,
        skipIf = function(ctx)
            local a, why = S(ctx).allies, Pe.noAllies(ctx)
            if why then return why end
            if a.groupId == nil then return "the crew has no crew id" .. (a.groupWhy and (" (" .. tostring(a.groupWhy) .. ")") or "") end
        end,
        check = function(ctx)
            local s = S(ctx)
            local first = W.record(s.allies.uids[1])
            local label = first and J.CrewStanding.labelFor(first, ctx.player)
            if label == "allied" then
                local relations = ProjectALife.Relations
                local okS, stance = pcall(relations.playerStance, first, ctx.player)
                return "PASS", "their crew's label for you is allied (A-Life shows " .. tostring(okS and stance) .. ")"
            end
            -- The allies step makes their faction allied first; a crew no step apart from its faction gets no label
            -- (CrewStanding only publishes crews a step apart), so nil is right while their faction is allied. Ask our
            -- Standing service (J.StandingService: J.Standing is the feature, with no labelFor - run 4 FAILed on that):
            -- A-Life's recordedStatus turns "allied" into "friendly", so it can never say allied.
            local standing = J.StandingService
            if label == nil and first and standing and type(standing.labelFor) == "function" then
                local okL, factionLabel = pcall(standing.labelFor, J.playerKey(ctx.player), first.factionId)
                if okL and factionLabel == "allied" then
                    return "PASS", "their faction is allied with you already, so their crew is no step apart and gets no crew label (by design)"
                end
            end
            pcall(J.CrewStanding.publish)
        end,
        onTimeout = function(ctx) local s = S(ctx) local first = W.record(s.allies.uids[1]) return "crew label " .. tostring(first and J.CrewStanding.labelFor(first, ctx.player)) end }

    -- PF-40: told to follow, the crew comes after you; told to wait, it stays.
    steps[#steps + 1] = { id = "friendlies follow", needs = "friendlies", timeoutMs = 45000, timeoutStatus = "WARN",
        skipIf = function(ctx) return Pe.noAllies(ctx) end,
        start = function(ctx)
            local s = S(ctx)
            local first = Pe.allyRecords(ctx)[1]
            -- (positions first: an ally killed in the defenders fight has none, and Mv.behind does maths on them)
            local x, y = W.pos(first.uid)
            local px, py = W.playerPos(ctx.player)
            if x == nil or px == nil then return "SKIP", "the ally or you has no position: " .. W.explain(first.uid) end
            J.Friendlies.order(ctx.player, first, "clear")
            local ok, why = J.Friendlies.order(ctx.player, first, "follow")
            if not ok then return "FAIL", "the follow order was refused: " .. tostring(why) end
            local away = Mv.behind({ x = px, y = py }, { x = x, y = y }, Pe.followOut)
            local spot = W.outdoorTileNear(away.x, away.y, 6)
            if spot == nil then return "SKIP", "no open ground " .. Pe.followOut .. " tiles away to walk to" end
            W.teleport(ctx.player, spot.x, spot.y, 0)
            s.followed = why
        end,
        check = function(ctx)
            local uid, d = Pe.allyNear(ctx, Pe.followNear)
            if uid then return "PASS", string.format("%s followed you %d tiles and is %.1f away", Mv.name(uid), Pe.followOut, d) end
        end,
        onTimeout = function(ctx)
            local first = Pe.allyRecords(ctx)[1]
            return "no ally within 5 tiles after 45 s: " .. (first and W.explain(first.uid) or "?")
        end }

    steps[#steps + 1] = { id = "friendlies wait", needs = "friendlies", timeoutMs = Pe.waitMs + 5000, timeoutStatus = "WARN",
        skipIf = function(ctx) return Pe.noAllies(ctx) end,
        start = function(ctx)
            local s = S(ctx)
            local first = Pe.allyRecords(ctx)[1]
            local px, py = W.playerPos(ctx.player)
            if px == nil then return "SKIP", "no player position" end
            local ok, why = J.Friendlies.order(ctx.player, first, "hold")
            if not ok then return "FAIL", "the wait order was refused: " .. tostring(why) end
            s.holder = first.uid
            local spot = W.outdoorTileNear(math.floor(px) + 10, math.floor(py), 6) or W.outdoorTileNear(math.floor(px) - 10, math.floor(py), 6)
            if spot then W.teleport(ctx.player, spot.x, spot.y, 0) end
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local x, y = W.pos(s.holder)
            Mv.track(s, "hold", x, y, elapsed)
            local drift = Mv.drift(s, "hold", Pe.waitMs, elapsed)
            if drift ~= nil then
                J.Friendlies.order(ctx.player, W.record(s.holder), "clear")
                if drift < Pe.waitDrift then return "PASS", string.format("told to wait, %s stayed (%.1f tiles in 10 s) while you walked off; order cleared", Mv.name(s.holder), drift) end
                return "WARN", string.format("told to wait, %s moved %.1f tiles in 10 s", Mv.name(s.holder), drift)
            end
        end,
        onTimeout = function(ctx) local s = S(ctx) J.Friendlies.order(ctx.player, W.record(s.holder), "clear") return "not watched: " .. W.explain(s.holder) end }

    steps[#steps + 1] = { id = "emotes", needs = "emotes", timeoutMs = 10000, timeoutStatus = "WARN",
        skipIf = function(ctx) return Pe.noAllies(ctx) end,
        start = function(ctx)
            local s = S(ctx)
            local first = Pe.allyRecords(ctx)[1]
            J.Friendlies.order(ctx.player, first, "clear")
            local x, y = W.pos(first.uid)
            local spot = x and W.outdoorTileNear(math.floor(x) + 3, math.floor(y), 3)
            if spot then W.teleport(ctx.player, spot.x, spot.y, 0) end
            J.call(ctx.player, "faceThisObject", W.shell(first.uid))
            local E = J.Emotes
            E.last[J.playerKey(ctx.player)] = nil
            W.snap(ctx, "emotes", E.metrics)
            s.emote = E.handle(ctx.player, "followme")
            if s.emote == nil then return "FAIL", "the emote got no answer (no listener within 12 tiles?)" end
        end,
        check = function(ctx)
            for _, r in ipairs(Pe.allyRecords(ctx)) do
                local o = r.memory.jimmyOrder
                if type(o) == "table" and o.kind == "follow" then
                    J.Friendlies.order(ctx.player, r, "clear")
                    return "PASS", string.format("\"follow me\" (emote) made %s follow you (answered +%d); order cleared", Mv.name(r.uid), W.delta(ctx, "emotes", J.Emotes.metrics, "answered"))
                end
            end
        end,
        onTimeout = function(ctx) return "the emote was answered as " .. tostring(S(ctx).emote) .. ", but no follow order was given" end }

    steps[#steps + 1] = { id = "allies gone", start = function(ctx)
        local n = 0
        for _, r in ipairs(Pe.allyRecords(ctx)) do if W.purge(r.uid) then n = n + 1 end end
        return "INFO", n .. " ally(ies) removed (they'd step into the fights next)"
    end }

    -- F3: a hostile stranger (their faction, no grudge: not an attacker) never freezes in a standoff; PF-36 keeps its distance.
    steps[#steps + 1] = { id = "standoff patience", needs = "discretion", timeoutMs = Mv.spawnMs + Mv.presentMs + Pe.standoffJudgeMs + 10000,
        start = function(ctx)
            local s = S(ctx)
            local faction = Pe.hostileFaction(ctx)
            if faction == nil then return "SKIP", "no faction is hostile to you by standing (a stranger with a grudge always fights)" end
            if not Pe.armPlayer(ctx) then return "SKIP", "couldn't put a pistol in your hands" end
            local args, why = Pe.near(ctx, Pe.standoffFar, { mode = "patrol", count = 1, radius = 6, factionId = faction })
            if args == nil then return "SKIP", why end
            local ok, whyS = W.spawn(ctx, "standoff", args)
            if not ok then return "SKIP", "couldn't spawn a " .. faction .. ": " .. tostring(whyS) end
            W.snap(ctx, "discretion", J.Discretion.metrics)
            s.so = { faction = faction, maxWait = 0 }
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local so = s.so
            if so.uid == nil then
                local uids, why = W.spawned(ctx, "standoff", 1)
                if uids == nil then
                    if why or elapsed > Mv.spawnMs then return "SKIP", "no " .. so.faction .. " turned up: " .. tostring(why) end
                    return nil
                end
                so.uid = uids[1]
            end
            local shell = W.shell(so.uid)
            if shell == nil then
                if elapsed > Mv.spawnMs + Mv.presentMs then return "SKIP", "the stranger never came on screen" end
                return nil
            end
            if so.readyAt == nil then
                if not Mv.hostile(ctx, so.uid) then W.purge(so.uid) return "SKIP", "the " .. so.faction .. " came not hostile to you" end
                so.readyAt = elapsed
            end
            local t = elapsed - so.readyAt
            local d = Pe.dist(so.uid, ctx)
            if Pe.fighting(so.uid) and so.combatAt == nil then so.combatAt = t end
            local D = J.Discretion
            if D.holding[so.uid] ~= nil then
                if so.heldAt == nil then so.heldAt, so.holdD0 = t, d end
                if d and (so.holdMax == nil or d > so.holdMax) then so.holdMax = d end
                local okK, spot = pcall(D.keepAwaySpot, so.uid, shell, J.nowMs())
                if okK and type(spot) == "table" and not W.standable(math.floor(spot.x), math.floor(spot.y), spot.z or 0) then so.badSpot = spot end
            end
            so.maxWait = math.max(so.maxWait, Pe.waiting(so.uid) or 0)
            if so.maxWait > Pe.patienceMax then W.purge(so.uid) return "WARN", string.format("frozen: waited %d s to decide (patience is %d s)", math.floor(so.maxWait / 1000), D.patienceMs / 1000) end
            if t < Pe.standoffJudgeMs then return nil end
            local detail = string.format("the %s: %s%s; longest wait %d s (patience %d s)", so.faction, so.combatAt and ("fought after " .. math.floor(so.combatAt / 1000) .. " s") or "didn't fight",
                so.heldAt and (", kept away from " .. math.floor(so.heldAt / 1000) .. " s") or "", math.floor(so.maxWait / 1000), D.patienceMs / 1000)
            if so.heldAt == nil then W.purge(so.uid) end   -- (keep distance only watches one keeping away)
            if so.combatAt or so.heldAt then return "PASS", detail end
            return "WARN", detail .. ": neither fought nor kept away in 30 s"
        end,
        onTimeout = function(ctx) local so = S(ctx).so or {} return "the stranger never got going: " .. (so.uid and W.explain(so.uid) or "no NPC") end }

    steps[#steps + 1] = { id = "keep distance", needs = "discretion", timeoutMs = Pe.keepAwayMs, timeoutStatus = "WARN",
        skipIf = function(ctx)
            local so = S(ctx).so
            if so == nil or so.uid == nil then return "no stranger" end
            if so.heldAt == nil then return "it fought instead (no keep-away to watch)" end
            if W.record(so.uid) == nil then return "the stranger is gone (the standoff step removed it)" end
        end,
        check = function(ctx)
            local so = S(ctx).so
            local d = Pe.dist(so.uid, ctx)
            if d and (so.holdMax == nil or d > so.holdMax) then so.holdMax = d end
            local grew = (so.holdMax or 0) - (so.holdD0 or 0)
            -- (keep-away walks them to J.Discretion.keep.tiles, 20, from where you stood: from 16 they gain 6 at most,
            -- and it ends at the 20 s patience, often before this step starts: the furthest seen since it began counts)
            local keepTiles = J.Discretion and J.Discretion.keep and tonumber(J.Discretion.keep.tiles) or 20
            if grew >= Pe.keepAwayGrow or (so.holdMax or 0) >= keepTiles - 1 then
                local note = so.badSpot and string.format(" (known risk: its keep-away spot %s isn't standable)", Mv.xyz(so.badSpot)) or ""
                W.purge(so.uid)
                return "PASS", string.format("backed off from %.0f to %.0f tiles%s", so.holdD0 or 0, so.holdMax or 0, note)
            end
        end,
        onTimeout = function(ctx)
            local so = S(ctx).so
            W.purge(so.uid)
            return string.format("only %.0f -> %.0f tiles while keeping away%s", so.holdD0 or 0, so.holdMax or 0,
                so.badSpot and (" (its keep-away spot " .. Mv.xyz(so.badSpot) .. " isn't standable: known risk)") or "")
        end }

    -- F7: someone who came for you commits: fights within 30 s and doesn't go back to waiting.
    steps[#steps + 1] = Mv.npcStep{ id = "attackers commit", key = "attacker", needs = "discretion", watchMs = Pe.commitWithinMs + Pe.commitWatchMs, timeoutStatus = "WARN",
        args = Pe.attackerArgs,
        ready = function(ctx, s, uid) s.ac = {} end,
        watch = Pe.attackerWatch,
        onTimeout = function(ctx, s, uid) if uid then W.purge(uid) end return "watched out without a verdict" end }

    -- F5 / PF-43: a zombie closing in from 13 tiles is seen and fought before it's on them.
    steps[#steps + 1] = Mv.npcStep{ id = "zombie focus", key = "focus", friendly = "you", needs = "zombie_focus", zombies = true, watchMs = Pe.focusMs, timeoutStatus = "WARN",
        skipIf = function(ctx) if ctx.ft.noZombies then return "no zombies can be made in this world" end end,
        args = function(ctx) return Pe.near(ctx, 8, { mode = "patrol", count = 1, radius = 6, hostileOverride = false }) end,
        ready = function(ctx, s, uid)
            local x, y = W.pos(uid)
            local spot = W.outdoorTileNear(math.floor(x) + Pe.focusZombie, math.floor(y), 3, { allowBase = true })
                or W.outdoorTileNear(math.floor(x) - Pe.focusZombie, math.floor(y), 3, { allowBase = true })
            local list = spot and W.testZombies(ctx, spot.x, spot.y, 0, 1) or {}
            if #list == 0 then return "SKIP", "no zombie could be made" end
            s.zf = { zombie = list[1] }
            J.call(list[1], "pathToCharacter", W.shell(uid))
            W.snap(ctx, "focus", J.ZombieFocus and J.ZombieFocus.metrics)
        end,
        watch = function(ctx, s, uid)
            local z = s.zf.zombie
            local _, dead = J.call(z, "isDead")
            local _, zx = J.call(z, "getX")
            local _, zy = J.call(z, "getY")
            local x, y = W.pos(uid)
            local d = (tonumber(zx) and x) and W.dist(zx, zy, x, y) or nil
            local kept = W.delta(ctx, "focus", J.ZombieFocus and J.ZombieFocus.metrics, "kept")
            if Pe.fighting(uid) or dead == true then
                if dead ~= true then J.call(z, "removeFromWorld") J.call(z, "removeFromSquare") end
                W.purge(uid)
                if dead == true or (d and d > 2) then return "PASS", string.format("%s took on the zombie %s (focus kept +%d)", Mv.name(uid), d and string.format("%.1f tiles off", d) or "and killed it", kept) end
                return "WARN", "only fought once the zombie was on them (focus kept +" .. kept .. ")"
            end
        end,
        onTimeout = function(ctx, s, uid)
            if s.zf then J.call(s.zf.zombie, "removeFromWorld") J.call(s.zf.zombie, "removeFromSquare") end
            if uid then W.purge(uid) end
            return "no reaction to the zombie in 30 s"
        end }

    steps[#steps + 1] = { id = "arms back", start = function(ctx)
        F.runUndo(ctx.player, function(e) return e.kind == "playerItems" and e.station == ctx.ft.station end)
        S(ctx).armed, S(ctx).itemsEntry = nil, nil
        return "INFO", "the test pistol is gone from your hands"
    end }

    steps[#steps + 1] = F.trips.toBase("travel base", { sectionRequired = true })

    -- R8, BP3, PF-37: a raid party comes at the base: residents fight it, and rally. Spawned as A-Life's own RaidDirector
    -- spawns its scouts, support off (Pe.raidArgs), Pe.raidOut from the building on the first side with open ground (yours
    -- first: you stand at the east edge), and, once placed, ordered to open ground Pe.raidIn past the grounds' edge on that
    -- side for Pe.raidOrderMs (W.order: A-Life's own hunt program never brought the 2026-10-02 party in; it moved 5 tiles in
    -- 150 s, 33 tiles from the building, past a resident's sight of 16 + 5 x awareness). Its radioman called in a backup
    -- party that did the fighting and wasn't counted. What counts as engaged and fought is in Pe.raidTally.
    steps[#steps + 1] = { id = "raid", needs = "residents", timeoutMs = Pe.raidMs + 10000,
        start = function(ctx)
            local s = S(ctx)
            local spot, spotSide
            for _, side in ipairs({ "E", "W", "N", "S" }) do
                if spot == nil then
                    local x, y = Mv.sidePoint(Mv.grounds(ctx), side, Pe.raidOut - F.Sites.grounds)
                    spot = Mv.spawnSpot(x, y, 6)
                    spotSide = side
                end
            end
            if spot == nil then return "SKIP", "no open ground for the raiders" end
            local ok, why = W.spawn(ctx, "raid", Pe.raidArgs(ctx, spot))
            if not ok then return "SKIP", "A-Life wouldn't spawn the raiders: " .. tostring(why) end
            s.raid = { fought = {}, engaged = {}, near = {}, joined = {}, spot = spot, spotSide = spotSide, set = {}, side = {}, nearest = math.huge,
                grounds = Mv.grounds(ctx) }
            Mv.standAt(ctx, "E", 3)
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local r = s.raid
            if r.uids == nil then
                local uids, why = W.spawned(ctx, "raid", 3)
                if uids == nil then
                    if why then return "SKIP", "the raiders didn't spawn: " .. tostring(why) end
                    return nil
                end
                r.uids, r.goal, r.ordered = uids, Pe.raidGoal(ctx, r.spotSide), 0
                for _, uid in ipairs(uids) do
                    r.set[uid], r.side[uid] = true, true
                    local rec = W.record(uid)
                    local m = type(rec) == "table" and rec.memory or nil
                    if r.group == nil and type(m) == "table" and type(m.groupId) == "string" then r.group = m.groupId end
                    local okO, whyO = W.order(uid, r.goal, Pe.raidOrderMs)
                    if okO then r.ordered = r.ordered + 1 else r.orderWhy = whyO end
                end
                if r.ordered == 0 then F.info(ctx, "raid: A-Life refused the order in: " .. tostring(r.orderWhy) .. " (left to its own hunt program)") end
            end
            Pe.raidTally(ctx, r)
            local D = J.Discretion
            local rally = D and D.rallies[ctx.base.id]
            if type(rally) == "table" then
                r.rally = { x = rally.x, y = rally.y, by = rally.by }
                for _, res in ipairs(F.residents(ctx)) do
                    local x, y = W.pos(res.uid)
                    if res.uid ~= rally.by and x and W.dist(x, y, rally.x, rally.y) <= D.rally.arrive then r.joined[res.uid] = true end
                end
            end
            local i = r.info
            if Pe.raidPassed(i) then
                return "PASS", string.format("%d resident(s) fought the raid party (%d engaged); %d raider(s) down (%d by residents)%s", i.fighters, i.engaged,
                    i.dead, i.byResidents, i.backups > 0 and (" (" .. i.backups .. " backup(s) came for them)") or "")
            end
            if (tonumber(elapsed) or 0) >= Pe.raidMs then return Pe.raidVerdict(ctx, r) end
        end,
        onTimeout = function(ctx)
            local r = S(ctx).raid
            if r == nil then return "no raid" end
            local _, why = Pe.raidVerdict(ctx, r)
            return why
        end }

    steps[#steps + 1] = { id = "rally", needs = "discretion",
        skipIf = function(ctx) if S(ctx).raid == nil then return "no raid" end end,
        start = function(ctx)
            local r = S(ctx).raid
            for _, uid in ipairs(r.uids or {}) do W.purge(uid) end
            for uid in pairs(r.side or {}) do if not (r.set and r.set[uid]) then W.purge(uid) end end   -- (a backup party, if one came even so)
            if r.rally == nil then return "SKIP", "nobody held and called for help (they went straight in: raiders are attackers)" end
            local joined = 0
            for _ in pairs(r.joined) do joined = joined + 1 end
            if joined >= 1 then return "PASS", string.format("%s held and called for help; %d came to them", Mv.name(r.rally.by), joined) end
            return "WARN", Mv.name(r.rally.by) .. " called for help, but nobody reached them"
        end }

    steps[#steps + 1] = F.scenarioStep("residents friendly", { id = "residents friendly after", always = false })
    return steps
end

F.station{ id = "social", nameKey = "IGUI_ALJ_FullTest_Station_Social", order = 80, part = 3, needs = { "base" }, minutes = 10, player = "visible",
    build = function() return socialSteps() end }

-- ---------------------------------------------------------------- safety
local function safetySteps()
    local steps = {}
    steps[#steps + 1] = { id = "matrix", needs = "npc_safety", start = function(ctx)
        local vars = SandboxVars and SandboxVars.ALifeJimmy
        local _, data = J.call(ctx.player, "getModData")
        if type(vars) ~= "table" or type(data) ~= "table" then return "SKIP", "no sandbox options or player data here" end
        F.undo(ctx, { kind = "sandbox", key = "NpcSafety_Who", value = vars.NpcSafety_Who })
        F.undo(ctx, { kind = "playerModData", key = "jimmySafety", value = data.jimmySafety })
        data.jimmySafety = true
        local old = vars.NpcSafety_Who
        local rows, wrong = Pe.safetyMatrix(ctx.player, Pe.safetyRecords(ctx), function(who) vars.NpcSafety_Who = who end)
        vars.NpcSafety_Who = old
        if #wrong > 0 then return "FAIL", table.concat(wrong, "; ") end
        return "PASS", table.concat(rows, " | ")
    end }

    steps[#steps + 1] = { id = "off", needs = "npc_safety", start = function(ctx)
        local _, data = J.call(ctx.player, "getModData")
        if type(data) ~= "table" then return "SKIP", "no player data" end
        F.undo(ctx, { kind = "playerModData", key = "jimmySafety", value = data.jimmySafety })
        data.jimmySafety = false
        local yes, why = J.NpcSafety.protects(Pe.safetyRecords(ctx).resident, ctx.player)
        if yes == false and why == "safety off" then return "PASS", "with safety off even your resident can be hurt (safety off)" end
        return "FAIL", "safety off, your resident: " .. tostring(yes) .. " (" .. tostring(why) .. ")"
    end }

    steps[#steps + 1] = { id = "real hit", needs = "npc_safety", start = function()
        return "SKIP", "needs a real swing at an NPC (test-plan 6e5)"
    end }
    return steps
end

F.station{ id = "safety", nameKey = "IGUI_ALJ_FullTest_Station_Safety", order = 88, part = 3, needs = { "base" }, minutes = 1, player = "visible",
    build = function() return safetySteps() end }

-- ---------------------------------------------------------------- undo kinds (part 3, people)
F.undoKinds.standing = function(e)
    local standing = J.StandingService
    if standing == nil or ModData == nil then return true, "no standing here" end
    local state = standing.data().players[e.key]
    if type(e.points) == "number" then standing.set(e.key, e.factionId, e.points)
    elseif type(state) == "table" and type(state.factions) == "table" then state.factions[e.factionId] = nil end
    if J.Standing and type(J.Standing.apply) == "function" then pcall(J.Standing.apply, e.key, e.factionId) end
    return true
end

F.undoKinds.groupStanding = function(e)
    local standing = J.StandingService
    if standing == nil or ModData == nil then return true, "no standing here" end
    local state = standing.data().players[e.key]
    local groups = type(state) == "table" and type(state.groups) == "table" and state.groups or nil
    if groups ~= nil then
        if type(e.points) == "number" then
            groups[e.groupId] = type(groups[e.groupId]) == "table" and groups[e.groupId] or { factionId = e.factionId }
            groups[e.groupId].points = e.points
        else groups[e.groupId] = nil end
    end
    if J.CrewStanding and type(J.CrewStanding.publish) == "function" then pcall(J.CrewStanding.publish) end
    return true
end

F.undoKinds.mercyEntry = function(e)
    local M = J.Mercy
    if M and ModData ~= nil then M.data().list[e.uid] = nil end
    return true
end

return Pe
