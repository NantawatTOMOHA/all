-- Missions: send residents out from the faction window. They still belong to the base
-- (and keep their beds) while they're away.
--   Scavenge / patrol  they walk out to an exit point 50 tiles past the base, towards
--            the nearest road. Out of sight (no player within 45 tiles) their records
--            are snapshotted and they become an off-screen A-Life squad, which A-Life
--            tasks, and which can be met, fight, get hurt or die. After the trip
--            (scavenge 12-24 game h, patrol 4-8) it routes back to the road node by the
--            exit; the survivors come back as the same people at the exit point and
--            walk in to their posts. Scavengers bring supplies (their squad's gain, at
--            least 3 each), some rounds, sometimes a gun. If A-Life's squad list is full,
--            the trip happens off the map without a squad: same length, and a rolled
--            outcome (scavenge: 5 percent chance each of not coming back, 30 percent of
--            coming back hurt; patrol 3 / 20). A trip the schedule sends (Roster.tripTick: args.backBy, the end of its
--            last shift) turns for home half-way to backBy, never under 2 h out, and off the map without a squad it is
--            back at backBy itself (M.turn, M.dueBack); its arrival is logged against backBy (M.logArrival).
--   Hunt     go after a crew that holds a grudge against you (or the base's founder).
--            They leave like a scavenging party and travel to the crew's area; there,
--            while nobody can see, it's fought out with A-Life's off-screen fight rules
--            (Services/Fight), up to 3 rounds, until one side breaks. Dead grudge-holders
--            are gone for good (bodies left where they were); their faction thinks a
--            little less of you. Survivors come home.
--   Trade    take 10 supplies to a friendly or neutral outpost within 600 tiles and come
--            back with ammo, a gun or goodwill (allies give a better deal, neutrals a
--            worse one). Every trade also raises standing a little.
--   Patrol an area  you draw a rectangle; they walk its edge (8 waypoints) until called
--            back or 12 game hours pass, fighting whatever they meet, then go home.
--            They stay on the map (no squad).
--   Escort   they follow you (Friendlies' follow order) until you call them back or a
--            game day passes, then walk back to their posts.
--   Call back: escort / area patrol ends now; leaving ones turn round; ones out head home now.
-- Everything runs on the server (or in single player).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Services/Fight"
local J = ProjectALifeJimmy
local R = J.Residents
local A, Fight = J.ArmoryService, J.FightService

local M = { KEY = "ProjectALifeJimmy.Missions", exitBeyond = 50, clearOfPlayers = 45, lateClear = 25, leaveTimeoutHours = 3,
    trips = { scavenge = { 12, 24 }, patrol = { 4, 8 }, hunt = { 6, 12 }, trade = { 8, 16 } },
    startSupplies = { scavenge = 10, patrol = 60, hunt = 30, trade = 30 },
    giveUpHours = 96, escortHours = 24, squadWaitHours = 2, overdueHours = 72,
    risk = { scavenge = { die = 0.05, hurt = 0.3 }, patrol = { die = 0.03, hurt = 0.2 }, trade = { die = 0.02, hurt = 0.1 }, hunt = { die = 0, hurt = 0 } },
    hurtMax = 40, suppliesEach = { 3, 8 }, minSuppliesEach = 3, roundsEach = { 0, 10 }, gunChanceEach = 0.1,
    lootGun = "Base.Pistol",
    labels = { scavenge = "scavenging", patrol = "on patrol", escort = "escorting", hunt = "hunting", trade = "trading", patrolArea = "patrolling an area" },
    -- (labels: the words the faction page's status reads; what players see is labelKeys, translated)
    labelKeys = { scavenge = "IGUI_ALJ_Missions_LabelScavenge", patrol = "IGUI_ALJ_Missions_LabelPatrol", escort = "IGUI_ALJ_Missions_LabelEscort", hunt = "IGUI_ALJ_Missions_LabelHunt", trade = "IGUI_ALJ_Missions_LabelTrade", patrolArea = "IGUI_ALJ_Missions_LabelPatrolArea" },
    kindKeys = { scavenge = "IGUI_ALJ_Missions_KindScavenge", patrol = "IGUI_ALJ_Missions_KindPatrol", escort = "IGUI_ALJ_Missions_KindEscort", hunt = "IGUI_ALJ_Missions_KindHunt", trade = "IGUI_ALJ_Missions_KindTrade", patrolArea = "IGUI_ALJ_Missions_KindPatrolArea" },
    stay = { hunt = 0.5, trade = 2 }, arriveWaitHours = 6,
    huntRules = { rounds = 3, radius = 120, playerKeepOut = 110, standingPerKill = -2 },
    trade = { cost = 10, range = 600, labels = { allied = 1.25, friendly = 1, neutral = 0.75 }, roundsPerSupply = 4, goodwillPerSupply = 0.8,
        standing = 2, gun = { allied = "Base.Shotgun", friendly = "Base.Pistol", neutral = "Base.Pistol" } },
    area = { maxSide = 80, minSide = 3, reach = 200, hours = 12, rosterHours = 16, near = 3, stepHours = 1 / 6, stuckTicks = 3 },
    party = 4,
    -- A roster trip (args.backBy: the end of its last shift, docs/schedule.md §2.12) turns for home at `at` of the time left
    -- when it departs, never before `min` hours out; an area patrol ends `areaBefore` hours before backBy; off the map
    -- without a squad (no travel) it is back at backBy itself.
    turn = { at = 0.5, min = 2, areaBefore = 1 },
    metrics = { started = 0, departed = 0, returned = 0, lost = 0, died = 0, hunted = 0, traded = 0 } }
R.missions = M

-- What players see for a mission: "scavenging" (label) / "scavenge" (kind), translated.
function M.labelText(kind) return M.labelKeys[kind] and J.t(M.labelKeys[kind]) or tostring(kind) end
function M.kindText(kind) return M.kindKeys[kind] and J.t(M.kindKeys[kind]) or tostring(kind) end

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function ledger() return ProjectALife and ProjectALife.SquadLedger end
local function roads() return ProjectALife and ProjectALife.RoadGraph end

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 8 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

-- The seed a resident's stand-in on the road is drawn with: A-Life's own (memory.identitySeed, else the uid), so they
-- look like themselves out there, and survivors are matched by it on the way back. Before 0.4.1 it was "jimmy:<uid>":
-- people out when the update came still carry that, so both are matched (M.oldSeed) for now.
local function seedOf(memory, uid) return type(memory) == "table" and memory.identitySeed or tostring(uid) end
function M.oldSeed(memory, uid)
    if type(memory) == "table" and memory.identitySeed ~= nil then return nil end
    return "jimmy:" .. tostring(uid)
end
M.seedOf = seedOf

local function roll(lo, hi)
    if type(ZombRand) == "function" then return lo + ZombRand(hi - lo + 1) end
    return math.random(lo, hi)
end

function M.data()
    local data = ModData.getOrCreate(M.KEY)
    data.list = type(data.list) == "table" and data.list or {}      -- id -> mission
    data.seq = tonumber(data.seq) or 0
    data.recent = type(data.recent) == "table" and data.recent or {}  -- baseId -> last result line
    data.stranded = type(data.stranded) == "table" and data.stranded or {}   -- people whose coming home failed, tried again (M.strand)
    return data
end

-- People of a base who are away (their records are gone while the squad is out).
function M.away(baseId)
    local n = 0
    for _, m in pairs(M.data().list) do
        if m.baseId == baseId then n = n + #(m.snapshots or {}) end
    end
    for _, e in ipairs(M.data().stranded) do   -- (someone whose coming home is being retried still has their bed)
        if e.baseId == baseId then n = n + 1 end
    end
    return n
end

function M.ofBase(baseId)
    local out = {}
    for _, m in pairs(M.data().list) do if m.baseId == baseId then out[#out + 1] = m end end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- Can they stand there? Unloaded squares can't be checked (nil); loaded ones must be
-- free, dry, outdoors and in nobody's base.
function M.openTile(x, y)
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", x, y, 0)
    if square == nil then return nil end
    local _, free = J.call(square, "isFree", false)
    local _, building = J.call(square, "getBuilding")
    return free == true and building == nil and not J.isWater(square) and not B().contains(x, y, 1)
end

-- Where they walk out to: past the base's edge, towards the nearest road node; if
-- that tile is blocked, the next direction round (45 degrees at a time).
function M.exitFor(base)
    local b = R.bounds(base.id)
    if b == nil then return nil end
    local cx, cy = (b.x1 + b.x2) / 2, (b.y1 + b.y2) / 2
    local graph = roads()
    local nodeId = graph and type(graph.nearest) == "function" and graph.nearest(cx, cy) or nil
    local node = nodeId and type(graph.nodes) == "table" and graph.nodes[nodeId] or nil
    local angle = 0
    if node and (node.x ~= cx or node.y ~= cy) then angle = math.atan2(node.y - cy, node.x - cx) end
    local reach = math.max(b.x2 - b.x1, b.y2 - b.y1) / 2 + M.exitBeyond
    local first
    for turn = 0, 7 do
        local a = angle + (turn % 2 == 1 and 1 or -1) * math.ceil(turn / 2) * math.pi / 4
        local x, y = math.floor(cx + math.cos(a) * reach), math.floor(cy + math.sin(a) * reach)
        first = first or { x = x, y = y, z = 0 }
        if M.openTile(x, y) ~= false then return { x = x, y = y, z = 0 }, nodeId end
    end
    return first, nodeId   -- every direction blocked: the road side anyway (the leave timeout covers it)
end

local function playerPositions()
    local out = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = players:get(i)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) then out[#out + 1] = { x = x, y = y } end
    end
    if #out == 0 and type(getSpecificPlayer) == "function" then
        local p = getSpecificPlayer(0)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) then out[1] = { x = x, y = y } end
    end
    return out
end

local function nearestPlayer(x, y, players)
    local best = math.huge
    for _, p in ipairs(players) do best = math.min(best, math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)) end
    return best
end

-- ---------------------------------------------------------------- targets
local function factionName(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    return ok and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or tostring(factionId)
end

-- The player keys whose grudges count for this player: theirs, and the founders of the bases they manage.
function M.grudgeKeys(who)
    local keys = { [who.key] = true }
    for _, base in ipairs(B().basesFor(who.key, who.faction, false)) do
        if base.createdBy then keys[base.createdBy] = true end
    end
    return keys
end

-- Crews holding a grudge against any of these keys: { id = groupId, name, factionId, faction, count, x, y }.
function M.grudgeCrews(keys)
    local reg, crews, order = actors(), {}, {}
    if reg == nil or type(reg.each) ~= "function" then return order end
    pcall(reg.each, function(record)
        local m = type(record.memory) == "table" and record.memory or nil
        local grudges = m and m.hostileToPlayerKeys
        if record.lifecycle ~= "dead" and type(grudges) == "table" and m.groupId ~= nil and R.residentOf(record) == nil
                and m.jimmyTrader == nil then   -- (a visit's party, traders or refugees, that turned on you just leaves; its visit owns the records)
            local holds = false
            for key in pairs(keys) do if grudges[key] == true then holds = true end end
            if holds then
                local x, y = J.xy(record.worldPosition)
                local crew = crews[m.groupId]
                if crew == nil then
                    crew = { id = m.groupId, name = J.t("IGUI_ALJ_Missions_CrewName", m.name and tostring(m.name) or J.t("IGUI_ALJ_Missions_Someone")), factionId = record.factionId,
                        faction = factionName(record.factionId), count = 0, x = x, y = y }
                    crews[m.groupId] = crew
                    order[#order + 1] = crew
                end
                crew.count = crew.count + 1
            end
        end
    end)
    return order
end

local function distance(ax, ay, bx, by) return math.sqrt(((ax or 0) - (bx or 0)) ^ 2 + ((ay or 0) - (by or 0)) ^ 2) end

local function baseCentre(base)
    local b = R.bounds(base.id)
    if b == nil then return nil end
    return (b.x1 + b.x2) / 2, (b.y1 + b.y2) / 2
end

-- Outposts this base can trade with: garrisoned, not a player base, standing neutral or
-- better, within range. { siteId, name, factionId, label, rate, distance }, nearest first.
function M.tradePosts(base, key)
    local out = {}
    local sites, standing = ProjectALife and ProjectALife.OutpostRegistry, J.StandingService
    local cx, cy = baseCentre(base)
    if sites == nil or type(sites.list) ~= "function" or standing == nil or cx == nil then return out end
    local ok, list = pcall(sites.list)
    for _, site in ipairs(ok and type(list) == "table" and list or {}) do
        if site.state == "garrisoned" and not R.isBaseSite(site) and site.factionId then
            local label = standing.labelFor(key, site.factionId)
            local rate = M.trade.labels[label]
            local d = distance(cx, cy, site.x, site.y)
            if rate and d <= M.trade.range then
                out[#out + 1] = { siteId = site.id, name = string.format("%s (%s)", factionName(site.factionId), tostring(site.presetId)),
                    factionId = site.factionId, label = label, rate = rate, distance = math.floor(d), x = site.x, y = site.y }
            end
        end
    end
    table.sort(out, function(a, b) return a.distance < b.distance end)
    return out
end

-- The 8 waypoints round a rectangle's edge, clockwise from the top-left corner.
function M.waypoints(a)
    local mx, my = math.floor((a.x1 + a.x2) / 2), math.floor((a.y1 + a.y2) / 2)
    return { { x = a.x1, y = a.y1 }, { x = mx, y = a.y1 }, { x = a.x2, y = a.y1 }, { x = a.x2, y = my },
        { x = a.x2, y = a.y2 }, { x = mx, y = a.y2 }, { x = a.x1, y = a.y2 }, { x = a.x1, y = my } }
end

-- Check a mission's extra arguments. Returns target (or area), or nil, why.
local function prepare(kind, base, who, args)
    args = type(args) == "table" and args or {}
    if kind == "hunt" then
        for _, crew in ipairs(M.grudgeCrews(M.grudgeKeys(who))) do
            if crew.id == args.target then
                return { groupId = crew.id, name = crew.name, factionId = crew.factionId, x = crew.x, y = crew.y }
            end
        end
        return nil, "no_grudge"
    elseif kind == "trade" then
        if not (args.goods == "ammo" or args.goods == "gun" or args.goods == "goodwill") then return nil, "unknown_goods" end
        for _, post in ipairs(M.tradePosts(base, who.key)) do
            if post.siteId == args.siteId then
                local have = R.stores and tonumber(R.stores.data().supplies[base.id]) or 0
                if have < M.trade.cost then return nil, "trade_supplies" end
                return { siteId = post.siteId, name = post.name, factionId = post.factionId, x = post.x, y = post.y,
                    goods = args.goods, rate = post.rate, label = post.label }
            end
        end
        return nil, "no_trade_post"
    elseif kind == "patrolArea" then
        local a = type(args.area) == "table" and args.area or nil
        local x1, y1, x2, y2 = a and tonumber(a.x1), a and tonumber(a.y1), a and tonumber(a.x2), a and tonumber(a.y2)
        if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return nil, "no_area" end
        x1, x2 = math.floor(math.min(x1, x2)), math.floor(math.max(x1, x2))
        y1, y2 = math.floor(math.min(y1, y2)), math.floor(math.max(y1, y2))
        if x2 - x1 + 1 > M.area.maxSide or y2 - y1 + 1 > M.area.maxSide then return nil, "area_too_big" end
        if x2 - x1 + 1 < M.area.minSide or y2 - y1 + 1 < M.area.minSide then return nil, "area_too_small" end
        local cx, cy = baseCentre(base)
        if cx == nil or distance(cx, cy, (x1 + x2) / 2, (y1 + y2) / 2) > M.area.reach then return nil, "area_too_far" end
        return { x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
    end
    return true
end
M.prepare = prepare   -- (routines check an area when they're made)

-- Start a mission for these residents (all of one base). Returns the mission id or nil, why.
-- args: hunt { target = groupId }, trade { siteId, goods = "ammo" | "gun" | "goodwill" },
-- patrolArea { area = { x1, y1, x2, y2 }, hours = up to area.hours }; any: baseId (only residents of that base),
-- scheduleId (the routine that sent them, Schedule.lua), backBy + roster (a roster trip, Roster.tripTick: the world hour
-- its last shift ends and its rosterTrips key; the turn-around rule M.turn applies, an area patrol runs to backBy less
-- turn.areaBefore, at most area.rosterHours).
-- who: { key, faction, admin } (a routine runs as the player who made it, online or not).
function M.startAs(who, kind, uids, args)
    args = type(args) == "table" and args or {}
    if not (kind == "scavenge" or kind == "patrol" or kind == "escort" or kind == "hunt" or kind == "trade" or kind == "patrolArea") then
        return nil, "unknown_mission"
    end
    local reg = actors()
    if reg == nil or type(uids) ~= "table" or #uids == 0 then return nil, "nobody" end
    local base, members, companions = nil, {}, 0
    for _, uid in ipairs(uids) do
        local record = reg.read(uid)
        local resident = R.residentOf(record)
        local b = resident and B().base(resident.baseId)
        -- (an A-Life 1.5 companion goes where the player who has them goes: never on our trips, J.alifeCompanion)
        local companion = resident ~= nil and J.alifeCompanion(record.memory)
        if companion then companions = companions + 1 end
        if b and not companion and (base == nil or b.id == base.id) and (args.baseId == nil or b.id == args.baseId)
                and record.memory.jimmyMission == nil and record.lifecycle ~= "dead" then
            base = b
            members[#members + 1] = record
        end
    end
    if #members == 0 and companions > 0 then return nil, "companion" end
    if base == nil or #members == 0 then return nil, "nobody_free" end
    if not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    while #members > M.party do table.remove(members) end
    local target, why = prepare(kind, base, who, args)
    if target == nil then return nil, why end
    local data, hours = M.data(), J.worldHours()
    data.seq = data.seq + 1
    local id = "mission:" .. tostring(data.seq)
    local backBy = tonumber(args.backBy)
    local m = { id = id, kind = kind, baseId = base.id, members = {}, departed = {}, snapshots = {}, startedHours = hours, by = who.key,
        scheduleId = args.scheduleId, backBy = backBy, roster = backBy ~= nil and args.roster or nil }
    if kind == "escort" then
        m.phase = "escort"
        m.untilHours = hours + M.escortHours
    elseif kind == "patrolArea" then
        m.phase, m.area, m.waypoints = "patrolling", target, M.waypoints(target)
        if backBy ~= nil then
            m.untilHours = hours + math.min(M.area.rosterHours, math.max(1, backBy - M.turn.areaBefore - hours))
        else
            m.untilHours = hours + math.min(M.area.hours, math.max(1, tonumber(args.hours) or M.area.hours))
        end
        m.step, m.stepAt = {}, {}
    else
        if kind == "hunt" or kind == "trade" then m.target = target end
        local exit, nodeId = M.exitFor(base)
        if exit == nil then return nil, "no_areas" end
        m.phase, m.exit, m.exitNode = "leaving", exit, nodeId
    end
    for _, record in ipairs(members) do
        local ok = reg.update(record.uid, record.revision, function(r)
            r.memory.jimmyMission = { id = id, kind = kind }
            -- (a sleeper sent out wakes: the watches' sleep tick sees only those at home, and Needs rests by a live block)
            r.memory.jimmyDay = nil
            if kind == "escort" then
                r.memory.jimmyOrder = { kind = "follow", player = who.key, untilHours = m.untilHours, source = "mission" }
            elseif kind == "patrolArea" then
                local wp = m.waypoints[((#m.members * 2) % #m.waypoints) + 1]
                r.memory.holdPost = false
                r.memory.garrisonBounds = nil
                r.memory.jimmyTarget, r.memory.jimmyTargetHold = { x = wp.x, y = wp.y, z = 0 }, false
            else
                r.memory.garrisonPost = { x = m.exit.x + 0.5, y = m.exit.y + 0.5, z = 0 }
                r.memory.home = { x = m.exit.x + 0.5, y = m.exit.y + 0.5, z = 0 }
                r.memory.holdPost = false
                r.memory.garrisonBounds = nil   -- the exit is outside the base; A-Life would clamp them inside
                r.memory.jimmyTarget, r.memory.jimmyTargetHold = { x = m.exit.x, y = m.exit.y, z = 0 }, false
            end
        end) ~= nil
        if ok then
            if kind == "patrolArea" then m.step[record.uid], m.stepAt[record.uid] = ((#m.members * 2) % #m.waypoints) + 1, hours end
            m.members[#m.members + 1] = record.uid
        end
    end
    if #m.members == 0 then return nil, "busy" end
    if kind == "trade" and R.stores then R.stores.addSupplies(base.id, -M.trade.cost) end
    data.list[id] = m
    M.metrics.started = M.metrics.started + 1
    J.log(string.format("missions: %s sent %d from %s on a %s mission (%s)", tostring(who.key), #m.members, base.id, kind, id))
    J.emit("missionStarted", { id = id, baseId = base.id, kind = kind, count = #m.members, scheduleId = m.scheduleId, roster = m.roster, backBy = m.backBy })
    return id
end

-- When a party that has just departed (world hour `hours`) is due to turn for home. A roster trip (m.backBy) turns at
-- M.turn.at of the time left, never before M.turn.min hours out; off the map without a squad (abstract: no travel) it is
-- back at backBy itself. Any other trip rolls its kind's length (M.trips). Called back already: now.
function M.dueBack(m, hours, abstract)
    if m.recalled then return hours end
    local backBy = tonumber(m.backBy)
    if backBy ~= nil then
        if abstract then return math.max(hours, backBy) end
        return hours + math.max(M.turn.min, M.turn.at * (backBy - hours))
    end
    local trip = M.trips[m.kind] or M.trips.patrol
    return hours + roll(trip[1], trip[2])
end

-- The arrival line of a roster trip (the Full test reads the hour each party is back against the hour it was due by, to
-- tune M.turn): "missions: roster trip <key> (<id>) back at <hour>, due by <hour>: <n> h early / late".
-- clockText: an hour of the clock (any number of days on) as "hh:mm". clockAt: the clock a world hour reads, from the
-- clock now (nowH, tod: read when nil). A world hour is not a time of day: the game counts world hours from 07:00 of the
-- first day (GameTime.getWorldAgeHours: nights survived x 24, plus the hours since 07:00), so "22:00" read straight off a
-- world hour came out 7 hours early.
function M.clockText(h)
    local minutes = math.floor(J.mod(tonumber(h) or 0, 24) * 60 + 0.5)
    return string.format("%02d:%02d", math.floor(minutes / 60) % 24, minutes % 60)
end
function M.clockAt(h, nowH, tod)
    nowH = tonumber(nowH) or J.worldHours()
    tod = tonumber(tod) or J.timeOfDay()
    if tod == nil then return M.clockText(h) end
    return M.clockText(tod + (tonumber(h) or nowH) - nowH)
end
function M.logArrival(m, hours)
    if m == nil or tonumber(m.backBy) == nil then return nil end
    local diff = hours - m.backBy
    local line = string.format("missions: roster trip %s (%s) back at %s, due by %s: %.1f h %s", tostring(m.roster), tostring(m.id),
        M.clockAt(hours), M.clockAt(m.backBy), math.abs(diff), diff > 0 and "late" or "early")
    J.log(line)
    return line
end

-- The world hour a party is due home, as the Schedule tab and the person panel say it (docs/schedule.md §2.12, S17b), or
-- nil: a roster trip by the end of its last shift (backBy: the turn-around is half-way, so they are home about then); an
-- area patrol when its walk ends; any other trip, once off the map, when it turns for home. An escort, and a party still
-- walking out on a trip of its own, have none yet.
function M.dueBy(m)
    if type(m) ~= "table" or m.recalled then return nil end
    if tonumber(m.backBy) ~= nil then return tonumber(m.backBy) end
    if m.kind == "patrolArea" then return tonumber(m.untilHours) end
    if m.phase == "out" then return tonumber(m.returnAt) end
    return nil
end

-- The world hour a party off the map counts its "back in ~N h" to (the where text, the Missions tab), or nil while it is
-- not off the map: a roster trip's due hour (M.dueBy: backBy), so the count and the due clock say the same; else when it
-- turns for home (returnAt; called back, now).
function M.backAt(m)
    if type(m) ~= "table" or m.phase ~= "out" then return nil end
    if tonumber(m.backBy) ~= nil and not m.recalled then return tonumber(m.backBy) end
    return tonumber(m.returnAt)
end

function M.start(player, kind, uids, args) return M.startAs(B().who(player), kind, uids, args) end

-- Back to their posts (clears the mission from anyone still here).
-- Takes mission `id` off one person's record (and the follow order an escort gave them). Returns the base they live at
-- (nil: no record, or not on that mission); false when the write failed (A-Life wrote the record first: the stale-mission
-- sweep, R.sweepMission, finishes it).
local function clearMember(uid, id)
    local reg = actors()
    local record = reg and reg.read(uid)
    if not (record and type(record.memory) == "table" and type(record.memory.jimmyMission) == "table" and record.memory.jimmyMission.id == id) then
        return nil
    end
    local done = reg.update(uid, record.revision, function(r)
        r.memory.jimmyMission = nil
        if type(r.memory.jimmyOrder) == "table" and r.memory.jimmyOrder.source == "mission" then r.memory.jimmyOrder = nil end
    end)
    if done == nil then
        J.log(string.format("missions: couldn't take %s off %s (record busy): the stale-mission sweep will", tostring(uid), tostring(id)))
        return false
    end
    local res = R.residentOf(done)
    return res and res.baseId or nil
end
M.clearMember = clearMember

local function release(m)
    local bases = { [m.baseId] = true }
    for _, uid in ipairs(m.members) do
        if M.leftSeen ~= nil then M.leftSeen[uid] = nil end   -- (an escort's left-behind count: M.escortCar)
        local baseId = clearMember(uid, m.id)
        if baseId then bases[baseId] = true end   -- (moved to another base since they left: re-laid out there)
    end
    M.data().list[m.id] = nil
    for baseId in pairs(bases) do R.reassign(baseId) end
end

-- Out of sight: take one leaving resident off the map (snapshot, then remove).
local function depart(m, record, players, hours)
    local reg = actors()
    local x, y = R.livePosition(record)
    if x == nil then return false end
    local late = hours - m.startedHours >= M.leaveTimeoutHours
    local clear = nearestPlayer(x, y, players) >= (late and M.lateClear or M.clearOfPlayers)
    if record.lifecycle == "active" then
        if not clear then return false end
        local spawn = ProjectALife.SpawnService
        if spawn == nil or type(spawn.dehydrate) ~= "function" or not pcall(spawn.dehydrate, record.uid, "jimmy_mission") then return false end
        record = reg.read(record.uid)
        if record == nil or record.lifecycle ~= "dormant" then return false end
    elseif record.lifecycle ~= "dormant" or not (clear or nearestPlayer(m.exit.x, m.exit.y, players) >= M.lateClear) then
        return false
    end
    if #A.pendingGifts(record.memory) > 0 then   -- a gift waiting to go in (Armory.pendGift): in now, or it's lost with the record
        local off
        local planned = A.planned(record)
        record = reg.update(record.uid, record.revision, function(r) off = A.settleGift(r.memory, planned) end)
        if record == nil then return false end
        A.overflow(record, off)
    end
    if R.tools ~= nil and R.tools.held(record) ~= nil then   -- (a tool from the stores stays at the base: Tools.lua)
        local res = R.residentOf(record)
        local home = res and J.BaseAreas.base(res.baseId)
        if home == nil or R.tools.lost(home, record) == nil then return false end
        record = reg.read(record.uid)
        if record == nil then return false end
    end
    if R.felling ~= nil and R.felling.loadOf(record) ~= nil then   -- (wood they carry goes into the base's pile: Felling.lua)
        local res = R.residentOf(record)
        local home = res and J.BaseAreas.base(res.baseId)
        if home == nil or R.felling.unload(home, record) == nil then return false end
        record = reg.read(record.uid)
        if record == nil then return false end
    end
    local snap = { uid = record.uid, profileId = record.profileId, factionId = record.factionId, activity = record.activity,
        intent = record.intent, memory = copy(record.memory), generation = record.generation }
    -- (a woodcutter's felling errand out past the bounds is the base's, not the trip's: Felling.lua)
    if R.felling ~= nil and R.felling.errands[record.uid] ~= nil then
        if snap.memory.jimmyJob == true then snap.memory.jimmyJob = nil end
        R.felling.errands[record.uid] = nil
    end
    if not reg.remove(record.uid, record.revision, "jimmy_mission") then return false end
    m.snapshots[#m.snapshots + 1] = snap
    m.departed[record.uid] = true
    return true
end
M.depart = depart

local function squadMembers(m)
    local members = {}
    for _, snap in ipairs(m.snapshots) do
        local memory = snap.memory or {}
        local state = type(memory.shellState) == "table" and memory.shellState or nil
        local health = state and tonumber(state.health) or 100
        if state and tonumber(state.maximumHealth) and state.maximumHealth > 0 then health = health * 100 / state.maximumHealth end
        members[#members + 1] = { profileId = snap.profileId, health = health, name = memory.name,
            identitySeed = seedOf(memory, snap.uid), shellState = copy(state) }
    end
    return members
end

-- Route the squad to node dest (task tagged key = mission id, so we know it's ours).
local function routeTo(m, q, hours, dest, key, label)
    local squads, graph = ledger(), roads()
    if graph == nil or type(graph.route) ~= "function" or dest == nil then return false end
    local nodes = type(graph.nodes) == "table" and graph.nodes or {}
    local from = (q.nodeId ~= nil and nodes[q.nodeId] ~= nil) and q.nodeId or (type(graph.nearest) == "function" and graph.nearest(q.x, q.y))
    if from == nil then return false end
    local route = from == dest and { from } or graph.route(from, dest)
    if type(route) ~= "table" or #route == 0 then return false end
    local legs = {}
    for index = 2, #route do legs[#legs + 1] = route[index] end
    return squads.update(q.id, q.revision, function(s)
        s.task = { kind = "travel", label = label, dest = dest, [key] = m.id, assignedHours = hours, untilHours = hours + 48 }
        s.route = legs
        s.legFrom = from
        s.legStartedHours = hours
        s.legHours = nil
        if #legs == 0 then s.nodeId = from; s.decisionDueHours = hours + 1 end
    end) ~= nil
end

-- Out to the target (hunt, trade): its nearest road node.
local function goOut(m, q, hours)
    local graph = roads()
    if m.destNode == nil and graph and type(graph.nearest) == "function" then m.destNode = graph.nearest(m.target.x, m.target.y) end
    return routeTo(m, q, hours, m.destNode, "jimmyOut", m.kind == "hunt" and "hunting" or "going to trade")
end

local function sendHome(m, q, hours)
    local squads, graph = ledger(), roads()
    if graph == nil or type(graph.route) ~= "function" then return false end
    local dest = m.exitNode or (type(graph.nearest) == "function" and graph.nearest(m.exit.x, m.exit.y)) or nil
    local nodes = type(graph.nodes) == "table" and graph.nodes or {}
    local from = (q.nodeId ~= nil and nodes[q.nodeId] ~= nil) and q.nodeId or (type(graph.nearest) == "function" and graph.nearest(q.x, q.y))
    if dest == nil or from == nil then return false end
    local route = from == dest and { from } or graph.route(from, dest)
    if type(route) ~= "table" or #route == 0 then return false end
    local legs = {}
    for index = 2, #route do legs[#legs + 1] = route[index] end
    return squads.update(q.id, q.revision, function(s)
        s.task = { kind = "travel", label = "heading home", dest = dest, jimmyMission = m.id, assignedHours = hours, untilHours = hours + 48 }
        s.route = legs
        s.legFrom = from
        s.legStartedHours = hours
        s.legHours = nil
        if #legs == 0 then s.nodeId = from; s.decisionDueHours = hours + 1 end
    end) ~= nil
end

-- Recreate the people of a mission at the exit point (they walk in to their posts), at the generation they left with
-- (J.createActor: made again at generation 0, A-Life's next spawns asked under names it had already used, and someone
-- who'd been brought on twice before the trip never came on again after one wake at home). A party out before 0.4.3
-- has no generation saved: the highest A-Life still remembers for them.
-- alive: identitySeed -> health percent (nil: everyone, as they left).
-- Returns how many came back, and { { snap, alive, why } } for each whose record couldn't be made (a retry takes `alive`
-- as given: their seed -> health, nil for everyone).
local function recreate(m, alive, hours)
    local back, failed = 0, {}
    for _, snap in ipairs(m.snapshots) do
        local memory = copy(snap.memory or {})
        local seed = seedOf(memory, snap.uid)
        local old = M.oldSeed(memory, snap.uid)
        if alive ~= nil and alive[seed] == nil and old ~= nil and alive[old] ~= nil then seed = old end
        if alive == nil or alive[seed] ~= nil then
            memory.jimmyMission = nil
            memory.dormantSinceHours = hours
            if alive ~= nil and type(memory.shellState) == "table" then
                memory.shellState.health = alive[seed] * (tonumber(memory.shellState.maximumHealth) or 100) / 100
            end
            local spec = { uid = snap.uid, operationId = "jimmy:mission:" .. tostring(snap.uid) .. ":" .. tostring(math.floor(hours * 100)),
                fingerprint = "jimmy:mission:" .. tostring(snap.uid), profileId = snap.profileId, factionId = snap.factionId,
                worldPosition = { x = m.exit.x + 0.5, y = m.exit.y + 0.5, z = 0 }, activity = snap.activity, intent = snap.intent, memory = memory }
            local ok, record, why = pcall(J.createActor, spec, snap.generation)
            if ok and record ~= nil then back = back + 1
            else
                failed[#failed + 1] = { snap = snap, alive = alive ~= nil and { [seed] = alive[seed] } or nil,
                    why = tostring(ok and (why or "no record") or record) }
            end
        end
    end
    return back, failed
end

-- Someone whose record couldn't be made at the exit isn't dead: they're kept, and made again on a later tick (the record is
-- gone from A-Life, ours is the only copy). Out of tries it's said to the base as "never came back", not as a death.
-- Every number is in docs/tuning.md ("Missions: coming home fails").
M.stranded = { retries = 3, everyHours = 0.25 }

local function nameOfSnap(snap)
    return J.nameOf({ memory = snap.memory or {}, profileId = snap.profileId }, "IGUI_ALJ_Missions_SomeoneName")
end

function M.strand(m, failed, hours, trip)
    for i, f in ipairs(failed or {}) do
        local list = M.data().stranded
        list[#list + 1] = { missionId = m.id, baseId = m.baseId, exit = { x = m.exit.x, y = m.exit.y }, snap = f.snap, alive = f.alive,
            tries = 1, dueHours = hours + M.stranded.everyHours, why = f.why, trip = i == 1 and trip or nil }
        J.log(string.format("missions: %s: couldn't bring %s back at the exit (%s); will try again", tostring(m.id), tostring(f.snap.uid), f.why))
    end
end

function M.retryStranded(hours)
    local list = M.data().stranded
    for i = #list, 1, -1 do
        local e = list[i]
        if hours >= (tonumber(e.dueHours) or 0) then
            local back, failed = recreate({ snapshots = { e.snap }, exit = e.exit }, e.alive, hours)
            local base = B().base(e.baseId)
            if back > 0 then
                table.remove(list, i)
                local name = nameOfSnap(e.snap)
                if base == nil then
                    -- (their base was deleted meanwhile: an ordinary NPC again, as when a crew leaves, not a resident of nowhere)
                    local record = actors().read(e.snap.uid)
                    if record ~= nil and type(R.free) == "function" then
                        pcall(R.free, record, "group:jimmy:gone:" .. tostring(e.snap.uid))
                    end
                elseif R.news then
                    local parts = {}
                    if e.trip then M.bringGoods(e.trip, { supplies = e.trip.supplies }, base, 1, function(part) parts[#parts + 1] = part end) end
                    if #parts > 0 then
                        local line = { J.keyed("IGUI_ALJ_Missions_LateBack", name, M.kindKeys[e.trip.kind] or tostring(e.trip.kind)) }
                        for _, part in ipairs(parts) do line[#line + 1] = part end
                        R.news.add(e.baseId, "IGUI_ALJ_News_MissionBack", { line }, true)
                    else
                        R.news.add(e.baseId, "IGUI_ALJ_News_MissionBackLate", { name }, true)
                    end
                end
                if base ~= nil then pcall(R.reassign, e.baseId) end
                J.log(string.format("missions: %s: %s came back at the exit on try %d%s", tostring(e.missionId), tostring(e.snap.uid), e.tries + 1,
                    base == nil and " (their base is gone: an ordinary NPC)" or ""))
            else
                e.tries = e.tries + 1
                e.why = failed[1] and failed[1].why or e.why
                if e.tries > M.stranded.retries then
                    table.remove(list, i)
                    M.metrics.stranded = (M.metrics.stranded or 0) + 1
                    if base ~= nil and R.news then R.news.add(e.baseId, "IGUI_ALJ_News_MissionNeverBack", { nameOfSnap(e.snap) }, true) end
                    J.log(string.format("missions: %s: gave up bringing %s back after %d tries (%s); not known to be dead",
                        tostring(e.missionId), tostring(e.snap.uid), e.tries, tostring(e.why)))
                    if e.trip then   -- (the trip's goods go with the next of that trip still being brought back, else they are lost)
                        local heir
                        for _, other in ipairs(list) do if other.missionId == e.missionId and other.trip == nil then heir = other break end end
                        if heir ~= nil then heir.trip = e.trip
                        else J.log(string.format("missions: %s: nobody of the trip came back: its goods are lost", tostring(e.missionId))) end
                    end
                else
                    e.dueHours = hours + M.stranded.everyHours
                end
            end
        end
    end
end

-- The party's dead: { { uid, name } } for everyone not in alive (identity seed -> health; nil: all of them). For Grief,
-- which never sees a death here (they left the base's list as they set out).
local function fallenOf(m, alive)
    local out = {}
    for _, snap in ipairs(m.snapshots) do
        local memory = snap.memory or {}
        -- (the seed they came back under, as recreate matches it: their own seed or the uid, else a party from before
        -- 0.4.1 under "jimmy:<uid>"; only "jimmy:<uid>" here mourned everyone with no identitySeed who came home)
        local seed, old = seedOf(memory, snap.uid), M.oldSeed(memory, snap.uid)
        if alive == nil or (alive[seed] == nil and (old == nil or alive[old] == nil)) then
            out[#out + 1] = { uid = snap.uid, name = J.nameOf({ memory = memory, profileId = snap.profileId }, J.t("IGUI_ALJ_Residents_OneOfThem")) }
        end
    end
    return out
end

-- ---------------------------------------------------------------- hunts and trades
-- Weapons for a base: into its weapon store when it has one (Manage puts them in when
-- the store is loaded), else the armory as before.
-- A scavenging haul: real items, rolled per person who came back (M.loot: { fullType, weight } by group,
-- lootEach items each). Queued on the base (Manage.deliverLoot puts them in a container).
M.loot = {
    food = { { "Base.TinnedBeans", 3 }, { "Base.CannedCorn", 2 }, { "Base.CannedPeas", 2 }, { "Base.CannedChili", 2 }, { "Base.TinnedSoup", 2 },
        { "Base.CannedCornedBeef", 1 }, { "Base.Crisps", 2 }, { "Base.Cereal", 1 }, { "Base.PopBottle", 2 } },
    medical = { { "Base.Bandage", 3 }, { "Base.AlcoholWipes", 2 }, { "Base.Pills", 1 }, { "Base.PillsVitamins", 1 }, { "Base.Disinfectant", 1 } },
    materials = { { "Base.Nails", 3 }, { "Base.Screws", 2 }, { "Base.DuctTape", 2 }, { "Base.ScrapMetal", 2 }, { "Base.Plank", 2 } },
}
M.lootGroups = { { "food", 6 }, { "medical", 2 }, { "materials", 2 } }
-- Each loot item's group, which is also the kind of store it goes to (StoreKinds: food, medical, materials).
M.lootKind = {}
for group, list in pairs(M.loot) do for _, e in ipairs(list) do M.lootKind[e[1]] = group end end
M.lootEach = { 2, 4 }

local function pick(list)
    local total = 0
    for _, e in ipairs(list) do total = total + e[2] end
    local r = roll(1, total)
    for _, e in ipairs(list) do r = r - e[2] if r <= 0 then return e[1] end end
    return list[1][1]
end

function M.rollLoot(back)
    local out = {}
    for _ = 1, back do
        for _ = 1, roll(M.lootEach[1], M.lootEach[2]) do out[#out + 1] = pick(M.loot[pick(M.lootGroups)]) end
    end
    return out
end

-- "3 Tinned Beans, 2 Bandage" (names from the game's scripts when it has them).
function M.lootText(items)
    local counts, order = {}, {}
    for _, t in ipairs(items) do
        if counts[t] == nil then counts[t] = 0 order[#order + 1] = t end
        counts[t] = counts[t] + 1
    end
    local parts = {}
    for _, t in ipairs(order) do
        local name
        if type(getScriptManager) == "function" then
            local okS, sm = pcall(getScriptManager)
            local _, item = J.call(okS and sm or nil, "FindItem", t)
            local _, display = J.call(item, "getDisplayName")
            name = display
        end
        parts[#parts + 1] = counts[t] .. " " .. tostring(name or (t:gsub("^Base%.", "")))
    end
    return table.concat(parts, ", ")
end

-- Does the game have this item? Unknown (no script manager, as in the offline tests) counts as yes.
function M.itemExists(fullType)
    if type(fullType) ~= "string" or fullType == "" then return false end
    if type(getScriptManager) ~= "function" then return true end
    local okS, sm = pcall(getScriptManager)
    if not okS or sm == nil then return true end
    local okF, item = J.call(sm, "FindItem", fullType)
    return not okF or item ~= nil
end

-- The guns this base's people carry, each type once (their weapons with a round we can read: GiftWorth.ammoOf), and
-- those in its armory that aren't theirs: two lists.
function M.baseGuns(base)
    local GW = J.GiftWorth
    local out, armory, seen = {}, {}, {}
    local into = out
    local function add(t)
        if type(t) == "string" and not seen[t] and GW and GW.ammoOf(t) ~= nil and M.itemExists(t) then seen[t] = true into[#into + 1] = t end
    end
    for _, record in ipairs(R.residents(base.id)) do
        local memory = type(record.memory) == "table" and record.memory or {}
        if type(memory.jimmyWeapon) == "table" then add(memory.jimmyWeapon.fullType) end
        local okOwn, own = pcall(A.ownWeapons, record)
        for _, w in ipairs(okOwn and type(own) == "table" and own or {}) do add(w.type) end
    end
    into = armory
    if base.siteId ~= nil then
        local okA, row = pcall(A.of, base.siteId)
        for _, gun in ipairs(okA and type(row) == "table" and row.guns or {}) do add(type(gun) == "table" and gun.t or gun) end
    end
    return out, armory
end

-- The gun a mission brings home for this base: the vanilla one it would be (`preferred`) when the game has it and the crew
-- carries its rounds; else one of the crew's own guns (so the rounds that come home fit it), else one from its armory, else
-- the preferred one if the game has it. nil: nothing usable (a mod that removed vanilla guns, and a crew with none).
function M.lootGunFor(base, preferred)
    local GW = J.GiftWorth
    local calibres = {}
    for _, c in ipairs(M.crewKeys(base)) do calibres[c] = true end
    local ammo = preferred ~= nil and M.itemExists(preferred) and GW and GW.ammoOf(preferred) or nil
    if preferred ~= nil and M.itemExists(preferred) and (ammo and calibres[ammo.key] or (ammo == nil and J.isEmpty(calibres))) then return preferred end
    local crew, armory = M.baseGuns(base)
    local guns = #crew > 0 and crew or armory
    if #guns > 0 then return guns[roll(1, #guns)] end
    if preferred ~= nil and M.itemExists(preferred) then return preferred end
    return nil
end

-- The loose-round types the crew's guns take.
function M.crewKeys(base)
    local out = {}
    local manage = R.manage
    if manage and type(manage.crewCalibres) == "function" then
        local ok, list = pcall(manage.crewCalibres, base)
        for _, c in ipairs(ok and type(list) == "table" and list or {}) do out[#out + 1] = c.t end
    end
    return out
end

function M.deliver(base, fullType)
    local stores = R.stores
    local stored = stores and stores.hasStore and stores.hasStore(base, "weapons") or #B().storesOf(base, "weapons") > 0
    if stored then   -- (a marked Weapons store, or quarters containers with every container in Quarters on)
        base.deliveries = type(base.deliveries) == "table" and base.deliveries or {}
        base.deliveries[#base.deliveries + 1] = fullType
        B().transmit()
    elseif base.siteId then
        A.addGun(base.siteId, fullType)
        pcall(A.assign, base.siteId)
    end
end

local function playerNear(x, y, players, radius)
    for _, p in ipairs(players) do if distance(p.x, p.y, x, y) <= radius then return true end end
    return false
end

local function healthOf(memory)
    local s = type(memory) == "table" and type(memory.shellState) == "table" and memory.shellState or nil
    if s == nil or tonumber(s.health) == nil then return 100 end
    local max = tonumber(s.maximumHealth) or 100
    return s.health * 100 / (max > 0 and max or 100)
end

-- The hunters: the squad's members (or, off the map, who left and hasn't fallen), with
-- the weapons they were given.
local function huntersOf(m, q)
    local weapons = {}
    for _, snap in ipairs(m.snapshots) do
        local memory = snap.memory or {}
        local weapon = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon.fullType or nil
        weapons[seedOf(memory, snap.uid)] = weapon
        local old = M.oldSeed(memory, snap.uid)
        if old ~= nil then weapons[old] = weapon end
    end
    local members = {}
    local source = q and q.members or squadMembers(m)
    for _, member in ipairs(source) do
        if not (m.lostSeeds or {})[member.identitySeed] then
            members[#members + 1] = { profileId = member.profileId, health = member.health, identitySeed = member.identitySeed,
                weapon = weapons[member.identitySeed] }
        end
    end
    return { members = members, morale = q and q.morale or 0.65 }
end
M.huntersOf = huntersOf

-- The fight. Returns true when it's settled (fought, or nothing to fight), false to wait.
function M.hunt(m, q, hours, players)
    local reg = actors()
    local t = m.target
    local here = q and { x = q.x, y = q.y } or { x = t.x, y = t.y }
    local crew, active = {}, false
    pcall(reg.each, function(record)
        local memory = type(record.memory) == "table" and record.memory or nil
        if memory and memory.groupId == t.groupId and record.lifecycle ~= "dead" then
            local x, y = J.xy(record.worldPosition)
            if x and distance(x, y, here.x, here.y) <= M.huntRules.radius then
                if record.lifecycle == "active" or playerNear(x, y, players, M.huntRules.playerKeepOut) then active = true end
                crew[#crew + 1] = { uid = record.uid, profileId = record.profileId, health = healthOf(memory), x = x, y = y,
                    identitySeed = memory.identitySeed, factionId = record.factionId }
            end
        end
    end)
    if #crew == 0 then
        m.result = { killed = 0, lost = 0, left = 0, missed = true }
        return true
    end
    if active then return false end   -- someone could see: wait (up to arriveWaitHours)
    local hunters = huntersOf(m, q)
    local defenders = { members = crew, morale = 0.65 }
    local killed, lost, fled = 0, {}, false
    for _ = 1, M.huntRules.rounds do
        if #hunters.members == 0 or #defenders.members == 0 then break end
        local round = Fight.round(hunters, defenders, 1)
        table.sort(defenders.members, function(a, b) return (a.health or 100) < (b.health or 100) end)
        for _ = 1, round.defenderCasualties do
            local dead = table.remove(defenders.members, 1)
            local fresh = dead and reg.read(dead.uid)
            if fresh and fresh.lifecycle == "dormant" and reg.remove(fresh.uid, fresh.revision, "jimmy_hunt") then
                killed = killed + 1
                J.emit("warDead", { x = dead.x, y = dead.y, factionId = dead.factionId, profileId = dead.profileId,
                    identitySeed = dead.identitySeed, squadName = t.name, hours = hours })
                J.emit("standingDeed", { key = m.by, factionId = dead.factionId, points = M.huntRules.standingPerKill, kind = "hunt",
                    x = dead.x, y = dead.y })
            end
        end
        for _ = 1, round.attackerCasualties do
            local gone = table.remove(hunters.members)
            if gone then lost[#lost + 1] = gone end
        end
        if not round.attackersWin then fled = true break end
    end
    m.lostSeeds = m.lostSeeds or {}
    for _, gone in ipairs(lost) do
        m.lostSeeds[gone.identitySeed or "?"] = true
        J.emit("warDead", { x = here.x, y = here.y, factionId = m.snapshots[1] and m.snapshots[1].factionId, profileId = gone.profileId,
            identitySeed = gone.identitySeed, squadName = "hunters", hours = hours })
    end
    if q and #lost > 0 then
        ledger().update(q.id, q.revision, function(s)
            local keep = {}
            for _, member in ipairs(s.members or {}) do if not m.lostSeeds[member.identitySeed or "?"] then keep[#keep + 1] = member end end
            s.members = keep
        end)
    end
    m.result = { killed = killed, lost = #lost, left = #defenders.members, fled = fled }
    M.metrics.hunted = M.metrics.hunted + 1
    J.log(string.format("missions: %s hunted %s: %d killed, %d lost, %d left%s", m.id, tostring(t.name), killed, #lost,
        #defenders.members, fled and " (driven off)" or ""))
    return true
end

-- At the target. Returns true when done there.
function M.arrive(m, q, hours, players)
    if m.kind == "hunt" then
        local settled = M.hunt(m, q, hours, players)
        if not settled then
            m.waitingSince = m.waitingSince or hours
            if hours - m.waitingSince < M.arriveWaitHours then return false end
            m.result = { killed = 0, lost = 0, left = 0, missed = true }
        end
    elseif m.kind == "trade" then
        local t = m.target
        m.result = { traded = true }
        J.emit("standingDeed", { key = m.by, factionId = t.factionId, points = M.trade.standing, kind = "trade", x = t.x, y = t.y,
            act = "mission_trade" })
        if t.goods == "goodwill" then
            J.emit("standingDeed", { key = m.by, factionId = t.factionId, points = math.floor(M.trade.cost * M.trade.goodwillPerSupply * t.rate + 0.5),
                kind = "trade", x = t.x, y = t.y })
        end
        M.metrics.traded = M.metrics.traded + 1
    end
    m.arrived = hours
    if not m.recalled then m.returnAt = hours + (M.stay[m.kind] or 1) end
    return true
end

-- Rounds brought home (scavenged, traded): real loose rounds of the crew's calibres for the Ammo store when the base has
-- one and a Weapons store that arms from it (Manage.storeRounds), else the armory's loose rounds as before. Returns the
-- news line's note of where they went, as a key (storeRounds says nil when they'd end up in the armory).
function M.bankRounds(base, rounds)
    if rounds <= 0 then return "" end
    local manage = R.manage
    local ok, stored = false, nil
    if manage and type(manage.storeRounds) == "function" then ok, stored = pcall(manage.storeRounds, base, rounds) end
    if ok and stored then return "IGUI_ALJ_Missions_RoundsStored" end
    if base.siteId then A.addAmmo(base.siteId, rounds) pcall(A.assign, base.siteId) end
    return "IGUI_ALJ_Missions_RoundsArmory"
end

-- What a trade brings home (only if someone makes it back), as keys (J.keyed).
local function tradeGoods(m, base)
    local t = m.target
    if t.goods == "ammo" then
        local rounds = math.floor(M.trade.cost * M.trade.roundsPerSupply * t.rate)
        return { J.keyed("IGUI_ALJ_Missions_Rounds", rounds), M.bankRounds(base, rounds) }
    elseif t.goods == "gun" then
        local gun = M.lootGunFor(base, M.trade.gun[t.label] or M.lootGun)
        if gun == nil then return "IGUI_ALJ_Missions_Goodwill" end
        M.deliver(base, gun)
        return J.keyed("IGUI_ALJ_Missions_AGun", (tostring(gun):gsub("^Base%.", "")))
    end
    return "IGUI_ALJ_Missions_Goodwill"
end

-- Called off before the squad could leave: everyone walks back in.
function M.bringBack(m, _, hours, why)
    local back, failed = recreate(m, nil, hours)
    M.strand(m, failed, hours)
    M.data().list[m.id] = nil
    M.data().recent[m.baseId] = J.keyed("IGUI_ALJ_Missions_PartyWhy", M.kindKeys[m.kind] or tostring(m.kind), tostring(why))
    R.reassign(m.baseId)
    J.log(string.format("missions: %s: %s; %d back%s", m.id, tostring(why), back, #failed > 0 and string.format(", %d not yet", #failed) or ""))
    return back
end

-- What a trip brings home for `back` people who made it (add(part) puts each piece in the news line): a scavenging haul, a
-- trade's goods. m needs kind, startSupplies, target and result (a stranded entry keeps them as its `trip`); q.supplies is
-- what the squad carried back. pending: nobody is home yet but someone is still being brought back (M.strand), so the
-- goods wait for them.
function M.bringGoods(m, q, base, back, add, pending)
    if m.kind == "scavenge" and back > 0 and base and base.siteId then
        local supplies = math.max((tonumber(q.supplies) or 0) - (tonumber(m.startSupplies) or 0), back * M.minSuppliesEach)
        local rounds, guns = 0, 0
        for _ = 1, back do
            rounds = rounds + roll(M.roundsEach[1], M.roundsEach[2])
            if roll(1, 100) <= M.gunChanceEach * 100 then guns = guns + 1 end
        end
        if R.stores then R.stores.addSupplies(base.id, supplies) end
        local banked = M.bankRounds(base, rounds)   -- (before the guns: an armory gun takes its rounds as it's delivered)
        local brought = 0
        for _ = 1, guns do
            local gun = M.lootGunFor(base, M.lootGun)
            if gun ~= nil then M.deliver(base, gun) brought = brought + 1 end
        end
        guns = brought
        add(J.keyed("IGUI_ALJ_Missions_Scavenged", math.floor(supplies), rounds)) add(banked)
        if guns > 0 then add(J.keyed("IGUI_ALJ_Missions_GunsSuffix", guns)) end
        local items = M.rollLoot(back)
        if #items > 0 then
            base.lootDeliveries = type(base.lootDeliveries) == "table" and base.lootDeliveries or {}
            for _, t in ipairs(items) do base.lootDeliveries[#base.lootDeliveries + 1] = t end
            add(J.keyed("IGUI_ALJ_Missions_Brought", M.lootText(items)))
            if R.manage then pcall(R.manage.deliverLoot, base) end
        end
    end
    if m.kind == "trade" and m.result and base then
        if back > 0 then add(J.keyed("IGUI_ALJ_Missions_Traded", tostring(m.target.name), tradeGoods(m, base)))
        else add(pending and "IGUI_ALJ_Missions_GoodsPending" or "IGUI_ALJ_Missions_GoodsLost") end
    elseif m.kind == "trade" and base then
        add("IGUI_ALJ_Missions_NeverReached")
    end
end

-- The squad is back at the road by the base: the survivors walk in.
function M.returnHome(m, q, hours)
    local squads = ledger()
    local base = B().base(m.baseId)
    local alive = {}
    for _, member in ipairs(q.members or {}) do
        if member.identitySeed ~= nil then alive[member.identitySeed] = tonumber(member.health) or 100 end
    end
    local back, failed = recreate(m, alive, hours)
    -- (nobody home yet: what the trip brought waits on the first person still being brought back, and goes in with them)
    local trip
    if back == 0 and #failed > 0 and (m.kind == "scavenge" or (m.kind == "trade" and m.result)) then
        trip = { id = m.id, baseId = m.baseId, kind = m.kind, startSupplies = m.startSupplies, target = m.target, result = m.result,
            supplies = tonumber(q.supplies) or 0 }
    end
    M.strand(m, failed, hours, trip)
    local died = #m.snapshots - back - #failed   -- (someone whose record couldn't be made isn't counted dead: M.strand keeps trying)
    -- (the line goes as keys, J.keyed: the news and the faction window word it in each player's language)
    local line = { J.keyed("IGUI_ALJ_Missions_BackFrom", back, M.kindKeys[m.kind] or tostring(m.kind)) }
    local function add(part) line[#line + 1] = part end
    if died > 0 then add(J.keyed("IGUI_ALJ_Missions_LostSuffix", died)) end
    if #failed > 0 then add(J.keyed("IGUI_ALJ_Missions_NotBackYetSuffix", #failed)) end
    M.bringGoods(m, q, base, back, add, #failed > 0)
    if m.kind == "hunt" and m.result then
        local r = m.result
        if r.missed then add(J.keyed("IGUI_ALJ_Missions_HuntMissed", tostring(m.target.name)))
        else
            add(J.keyed("IGUI_ALJ_Missions_HuntResult", tostring(m.target.name), r.killed, r.left))
            if r.fled then add("IGUI_ALJ_Missions_HuntFled") end
        end
    end
    if q.id ~= nil and not squads.remove(q.id, q.revision, "jimmy_mission_back") then
        -- (a squad left in the ledger would come back on the map as a copy of everyone just recreated)
        local again = squads.read(q.id)
        if again ~= nil then squads.remove(again.id, again.revision, "jimmy_mission_back") end
    end
    M.data().list[m.id] = nil
    M.data().recent[m.baseId] = line
    M.metrics.returned = M.metrics.returned + 1
    M.metrics.died = M.metrics.died + died
    if base then R.reassign(base.id) end
    J.log(string.format("missions: %s (%s): %s", m.id, tostring(m.baseId), J.shown(line)))
    M.logArrival(m, hours)
    local fallen, stranded = {}, {}
    for _, f in ipairs(failed) do stranded[f.snap.uid] = true end
    for _, one in ipairs(fallenOf(m, alive)) do if not stranded[one.uid] then fallen[#fallen + 1] = one end end
    J.emit("missionReturned", { id = m.id, baseId = m.baseId, count = back, died = died, kind = m.kind, line = line, fallen = fallen })
    return back
end

-- Who of a party on the map is alive, as A-Life's release reads it (RenderProtocol): a member on the map by their body,
-- one not on yet by the squad's list (members and renderedUids go by index); none of their bodies there at all is
-- A-Life's stale case, everyone as the squad has them. { { identitySeed, health percent } }.
local function aliveOnMap(q)
    local reg, alive = actors(), {}
    local uids = type(q.renderedUids) == "table" and q.renderedUids or {}
    local present = false
    for _, uid in ipairs(uids) do if reg.read(uid) ~= nil then present = true break end end
    if not present then uids = {} end
    for index, member in ipairs(q.members or {}) do
        local uid = uids[index]
        local record = uid ~= nil and reg.read(uid) or nil
        if uid == nil or (record ~= nil and record.lifecycle ~= "dead") then
            local memory = record and type(record.memory) == "table" and record.memory or {}
            local state = type(memory.shellState) == "table" and memory.shellState or member.shellState
            local health = type(state) == "table" and tonumber(state.health) or tonumber(member.health) or 100
            if type(state) == "table" and tonumber(state.maximumHealth) and state.maximumHealth > 0 then health = health * 100 / state.maximumHealth end
            alive[#alive + 1] = { identitySeed = memory.identitySeed or member.identitySeed, health = health }
        end
    end
    return alive
end

-- How far from the exit a party on the map counts as home: A-Life's release radius (it keeps a squad on the map while a
-- player is that near) plus twice the exit's distance past the base (a player anywhere at the base).
function M.homeReach()
    local render = ProjectALife and ProjectALife.RenderProtocol
    local settings = render and type(render.settings) == "table" and render.settings or {}
    return (tonumber(settings.releaseRadius) or 120) + 2 * M.exitBeyond
end

local function putAway(spawn, uid)
    if spawn == nil or type(spawn.dehydrate) ~= "function" then return false end
    local ok, done = pcall(spawn.dehydrate, uid, "jimmy_mission")
    return ok and done == true
end

-- A-Life puts a squad on the map while a player is within its render radius (its simulation radius, 60-80 tiles) and
-- takes it off again only when every player is 40 tiles further (RenderProtocol.tick, shouldRelease). A trip ends off
-- the map, at the road by the base, which is inside that radius for a player at home: a party coming home to a base its
-- player never left stayed on the map by the road for good ("back in ~0 h"), and a call back, which only brings the
-- time forward, waited the same way. Due, on the map and near home: once no player is near any of them (whoever's near
-- once they're overdue), their bodies come off the map the way A-Life's own release does it and the trip ends as at
-- the road. Met further out, A-Life lets them go when the player does and they travel on home. Returns true when it ended.
function M.homeOnMap(m, q, hours, players)
    local reg, spawn = actors(), ProjectALife.SpawnService
    local uids = type(q.renderedUids) == "table" and q.renderedUids or {}
    if type(m.onMapAlive) ~= "table" then
        if q.releasePending ~= nil or q.stagePending ~= nil then return false end   -- (A-Life is mid-way: its next pass settles it)
        local due = tonumber(m.returnAt) or hours
        local overdue = hours - due > M.overdueHours
        local clear = hours - due >= M.leaveTimeoutHours and M.lateClear or M.clearOfPlayers
        local reach = M.homeReach()
        local home = overdue or (tonumber(q.x) ~= nil and distance(q.x, q.y, m.exit.x, m.exit.y) <= reach)
        for _, uid in ipairs(uids) do
            local record = reg.read(uid)
            if record ~= nil and record.lifecycle == "spawning" then return false end
            if record ~= nil and record.lifecycle == "active" then
                local x, y = R.livePosition(record)
                if x == nil or (not overdue and nearestPlayer(x, y, players) < clear) then return false end
                home = home or distance(x, y, m.exit.x, m.exit.y) <= reach
            end
        end
        if not home then return false end
        -- Every body off the map before anything is removed (A-Life's order): one that fails leaves the rest to A-Life's
        -- own release, which reads a body put away as well as one still on. Then who's alive, with the health their
        -- bodies were put away with (dehydrate saves it; before that their memory has the staging copy).
        for _, uid in ipairs(uids) do
            local record = reg.read(uid)
            if record ~= nil and record.lifecycle == "active" and not putAway(spawn, uid) then return false end
        end
        m.onMapAlive = aliveOnMap(q)
    end
    -- From here the trip ends whatever A-Life does with the squad meanwhile (M.tick comes back here first).
    for _, uid in ipairs(uids) do
        local record = reg.read(uid)
        if record ~= nil and record.lifecycle == "active" then   -- (brought on again between tries)
            if not putAway(spawn, uid) then return false end
            record = reg.read(uid)
        end
        if record ~= nil then
            if record.lifecycle ~= "dormant" and record.lifecycle ~= "dead" then return false end
            if record.lifecycle ~= "dead" then pcall(M.learnFrom, record.memory) end   -- (before returnHome makes them again)
            local ok, removed = pcall(reg.remove, uid, record.revision, "jimmy_mission")
            if not ok or not removed then return false end
        end
    end
    if m.target and not m.arrived then
        m.arrived = hours
        if m.kind == "hunt" then m.result = m.result or { killed = 0, lost = 0, left = 0, missed = true } end
    end
    local fresh = q.id ~= nil and ledger().read(q.id) or nil
    J.log(string.format("missions: %s: A-Life had the party on the map (%s) when they were due home; brought in off the map",
        tostring(m.id), tostring(q.state)))
    M.metrics.onMapHome = (M.metrics.onMapHome or 0) + 1
    M.returnHome(m, { id = fresh and fresh.id, revision = fresh and fresh.revision, members = m.onMapAlive,
        supplies = fresh and fresh.supplies or q.supplies }, hours)
    return true
end

-- A trip without a squad is over: roll who comes back, how hurt, and what they bring.
function M.returnAbstract(m, hours)
    local risk = M.risk[m.kind] or { die = 0, hurt = 0 }
    local alive = {}
    for _, snap in ipairs(m.snapshots) do
        local memory = snap.memory or {}
        local seed = seedOf(memory, snap.uid)
        local old = M.oldSeed(memory, snap.uid)
        local state = type(memory.shellState) == "table" and memory.shellState or nil
        local health = 100
        if state and tonumber(state.health) and tonumber(state.maximumHealth) and state.maximumHealth > 0 then
            health = state.health * 100 / state.maximumHealth
        end
        local lost = m.lostSeeds or {}
        if not (lost[seed] or (old ~= nil and lost[old])) and roll(1, 1000) > risk.die * 1000 then
            if roll(1, 1000) <= risk.hurt * 1000 then health = math.max(10, health - roll(10, M.hurtMax)) end
            alive[seed] = health
        end
    end
    local q = { members = {}, supplies = 0 }
    for seed, health in pairs(alive) do q.members[#q.members + 1] = { identitySeed = seed, health = health } end
    local n = #q.members
    q.supplies = (tonumber(m.startSupplies) or 0)
    if m.kind == "scavenge" then
        for _ = 1, n do q.supplies = q.supplies + roll(M.suppliesEach[1], M.suppliesEach[2]) end
    end
    return M.returnHome(m, q, hours)
end

-- The base has no crew any more: anyone out carries on as an ordinary squad.
function M.orphan(baseId)
    local squads = ledger()
    for _, e in ipairs(M.data().stranded) do   -- (retried later as ordinary NPCs: M.retryStranded sees the base is gone)
        if e.baseId == baseId then
            J.log(string.format("missions: %s: %s is still being brought back and their base is gone: they will come back as an ordinary NPC",
                tostring(e.missionId), tostring(e.snap.uid)))
        end
    end
    for id, m in pairs(M.data().list) do
        if m.baseId == baseId then
            for _, uid in ipairs(m.members or {}) do   -- (anyone still on the map: off it, laid out again where they live now)
                local home = clearMember(uid, m.id)
                if home and R.postsDirty then R.postsDirty[home] = true end
            end
            if m.squadId and squads then
                local q = squads.read(m.squadId)
                if q then squads.update(q.id, q.revision, function(s)
                    s.homeOutpostId = nil
                    s.task = { kind = "idle", label = "idle" }
                    s.route = {}
                end) end
            end
            M.data().list[id] = nil
        end
    end
end

-- Call back: escort / leaving -> back to posts now; out -> head home now.
-- uid: the person it was asked for. A mission that is over but still on their record (its entry gone: their base emptied, a
-- write lost) is taken off them here, so Call back always ends it.
function M.recall(player, id, uid)
    local m = M.data().list[id]
    if m == nil then return M.recallStale(player, id, uid) end
    local who = B().who(player)
    local base = B().base(m.baseId)
    if base == nil or not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    if m.phase == "out" then   -- squad or not
        local now = J.worldHours()
        m.returnAt, m.recalled = math.min(tonumber(m.returnAt) or now, now), true   -- (already due: how late they are counts on)
        if m.target and not m.arrived then m.arrived = m.returnAt end
        return true
    end
    if m.phase == "leaving" and #m.snapshots > 0 then
        -- Those still walking out turn round; those already gone come straight back.
        local reg, gone = actors(), {}
        for _, uid in ipairs(m.members) do
            if m.departed[uid] then gone[#gone + 1] = uid
            else
                local record = reg.read(uid)
                if record then reg.update(uid, record.revision, function(r) r.memory.jimmyMission = nil end) end
            end
        end
        m.members, m.recalled = gone, true
        R.reassign(m.baseId)
        return true
    end
    release(m)
    return true
end

-- Call back on a mission that is over: if it is still on their record and the caller runs their base, it comes off now.
function M.recallStale(player, id, uid)
    local reg = actors()
    local record = uid ~= nil and reg and reg.read(uid) or nil
    local mission = record and type(record.memory) == "table" and record.memory.jimmyMission or nil
    if type(mission) ~= "table" or mission.id ~= id then return nil, "no_mission" end
    local res = R.residentOf(record)
    local base = res and B().base(res.baseId)
    local who = B().who(player)
    if base == nil or not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    local baseId = clearMember(uid, id)
    if not baseId then return nil, "busy" end
    J.log(string.format("missions: %s called back %s from %s, which was over: back to their spot", tostring(who.key), tostring(uid), tostring(id)))
    R.reassign(baseId)
    return true
end

-- One person off an escort (to take an order of their own where they are, Residents/TalkOrders' Wait here): the others go
-- on escorting; the escort ends once nobody is left on it. Nobody is sent back to a post (the caller gives them their order).
function M.leave(player, id, uid)
    local m = M.data().list[id]
    if m == nil or m.phase ~= "escort" then return nil, "no_mission" end
    local who = B().who(player)
    local base = B().base(m.baseId)
    if base == nil or not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    local kept, found = {}, false
    for _, u in ipairs(m.members) do
        if u == uid then found = true else kept[#kept + 1] = u end
    end
    if not found then return nil, "not_on_it" end
    local reg = actors()
    local record = reg.read(uid)
    if record and type(record.memory) == "table" and type(record.memory.jimmyMission) == "table" and record.memory.jimmyMission.id == m.id then
        reg.update(uid, record.revision, function(r)
            r.memory.jimmyMission = nil
            if type(r.memory.jimmyOrder) == "table" and r.memory.jimmyOrder.source == "mission" then r.memory.jimmyOrder = nil end
        end)
    end
    m.members = kept
    if #kept == 0 then M.data().list[m.id] = nil end
    return true
end

-- Area patrol: each walks the waypoints in turn (the resident walking code gets them
-- there); off screen they move on every stepHours. Over: back to their posts.
function M.patrolTick(m, hours)
    if hours >= (tonumber(m.untilHours) or 0) then
        M.data().recent[m.baseId] = J.keyed("IGUI_ALJ_Missions_BackFromArea", #m.members)
        M.logArrival(m, hours)
        release(m)
        return
    end
    local reg = actors()
    for _, uid in ipairs(m.members) do
        local record = reg.read(uid)
        if record and record.lifecycle ~= "dead" then
            local i = tonumber(m.step[uid]) or 1
            local wp = m.waypoints[i]
            local x, y = R.livePosition(record)
            local there = x ~= nil and distance(x, y, wp.x + 0.5, wp.y + 0.5) <= M.area.near
            local waited = record.lifecycle ~= "active" and hours - (tonumber(m.stepAt[uid]) or hours) >= M.area.stepHours
            local walk = R.walking and R.walking[uid]
            local stuck = record.lifecycle == "active" and type(walk) == "table" and (tonumber(walk.stuck) or 0) >= M.area.stuckTicks
            if there or waited or stuck then
                if stuck then walk.stuck = 0 end
                i = i % #m.waypoints + 1
                m.step[uid], m.stepAt[uid] = i, hours
                wp = m.waypoints[i]
            end
            local t = record.memory.jimmyTarget
            if type(t) ~= "table" or t.x ~= wp.x or t.y ~= wp.y then
                reg.update(uid, record.revision, function(r)
                    r.memory.jimmyTarget, r.memory.jimmyTargetHold = { x = wp.x, y = wp.y, z = 0 }, false
                    r.memory.holdPost = false
                    r.memory.garrisonBounds = nil
                end)
            end
        end
    end
end

-- An escort can't follow a car on foot: A-Life stores a body 90+ tiles from every player and brings it back within 60, with
-- no catching up, so one that chases a car is gone from the map. With A-Life 1.5's seating call (J.EscortRide.on) an escort
-- gets into the player's vehicle on their own machine (Residents/EscortRide.lua) and says so in memory.jimmyRide; here,
-- one that isn't seated in it once it drives off (faster than M.leftKmh) was left behind: seen so on M.leftChecks checks in
-- a row (the first within follow reach of the player; a seated escort's report can lag a check), they stop following and
-- wait where they stand. Without the seating call, each escort within follow reach waits as soon as the player is in a
-- vehicle. The wait is a hold order with the escort's own end time, source "mission": Call back or the talk "That's all"
-- still end it, as for any escort. Said to the player about those held only. Not those still stored at the base, or a
-- radio call's helpers before their travel time is up: they haven't left, and a hold anchored where they are would walk
-- them back. Polled each minute, so someone who arrives while the player is still driving is held then. Returns how many
-- were held.
M.leftKmh = 5
M.leftChecks = 2
M.leftSeen = M.leftSeen or {}

function M.rides()
    return type(J.EscortRide) == "table" and type(J.EscortRide.on) == "function" and J.EscortRide.on() == true
end

-- Seated in that vehicle, by their own machine's word.
function M.seatedIn(record, carId)
    local ride = type(record.memory) == "table" and record.memory.jimmyRide or nil
    return carId ~= nil and type(ride) == "table" and tonumber(ride.car) == carId
end

function M.escortCar(m, hours)
    local radio = type(m.radio) == "table" and m.radio or nil
    if radio ~= nil and hours < (tonumber(radio.etaH) or 0) then return 0 end
    local player = J.playerByKey(m.by)
    local vehicle = nil
    if player ~= nil then
        local okV, v = J.call(player, "getVehicle")
        if okV then vehicle = v end
    end
    if vehicle == nil then
        for _, uid in ipairs(m.members) do M.leftSeen[uid] = nil end
        return 0
    end
    local rides = M.rides()
    local _, carId = J.call(vehicle, "getId")
    carId = tonumber(carId)
    local _, kmh = J.call(vehicle, "getCurrentSpeedKmHour")
    local moving = (tonumber(kmh) or 0) > M.leftKmh   -- (forward: a turn in reverse isn't driving off)
    local reg, names = actors(), {}
    for _, uid in ipairs(m.members) do
        local record = reg.read(uid)
        local o = record and type(record.memory) == "table" and record.memory.jimmyOrder or nil
        local held = false
        if type(o) == "table" and o.kind == "follow" and o.source == "mission" and record.lifecycle == "active" then
            local x, y, z = R.livePosition(record)
            local left
            if not rides then
                left = x ~= nil and R.followAnchor(o, x, y) ~= nil
            elseif x == nil or M.seatedIn(record, carId) then
                M.leftSeen[uid] = nil
            elseif not moving then
                -- (stopped: one in reach and not in it is counted from 0, so the first check after it drives off counts
                -- however far it got by then)
                M.leftSeen[uid] = R.followAnchor(o, x, y) ~= nil and 0 or nil
            else
                local seen = M.leftSeen[uid]
                if seen == nil and R.followAnchor(o, x, y) ~= nil then seen = 0 end
                if seen ~= nil then
                    seen = seen + 1
                    left = seen >= M.leftChecks
                    M.leftSeen[uid] = seen
                end
            end
            if left then
                local anchor = { x = x, y = y, z = z or 0 }
                local done = reg.update(uid, record.revision, function(r)
                    r.memory.jimmyOrder = { kind = "hold", player = m.by, untilHours = m.untilHours, anchor = anchor, source = "mission" }
                end)
                if done ~= nil then names[#names + 1] = J.nameOf(done, "IGUI_ALJ_Missions_SomeoneName") held = true end
            end
        end
        -- (the count goes once they're held, or off an escort's follow; a hold refused by A-Life's revision check keeps it
        -- for the next minute)
        if held or not (type(o) == "table" and o.kind == "follow" and o.source == "mission") then M.leftSeen[uid] = nil end
    end
    if #names == 0 then return 0 end
    J.notice(player, "IGUI_ALJ_Missions_EscortCar", table.concat(names, ", "))
    J.log(string.format("missions: %s: %s drove off: %d escort(s) wait where they stand", tostring(m.id), tostring(m.by), #names))
    return #names
end

function M.tick(hours)
    local reg, squads = actors(), ledger()
    if reg == nil or squads == nil then return end
    local players = playerPositions()
    M.retryStranded(hours)
    for id, m in pairs(M.data().list) do
        local base = B().base(m.baseId)
        if base == nil or base.siteId == nil then
            M.orphan(m.baseId)
        elseif m.phase == "escort" then
            if hours >= (tonumber(m.untilHours) or 0) then release(m) else M.escortCar(m, hours) end
        elseif m.phase == "leaving" then
            local waiting = 0
            for _, uid in ipairs(m.members) do
                if not m.departed[uid] then
                    local record = reg.read(uid)
                    if record and record.lifecycle ~= "dead" and not depart(m, record, players, hours) then waiting = waiting + 1 end
                end
            end
            if waiting == 0 then
                if #m.snapshots == 0 then
                    M.data().list[id] = nil
                else
                    local members = squadMembers(m)
                    local names = { scavenge = "IGUI_ALJ_Missions_SquadScavengers", patrol = "IGUI_ALJ_Missions_SquadPatrol", hunt = "IGUI_ALJ_Missions_SquadHunters", trade = "IGUI_ALJ_Missions_SquadTraders" }
                    local q = squads.create({ name = J.t(names[m.kind] or "IGUI_ALJ_Missions_SquadParty", base.name),
                        factionId = m.snapshots[1].factionId, x = m.exit.x, y = m.exit.y, nodeId = m.exitNode, homeNodeId = m.exitNode,
                        homeOutpostId = base.siteId, members = members, supplies = M.startSupplies[m.kind],
                        decisionDueHours = hours, foundedHours = hours })
                    if q == nil then
                        -- A-Life's squad list is full: the trip happens off the map without a squad
                        -- (same length, a rolled outcome), rather than not at all.
                        m.phase, m.abstract, m.departedHours = "out", true, hours
                        m.returnAt = M.dueBack(m, hours, true)
                        if m.target then m.arriveAt = hours + (m.returnAt - hours) / 2 end
                        M.metrics.departed = M.metrics.departed + 1
                        J.log(string.format("missions: %s left %s off the map (A-Life's squad list is full), back in about %d h",
                            id, base.id, math.floor(m.returnAt - hours)))
                    else
                        m.phase, m.squadId, m.departedHours = "out", q.id, hours
                        -- (A-Life 1.5 seeds a new squad's gear record as it's made, Evolution.onCreate; a party of ours keeps
                        -- none: Features/Ownership, whose step hook doesn't reach a squad A-Life isn't stepping)
                        if q.evo ~= nil and type(squads.update) == "function" then
                            squads.update(q.id, q.revision, function(s) s.evo = nil end)
                        end
                        m.startSupplies = tonumber(q.supplies) or M.startSupplies[m.kind]
                        m.returnAt = M.dueBack(m, hours, false)
                        if m.target and not m.recalled then
                            m.returnAt = hours + M.giveUpHours   -- set on arrival
                            goOut(m, squads.read(q.id), hours)
                        end
                        M.metrics.departed = M.metrics.departed + 1
                        J.log(string.format("missions: %s left %s as %s (%d), back in about %d h", id, base.id, q.id, #members, math.floor(m.returnAt - hours)))
                    end
                end
            end
        elseif m.phase == "patrolling" then
            M.patrolTick(m, hours)
        elseif m.phase == "out" and m.abstract then
            if m.target and not m.arrived and hours >= (tonumber(m.arriveAt) or 0) then
                if m.kind == "hunt" then
                    if not M.hunt(m, nil, hours, {}) then m.result = { killed = 0, lost = 0, left = 0, missed = true } end
                    m.arrived = hours
                else M.arrive(m, nil, hours, {}) end
                m.returnAt = math.max(tonumber(m.returnAt) or hours, hours)
            end
            if hours >= (tonumber(m.returnAt) or 0) and (m.arrived or not m.target) then M.returnAbstract(m, hours) end
        elseif m.phase == "out" then
            local q = squads.read(m.squadId)
            if type(m.onMapAlive) == "table" then
                M.homeOnMap(m, q or {}, hours, players)   -- (coming in off the map, half done: finished first)
            elseif q == nil or q.state == "wiped" then
                M.data().list[id] = nil
                M.data().recent[m.baseId] = J.keyed("IGUI_ALJ_Missions_NeverCameBack", M.kindKeys[m.kind] or tostring(m.kind), #m.snapshots)
                M.metrics.lost = M.metrics.lost + 1
                M.metrics.died = M.metrics.died + #m.snapshots
                J.log(string.format("missions: %s from %s never came back", id, m.baseId))
                J.emit("missionLost", { id = id, baseId = m.baseId, fallen = fallenOf(m, nil) })
            elseif q.state == "offline" and m.target and not m.arrived then
                local task = type(q.task) == "table" and q.task or {}
                if (type(q.route) ~= "table" or #q.route == 0) and m.destNode ~= nil and q.nodeId == m.destNode then
                    M.arrive(m, q, hours, players)
                elseif task.jimmyOut ~= id then
                    goOut(m, q, hours)   -- A-Life gave them something else to do
                end
                if not m.arrived and hours - (tonumber(m.departedHours) or hours) > M.giveUpHours then
                    m.arrived, m.returnAt, m.result = hours, hours, { killed = 0, lost = 0, left = 0, missed = true }
                end
            elseif q.state == "offline" then
                local task = type(q.task) == "table" and q.task or {}
                if task.jimmyMission == id then
                    if ((type(q.route) ~= "table" or #q.route == 0) and q.nodeId == task.dest)
                            or hours - (tonumber(m.returnAt) or hours) > M.overdueHours then
                        M.returnHome(m, q, hours)   -- (overdue: A-Life's travel stalled; they find their own way back)
                    end
                elseif hours >= (tonumber(m.returnAt) or 0) then
                    if not sendHome(m, q, hours) and hours - (tonumber(m.departedHours) or hours) > M.giveUpHours then
                        M.returnHome(m, q, hours)   -- no road home: they find their own way back
                    end
                end
            elseif (q.state == "rendered" or q.state == "staging") and hours >= (tonumber(m.returnAt) or 0) then
                M.homeOnMap(m, q, hours, players)
            end
        end
    end
end

-- The snapshot of someone away (their record is gone while the squad is out) and its mission, or nil.
function M.snapshotOf(uid)
    if uid == nil then return nil end
    for _, m in pairs(M.data().list) do
        for _, snap in ipairs(type(m) == "table" and m.snapshots or {}) do
            if snap.uid == uid then return snap, m end
        end
    end
    return nil
end

-- Change the memory of someone away: fn(memory) runs on a copy that replaces the snapshot's (dropped if it throws),
-- as a record update does. Missions stays the one writer of snapshots (docs/schedule.md §2.5: a daily scavenger is
-- away most of the day, and their schedule, role and lock must still be editable; the migration patches them too).
-- Returns true, or nil when nobody away has that uid. The missions ModData is saved with the world, so nothing more
-- is needed for it to come home with them (recreate).
function M.patchSnapshot(uid, fn)
    local snap = M.snapshotOf(uid)
    if snap == nil or type(fn) ~= "function" then return nil end
    local memory = copy(type(snap.memory) == "table" and snap.memory or {})
    local ok, err = pcall(fn, memory)
    if not ok then
        J.log(string.format("missions: a change to %s's snapshot failed: %s", tostring(uid), tostring(err)))
        return nil
    end
    snap.memory = memory
    return true
end

-- Everyone of a base who is away, as light records { uid, memory, missionId, away = true } for code that reads a crew
-- at home and away alike (the roster's one-guard-per-post rule, Roster.lua). The memory is the snapshot's own: read
-- it, and write it through patchSnapshot.
function M.awayRecords(baseId)
    local out = {}
    for _, m in ipairs(M.ofBase(baseId)) do
        for _, snap in ipairs(m.snapshots or {}) do
            out[#out + 1] = { uid = snap.uid, memory = type(snap.memory) == "table" and snap.memory or {}, missionId = m.id, away = true }
        end
    end
    return out
end

-- Faction page rows for people who are away (their records are gone). due: the clock they are due home by (M.dueBy), as
-- digits ("22:00"), for the Schedule tab's Now column and the person panel (S17b).
function M.awayPeople(baseId, hours, light)
    local out = {}
    local page = R.page
    for _, m in ipairs(M.ofBase(baseId)) do
        local dueH, backH = M.dueBy(m), M.backAt(m)
        local dueClock = dueH ~= nil and M.clockAt(dueH) or nil
        for _, snap in ipairs(m.snapshots or {}) do
            local memory = snap.memory or {}
            local back = backH ~= nil and math.max(0, math.ceil(backH - hours)) or nil
            local due = back ~= nil and back <= 0   -- (due: on their way in, however long that takes; not "back in ~0 h")
            out[#out + 1] = { uid = snap.uid, name = J.nameOf(snap, "IGUI_ALJ_Missions_SomeoneName"), missionId = m.id, away = true,
                where = string.format("away %s%s", M.labels[m.kind] or m.kind, due and ", on the way home" or (back and string.format(", back in ~%d h", back) or "")),
                whereText = { J.keyed("IGUI_ALJ_Missions_Away", M.labelKeys[m.kind] or tostring(m.kind)),
                    due and "IGUI_ALJ_Missions_OnTheWay" or (back and J.keyed("IGUI_ALJ_Missions_BackIn", back) or "") }, due = dueClock }
            -- (the person panel: the state code, and their needs and weapon as of leaving; FactionPage.lua)
            if page and page.awayExtras then pcall(page.awayExtras, out[#out], snap, light) end
        end
    end
    return out
end

J.command("missionStart", function(player, args)
    if type(args) ~= "table" then return end
    local id, why = M.start(player, args.kind, args.uids, args)
    local report = R.page and R.page.report(player) or {}
    report.note = id and J.keyed("IGUI_ALJ_Missions_Started", M.labelKeys[args.kind] or tostring(args.kind)) or (R.explainKey(why) or tostring(why))
    report.noteBad = id == nil
    if J.isMultiplayer() then J.reply(player, "factionReport", report) elseif J.FactionWindow then J.FactionWindow.show(report) end
end)

-- args.notice: from the world's right-click (Residents/Menu.lua), answered with a notice instead of the faction page.
J.command("missionRecall", function(player, args)
    if type(args) ~= "table" then return end
    local ok, why = M.recall(player, args.id, args.uid)
    if args.notice == true then
        J.notice(player, ok and "IGUI_ALJ_Missions_CalledBack" or (R.explainKey(why) or "IGUI_ALJ_Missions_CallBackFailed"))
        return
    end
    local report = R.page and R.page.report(player) or {}
    report.note = ok and "IGUI_ALJ_Missions_CalledBack" or (R.explainKey(why) or tostring(why))
    report.noteBad = not ok
    if J.isMultiplayer() then J.reply(player, "factionReport", report) elseif J.FactionWindow then J.FactionWindow.show(report) end
end)

-- Is this ledger squad a party of ours out on a mission?
function M.onTrip(squadId)
    if squadId == nil then return false end
    for _, m in pairs(M.data().list) do
        if type(m) == "table" and m.squadId == squadId then return true end
    end
    return false
end

-- The saved snapshot of the party member A-Life is about to bring on the map (or has on it) from squad squad.id, member
-- index, and its mission; nil when it isn't one of our parties. Matched by identity seed, as the way home matches them:
-- the squad's list loses its dead between renders, so an index alone can point at someone else. Without a member (index
-- nil) the stand-in's own memory gives the seed.
function M.snapFor(squad, index, memory)
    if type(squad) ~= "table" or squad.id == nil then return nil end
    local member = index ~= nil and type(squad.members) == "table" and squad.members[index] or nil
    local seed = type(member) == "table" and member.identitySeed or (type(memory) == "table" and memory.identitySeed) or nil
    if seed == nil then return nil end
    for _, m in pairs(M.data().list) do
        if type(m) == "table" and m.squadId == squad.id then
            for _, snap in ipairs(m.snapshots or {}) do
                local saved = snap.memory
                if seedOf(saved, snap.uid) == seed or M.oldSeed(saved, snap.uid) == seed then return snap, m end
            end
            return nil
        end
    end
    return nil
end

function M.savedFor(squad, index, memory)
    local snap = M.snapFor(squad, index, memory)
    return snap and snap.memory or nil
end

-- A party member brought on the map is a new record each time (RenderProtocol.memoryFor: a new uid, A-Life's squad
-- memory), so A-Life drew them a new name from it and they'd met nobody: a resident met on the road was a stranger. The
-- body stays A-Life's stand-in (its own uid, no resident fields: their record is the saved one, made again on the way
-- home and matched by seed); it only carries who they are (J.carryIdentity). RenderProtocol.refreshTask asks memoryFor
-- again for members already on the map (renderedUids[index] set; a member being staged is always the next index) and
-- keeps only task fields from it: nothing to carry there.
function M.carryIdentity(squad, index, memory)
    if type(squad.renderedUids) == "table" and squad.renderedUids[index] ~= nil then return false end
    local saved = M.savedFor(squad, index, memory)
    if saved == nil or not J.carryIdentity(memory, saved) then return false end
    M.metrics.identities = (M.metrics.identities or 0) + 1
    return true
end

-- A stand-in coming off the map (A-Life's release, or ours in M.homeOnMap): who they introduced themselves to and their
-- newer opinion and talk rows go into the saved copy (J.learnIdentity), so the next time they come on, and once home,
-- they remember. memory: the stand-in's, as the record holds it. true when the saved copy changed.
function M.learnFrom(memory)
    if type(memory) ~= "table" or memory.squadId == nil then return false end
    local snap = M.snapFor({ id = memory.squadId }, nil, memory)
    if snap == nil then return false end
    local changed = false
    M.patchSnapshot(snap.uid, function(saved) changed = J.learnIdentity(saved, memory) end)
    if changed then M.metrics.learnt = (M.metrics.learnt or 0) + 1 end
    return changed
end

-- One of this player's own parties: the base it's from is one they manage.
function M.mine(squadId, key)
    if squadId == nil or key == nil then return false end
    for _, m in pairs(M.data().list) do
        if type(m) == "table" and m.squadId == squadId then
            local base = B().base(m.baseId)
            return base ~= nil and B().canManage(base, key, J.isMultiplayer() and J.factionOfKey(key) or nil, false) == true
        end
    end
    return false
end

-- A-Life's release takes a stand-in off the map (dehydrate, then ActorRegistry.remove with "render_out", RenderProtocol's
-- local release): what they learnt goes into the saved copy once the record is really gone. The wrap of remove.
function M.removeHook(original)
    return function(uid, revision, reason, ...)
        local reg = ProjectALife and ProjectALife.ActorRegistry
        local before = reason == "render_out" and J.enabled("residents") and reg ~= nil and type(reg.read) == "function"
            and reg.read(uid) or nil
        local removed, why = original(uid, revision, reason, ...)
        if removed == true and type(before) == "table" and before.lifecycle ~= "dead" then
            local ok, err = pcall(M.learnFrom, before.memory)
            if not ok then J.log("missions: keeping what a party member learnt failed: " .. tostring(err)) end
        end
        return removed, why
    end
end

J.addTrip("residents", { onTrip = M.onTrip, savedFor = M.savedFor, mine = M.mine })

-- A-Life (1.3.14) deletes an off-screen squad whose faction is past its season (RenderProtocol.tick ->
-- retireOutOfSeason). A party on a mission is residents whose records are gone until they're back; it carries the
-- first one's faction, their original one until they join the base's (Residents_JoinFaction off, or not yet done).
-- It always comes home.
J.addInstaller("residents", function()
    J.wrap("residents", "ProjectALife.RenderProtocol", "retireOutOfSeason", function(original)
        return function(brief, ...)
            if J.enabled("residents") and type(brief) == "table" and M.onTrip(brief.id) then return false end
            return original(brief, ...)
        end
    end)
    if J.resolve("ProjectALife.ActorRegistry.remove") ~= nil then J.wrap("residents", "ProjectALife.ActorRegistry", "remove", M.removeHook) end
    J.wrap("residents", "ProjectALife.RenderProtocol", "memoryFor", function(original)
        return function(squad, index, ...)
            local memory = original(squad, index, ...)
            if J.enabled("residents") and type(memory) == "table" and ModData ~= nil then
                local ok, err = pcall(M.carryIdentity, squad, index, memory)
                if not ok then J.log("missions: carrying a party member's identity failed: " .. tostring(err)) end
                -- (marked as one of ours, relayed to the machine running them: J.oursToRun, A-Life 1.5's routines)
                if type(squad) == "table" and M.onTrip(squad.id) then memory.jimmyTrip = "residents" end
            end
            return memory
        end
    end)
end)

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() or ModData == nil then return end
        local ok, err = pcall(M.tick, J.worldHours())
        if not ok then J.log("missions tick failed: " .. tostring(err)) end
    end)
end

return M
