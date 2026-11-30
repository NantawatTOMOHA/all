-- Daily routines: a mission (scavenge, patrol, patrol an area) or a clean-up duty that repeats at the same hour
-- of the game clock, every 1, 2 or 3 days (area patrols and clean-up: every day). Made from the faction window
-- (People > Every day...), run by the server whether anyone is online or not, as the player who made it.
--   When     every 10 game minutes. A routine whose hour has come fires once. Up to lateHours late it still
--            fires (after a restart, or once the last party is back or an alert is over: it waits and retries
--            in that window); later than that the run is missed. Runs never stack up.
--   Who      residents free at the base (no mission, alert, bite, order, errand or duty; health 50+), least tired
--            first, never so many that fewer than Residents_RoutineKeepHome stay home. In a tiredness world a
--            trainee never goes, and pinned guards and workers only when picked by hand (the person selected when
--            it was made); on the schedule Roster.busy says who is free (someone on a Free shift, off a post, with
--            no task shift called within the hour; sleepers never), and the picked person goes unless asleep. On the
--            schedule nobody whose row has a Trip cell goes, picked or not: the roster's trips send them (S17a).
--   Clean-up one resident is off guard duty for cleanupHours: they rest instead of guarding, are the first sent
--            for a body (Bodies.lua), and add to the tidying done while nobody's around.
--   Owner    checked each time it fires: a player who no longer runs the base loses the routine (paused).
-- Stored with the residents' ModData (server only); the faction report carries the rows (report.routines).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Server"
require "ProjectALifeJimmy/Features/Residents/Missions"
require "ProjectALifeJimmy/Features/Residents/News"
require "ProjectALifeJimmy/Features/Residents/FactionPage"
local J = ProjectALifeJimmy
local R = J.Residents

local S = { lateHours = 6, maxPerBase = 6, cleanupHours = 2, minHealth = 50, slack = 1,
    kinds = { scavenge = true, patrol = true, patrolArea = true, cleanup = true },
    kindKeys = { scavenge = "IGUI_ALJ_Faction_Mission_Scavenge", patrol = "IGUI_ALJ_Faction_Mission_Patrol",
        patrolArea = "IGUI_ALJ_Faction_Mission_PatrolArea", cleanup = "IGUI_ALJ_Routine_KindCleanup" },
    -- why a run didn't happen (the reason part of "... skipped - <reason>")
    skipKeys = { not_back = "IGUI_ALJ_Routine_ReasonNotBack", nobody_free = "IGUI_ALJ_Routine_ReasonNobody",
        alert = "IGUI_ALJ_Routine_ReasonAlert", area = "IGUI_ALJ_Routine_ReasonArea", cleanup_off = "IGUI_ALJ_Routine_ReasonCleanupOff",
        busy = "IGUI_ALJ_Routine_ReasonBusy", on_duty = "IGUI_ALJ_Routine_ReasonOnDuty", other = "IGUI_ALJ_Routine_ReasonOther" },
    retry = { not_back = true, nobody_free = true, alert = true, busy = true },
    -- why making or changing a routine was refused
    whyKeys = { kind = "IGUI_ALJ_Routine_WhyKind", hour = "IGUI_ALJ_Routine_WhyHour", every = "IGUI_ALJ_Routine_WhyEvery",
        party = "IGUI_ALJ_Routine_WhyParty", hours = "IGUI_ALJ_Routine_WhyHours", too_many = "IGUI_ALJ_Routine_WhyTooMany",
        not_yours = "IGUI_ALJ_Routine_WhyNotYours", gone = "IGUI_ALJ_Routine_WhyGone", off = "IGUI_ALJ_Routine_WhyOff",
        cleanup_off = "IGUI_ALJ_Routine_WhyCleanupOff", not_resident = "IGUI_ALJ_Routine_WhyNotResident" },
    doneKeys = { stop = "IGUI_ALJ_Routine_Stopped", pause = "IGUI_ALJ_Routine_Paused", resume = "IGUI_ALJ_Routine_Resumed",
        run = "IGUI_ALJ_Routine_Ran" },
    metrics = { fired = 0, skipped = 0, missed = 0 } }
