-- The base alarm (Residents, server or single player; sandbox Residents_BaseAlarm, on by default). Every game minute
-- from R.tick, after the watches and the day plan, at a base with someone at home on screen: when a real threat
-- gathers, everyone at home gets up and the people off a post go to it. Raised when
--   a resident at the base (within 25 tiles of its areas: not a follower out with a player, nor a recruit still walking
--     in) is fighting an NPC or a player (R.fighting, A-Life's threat kind "actor" or "player");
--   a resident at the base was shot (npcWounded, a bullet wound) or killed (actorDied, not by bleeding, hunger or
--     sickness) in the last BA.alarm.eventHours;
--   1 or more raiders of the base (R.raider: a raid party, hostileOverride, a grudge against its owner or creator) are
--     on the map within 40 tiles of its areas; an A-Life outpost's garrison (R.garrison) is never one, and counts for
--     nothing below either unless it holds a grudge: it holds its own post, and one that comes at the base starts a fight;
--   2 or more other hostile NPCs are within 25 tiles (someone hostile to every player or to one of the base's people
--     online, or A-Life's stance "hostile" between them and a resident, either way round; captives don't count);
--   a hostile NPC in a vehicle is within 40 tiles;
--   on A-Life 1.4, a loud noise (Investigation.marks, radius 20 or more: shots, engines) within 30 tiles of the grounds
--     with a hostile NPC within 40 tiles. A loud noise alone only raises "heard something": the awake residents off a
--     post get a short lead to it (nobody is woken), at most once every BA.alarm.heardEveryHours per base. Noises the
--     base's own people make don't count: within 6 tiles of one of its players, or of one of its residents (A-Life marks
--     an NPC's shot with no source or group: Combat.worldNoise calls addSound(nil, ...)), the reach growing with the
--     mark's age for someone who moved since, nor a running generator's (BA.ownNoise);
--   5 or more zombies are within 6 tiles of one sleeper's spot (a live sleep block's, on its floor) or of one of the
--     base's buildings (not the guard posts: those are the guards' and the sweep's) - for half an hour at most: zombies
--     that stay (outside a fence the guards don't leave) then raise nothing for 3 hours.
-- It writes memory.jimmyAlarmUntil = now + 0.25 h (world hours, relayed) for everyone at home, one revision-checked update
-- each, and again only for whoever has under half of it left: while everyone has more, nothing is scanned at all. With
-- it goes memory.jimmyAlarmLead = { x, y, z, untilH }, the muster point (the fight, the shot or killed resident, the
-- nearest raider or hostile, the noise; none for zombies), for those who go to it: on screen within 40 tiles of the
-- grounds, off a post (guards stay pinned), not following a player, not a captive - and with more than 3 of them, the
-- first in each quarters area stays home. On the NPC's machine (Residents.lua R.shareLead) the lead becomes A-Life's
-- own shared lead, so its search walks them there, and their combat leash is 20 tiles around it (R.leashFor).
-- The zombie list and the NPC list are each read once a game minute for every base together (BA.zombiesNow, BA.npcsNow),
-- and only once a cheaper trigger hasn't answered. A new alarm puts one line in the base's News with a note on screen
-- for its people (why), at most one an hour per base. Readers: the day plan holds blocks (DayPlan.lua DP.eligible), the
-- day module stops acts (DayActs.lua), the mover stands sleepers up (Mover.lua), training and work pause (Manage.lua),
-- the task line says Alarm (Tasks.lua), QuietSleep lets them wake. Every number is in docs/tuning.md ("The base alarm").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Server"
require "ProjectALifeJimmy/Features/Residents/Sweep"
local J = ProjectALifeJimmy
local R = J.Residents

local BA = R.baseAlarm or {}
R.baseAlarm = BA

BA.alarm = BA.alarm or {}
local A = BA.alarm
A.hours = 0.25                                -- an alarm lasts this long from its last write (world hours)
A.rewriteShare = 0.5                          -- ... and is written again (the threat still there) only with under this share of it left
A.fightKinds = { actor = true, player = true } -- a resident at the base fighting one of these (A-Life's threat kinds; not "zombie")
A.homeTiles = 25                              -- at the base: within this many tiles of one of its areas (the fight trigger, and who counts as on screen)
A.npcTiles, A.npcCount = 25, 2                -- this many hostile NPCs on the map within this many tiles of the base's areas
A.raiderTiles = 40                            -- one raider of the base within this many tiles raises it
A.vehicleTiles = 40                           -- ... and one hostile NPC in a vehicle
A.stances = { hostile = true }                -- A-Life's stances that count as hostile there (not "careful": a fight raises it)
A.eventHours = 2 / 60                         -- a resident shot or killed at the base counts this long
A.zombieTiles, A.zombieCount = 6, 5           -- this many zombies within this many tiles of one sleeper's spot (their floor) or one base building
A.zombieMaxHours = 0.5                        -- zombies raise and keep up an alarm for this long from a run's first write ...
A.zombieRestHours = 3                         -- ... then the base stands down: zombies alone raise nothing there for this long
A.zombieClearHours = 0.5                      -- a run is over once zombies have written no alarm for this long (the next is a new one)
A.soundRadius, A.soundTiles = 20, 30          -- a noise this loud (A-Life's mark radius) this close to the grounds (A-Life 1.4)
A.soundHostileTiles = 40                      -- ... raises the alarm with a hostile NPC this close; alone, "heard something"
A.ownNoiseTiles = 6                           -- a noise this close to one of the base's players or residents is theirs ...
A.ownNoiseDrift, A.ownNoiseDriftMax = 2, 6    -- ... plus this many tiles a second of the mark's age (they moved since), at most this many more
A.ownMarks = A.ownMarks or setmetatable({}, { __mode = "k" })   -- mark -> true / false: whose it is, judged once (the first time it's seen)
A.heardHours = 3 / 60                         -- "heard something": the lead lasts this long ...
A.heardEveryHours = 0.1                       -- ... and is given at most this often per base
A.leadTiles = 40                              -- residents this close to the grounds go to the muster point
A.stayAbove = 3                               -- with more than this many going, the first in each quarters area stays home
A.newsHours = 1                               -- a new alarm's News line: at most one per base this often
A.reasonKeys = { fight = "IGUI_ALJ_News_AlarmFight", npcs = "IGUI_ALJ_News_AlarmNpcs", zombies = "IGUI_ALJ_News_AlarmZombies",
    raiders = "IGUI_ALJ_News_AlarmRaiders", shot = "IGUI_ALJ_News_AlarmShot", killed = "IGUI_ALJ_News_AlarmKilled",
    vehicle = "IGUI_ALJ_News_AlarmVehicle", noise = "IGUI_ALJ_News_AlarmNoise" }
A.zombie = A.zombie or {}                     -- baseId -> { since, last } (a run) or { restFrom, restUntil } (stood down); this session
A.newsAt = A.newsAt or {}                     -- baseId -> world hours of its last News line
A.heardAt = A.heardAt or {}                   -- baseId -> world hours of its last "heard something"
A.events = A.events or {}                     -- baseId -> { why, x, y, z, atH }: a resident shot or killed there
A.scan = A.scan or {}                         -- this game minute's lists, shared by every base: { at, zombies, npcs }
BA.metrics = BA.metrics or {}
for _, k in ipairs({ "alarms", "alarmWrites", "zombieScans", "npcScans", "stoodDown", "leads", "stayed", "heard" }) do BA.metrics[k] = BA.metrics[k] or 0 end

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function valid(p) return type(p) == "table" and tonumber(p.x) ~= nil and tonumber(p.y) ~= nil end

-- The option (sandbox Residents_BaseAlarm, on by default).
function BA.on() return R.baseAlarmOn() end

-- What a resident is fighting, when they are (R.fighting): A-Life's threat kind - "actor", "player" or "zombie" - from
-- its decision state where their AI runs here, else from what their record carries (memory.combatTargetKind, which the
-- machine running them reports; A-Life never clears it, so it only counts in a fight).
function BA.fightKind(r)
    if not R.fighting(r) then return nil end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[r.uid] or nil
    if type(state) == "table" and state.kind == "combat" and state.threatKind ~= nil then return state.threatKind end
    return type(r.memory) == "table" and r.memory.combatTargetKind or nil
end

-- This game minute's lists (keyed on the tick's world hours, which R.tick hands every base alike): each is made once,
-- by the first base that gets as far as needing it.
local function scanOf(nowH)
    local s = A.scan
    if s.at ~= nowH then
        s = { at = nowH }
        A.scan = s
    end
    return s
end

-- The live zombies loaded here, { { x, y, obj } }: Sweep's pass of the cell's list (its cap, never an NPC's body).
function BA.zombiesNow(nowH)
    local s = scanOf(nowH)
    if s.zombies == nil then
        s.zombies = R.sweep ~= nil and R.sweep.liveZombies() or {}
        BA.metrics.zombieScans = BA.metrics.zombieScans + 1
    end
    return s.zombies
end

-- The NPCs on the map who could be a threat to a base, { { record, x, y, z } }: on screen (lifecycle active), not a
-- resident of any base, not a captive. One pass of A-Life's registry.
function BA.npcsNow(nowH)
    local s = scanOf(nowH)
    if s.npcs == nil then
        local list = {}
        local reg = actors()
        if reg ~= nil and type(reg.each) == "function" then
            pcall(reg.each, function(record)
                if type(record) ~= "table" or record.lifecycle ~= "active" or type(record.memory) ~= "table" then return end
                if R.residentOf(record) ~= nil or record.memory.jimmySurrender ~= nil then return end
                local x, y, z = R.livePosition(record)
                if x ~= nil and y ~= nil then list[#list + 1] = { record = record, x = x, y = y, z = z or 0 } end
            end)
        end
        s.npcs = list
        BA.metrics.npcScans = BA.metrics.npcScans + 1
    end
    return s.npcs
end

-- Within m tiles of one of these areas (each rectangle grown by m).
function BA.byAreas(areas, x, y, m)
    for _, a in ipairs(areas) do
        if x >= a.x1 - m and x <= a.x2 + 1 + m and y >= a.y1 - m and y <= a.y2 + 1 + m then return true end
    end
    return false
end

-- How far (x, y) is from the nearest of these areas' rectangles (0 inside one).
function BA.areaDistance(areas, x, y)
    local best = math.huge
    for _, a in ipairs(areas) do
        local dx = math.max(a.x1 - x, 0, x - (a.x2 + 1))
        local dy = math.max(a.y1 - y, 0, y - (a.y2 + 1))
        best = math.min(best, math.sqrt(dx * dx + dy * dy))
    end
    return best
end

-- The residents at home who are at the base: where they really are (R.livePosition) is within BA.alarm.homeTiles of one
-- of its areas. R.atHome only leaves out missions: someone following a player across the map, or a recruit still walking
-- in, is "at home" there, and their fight out there is not the base under attack.
function BA.atBase(base, home)
    local areas = J.BaseAreas.areasOf(base.id)
    local out = {}
    if #areas == 0 then return out end
    for _, r in ipairs(home) do
        local x, y = R.livePosition(r)
        if x ~= nil and y ~= nil and BA.byAreas(areas, x, y, A.homeTiles) then out[#out + 1] = r end
    end
    return out
end

-- The base's people online (R.isMember), read once a game minute per base.
function BA.membersNow(base, nowH)
    local s = scanOf(nowH)
    s.members = s.members or {}
    local list = s.members[base.id]
    if list == nil then
        list = {}
        for _, p in ipairs(type(R.playerObjects) == "function" and R.playerObjects() or {}) do
            if R.isMember(base.id, p) then list[#list + 1] = p end
        end
        s.members[base.id] = list
    end
    return list
end

-- Hostile to the base: a raider of it (R.raider: a raid party, hostileOverride, a grudge against its owner or creator);
-- someone hostile to every player, or to one of the base's people online (A-Life's Relations.hostileToPlayer: their
-- faction's stance, a grudge, a bad name); or A-Life's own stance between them and one of its residents, either way
-- round, is "hostile" (BA.alarm.stances; Relations.status). Not "careful": if it comes to a fight, that raises the alarm
-- by itself. The players come before the stance, and on purpose: with Defenders on, Relations.status answers "hostile"
-- for such an NPC only where that one resident could reach them (its leash and weapon), so the answer hung on where the
-- first resident stood - and each asking that did flip made Defenders note the resident as stepping in. Asked first,
-- what's left for the stance is the factions' own relations and a personal grudge, the same for every resident.
-- A visitor the base welcomes (R.welcomeVisitor): never hostile to it unless they raid it. A-Life can still call them
-- hostile to a resident (a crossfire grudge); a real fight raises the alarm by itself.
function BA.welcome(base, record, nowH, resident)
    return R.welcomeVisitor(record, BA.membersNow(base, nowH or J.worldHours()), resident)
end

function BA.hostileTo(base, resident, record, nowH)
    if R.raider(record, base) then return true end
    if BA.welcome(base, record, nowH, resident) then return false end
    local rel = ProjectALife and ProjectALife.Relations
    if rel == nil then return false end
    if type(rel.hostileToPlayer) == "function" then
        local ok, hostile = pcall(rel.hostileToPlayer, record, nil)
        if ok and hostile == true then return true end
        for _, p in ipairs(BA.membersNow(base, nowH or J.worldHours())) do
            ok, hostile = pcall(rel.hostileToPlayer, record, p)
            if ok and hostile == true then return true end
        end
    end
    if type(resident) ~= "table" or type(rel.status) ~= "function" then return false end
    for _, pair in ipairs({ { resident, record }, { record, resident } }) do
        local ok, stance = pcall(rel.status, pair[1], pair[2])
        if ok and stance ~= nil and A.stances[stance] == true then return true end
    end
    return false
end

-- In a vehicle (their body, where it's loaded here).
function BA.inVehicle(record)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[record.uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    local _, vehicle = J.call(shell, "getVehicle")
    return vehicle ~= nil
end

-- The NPCs about the base, from one pass of the list: { raider, near, vehicle, hostile }. raider: the nearest raider
-- within BA.alarm.raiderTiles of the grounds; near: how many hostiles within BA.alarm.npcTiles (counted up to `need`),
-- and the nearest of them; vehicle: a hostile in a vehicle within BA.alarm.vehicleTiles; hostile: the nearest hostile
-- within BA.alarm.soundHostileTiles. Each is an entry of BA.npcsNow (or nil). Only NPCs within the widest reach are asked
-- whether they're hostile.
function BA.hostiles(base, home, nowH, need)
    local out = { near = 0 }
    local areas = J.BaseAreas.areasOf(base.id)
    if #areas == 0 or #home == 0 then return out end
    local reach = math.max(A.raiderTiles, A.npcTiles, A.vehicleTiles, A.soundHostileTiles)
    local best = {}
    local function keep(key, e, d)
        if best[key] == nil or d < best[key] then out[key], best[key] = e, d end
    end
    for _, e in ipairs(BA.npcsNow(nowH)) do
        if BA.byAreas(areas, e.x, e.y, reach) then
            local d = BA.areaDistance(areas, e.x, e.y)
            if R.raider(e.record, base) then
                if d <= A.raiderTiles then keep("raider", e, d) end
                if d <= A.npcTiles then out.near = out.near + 1 keep("nearest", e, d) end
                if d <= A.soundHostileTiles then keep("hostile", e, d) end
            elseif not R.garrison(e.record.memory) and BA.hostileTo(base, home[1], e.record, nowH) then
                if d <= A.npcTiles and out.near < (need or math.huge) then out.near = out.near + 1 keep("nearest", e, d) end
                if d <= A.vehicleTiles and BA.inVehicle(e.record) then keep("vehicle", e, d) end
                if d <= A.soundHostileTiles then keep("hostile", e, d) end
            end
        end
    end
    return out
end

-- How many hostile NPCs on the map are within BA.alarm.npcTiles of one of the base's areas (its rectangle grown by
-- that), counted only up to `need`.
function BA.hostilesNear(base, home, nowH, need)
    return BA.hostiles(base, home, nowH, need).near
end

-- May zombies raise the base's alarm now? Not while it stands down (BA.zombieRun): then the list isn't read for it.
function BA.zombiesMay(base, nowH)
    local z = A.zombie[base.id]
    if z == nil or z.restUntil == nil then return true end
    if nowH >= z.restUntil or nowH < z.restFrom then   -- (over; or the clock went back: another save)
        A.zombie[base.id] = nil
        return true
    end
    return false
end

-- Zombies are gathered at the base: may they raise the alarm, or keep it up? For BA.alarm.zombieMaxHours from the first
-- write of a run; then the base stands down, and zombies alone raise nothing there for BA.alarm.zombieRestHours. A run
-- is over once zombies have written no alarm for BA.alarm.zombieClearHours. Zombies that stay within reach of a post or
-- a sleeper without ever coming at anyone (outside a fence the guards don't leave) would otherwise keep the alarm up
-- for good: no sleep, no meals. A fight or hostile people raise it as ever.
function BA.zombieRun(base, nowH)
    local z = A.zombie[base.id]
    if z == nil or z.since == nil or nowH < z.since or nowH - (z.last or z.since) > A.zombieClearHours then
        z = { since = nowH }
        A.zombie[base.id] = z
    end
    if nowH - z.since < A.zombieMaxHours then return true end
    A.zombie[base.id] = { restFrom = nowH, restUntil = nowH + A.zombieRestHours }
    BA.metrics.stoodDown = BA.metrics.stoodDown + 1
    J.log(string.format("residents: alarm at base %s '%s': the zombies have stayed %.0f game minutes - standing down, zombies raise no alarm there for %.0f game hours",
        tostring(base.id), tostring(base.name), (nowH - z.since) * 60, A.zombieRestHours))
    return false
end

-- Zombies gathering: BA.alarm.zombieCount or more within BA.alarm.zombieTiles of one sleeper's spot (a live sleep
-- block's: they're on it, or on their way) on its floor, or of one of the base's buildings (main or quarters: its
-- rectangle grown by that; a quarters room counts only its own floor, a whole building every floor, upstairs inside it
-- too). Not the guard posts: zombies by a post are the guards' business, and the sweep's. With no sleeper and no building
-- the list isn't read at all; the points' box comes first, so a zombie far from the base costs one comparison, and a
-- zombie's floor is read only once it's inside the box.
function BA.zombiesGather(base, home, nowH)
    local t = A.zombieTiles
    local points = {}
    for _, r in ipairs(home) do
        local day = R.liveDay(r, nowH)
        if day ~= nil and day.act == "sleep" and valid(day.spot) then
            local x, y = math.floor(day.spot.x) + 0.5, math.floor(day.spot.y) + 0.5
            points[#points + 1] = { x1 = x - t, y1 = y - t, x2 = x + t, y2 = y + t, x = x, y = y, z = math.floor(tonumber(day.spot.z) or 0), n = 0 }
        end
    end
    local B = J.BaseAreas
    for _, a in ipairs(B.areasOf(base.id)) do
        if B.isBuilding(a) then
            points[#points + 1] = { x1 = a.x1 - t, y1 = a.y1 - t, x2 = a.x2 + 1 + t, y2 = a.y2 + 1 + t,
                z = a.roomId ~= nil and math.floor(tonumber(a.z) or 0) or nil, area = true, n = 0 }
        end
    end
    if #points == 0 then return false end
    local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
    for _, p in ipairs(points) do
        x1, y1, x2, y2 = math.min(x1, p.x1), math.min(y1, p.y1), math.max(x2, p.x2), math.max(y2, p.y2)
    end
    local W = R.sweep
    for _, z in ipairs(BA.zombiesNow(nowH)) do
        if z.x >= x1 and z.x <= x2 and z.y >= y1 and z.y <= y2 then
            local floor = W.floorOfZombie(z)
            for _, p in ipairs(points) do
                local hit
                if p.area then
                    hit = (p.z == nil or p.z == floor) and z.x >= p.x1 and z.x <= p.x2 and z.y >= p.y1 and z.y <= p.y2
                else
                    hit = p.z == floor and (z.x - p.x) ^ 2 + (z.y - p.y) ^ 2 <= t * t
                end
                if hit then
                    p.n = p.n + 1
                    if p.n >= A.zombieCount then return true end
                end
            end
        end
    end
    return false
end

-- ---------------------------------------------------------------- shot or killed at the base
-- A resident of a base, at it (within BA.alarm.homeTiles of its areas), shot or killed: noted for the next minute's tick
-- (BA.alarm.events), with where. Returns true when noted.
function BA.noteEvent(record, why, x, y, z, nowH)
    local resident = R.residentOf(record)
    if resident == nil or not BA.on() or type(record.memory) ~= "table" or record.memory.jimmyMission ~= nil then return false end
    local base = J.BaseAreas.base(resident.baseId)
    if base == nil then return false end
    if tonumber(x) == nil then x, y, z = R.livePosition(record) end
    if tonumber(x) == nil or tonumber(y) == nil then return false end
    local areas = J.BaseAreas.areasOf(base.id)
    if #areas == 0 or not BA.byAreas(areas, x, y, A.homeTiles) then return false end
    A.events[base.id] = { why = why, x = x, y = y, z = J.floorOf(z), atH = nowH or J.worldHours() }
    return true
end

-- The event at the base still counting now, or nil.
function BA.eventNow(base, nowH)
    local e = A.events[base.id]
    if e == nil then return nil end
    if nowH < e.atH or nowH - e.atH > A.eventHours then
        A.events[base.id] = nil
        return nil
    end
    return e
end

-- A wound reported (Injuries' npcWounded): a bullet wound only (a zombie's scratch or bite is the guards' business).
function BA.onWounded(e)
    if type(e) ~= "table" or e.kind ~= "bullet" then return false end
    local reg = actors()
    local record = reg and type(reg.read) == "function" and reg.read(e.uid) or nil
    return record ~= nil and BA.noteEvent(record, "shot")
end

-- A death (Deaths.lua's actorDied): not bleeding out, hunger or sickness (our own causes: nobody came for them).
function BA.onDied(e)
    if type(e) ~= "table" or type(e.actor) ~= "table" or e.cause ~= nil then return false end
    return BA.noteEvent(e.actor, "killed", e.x, e.y, nil)
end

-- A resident's death, one log line: where (inside the base, or how far outside it), the alarm, what they were doing (a
-- player's order, a mission, a job, a sweep's chase) and whether their walking bounds were lifted (no garrisonBounds), and
-- what killed them. Whoever dies past the fence can be read back. Returns the line (nil: not a resident).
function BA.deathLine(e)
    local record = type(e) == "table" and e.actor or nil
    local resident = R.residentOf(record)
    if resident == nil then return nil end
    local m = record.memory
    local x, y = tonumber(e.x), tonumber(e.y)
    if x == nil or y == nil then x, y = J.xy(record.worldPosition) end
    local z = type(record.worldPosition) == "table" and J.floorOf(record.worldPosition.z) or 0
    local C = R.calm
    local out = x ~= nil and C ~= nil and type(C.outsideBy) == "function" and C.outsideBy(m, x, y) or nil
    local where = out == nil and "base bounds unknown" or (C.inBase(m, x, y) and "in the base: yes")
        or string.format("in the base: no, %.0f tiles outside", out)
    local lead = R.alarmLead(record)
    local alarm = not R.alarmed(record) and "no" or lead ~= nil and string.format("up, muster point %d,%d", math.floor(lead.x), math.floor(lead.y))
        or "up, no muster point"
    local doing = {}
    if type(m.jimmyOrder) == "table" then doing[#doing + 1] = "order " .. tostring(m.jimmyOrder.kind) end
    if m.jimmyMission ~= nil then doing[#doing + 1] = "mission " .. tostring(type(m.jimmyMission) == "table" and m.jimmyMission.kind or m.jimmyMission) end
    if m.jimmyJob ~= nil then doing[#doing + 1] = "job" end
    if m.jimmyAlert ~= nil then doing[#doing + 1] = "chasing a zombie in the base" end
    local line = string.format("residents: %s of base %s died at %s - %s; alarm %s; %s; bounds %s; killed by %s%s",
        tostring(record.uid), tostring(resident.baseId), x ~= nil and string.format("%d,%d,%d", math.floor(x), math.floor(y), z) or "?",
        where, alarm, #doing > 0 and table.concat(doing, ", ") or "no order, mission or job",
        m.garrisonBounds == nil and "lifted" or "kept", tostring(e.kind or "?"), e.cause ~= nil and (" (" .. tostring(e.cause) .. ")") or "")
    J.log(line)
    return line
end

J.on("npcWounded", function(e) BA.onWounded(e) end)
J.on("actorDied", function(e) BA.onDied(e) pcall(BA.deathLine, e) end)

-- ---------------------------------------------------------------- noise (A-Life 1.4)
-- Is this mark the base's own noise: within BA.alarm.ownNoiseTiles (plus BA.alarm.ownNoiseDrift tiles a second of its age,
-- at most ownNoiseDriftMax more) of one of the base's players online or of one of its residents (`people`: records, where
-- they really are)? A mark from a resident's group (jimmybase:<id>) is theirs too, should A-Life ever fill it, and so is a
-- running generator's (SafeBase's C.machineNoise: it sounds on every update, wherever its people are). Judged the first
-- time the mark is seen and kept (BA.alarm.ownMarks): a resident walking away from their own shot leaves it theirs.
function BA.ownNoise(base, mark, people, nowH, nowMs)
    local kept = A.ownMarks[mark]
    if kept ~= nil then return kept end
    local C = R.calm
    local own = (type(mark.group) == "string" and string.sub(mark.group, 1, 9) == "jimmybase")
        or (C ~= nil and type(C.machineNoise) == "function" and C.machineNoise(mark) == true)
    local age = math.max(0, ((nowMs or J.nowMs()) - (tonumber(mark.atMs) or nowMs or 0)) / 1000)
    local reach = A.ownNoiseTiles + math.min(A.ownNoiseDriftMax, age * A.ownNoiseDrift)
    local function near(x, y)
        return tonumber(x) ~= nil and tonumber(y) ~= nil and (x - mark.x) ^ 2 + (y - mark.y) ^ 2 <= reach * reach
    end
    for _, p in ipairs(own and {} or BA.membersNow(base, nowH)) do
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        if near(px, py) then own = true break end
    end
    for _, r in ipairs(own and {} or people or {}) do
        local x, y = R.livePosition(r)
        if near(x, y) then own = true break end
    end
    A.ownMarks[mark] = own
    return own
end

-- A loud noise near the grounds that isn't the base's own, or nil: the loudest of A-Life's live marks (Investigation.marks,
-- its OnWorldSound feed; "noise" marks only) with a radius of BA.alarm.soundRadius or more, within BA.alarm.soundTiles of
-- the base's areas, and not the base's own (BA.ownNoise; people: its residents at home).
function BA.loudNoise(base, nowH, nowMs, people)
    local inv = ProjectALife and ProjectALife.Investigation
    local marks = inv and type(inv.marks) == "table" and inv.marks or nil
    if marks == nil then return nil end
    local areas = J.BaseAreas.areasOf(base.id)
    if #areas == 0 then return nil end
    nowMs = nowMs or J.nowMs()
    local need = A.soundRadius * A.soundRadius
    local best
    for _, mark in ipairs(marks) do
        if type(mark) == "table" and (mark.kind == nil or mark.kind == "noise") and (tonumber(mark.radiusSquared) or 0) >= need
                and nowMs < (tonumber(mark.untilMs) or 0) and tonumber(mark.x) and tonumber(mark.y)
                and BA.byAreas(areas, mark.x, mark.y, A.soundTiles)
                and (best == nil or mark.radiusSquared > best.radiusSquared)
                and not BA.ownNoise(base, mark, people, nowH, nowMs) then
            best = mark
        end
    end
    return best
end

-- ---------------------------------------------------------------- why, and where
local function at(e) return { x = e.x, y = e.y, z = J.floorOf(e.z) } end

-- Why the base's alarm should be up now - "fight", "shot", "killed", "raiders", "npcs", "vehicle", "noise" or
-- "zombies" - and its muster point ({ x, y, z }, none for zombies), or nil. The cheapest first: a look at each resident at
-- the base (`here`: BA.atBase), the events, then the NPCs on the map, A-Life's noises, then the zombies (unless the base
-- stands down for them: BA.zombiesMay, BA.zombieRun). A third result, a loud noise with no hostile near, says "heard
-- something" (BA.heard) when there's no alarm.
function BA.why(base, home, nowH, here)
    for _, r in ipairs(here or BA.atBase(base, home)) do
        local kind = BA.fightKind(r)
        if kind ~= nil and A.fightKinds[kind] == true then
            local x, y, z = R.livePosition(r)
            return "fight", x and { x = x, y = y, z = J.floorOf(z) } or nil
        end
    end
    local event = BA.eventNow(base, nowH)
    if event ~= nil then return event.why, at(event) end
    local h = BA.hostiles(base, home, nowH, A.npcCount)
    if h.raider ~= nil then return "raiders", at(h.raider) end
    if h.near >= A.npcCount then return "npcs", h.nearest and at(h.nearest) or nil end
    if h.vehicle ~= nil then return "vehicle", at(h.vehicle) end
    local noise = BA.loudNoise(base, nowH, nil, home)
    if noise ~= nil and h.hostile ~= nil then return "noise", { x = noise.x, y = noise.y, z = J.floorOf(noise.z) } end
    if BA.zombiesMay(base, nowH) and BA.zombiesGather(base, home, nowH) and BA.zombieRun(base, nowH) then return "zombies" end
    return nil, nil, noise
end

-- A new alarm's line in the base's News, with a note on screen for its people (so they know why everyone got up): once
-- an alarm, and at most one per base every BA.alarm.newsHours (a threat that comes and goes raises a new alarm each time).
function BA.news(base, why, nowH)
    local last = A.newsAt[base.id]
    if last ~= nil and nowH >= last and nowH - last < A.newsHours then return false end
    A.newsAt[base.id] = nowH
    if R.news then R.news.add(base.id, "IGUI_ALJ_News_Alarm", { A.reasonKeys[why] }, true) end
    return true
end

-- Who goes to the muster point: uid -> true for those at home who are on screen within BA.alarm.leadTiles of the grounds,
-- off a post (jimmyTargetHold: guards stay pinned), not following or holding for a player, not a captive. With more than
-- BA.alarm.stayAbove of them, the first (in index order) standing in each quarters area stays home. `awake`: only those
-- not in a sleep block (for "heard something").
function BA.goers(base, home, nowH, awake)
    local B = J.BaseAreas
    local areas = B.areasOf(base.id)
    local list = {}
    if #areas == 0 then return {}, 0 end
    for _, r in ipairs(home) do
        local m = r.memory
        if r.lifecycle == "active" and m.jimmyTargetHold ~= true and type(m.jimmyOrder) ~= "table" and m.jimmySurrender == nil then
            local x, y, z = R.livePosition(r)
            local day = awake and R.liveDay(r, nowH) or nil
            if x ~= nil and BA.byAreas(areas, x, y, A.leadTiles) and not (day ~= nil and day.act == "sleep") then
                list[#list + 1] = { r = r, x = x, y = y, z = J.floorOf(z) }
            end
        end
    end
    local out, stayed = {}, 0
    local kept = {}
    if #list > A.stayAbove then
        for _, q in ipairs(B.quartersOf(base.id)) do
            for _, e in ipairs(list) do
                if kept[q.id] == nil and out[e.r.uid] ~= false and e.x >= q.x1 and e.x < q.x2 + 1 and e.y >= q.y1 and e.y < q.y2 + 1
                        and (q.roomId == nil or J.floorOf(q.z) == e.z) then
                    kept[q.id], out[e.r.uid] = e.r.uid, false
                    stayed = stayed + 1
                end
            end
        end
    end
    for _, e in ipairs(list) do if out[e.r.uid] == nil then out[e.r.uid] = true end end
    for uid, go in pairs(out) do if go == false then out[uid] = nil end end
    return out, stayed
end

-- "Heard something": a loud noise near the grounds and no alarm. The awake people off a post (BA.goers) get a lead to it
-- for BA.alarm.heardHours (nobody is woken: no jimmyAlarmUntil), at most once every BA.alarm.heardEveryHours per base.
-- Returns how many records were written.
function BA.heard(base, home, noise, nowH)
    local last = A.heardAt[base.id]
    if last ~= nil and nowH >= last and nowH - last < A.heardEveryHours then return 0 end
    A.heardAt[base.id] = nowH
    local reg = actors()
    local goers = BA.goers(base, home, nowH, true)
    local lead = { x = noise.x, y = noise.y, z = J.floorOf(noise.z), untilH = nowH + A.heardHours }
    local n = 0
    for _, r in ipairs(home) do
        if goers[r.uid] then
            local record = reg.read(r.uid)
            if record ~= nil and reg.update(r.uid, record.revision, function(x) x.memory.jimmyAlarmLead = lead end) ~= nil then n = n + 1 end
        end
    end
    BA.metrics.heard = BA.metrics.heard + n
    if n > 0 then J.log(string.format("residents: base %s '%s' heard something at %d,%d: %d go and look", tostring(base.id), tostring(base.name),
        math.floor(noise.x), math.floor(noise.y), n)) end
    return n
end

-- One base, one game minute: the alarm raised, or kept up, while a threat is there. Nothing with the option off, while
-- everyone at home has over half an alarm left, or with nobody on screen at the base (BA.atBase: nobody to wake, and no
-- fight, NPC or zombie is loaded where no player is; a follower on screen far away with a player doesn't count): only
-- then are the triggers looked at. Writes jimmyAlarmUntil for whoever is due, and jimmyAlarmLead (the muster point) for
-- those of them who go (BA.goers), cleared for the rest (a write A-Life's revision check turns away is due again next
-- minute). Returns how many records were written.
function BA.tick(base, nowH)
    if not BA.on() then return 0 end
    local reg = actors()
    if type(base) ~= "table" or reg == nil or type(reg.update) ~= "function" or type(reg.read) ~= "function" then return 0 end
    nowH = nowH or J.worldHours()
    local home = R.atHome(base.id)
    local due, live, onScreen = {}, false, false
    for _, r in ipairs(home) do
        local left = (tonumber(r.memory.jimmyAlarmUntil) or -math.huge) - nowH
        if left > 0 then live = true end
        if left < A.hours * A.rewriteShare then due[#due + 1] = r end
    end
    if #due == 0 then return 0 end
    local here = BA.atBase(base, home)
    for _, r in ipairs(here) do if r.lifecycle == "active" then onScreen = true end end
    if not onScreen then return 0 end
    local why, point, noise = BA.why(base, home, nowH, here)
    if why == nil then
        if noise ~= nil and not live then BA.heard(base, home, noise, nowH) end
        return 0
    end
    local untilH, n = nowH + A.hours, 0
    local goers, stayed = {}, 0
    if point ~= nil then goers, stayed = BA.goers(base, home, nowH, false) end
    local lead = point ~= nil and { x = point.x, y = point.y, z = point.z or 0, untilH = untilH } or nil
    local leads = 0
    for _, r in ipairs(due) do
        local record = reg.read(r.uid)
        local mine = goers[r.uid] and lead or nil
        if record ~= nil and reg.update(r.uid, record.revision, function(x) x.memory.jimmyAlarmUntil, x.memory.jimmyAlarmLead = untilH, mine end) ~= nil then
            n = n + 1
            if mine ~= nil then leads = leads + 1 end
        end
    end
    BA.metrics.alarmWrites = BA.metrics.alarmWrites + n
    BA.metrics.leads, BA.metrics.stayed = BA.metrics.leads + leads, BA.metrics.stayed + stayed
    if n > 0 and why == "zombies" and type(A.zombie[base.id]) == "table" then A.zombie[base.id].last = nowH end   -- (the run goes on: BA.zombieRun)
    if n > 0 and not live then   -- (a new alarm, not one kept up)
        BA.metrics.alarms = BA.metrics.alarms + 1
        local told = BA.news(base, why, nowH)
        J.log(string.format("residents: alarm at base %s '%s' (%s): %d at home up for %.0f game minutes, %d going to %s%s", tostring(base.id), tostring(base.name),
            why, n, A.hours * 60, leads, point and string.format("%d,%d", math.floor(point.x), math.floor(point.y)) or "no muster point",
            told and "" or " (no News line: one this hour already)"))
    end
    return n
end

return BA