R.schedule = S

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- data.routines = { seq, list = { ["routine:N"] = entry } } in the residents' ModData (never sent to clients).
-- entry: { id, baseId, kind, hour 0-23, every 1-3, party 1-4, hours (area patrol), area, prefer (uid), preferName,
--          by (player key), createdH, paused nil | "user" | "owner", lastSlot, lastFired, missionId, wait (a reason
--          it's retrying), skips (in a row), last = { h, k, a } (the latest outcome, as a text key), duty = { uid,
--          name, untilH, moved } (a clean-up duty under way) }
function S.data()
    local data = R.data()
    data.routines = type(data.routines) == "table" and data.routines or {}
    local r = data.routines
    r.seq = tonumber(r.seq) or 0
    r.list = type(r.list) == "table" and r.list or {}
    return r
end

function S.hourText(hour) return string.format("%02d:00", tonumber(hour) or 0) end

-- ---------------------------------------------------------------- clock
-- The latest time (world hours) the clock read `hour`: now, less how far past that hour the day is (0-24, so it's
-- never ahead of now). J.mod, not %: the game's % truncates, so before the hour it went negative - a routine ran
-- just after midnight instead of at its hour.
function S.slot(hour, nowH, tod) return nowH - J.mod(tod - hour, 24) end   -- (not %: the game's truncates)

-- This slot hasn't been dealt with, and the last run is `every` days back. (slack: the world clock and the time
-- of day aren't read at exactly the same instant; slots are 24 h apart.)
function S.ready(e, slot)
    return slot > (tonumber(e.lastSlot) or -1e9) + S.slack
        and (e.lastFired == nil or slot - e.lastFired >= 24 * (tonumber(e.every) or 1) - S.slack)
end

function S.due(e, slot) return not e.paused and S.ready(e, slot) end

-- When it next runs (world hours; at or before now when it's due or waiting).
function S.nextH(e, nowH, tod)
    local slot = S.slot(e.hour, nowH, tod)
    for _ = 1, 4 do
        if S.ready(e, slot) then return slot end
        slot = slot + 24
    end
    return slot
end

-- Checked each time it fires: the player it runs as may still run this base (their faction may have changed).
function S.allowed(e, base)
    return B().canManage(base, e.by, J.factionOfKey(e.by), false)
end

-- ---------------------------------------------------------------- who goes
local function healthOf(record)
    local s = type(record.memory) == "table" and type(record.memory.shellState) == "table" and record.memory.shellState or nil
    if s == nil or tonumber(s.health) == nil then return nil end
    local max = tonumber(s.maximumHealth) or 100
    return 100 * tonumber(s.health) / (max > 0 and max or 100)
end

-- Fit to be sent out, by a routine or by the roster's trips (Roster.tripsDue, docs/schedule.md §2.12): at this base, alive,
-- no mission, alert or bite, health 50+, no order, no conversion pending, no errand or clean-up duty.
function S.fit(r, base)
    local m = type(r.memory) == "table" and r.memory or {}
    local resident = R.residentOf(r)
    if resident == nil or resident.baseId ~= base.id or r.lifecycle == "dead" then return false end
    if m.jimmyMission ~= nil or m.jimmyAlert ~= nil or m.jimmyInfection ~= nil then return false end
    local health = healthOf(r)
    if health ~= nil and health < S.minHealth then return false end
    if type(m.jimmyOrder) == "table" then return false end        -- following someone, or told to wait
    if R.pending[r.uid] ~= nil then return false end               -- a conversion would retag them again
    if R.onErrand(r, base.id) or R.onDuty(r) then return false end
    return true
end

-- Free for a routine. preferred: picked by hand, so a pinned guard or a worker may go too.
function S.eligible(r, base, preferred)
    if not S.fit(r, base) then return false end
    local m = type(r.memory) == "table" and r.memory or {}
    local resident = R.residentOf(r)
    local scheduled = R.roster ~= nil and R.roster.on(base)
    -- on the schedule someone whose row has a Trip cell is the roster's to send (Roster.tripTick, §2.12, S17a): no routine
    -- takes them, picked by hand or not, so a routine and a roster trip never send the same person
    if scheduled and R.roster.hasTrip(r) then return false end
    -- a tiredness world: a training, a pin and a job are all day; on the schedule they are shifts, and Roster.busy below
    -- says whether this is one of them (docs/schedule.md §2.4: a trainee in their Free shift is free)
    if not scheduled and type(m.jimmyTraining) == "table" then return false end
    if not scheduled and not preferred and (resident.post ~= nil or resident.job ~= nil) then return false end
    -- a sleeper (either mode); on the schedule anyone not on a Free shift, on a post, or with a task shift called within the hour
    if not preferred and R.roster and R.roster.busy(base, r) then return false end
    return true
end

-- The party for a run: uids, or nil, "nobody_free". The preferred person first (if free), then the least tired.
function S.pickParty(base, e)
    local home = {}
    for _, r in ipairs(R.residents(base.id)) do
        -- (an A-Life 1.5 companion goes with the player who has them, never on our trips: Missions refuses them)
        if type(r.memory) == "table" and r.memory.jimmyMission == nil and not J.alifeCompanion(r.memory) then home[#home + 1] = r end
    end
    local picked, rest = {}, {}
    for _, r in ipairs(home) do
        if r.uid == e.prefer and S.eligible(r, base, true) then picked[1] = r.uid end
    end
    for i, r in ipairs(home) do
        if r.uid ~= picked[1] and S.eligible(r, base, false) then rest[#rest + 1] = { uid = r.uid, f = R.fatigueOf(r), i = i } end
    end
    table.sort(rest, function(a, b) if a.f ~= b.f then return a.f < b.f end return a.i < b.i end)
    local n
    if e.kind == "cleanup" then
        n = math.min(1, #picked + #rest)   -- (they stay at the base: keep-home doesn't apply)
    else
        local keep = math.max(0, math.floor(tonumber(J.opt("Residents_RoutineKeepHome", 2)) or 2))
        n = math.min(tonumber(e.party) or 1, R.missions.party, #home - keep, #picked + #rest)
    end
    if n <= 0 then return nil, "nobody_free" end
    while #picked > n do table.remove(picked) end
    for _, x in ipairs(rest) do
        if #picked >= n then break end
        picked[#picked + 1] = x.uid
    end
    return picked
end

-- ---------------------------------------------------------------- firing
local function kindArgs(e, extra)
    local args = { S.kindKeys[e.kind] or tostring(e.kind), S.hourText(e.hour) }
    if extra ~= nil then args[3] = extra end
    return args
end

-- A clean-up duty: one resident off guard duty for cleanupHours (written on them, so the layout and body
-- clearing see it).
local function fireCleanup(e, base, nowH)
    if J.opt("Residents_ClearBodies", true) ~= true then return nil, "cleanup_off" end
    if type(e.duty) == "table" then return nil, "on_duty" end
    local uids, why = S.pickParty(base, e)
    if uids == nil then return nil, why end
    local reg = actors()
    local record = reg and reg.read(uids[1])
    if record == nil then return nil, "busy" end
    local untilH = nowH + S.cleanupHours
    local done = reg.update(record.uid, record.revision, function(r)
        local resident = type(r.memory) == "table" and r.memory.jimmyResident or nil
        if type(resident) == "table" then
            resident.duty = { kind = "cleanup", routine = e.id, baseId = base.id, untilH = untilH }
        end
    end)
    if done == nil or not R.onDuty(done) then return nil, "busy" end   -- A-Life was writing them: next tick
    local name = J.nameOf(record, "IGUI_ALJ_Missions_SomeoneName")
    e.duty = { uid = record.uid, name = name, untilH = untilH, moved = 0 }
    e.last = { h = nowH, k = "IGUI_ALJ_Routine_LastDuty", a = { name } }
    R.postsDirty[base.id] = true
    return true
end

-- Run it now. Returns the mission id (true for a clean-up), or nil, why, detail. manual (Run now): the
-- schedule isn't touched.
function S.fire(e, base, slot, nowH, manual)
    local ok, why, detail
    if e.kind == "cleanup" then
        ok, why = fireCleanup(e, base, nowH)
    elseif R.sweep and type(R.sweep.alerts) == "table" and R.sweep.alerts[base.id] and not R.sweep.alerts[base.id].resting then   -- (not for zombies left be)
        why = "alert"
    elseif e.missionId and R.missions.data().list[e.missionId] then
        why = "not_back"
    else
        local uids
        uids, why = S.pickParty(base, e)
        if uids ~= nil then
            ok, why = R.missions.startAs({ key = e.by, faction = J.factionOfKey(e.by), admin = false }, e.kind, uids,
                { baseId = base.id, scheduleId = e.id, area = e.area, hours = e.hours })
            if ok then
                e.missionId = ok
                if #uids < (tonumber(e.party) or 1) then
                    R.news.add(base.id, "IGUI_ALJ_Routine_NewsShort", { S.kindKeys[e.kind], S.hourText(e.hour), #uids, e.party })
                end
                e.last = { h = nowH, k = "IGUI_ALJ_Routine_LastSent", a = { #uids } }
            elseif why ~= "busy" and why ~= "nobody_free" then
                if why == "no_area" or string.sub(tostring(why), 1, 5) == "area_" then why = "area"
                else why, detail = "other", why end
            end
        end
    end
    if not ok then return nil, why, detail end
    if not manual then e.lastSlot, e.lastFired, e.wait, e.skips = slot, slot, nil, 0 end
    S.metrics.fired = S.metrics.fired + 1
    J.log(string.format("routines: %s (%s at %s, %s) ran%s", tostring(e.id), tostring(e.kind), S.hourText(e.hour), tostring(base.id),
        manual and " (run now)" or ""))
    return ok
end

-- The reason text key for a run that didn't happen.
function S.reasonKey(why, detail)
    if why == "other" then return (detail ~= nil and R.explainKey(detail)) or tostring(detail or why) end
    return S.skipKeys[why] or tostring(why)
end

-- A run that couldn't happen in its window: News (a note only for the first in a row), and it waits for the next.
function S.skip(e, base, slot, why, detail)
    local reason = S.reasonKey(why, detail)
    e.lastSlot, e.wait = slot, nil
    e.skips = (tonumber(e.skips) or 0) + 1
    e.last = { h = J.worldHours(), k = "IGUI_ALJ_Routine_LastSkipped", a = { reason } }
    R.news.add(base.id, "IGUI_ALJ_Routine_Skipped", kindArgs(e, reason), e.skips == 1)
    S.metrics.skipped = S.metrics.skipped + 1
    J.log(string.format("routines: %s (%s at %s, %s) skipped: %s", tostring(e.id), tostring(e.kind), S.hourText(e.hour), tostring(base.id),
        tostring(detail or why)))
end

-- A clean-up duty is over (or its resident gone): off them, and News with how many bodies went.
-- Returns false when A-Life was writing the resident (retried next tick).
function S.endDuty(e, base)
    local d = type(e.duty) == "table" and e.duty or {}
    local reg = actors()
    local record = reg and d.uid and reg.read(d.uid) or nil
    local resident = R.residentOf(record)
    if resident and type(resident.duty) == "table" and resident.duty.routine == e.id then
        local done = reg.update(record.uid, record.revision, function(r)
            local x = type(r.memory) == "table" and r.memory.jimmyResident or nil
            if type(x) == "table" and type(x.duty) == "table" and x.duty.routine == e.id then x.duty = nil end
        end)
        if done == nil then return false end
    end
    e.duty = nil
    R.postsDirty[e.baseId] = true
    local name, moved = d.name or J.nameOf(record, "IGUI_ALJ_Missions_SomeoneName"), tonumber(d.moved) or 0
    if moved > 0 then R.news.add(e.baseId, "IGUI_ALJ_Routine_NewsCleanupDone", { name, moved })
    else R.news.add(e.baseId, "IGUI_ALJ_Routine_NewsCleanupNone", { name }) end
    e.last = { h = J.worldHours(), k = "IGUI_ALJ_Routine_LastCleaned", a = { name, moved } }
    return true
end

-- Bodies taken to the dump at a base: counted for its open clean-up duties. uid: who carried it (on screen,
-- only the duty holder's count); nil: unseen tidying (the whole crew's work, which the duty adds to).
function S.noteBodies(baseId, n, uid)
    if ModData == nil then return end
    for _, e in pairs(S.data().list) do
        local d = e.duty
        if e.baseId == baseId and type(d) == "table" and (uid == nil or uid == d.uid) then
            d.moved = (tonumber(d.moved) or 0) + (tonumber(n) or 0)
        end
    end
end

-- ---------------------------------------------------------------- the tick
function S.tickOne(e, base, nowH, tod)
    if type(e.duty) == "table" then
        local d = e.duty
        local reg = actors()
        local record = reg and reg.read(d.uid)
        local resident = R.residentOf(record)
        if record == nil or record.lifecycle == "dead" or resident == nil or resident.baseId ~= e.baseId
                or nowH >= (tonumber(d.untilH) or 0) then
            S.endDuty(e, base)
        end
        if e.duty ~= nil then return false end   -- (a duty under way: nothing else fires)
    end
    local slot = S.slot(e.hour, nowH, tod)
    if not S.due(e, slot) then return false end
    if nowH - slot > S.lateHours then
        if e.wait then
            S.skip(e, base, slot, e.wait)
        else   -- first seen too late (the server was down, or routines were off): missed, never made up
            e.lastSlot = slot
            e.last = { h = nowH, k = "IGUI_ALJ_Routine_LastMissed", a = { S.lateHours } }
            R.news.add(base.id, "IGUI_ALJ_Routine_NewsMissed", kindArgs(e, S.lateHours))
            S.metrics.missed = S.metrics.missed + 1
        end
        return false
    end
    if not S.allowed(e, base) then
        e.paused, e.wait = "owner", nil
        e.last = { h = nowH, k = "IGUI_ALJ_Routine_LastOwner", a = { tostring(e.by) } }
        R.news.add(base.id, "IGUI_ALJ_Routine_SkipOwner", kindArgs(e, tostring(e.by)), true)
        J.log(string.format("routines: %s paused: %s no longer runs %s", tostring(e.id), tostring(e.by), tostring(base.id)))
        return false
    end
    local ok, why, detail = S.fire(e, base, slot, nowH, false)
    if ok then return true end
    if S.retry[why] then e.wait = why else S.skip(e, base, slot, why, detail) end
    return false
end

function S.tick(nowH)
    if J.opt("Residents_Routines", true) ~= true then return 0 end
    local tod = J.timeOfDay()
    if tod == nil then return 0 end
    nowH = nowH or J.worldHours()
    local list, fired = S.data().list, 0
    for id, e in pairs(list) do
        local base = type(e) == "table" and B().base(e.baseId) or nil
        if base == nil then   -- the base was removed
            list[id] = nil
        elseif base.siteId ~= nil then
            local ok, result = pcall(S.tickOne, e, base, nowH, tod)
            if not ok then J.log("routine " .. tostring(id) .. " failed: " .. tostring(result))
            elseif result then fired = fired + 1 end
        end
    end
    return fired
end

-- ---------------------------------------------------------------- the faction window's rows
local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

-- The routines of the bases this player runs, as plain values, by base then hour.
function S.rows(player)
    local who = B().who(player)
    local mine = {}
    for _, base in ipairs(B().basesFor(who.key, who.faction, false)) do mine[base.id] = base end
    local tod, nowH = J.timeOfDay(), J.worldHours()
    local out = {}
    for _, e in pairs(S.data().list) do
        local base = mine[e.baseId]
        if base then
            local duty = type(e.duty) == "table" and e.duty or nil
            out[#out + 1] = { id = e.id, baseId = e.baseId, base = base.name, kind = e.kind, hour = e.hour, every = tonumber(e.every) or 1,
                party = tonumber(e.party) or 1, hours = e.hours, cleaner = duty and duty.name or e.preferName, prefer = e.prefer,
                by = e.by, paused = e.paused, nextH = tod and S.nextH(e, nowH, tod) or nil, wait = e.wait,
                last = type(e.last) == "table" and { h = e.last.h, k = e.last.k, a = copy(e.last.a) } or nil,
                onDutyUntil = duty and duty.untilH or nil }
        end
    end
    table.sort(out, function(a, b)
        if a.base ~= b.base then return tostring(a.base) < tostring(b.base) end
        if a.baseId ~= b.baseId then return tostring(a.baseId) < tostring(b.baseId) end
        if a.hour ~= b.hour then return (tonumber(a.hour) or 0) < (tonumber(b.hour) or 0) end
        return tostring(a.id) < tostring(b.id)
    end)
    return out
end

-- Every faction report carries them (FactionPage and Missions look the report up through R.page, so this reaches
-- every reply).
if R.page and not R.page.routinesWrapped then
    local inner = R.page.report
    R.page.report = function(player, ...)
        local report = inner(player, ...)
        local ok, rows = pcall(S.rows, player)
        report.routines = ok and rows or {}
        report.routinesOn = J.opt("Residents_Routines", true) == true
        report.routineMax = S.maxPerBase
        return report
    end
    R.page.routinesWrapped = true
end

-- ---------------------------------------------------------------- making and changing them
-- args { kind, hour, every, party, uid (the person selected: their base, and the preferred one), hours, area }.
-- Returns the entry, or nil, why.
function S.add(player, args)
    if J.opt("Residents_Routines", true) ~= true then return nil, "off" end
    local kind = args.kind
    if not S.kinds[kind] then return nil, "kind" end
    local hour = tonumber(args.hour)
    if hour == nil or hour ~= math.floor(hour) or hour < 0 or hour > 23 then return nil, "hour" end
    local every = (kind == "patrolArea" or kind == "cleanup") and 1 or (tonumber(args.every) or 1)
    if not (every == 1 or every == 2 or every == 3) then return nil, "every" end
    local party = kind == "cleanup" and 1 or (tonumber(args.party) or 1)
    if party ~= math.floor(party) or party < 1 or party > R.missions.party then return nil, "party" end
    local hours
    if kind == "patrolArea" then
        hours = tonumber(args.hours) or R.missions.area.hours
        if not (hours == 4 or hours == 8 or hours == 12) then return nil, "hours" end
    end
    local who = B().who(player)
    local reg = actors()
    local record = reg and args.uid ~= nil and reg.read(args.uid) or nil
    local resident = R.residentOf(record)
    local base = resident and B().base(resident.baseId)
    if base == nil then return nil, "not_resident" end
    -- As the player, not as an admin: a routine an admin could only make through admin rights would be refused
    -- every time it fired.
    if not B().canManage(base, who.key, who.faction, false) then return nil, "not_yours" end
    if kind == "cleanup" and J.opt("Residents_ClearBodies", true) ~= true then return nil, "cleanup_off" end
    local area
    if kind == "patrolArea" then
        local target, why = R.missions.prepare("patrolArea", base, who, { area = args.area })
        if type(target) ~= "table" then return nil, why or "no_area" end
        area = target
    end
    local data = S.data()
    local same, others = nil, 0
    for _, e in pairs(data.list) do
        if e.baseId == base.id then
            if e.kind == kind and e.hour == hour then same = e else others = others + 1 end
        end
    end
    if others >= S.maxPerBase then return nil, "too_many" end
    local e = same   -- the same kind at the same hour: this one replaces it (keeping its party out, its duty)
    if e == nil then
        data.seq = data.seq + 1
        e = { id = "routine:" .. data.seq, baseId = base.id, kind = kind, hour = hour, createdH = J.worldHours() }
        data.list[e.id] = e
    end
    e.every, e.party, e.hours, e.area, e.by = every, party, hours, area, who.key
    e.prefer, e.preferName = record.uid, J.nameOf(record, nil)
    e.paused, e.wait, e.skips = nil, nil, 0
    local tod = J.timeOfDay()
    if tod then e.lastSlot = S.slot(hour, J.worldHours(), tod) end   -- made after its hour today: it starts tomorrow
    J.log(string.format("routines: %s set %s (%s at %s, every %d day(s), %d) for %s", tostring(who.key), e.id, kind, S.hourText(hour),
        every, party, base.id))
    return e
end

-- stop / pause: anyone who runs the base (admins too). resume / run: as that player (it runs as them from then on).
function S.control(player, op, id)
    local list = S.data().list
    local e = id ~= nil and list[id] or nil
    local base = e and B().base(e.baseId)
    if base == nil then
        if e then list[id] = nil end
        return nil, "gone"
    end
    local who = B().who(player)
    if op == "stop" or op == "pause" then
        if not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
        if op == "pause" then
            e.paused = "user"
        else
            if type(e.duty) == "table" then S.endDuty(e, base) end
            list[id] = nil
        end
        return true
    end
    if op ~= "resume" and op ~= "run" then return nil, "kind" end
    if J.opt("Residents_Routines", true) ~= true then return nil, "off" end
    if not B().canManage(base, who.key, who.faction, false) then return nil, "not_yours" end
    e.by = who.key
    local tod, nowH = J.timeOfDay(), J.worldHours()
    if op == "resume" then
        e.paused, e.wait = nil, nil
        if tod then e.lastSlot = math.max(tonumber(e.lastSlot) or -1e9, S.slot(e.hour, nowH, tod)) end   -- no catching up
        return true
    end
    local ok, why, detail = S.fire(e, base, tod and S.slot(e.hour, nowH, tod) or nowH, nowH, true)
    if not ok then return nil, why, detail end
    return true
end

-- The refusal's text (in the server's language, like every other note).
-- (keyed, J.keyed: the faction window's note is worded in the player's language)
function S.explainKeyed(why)
    local key = S.whyKeys[why]
    if why == "too_many" then return J.keyed(key, S.maxPerBase) end
    if why == "party" then return J.keyed(key, R.missions.party) end
    if key then return key end
    return R.explainKey(why) or tostring(why)
end
function S.explain(why) return J.shown(S.explainKeyed(why)) end

-- One request from the faction window. Returns ok, the note.
function S.handle(player, args)
    local op = type(args) == "table" and args.op or nil
    if op == "add" then
        local e, why = S.add(player, args)
        if e == nil then return false, S.explainKeyed(why) end
        local tod, nowH = J.timeOfDay(), J.worldHours()
        local inH = tod and math.max(0, math.ceil(S.nextH(e, nowH, tod) - nowH)) or "?"
        return true, J.keyed("IGUI_ALJ_Routine_Added", S.kindKeys[e.kind], S.hourText(e.hour), inH)
    end
    local ok, why, detail = S.control(player, op, type(args) == "table" and args.id or nil)
    if ok then return true, S.doneKeys[op] end
    if op == "run" and S.whyKeys[why] == nil then return false, J.keyed("IGUI_ALJ_Routine_CantRun", S.reasonKey(why, detail)) end
    return false, S.explainKeyed(why)
end

J.command("residentRoutine", function(player, args)
    if type(args) ~= "table" then return end
    local ok, note = S.handle(player, args)
    local report = R.page and R.page.report(player) or {}
    report.note, report.noteBad = note, not ok
    if J.isMultiplayer() then J.reply(player, "factionReport", report) elseif J.FactionWindow then J.FactionWindow.show(report) end
end)

-- The crew left or is gone: that base's routines go too.
local function dropBase(event)
    if type(event) ~= "table" or event.baseId == nil or ModData == nil then return end
    local list = S.data().list
    for id, e in pairs(list) do if e.baseId == event.baseId then list[id] = nil end end
end
J.on("residentsLeft", dropBase)
J.on("residentsGone", dropBase)

if Events ~= nil and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(function()
        if not J.enabled("residents") or not J.isAuthority() or ModData == nil or J.opt("Residents_Routines", true) ~= true then return end
        local ok, err = pcall(S.tick, J.worldHours())
        if not ok then J.log("routines tick failed: " .. tostring(err)) end
    end)
end

return S
