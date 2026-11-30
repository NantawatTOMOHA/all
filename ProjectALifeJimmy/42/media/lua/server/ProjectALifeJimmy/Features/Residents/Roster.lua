-- The roster (Residents, server or single player): each resident's schedule of three shifts, stored in
-- memory.jimmyResident.roster (and their role in .role), as docs/schedule.md §2.2 lays it out. The pure rules are
-- shared (Residents/RosterRules.lua); this file gives them the base's facts (posts, the materials store, the jobs, a
-- training, a saved area), answers who else names a post, and since S14b is the one answer to "what are they on now"
-- (§2.4): Ro.kindNow, which every site that used to ask "has a job or is training, all day" goes through (R.offDuty, the
-- layout's workers and guards, Sh.standsWatch, Tasks, the report, the routines' busy test), and Ro.kindAt for a slot that
-- isn't on (the call's plan, the Posts rows). Written by Manage.setRoster (a player's edit, which locks the row; until
-- S15b the old Shift... / Guard post... buttons write through it too) and by the assigner (auto rows: the auto-schedule
-- block below, S14e, which runs RosterRules.autoAssign from Sh.tickBase and inside Apply). Someone away on a mission keeps
-- their row in the mission's snapshot and is written through Missions.patchSnapshot. A player's edit is one Apply per
-- base (§2.5): every row is checked before anything is written, one breach refuses the lot with the cells named, a record
-- mid-move comes back as "moving", then the assigner's frozen run around the new rows and one light retag (Sh.retagChanged).
--   No row   off duty: the default row, Free by day and evening and Sleep at night (decision 24: no tiredness "Auto" inside
--            the schedule). At an auto-scheduled base (base.autoRoster ~= false, the default) the assigner deals them a
--            row within a game minute; with the switch off this is what they do.
--   Now      kindNow(record, base): nil with the schedule off; "guard" for either side of an open hand-over and for a
--            cover's holder (overtime, a stand-in, an early relief), whatever their cell says, or the call would drop a
--            guard whose next shift is Work from their own hand-over; "free" for a guard relieved early this shift (they
--            may nap); else the cell for the shift that is on (the engine's slot, which turns over at the call), with
--            the fall-backs to Free: a Trip cell (the roster's trips run it when it is due: the block near the end, S17a;
--            at home in it they are Free), a Work cell at a base with no materials store, a Train cell with no training
--            under way.
--   Busy     busy(base, record): not free for a daily routine (Schedule.lua's S.eligible; S14c, §2.4 and §2.12): asleep
--            (a live sleep block, in either mode); on the schedule also anyone not on a Free shift now - Guard, Work,
--            Train, Sleep, and a guard relieved early, who rests - anyone on a post, and anyone whose next shift is a task
--            (Guard, Work, Train) called within the hour. The all-day tests (a pin, a job, a training) belong to the
--            tiredness world: on the schedule a trainee in their Free shift is free. Someone with a Trip cell is never a
--            routine's (Ro.hasTrip, S17a): the roster sends them.
--   Trips    Ro.tripTick (from Sh.tickBase each minute): at a shift's start the people whose Trip cell starts in it and is
--            due today leave in parties of four (Ro.tripsDue), once a day per trip and shift (R.data().rosterTrips).
--   Modes    one store per mode (§4.2, S14f, the block at the end): on the schedule the facts are the row; by tiredness the
--            pin and the job. The mode is per base (revision 4: base.shiftMode, chosen on the Schedule tab, else the
--            option). Ro.modeTick (from R.tick) converts a base once when its mode differs from the one it last ran
--            (base.rosterMode) - a locked row's pin and job out, the row parked in rosterOff; back, the parked row or
--            Ro.fromLegacy from the pin, the pick and the job (§4.3) - and runs the clock-world migration on the first
--            tick of a base that never ran it.
-- Every number and rule is in docs/tuning.md ("Daily life (Phase 6: the schedule)").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/RosterRules"
local J = ProjectALifeJimmy
local R = J.Residents
local RR = J.RosterRules

local Ro = { metrics = { written = 0, cleared = 0, refused = 0, demoted = 0 } }
R.roster = Ro

local function B() return J.BaseAreas end

-- The schedule runs at this base: the base is on it (Residents_Shifts on, and its mode - base.shiftMode, else
-- Residents_ShiftMode - is the schedule) and it has a crew (here or away). No post is needed (§2.13).
function Ro.on(base)
    return type(base) == "table" and R.scheduleOn(base) and R.headcount(base.id) > 0
end

-- Their row, or nil (no row: Auto, §2.7). record: an A-Life record, or anything with a memory (a snapshot).
function Ro.of(record)
    local res = R.residentOf(record)
    return res and type(res.roster) == "table" and res.roster or nil
end

-- Their role ({ k, job }), or nil: All-rounder.
function Ro.roleOf(record)
    local res = R.residentOf(record)
    return res and type(res.role) == "table" and res.role or nil
end

-- A row is locked when a player made it (no auto flag, §2A.2). nil with no row.
function Ro.locked(record)
    local row = Ro.of(record)
    if row == nil then return nil end
    return row.auto ~= true
end

-- What RosterRules.validate needs to know about this base and this person (memory: theirs, record or snapshot).
function Ro.context(base, memory, who)
    local M = R.manage
    return { posts = type(base) == "table" and base.posts or {}, store = type(base) == "table" and #B().materialStores(base) > 0,
        jobOk = M and type(base) == "table" and M.jobsOk(base) or nil, jobs = M and M.jobs or {}, training = type(memory) == "table" and type(memory.jimmyTraining) == "table",
        areaOk = function(area)
            local Ms = R.missions
            if Ms == nil or type(Ms.prepare) ~= "function" then return nil, "no_area" end
            local ok, why = Ms.prepare("patrolArea", base, who, { area = area })
            if type(ok) ~= "table" then return nil, why or "no_area" end
            return true
        end }
end

-- The row as it will be stored, or nil, errors ({ { slot, k, a } }): RosterRules.validate with this base's facts.
function Ro.validate(row, base, memory, who)
    return RR.validate(row, Ro.context(base, memory, who))
end

-- Everyone of the base with a row, at home and away: { { uid, memory, away } }, in no promised order. Away: on a mission
-- (jimmyMission set: still a record while they walk out or patrol an area) or a snapshot in the missions data, whose
-- memory is the snapshot's: read it; write it through Missions.patchSnapshot.
function Ro.everyone(base)
    local out = {}
    for _, record in ipairs(R.residents(base.id)) do
        out[#out + 1] = { uid = record.uid, memory = record.memory, record = record, away = (type(record.memory) == "table" and record.memory.jimmyMission ~= nil) or nil }
    end
    local Ms = R.missions
    for _, row in ipairs(Ms and type(Ms.awayRecords) == "function" and Ms.awayRecords(base.id) or {}) do
        out[#out + 1] = { uid = row.uid, memory = row.memory, away = true }
    end
    return out
end

-- Who else names this post in this shift (one named guard per post per shift, §2.5; someone away counts, as Manage.pin
-- counts them today): { uid, ... } without `except`.
function Ro.namedFor(base, slot, post, except)
    local key, out = RR.postKey(post), {}
    if key == nil then return out end
    for _, p in ipairs(Ro.everyone(base)) do
        local row = Ro.of(p)
        local cell = row and row[slot] or nil
        if p.uid ~= except and type(cell) == "table" and cell.k == "guard" and RR.postKey(cell.post) == key then out[#out + 1] = p.uid end
    end
    return out
end

-- ---------------------------------------------------------------- what they are on (§2.4, S14b)
-- No row: off duty (decision 24). Never written to a record: Ro.of says nil, every reader falls back to this.
Ro.defaultRow = { v = 1, day = { k = "free" }, evening = { k = "free" }, night = { k = "sleep" } }
-- Can a Worker's or a Work cell's job run at this base (Manage's jobOk; a cell with no job: the materials store, as before)?
function Ro.jobOk(base, job)
    local M = R.manage
    if M == nil or job == nil or M.jobs[job] == nil then return type(base) == "table" and #B().materialStores(base) > 0 end
    return M.jobOk(base, job) == true
end

-- Does this job need something besides the materials store (job.requires)?
function Ro.ownNeeds(job)
    local M = R.manage
    local def = M and M.jobs[job] or nil
    for _, need in ipairs(def and def.requires or {}) do
        if need ~= "store:materials" then return true end
    end
    return false
end

-- Why a Worker's or a Work cell's job can't run at this base, as a fall-back reason: "no_store" (the materials store, as
-- before jobs had needs of their own), "no_dropbox" (the quartermaster's), "no_food_store" (the farmer's), or nil when it can.
function Ro.jobWhy(base, job)
    if Ro.jobOk(base, job) then return nil end
    local M = R.manage
    if M == nil or job == nil or M.jobs[job] == nil then return "no_store" end
    local _, why = M.jobOk(base, job)
    if why == "no_dropbox" or why == "no_food_store" then return why end
    return "no_store"
end

-- A cell that falls back to Free, by reason (kindNow's third result)
Ro.fallbacks = { trip = true, no_store = true, no_dropbox = true, no_food_store = true, not_training = true, no_cell = true }

-- The base's Auto-schedule switch (§2A.2): base.autoRoster, nil = on. Read by the assigner (Ro.autoTick); set by Ro.setAuto
-- (the admin Debug entry of the bridge in §5, until S15c's button), transmitted with the base data.
function Ro.autoOn(base) return type(base) == "table" and base.autoRoster ~= false end

function Ro.setAuto(base, on)
    if type(base) ~= "table" then return false end
    if on == false then base.autoRoster = false else base.autoRoster = nil end   -- (nil = on: the default reads as on in a schedule world)
    if B() and type(B().transmit) == "function" then B().transmit() end
    return true
end

-- The schedule runs at this record's base: the base's mode (cheap: the record is a resident of it, so it has a crew;
-- Ro.on counts heads for callers with a bare base).
local function running(base) return type(base) == "table" and R.scheduleOn(base) end

-- The slot that is on at this base: the engine's (Sh.current, which turns over at the call), else the roster shift at
-- the time of day read the engine's way (callLead early).
function Ro.slotNow(base, tod)
    local Sh = R.shifts
    local st = Sh ~= nil and Sh.on(base) and Sh.current(base) or nil
    if st ~= nil and st.watch ~= nil then return st.watch end
    tod = tod or J.timeOfDay() or 0
    return RR.shiftAt(tod + (Sh and Sh.callLead or 0))
end

-- Their kind for a slot (a shift id), with the fall-backs of §2.4 rule 4. Returns kind, cell, why (a fall-back's reason:
-- "trip", "no_store", "no_dropbox", "no_food_store", "not_training", "no_cell"; nil when the cell stands). nil with the schedule off at the base.
function Ro.kindAt(record, base, slot)
    if not running(base) then return nil end
    local row = Ro.of(record) or Ro.defaultRow
    local k, cell = RR.kindAt(row, slot)
    if k == nil then return "free", nil, "no_cell" end
    if k == "trip" then return "free", cell, "trip" end
    if k == "work" then
        local why = Ro.jobWhy(base, cell and cell.job)
        if why ~= nil then return "free", cell, why end
    end
    if k == "train" and not (type(record.memory) == "table" and type(record.memory.jimmyTraining) == "table") then return "free", cell, "not_training" end
    return k, cell
end

-- What they are on now (the header). opts.plan: the roster alone for the slot (the call's plan, the Posts rows), no
-- hand-over, cover or early relief counted; opts.slot: that shift instead of the one on. Returns kind, cell, why ("handover",
-- the cover's kind, "relieved", or kindAt's).
function Ro.kindNow(record, base, opts)
    if not running(base) then return nil end
    local Sh = R.shifts
    local plan = type(opts) == "table" and opts.plan == true
    local slot = type(opts) == "table" and opts.slot or nil
    local st = Sh ~= nil and Sh.on(base) and Sh.current(base) or nil
    if slot == nil then slot = st ~= nil and st.watch or Ro.slotNow(base) end
    if st ~= nil and not plan then
        for _, h in pairs(st.handovers) do
            if h.out == record.uid or h.inn == record.uid then return "guard", nil, "handover" end
        end
        for _, c in pairs(st.covers) do
            if c.uid == record.uid then return "guard", nil, c.kind end
        end
    end
    local k, cell, why = Ro.kindAt(record, base, slot)
    if k == "guard" and st ~= nil and not plan and Sh.relieved(st, record.uid) then return "free", cell, "relieved" end
    return k, cell, why
end

-- Everyone's kind and named post for one layout: uid -> { k, post (the index of a named Guard post that still exists, else
-- nil: any post), cell }. opts as kindNow's. nil with the schedule off at the base.
function Ro.kinds(base, residents, opts)
    if not running(base) then return nil end
    local out = {}
    for _, r in ipairs(residents) do
        local k, cell, why = Ro.kindNow(r, base, opts)
        local post = k == "guard" and type(cell) == "table" and cell.k == "guard" and RR.postIndex(base.posts, cell.post) or nil
        out[r.uid] = { k = k, post = post, cell = cell, why = why }
    end
    return out
end

-- Who stands a post this layout (§2.6 levels 1 and 3; Sh.deal's successor): named = { [post index] = record } (the first
-- in list order to name a post that exists keeps it: a second reads as any post, §2.5), any = { record, ... } in list
-- order. Everyone whose kind is guard and who isn't on clean-up duty. kinds: Ro.kinds, or made here.
function Ro.guards(base, residents, opts, kinds)
    kinds = kinds or Ro.kinds(base, residents, opts)
    local named, any = {}, {}
    if kinds == nil then return named, any, nil end
    for _, r in ipairs(residents) do
        local e = kinds[r.uid]
        if e ~= nil and e.k == "guard" and not R.onDuty(r) then
            if e.post ~= nil and named[e.post] == nil then named[e.post] = r else any[#any + 1] = r end
        end
    end
    return named, any, kinds
end

-- Not free for a daily routine (the header's Busy). nowH, tod: the clock, read when nil. (Someone whose row has a Trip cell
-- is never a routine's at all, picked by hand or not: Schedule.lua's S.eligible asks Ro.hasTrip first, S17a.)
function Ro.busy(base, record, nowH, tod)
    local Sh = R.shifts
    if Sh == nil then return false end
    if Sh.asleep(record, nowH) then return true end
    if not running(base) then return false end
    local m = type(record.memory) == "table" and record.memory or {}
    if m.jimmyTargetHold == true then return true end
    local k, _, why = Ro.kindNow(record, base)
    if k ~= "free" or why == "relieved" then return true end
    tod = tod or J.timeOfDay()
    if tod == nil then return false end
    local nxt = RR.nextShift(Ro.slotNow(base, tod))
    local kn = Ro.kindAt(record, base, nxt)
    if kn ~= "guard" and kn ~= "work" and kn ~= "train" then return false end
    return J.mod(Sh.callHour(Sh.watch(nxt)) - tod, 24) < Sh.calledWithinHours
end

-- The Posts rows (§2.6, §2A.7): posts[i][shift] = { uid, how } or false (nobody), how one of named, any, handover (the
-- shift's outgoing guard still on it while the relief walks), stays (overtime), sub, early, away (a named guard who is out
-- on a mission, in a shift to come). The shift that is on is read from the live layout with its hand-overs and covers;
-- the other two from the plan layout for that shift, so the grid cannot promise what the engine won't do.
function Ro.coverage(base)
    local Sh = R.shifts
    local out = { posts = {}, now = nil, on = false }
    if Sh == nil or not Sh.on(base) then return out end
    out.on = true
    local st = Sh.current(base)
    out.now = st and st.watch or nil
    local home = R.atHome(base.id)
    local posts = base.posts or {}
    local away = {}
    for _, p in ipairs(Ro.everyone(base)) do
        local row = p.away and Ro.of(p) or nil
        for _, s in ipairs(row and RR.shifts or {}) do
            local c = row[s]
            local key = type(c) == "table" and c.k == "guard" and RR.postKey(c.post) or nil
            if key ~= nil then
                away[s] = away[s] or {}
                if away[s][key] == nil then away[s][key] = p.uid end
            end
        end
    end
    for i in ipairs(posts) do out.posts[i] = {} end
    for _, s in ipairs(RR.shifts) do
        local live = st ~= nil and s == st.watch
        local opts
        if not live then opts = { plan = true, slot = s } end   -- (live: nil; `live and nil or ...` would give the plan)
        local lay = R.layout(base, home, opts)
        local kinds = Ro.kinds(base, home, opts) or {}
        local byPost = {}
        for _, r in ipairs(home) do
            local p = lay[r.uid]
            local i = p and p.hasPost and R.postIndexAt(base, p.spot) or nil
            if i and byPost[i] == nil then byPost[i] = r end
        end
        for i, post in ipairs(posts) do
            local r, cell = byPost[i], false
            if r ~= nil then
                local e, how = kinds[r.uid], "any"
                local key = RR.postKey(post)
                if e ~= nil and e.post == i then how = "named" end
                if live then
                    local c = st.covers[key]
                    if st.handovers[key] ~= nil and st.handovers[key].out == r.uid then how = "handover"
                    elseif c ~= nil and c.uid == r.uid then how = c.kind == "overtime" and "stays" or c.kind end
                end
                cell = { uid = r.uid, how = how }
            elseif not live and away[s] ~= nil and away[s][RR.postKey(post)] ~= nil then
                cell = { uid = away[s][RR.postKey(post)], how = "away" }
            end
            out.posts[i][s] = cell
        end
    end
    return out
end

-- ---------------------------------------------------------------- auto-schedule (§2A.5, §2A.6; S14e)
-- The assigner on the server: every game minute (Ro.autoTick from Sh.tickBase, before the call) a signature of the
-- deal's inputs is compared with the last one, and a run (RosterRules.autoAssign, then one reg.update per changed row)
-- happens only when it differs - a recruit, a death, a post, the store, a role, a lock, a training, someone leaving or
-- home, the switch - or at a call with the settle mark set. Between two calls the run is frozen (the shift that is on
-- keeps its column, except a Free cell that becomes Guard on an empty post or Sleep, and a newcomer's); at a call it is
-- full. The run's own output is not in the signature (an auto row's cells at home), so a deal never triggers itself.
--   Away    someone on a mission with a row is held (away = true: their watches stay theirs, nothing new) unless their cell
--           for the shift that is on is Guard: then they are out - left out of the list, so their watches are dealt to
--           others - from the call their watch comes up at (or at once, sent out during it). Home again they are `back`
--           (st.autoAway: away at this base's last run) and give way in the running column.
--   Alarm   with the base alarm live for anyone at home (R.alarmed) a run waits, at most autoHoldHours from the minute
--           it was first due (st.autoWaitH); the old signature is kept, so it runs the minute the alarm ends.
--   Writes  only plan.changed, each under the record's revision; a refused write clears st.autoSig (tried again next
--           minute) and keeps st.autoAway. Then the tick's light retag (changed.any): a player's order survives a deal.
--   News    one line per run that wrote rows (a newcomer dealt in, or the schedule changed for n people), none for a run
--           a player's own command caused (Ro.autoNow: Apply, a role, a lock, the switch, Deal again, Fill the gaps -
--           Manage.setRoster / setRole / setLock / setAutoRoster / deal, S14e2).
--   Need    each run ends with the people-needed count (Ro.needOf: RosterRules.need over the plan just dealt, and the open
--           slots), kept in st.autoNeed with the run's signature; the report reads it (Ro.needReport) and deals nothing.
--           With the switch off it is worked out for the report once per change, every row locked. The report's other
--           fields (Ro.baseReport: the switch, how many rows are locked, who stands two watches, which Scavenger is kept
--           home; Ro.roleNote: why a role is not met) are read off the rows.
--   Open    `tied` is no trigger by itself (an order can last a minute), with one exception, the design's one mid-shift
--           case (§2A.5): a run that left a slot open (need.open > 0) with someone at home tied keeps those uids in
--           st.autoTied, and the first minute one of them is untied is a run (frozen: a Free cell becomes Guard on the empty
--           post and they walk). A run that leaves nothing open, or nobody tied, clears it; so does the call.
--   State   st.autoSig, st.autoSettle (true, or "fresh" after Deal again: the next call deals fresh), st.autoAway,
--           st.autoWaitH, st.autoMissed (a call's run the alarm held: a frozen run follows when the hold lifts, and the
--           mark stays for the next call), st.autoNeed, st.autoTied, st.autoScavs (the Scavengers the last full run tried:
--           Ro.keptWhy). All in Sh.current's memory: lost on a restart, rebuilt by the first tick.
Ro.autoHoldHours = 1   -- the longest the base alarm holds a run back
Ro.autoSlowMs = 50     -- a deal that takes longer is logged
Ro.rosterTrips = true  -- the deal writes Trip cells (a Scavenger's pair), which Ro.tripTick fires (S17a, the block below); with
                       -- Residents_Routines off nothing fires, so the deal is told trips are off and a Scavenger stands watch
Ro.stayConducts = { medic = true, leader = true }   -- (A-Life's memory.conduct: the first kept home from a trip, the last sent)
Ro.byShiftKeys = { day = "IGUI_ALJ_Roster_ByDay", evening = "IGUI_ALJ_Roster_ByEvening", night = "IGUI_ALJ_Roster_ByNight" }   -- (the News line's "by day")
Ro.metrics.runs, Ro.metrics.dealt, Ro.metrics.autoRefused, Ro.metrics.held, Ro.metrics.slow = 0, 0, 0, 0, 0

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function cellSig(c)
    if type(c) ~= "table" then return "-" end
    return table.concat({ tostring(c.k), RR.postKey(c.post) or "", tostring(c.job or ""), tostring(c.trip or ""), tostring(c.every or "") }, ":")
end
local function rowSig(row)
    if type(row) ~= "table" then return "-" end
    return cellSig(row.day) .. "/" .. cellSig(row.evening) .. "/" .. cellSig(row.night)
end
local function copyCell(c)
    if type(c) ~= "table" then return nil end
    return { k = c.k, post = type(c.post) == "table" and { x = c.post.x, y = c.post.y, z = c.post.z } or nil, job = c.job, trip = c.trip,
        every = c.every, area = type(c.area) == "table" and { x1 = c.area.x1, y1 = c.area.y1, x2 = c.area.x2, y2 = c.area.y2 } or nil }
end

-- What the deal is told about the base besides its posts (opts of RosterRules.autoAssign, less frozen / fresh): the
-- materials store, trips (Residents_Routines on, and Ro.rosterTrips), keepHome (Residents_RoutineKeepHome, the routines' own).
function Ro.routinesOn() return J.opt("Residents_Routines", true) == true end
function Ro.autoOpts(base)
    local M = R.manage
    return { store = type(base) == "table" and #B().materialStores(base) > 0,
        jobOk = M and type(base) == "table" and M.jobsOk(base) or nil, trips = Ro.rosterTrips == true and Ro.routinesOn(),
        keepHome = math.max(0, math.floor(tonumber(J.opt("Residents_RoutineKeepHome", 2)) or 2)) }
end

-- Cannot walk to a post this minute (§2A.5: not named for one standing empty now): under a player's order, on an alert
-- or an errand, asleep.
function Ro.tied(record, base, nowH)
    local m = type(record.memory) == "table" and record.memory or {}
    local Sh = R.shifts
    return type(m.jimmyOrder) == "table" or m.jimmyAlert ~= nil or R.onErrand(record, base.id) or (Sh ~= nil and Sh.asleep(record, nowH))
end

-- Everyone the deal sees at this base and the signature of its inputs: { people (RosterRules.autoAssign's list, in no
-- order), sig, home (the records at home), awayNow (uid -> true for everyone away, held or out), tied (uid -> true for
-- everyone at home who cannot walk to a post this minute: not in the signature, read by the open-slot trigger) }. shift: the shift that
-- is on (at a call, the one being called: an away person whose cell for it is Guard is out). st: the base's state
-- (autoAway for `back`). all: R.residents(base.id) when the caller has it. allLocked: every row counts as locked (its
-- cells in the signature too): Fill the gaps and the people-needed count with the switch off (§2A.4, §2A.7).
function Ro.autoGather(base, shift, st, all, allLocked)
    local people, home, awayNow, tied = {}, {}, {}, {}
    local parts = { Ro.autoOn(base) and "on" or "off" }
    if allLocked then parts[#parts + 1] = "all-locked" end
    for _, p in ipairs(base.posts or {}) do parts[#parts + 1] = RR.postKey(p) or "?" end
    local o = Ro.autoOpts(base)
    parts[#parts + 1] = string.format("store=%s trips=%s routines=%s keep=%d", tostring(o.store), tostring(o.trips), tostring(Ro.routinesOn()), o.keepHome)
    -- (jobs whose answer isn't the materials store's: none for jobs that only need it, so their signature stays as it was;
    -- a job with needs of its own, the quartermaster's drop box, adds a part only while it can run, so a base that never
    -- marks one isn't dealt again by the update, and marking or removing it deals once)
    local M = R.manage
    for _, id in ipairs(M and M.jobOrder or {}) do
        local v = type(o.jobOk) == "table" and o.jobOk[id] or nil
        if Ro.ownNeeds(id) then
            if v == true then parts[#parts + 1] = "job:" .. id .. "=true" end
        elseif (v == true) ~= (o.store == true) then parts[#parts + 1] = "job:" .. id .. "=" .. tostring(v) end
    end
    local nowH = J.worldHours()
    local away = {}
    for _, r in ipairs(all or R.residents(base.id)) do
        -- (a resident trader isn't dealt: their Free and Guard shifts are spent at the stall, R.tradesNow)
        if R.traderOf(r) ~= nil then
        -- (an A-Life 1.5 companion is away with the player who has them: dealt no shift and no trip, J.alifeCompanion)
        elseif type(r.memory) == "table" and r.memory.jimmyMission == nil and not J.alifeCompanion(r.memory) then home[#home + 1] = r
        else away[#away + 1] = r end
    end
    local Ms = R.missions
    for _, a in ipairs(Ms and type(Ms.awayRecords) == "function" and Ms.awayRecords(base.id) or {}) do away[#away + 1] = a end
    local function person(r)
        local res, m = R.residentOf(r) or {}, type(r.memory) == "table" and r.memory or {}
        local row, role = Ro.of(r), Ro.roleOf(r)
        return { uid = r.uid, since = tonumber(res.since) or 0, role = role and role.k or nil, job = role and role.job or nil,
            locked = row ~= nil and (allLocked == true or row.auto ~= true), roster = row, training = type(m.jimmyTraining) == "table",
            stay = Ro.stayConducts[m.conduct] == true }
    end
    local lines = {}
    local wasAway = st and type(st.autoAway) == "table" and st.autoAway or {}
    for _, r in ipairs(home) do
        local p = person(r)
        p.tied = Ro.tied(r, base, nowH) == true
        if p.tied then tied[r.uid] = true end
        p.back = wasAway[r.uid] == true
        people[#people + 1] = p
        lines[#lines + 1] = table.concat({ tostring(p.uid), tostring(p.role or ""), tostring(p.job or ""), p.locked and "L" or "A",
            p.training and "T" or "", p.stay and "S" or "", p.locked and rowSig(p.roster) or "" }, "|")
    end
    for _, r in ipairs(away) do
        awayNow[r.uid] = true
        local p = person(r)
        if p.roster ~= nil then
            local c = p.roster[shift]
            local out = type(c) == "table" and c.k == "guard"
            if not out then
                p.away = true
                people[#people + 1] = p
            end
            lines[#lines + 1] = table.concat({ tostring(p.uid), out and "out" or "held", rowSig(p.roster) }, "|")
        end
    end
    table.sort(lines)   -- (R.residents' order is by index, which R.reassign renumbers: the signature must not depend on it)
    for _, l in ipairs(lines) do parts[#parts + 1] = l end
    return { people = people, sig = table.concat(parts, ";"), home = home, awayNow = awayNow, tied = tied }
end

-- The signature alone (the report, the tests).
function Ro.autoSig(base, shift, st) return Ro.autoGather(base, shift, st).sig end

-- The base alarm is live for someone at home (S5: nothing is dealt during a fight).
function Ro.alarmLive(home, nowH)
    for _, r in ipairs(home) do if R.alarmed(r, nowH) then return true end end
    return false
end

-- The News line for a run (the News tab, no note on screen): one row written for a newcomer, "Hal was dealt in (Roof by
-- day)" with their first Guard cell (or "with no watch"); one row for someone who had one, "the schedule changed for
-- Hal"; several, "the schedule changed for 3 people". record / row: the one row's.
local function tellNews(base, written, newcomer, record, row)
    if R.news == nil then return end
    if written ~= 1 then return R.news.add(base.id, "IGUI_ALJ_Roster_Changed", { written }) end
    local name = J.nameOf(record, record.uid)
    if not newcomer then return R.news.add(base.id, "IGUI_ALJ_Roster_ChangedOne", { name }) end
    for _, s in ipairs(RR.shifts) do
        local c = row[s]
        local i = type(c) == "table" and c.k == "guard" and RR.postIndex(base.posts, c.post) or nil
        if i ~= nil then
            -- (the shift as a key, "by day" / "in the evening" / "at night": J.t translates a key argument on the client that
            -- shows the line; a server has only English, so a translated word sent from here would read wrong there)
            return R.news.add(base.id, "IGUI_ALJ_Roster_DealtIn", { name, J.BaseAreas.postLabelKeyed(base.posts[i], i), Ro.byShiftKeys[s] or "IGUI_ALJ_Roster_ByDay" })
        end
    end
    return R.news.add(base.id, "IGUI_ALJ_Roster_DealtInOff", { name })
end

-- How many more people would cover every post (§2A.4, §2A.7), worked out from a plan just dealt: { open (slots nobody is
-- named for), people (RosterRules.need: the fewest All-rounders that would cover them), slots = { { post, shift } } (the
-- open ones, post 1 first, night, evening, day) }. Kept in st.autoNeed with the run's signature, so a report deals nothing.
function Ro.needOf(people, base, opts, plan)
    local posts = base.posts or {}
    local slots = {}
    for i = 1, #posts do
        for _, s in ipairs(RR.dealOrder) do
            local col = type(plan.cover) == "table" and plan.cover[s] or nil
            if col == nil or col[i] == false or col[i] == nil then slots[#slots + 1] = { post = i, shift = s } end
        end
    end
    local n = 0
    if #slots > 0 then n = RR.need(people, posts, opts, plan) end
    return { open = #slots, people = n, slots = slots }
end

-- One run: the deal over `people` (Ro.autoGather's), then plan.changed written row by row under each record's revision.
-- frozen: the shift that is on (nil at a call: a full run). o: { fresh (Deal again), quiet (no News line: a player's own
-- command), why (for the log) }. Returns { written, refused, changed, plan, ms, need (Ro.needOf) }.
function Ro.autoRun(base, frozen, people, o)
    o = type(o) == "table" and o or {}
    local reg = actors()
    local opts = Ro.autoOpts(base)
    opts.frozen, opts.fresh = frozen, o.fresh == true
    local t0 = J.nowMs()
    local plan = RR.autoAssign(people, base.posts or {}, opts)
    local need = Ro.needOf(people, base, opts, plan)
    local ms = math.floor(J.nowMs() - t0)   -- (whole: %d of a double is not promised in Kahlua)
    Ro.metrics.runs = Ro.metrics.runs + 1
    if ms > Ro.autoSlowMs then
        Ro.metrics.slow = Ro.metrics.slow + 1
        J.log(string.format("residents: the deal at %s took %d ms (%d people, %d posts, %d checks, %d trials%s)", tostring(base.id), ms, #people,
            #(base.posts or {}), tonumber(plan.steps) or 0, tonumber(plan.trials) or 0, plan.capped and ", capped" or ""))
    end
    if plan.capped then J.log(string.format("residents: the deal at %s hit its %d-step cap: direct candidates only", tostring(base.id), RR.maxSteps)) end
    local hadRow = {}
    for _, p in ipairs(people) do hadRow[p.uid] = p.roster ~= nil end
    local written, refused, newcomers, lastRow, lastRecord = 0, 0, 0, nil, nil
    for _, uid in ipairs(plan.changed) do
        local record = reg and type(reg.read) == "function" and reg.read(uid) or nil
        local src = plan.rows[uid]
        local row = { v = RR.v, auto = true, day = copyCell(src.day), evening = copyCell(src.evening), night = copyCell(src.night) }
        if record ~= nil and type(reg.update) == "function" and reg.update(uid, record.revision, function(x)
                    x.memory = type(x.memory) == "table" and x.memory or {}
                    x.memory.jimmyResident = type(x.memory.jimmyResident) == "table" and x.memory.jimmyResident or {}
                    x.memory.jimmyResident.roster = row
                end) ~= nil then
            written = written + 1
            lastRow, lastRecord = row, record
            if not hadRow[uid] then newcomers = newcomers + 1 end
        else
            refused = refused + 1
        end
    end
    Ro.metrics.dealt = Ro.metrics.dealt + written
    Ro.metrics.autoRefused = Ro.metrics.autoRefused + refused
    if written > 0 then
        if not o.quiet then tellNews(base, written, newcomers == 1 and not hadRow[lastRecord.uid], lastRecord, lastRow) end
        J.log(string.format("residents: the deal at %s (%s%s) wrote %d row(s)%s%s: %d checks, %d ms", tostring(base.id), o.why or "run",
            frozen and (", " .. frozen .. " frozen") or ", full", written, newcomers > 0 and string.format(", %d dealt in", newcomers) or "",
            refused > 0 and string.format(", %d refused", refused) or "", tonumber(plan.steps) or 0, ms))
    elseif refused > 0 then
        J.log(string.format("residents: the deal at %s wrote nothing: %d row(s) refused mid-move, tried again next minute", tostring(base.id), refused))
    end
    return { written = written, refused = refused, changed = #plan.changed, plan = plan, ms = ms, need = need }
end

-- The run's people-needed count kept with its signature (the report reads it, §2A.7).
local function keepNeed(st, out, sig)
    if type(out) ~= "table" or type(out.need) ~= "table" then return end
    st.autoNeed = { open = out.need.open, people = out.need.people, slots = out.need.slots, sig = sig }
end

-- Who was tied at a run that left a slot open (st.autoTied), or nil: the open-slot trigger's memory.
local function keepTied(st, out, g)
    st.autoTied = nil
    if type(out) ~= "table" or type(out.need) ~= "table" or (tonumber(out.need.open) or 0) <= 0 then return end
    if type(g) ~= "table" or type(g.tied) ~= "table" or J.isEmpty(g.tied) then return end
    st.autoTied = g.tied
end

-- Someone tied at the last run that left a slot open is free to walk now.
local function untied(st, g)
    if type(st.autoTied) ~= "table" then return false end
    for uid in pairs(st.autoTied) do
        if not (type(g.tied) == "table" and g.tied[uid] == true) then return true end
    end
    return false
end

-- Each game minute from Sh.tickBase, before the call. called: this minute is a call (shift: the shift being called; else
-- the one on). changed.any is set when rows were written (the tick's light retag). all: R.residents(base.id) if read.
function Ro.autoTick(base, st, nowH, called, changed, shift, all)
    if type(st) ~= "table" or shift == nil then return false end
    if not (R.scheduleOn(base) and Ro.autoOn(base)) then   -- (Sh.tickBase is per base with a crew: Ro.on's head count is not read again)
        st.autoSig, st.autoWaitH, st.autoMissed, st.autoTied, st.autoScavs = nil, nil, nil, nil, nil
        return false
    end
    st.autoAway = type(st.autoAway) == "table" and st.autoAway or {}
    local g = Ro.autoGather(base, shift, st, all)
    local differs = g.sig ~= st.autoSig or untied(st, g)
    if not (differs or (called and st.autoSettle ~= nil) or st.autoMissed == true) then
        st.autoWaitH = nil
        return false
    end
    if Ro.alarmLive(g.home, nowH) then
        if st.autoWaitH == nil then
            st.autoWaitH = nowH
            Ro.metrics.held = Ro.metrics.held + 1
        end
        if nowH - st.autoWaitH < Ro.autoHoldHours then
            if called then st.autoMissed, st.autoSettle = true, st.autoSettle or true end
            return false
        end
    end
    st.autoWaitH, st.autoMissed = nil, nil
    local frozen = (not called) and shift or nil
    local out = Ro.autoRun(base, frozen, g.people, { fresh = called and st.autoSettle == "fresh", why = called and "call" or "change" })
    if called then st.autoSettle, st.autoScavs = nil, Ro.scavengersOf(g.people)
    elseif st.autoSettle ~= "fresh" then st.autoSettle = true end
    if out.refused > 0 then st.autoSig = nil
    else st.autoSig, st.autoAway = g.sig, g.awayNow end
    keepNeed(st, out, g.sig)
    keepTied(st, out, g)
    if out.written > 0 and type(changed) == "table" then changed.any = true end
    return out.written > 0
end

-- The run inside a player's own command (Apply, a role, a lock, the switch, Deal again, Fill the gaps): a frozen run at
-- once, no News line, the new signature stored so the next tick runs nothing. o.fresh: Deal again (the settle mark
-- "fresh", so the next call deals the running column fresh too). o.fill: Fill the gaps with the switch off (§2A.7): the
-- same deal once with every row locked, so only people with no row get one (auto rows, which nothing touches again until
-- the switch is on); it stores no signature or mark (the tick clears them while the switch is off) but keeps the count.
-- Returns the run, "held" while the alarm is live (the tick deals when it is over: the change is in the signature), or nil
-- when nothing runs here. The caller retags.
function Ro.autoNow(base, o)
    local Sh = R.shifts
    o = type(o) == "table" and o or {}
    local fill = o.fill == true
    if Sh == nil or not Sh.on(base) or not Ro.on(base) or not (fill or Ro.autoOn(base)) then return nil end
    local st = Sh.current(base)
    if st == nil then return nil end
    st.autoAway = type(st.autoAway) == "table" and st.autoAway or {}
    local nowH = J.worldHours()
    local g = Ro.autoGather(base, st.watch, st, nil, fill)
    if Ro.alarmLive(g.home, nowH) then return "held" end
    local fresh = o.fresh == true and not fill
    local out = Ro.autoRun(base, st.watch, g.people, { fresh = fresh, quiet = true, why = o.why or "command" })
    if fill then
        keepNeed(st, out, Ro.autoGather(base, st.watch, st, nil, true).sig)   -- (the signature after the writes: the rows it wrote are locked in it)
        return out
    end
    if fresh or st.autoSettle == "fresh" then st.autoSettle = "fresh" else st.autoSettle = true end
    if out.refused > 0 then st.autoSig = nil else st.autoSig, st.autoAway = g.sig, g.awayNow end
    keepNeed(st, out, g.sig)
    keepTied(st, out, g)
    st.autoWaitH, st.autoMissed = nil, nil
    return out
end

-- The people-needed count for the report (§2A.7): the last run's (st.autoNeed) while the switch is on - nil before the
-- first run after a start - and, with the switch off, worked out here once per change with every row locked (a hand-made
-- schedule gets the same count), kept under that signature. nil where the schedule doesn't run.
function Ro.needReport(base)
    local Sh = R.shifts
    if Sh == nil or not Sh.on(base) or not Ro.on(base) then return nil end
    local st = Sh.current(base)
    if st == nil then return nil end
    local function shown() return type(st.autoNeed) == "table" and { open = st.autoNeed.open, people = st.autoNeed.people, slots = st.autoNeed.slots } or nil end
    if Ro.autoOn(base) then return shown() end
    local g = Ro.autoGather(base, st.watch, st, nil, true)
    if type(st.autoNeed) == "table" and st.autoNeed.sig == g.sig then return shown() end
    local opts = Ro.autoOpts(base)
    local plan = RR.autoAssign(g.people, base.posts or {}, opts)
    keepNeed(st, { need = Ro.needOf(g.people, base, opts, plan) }, g.sig)
    return shown()
end

-- Why the base could not give someone what their role asks (the `!` on the Role column, §2A.7), or nil: no_post (a Sentry
-- with no post for both watches), no_store (a Worker at a base with no materials store), no_dropbox (a quartermaster at a
-- base with no drop box), no_food_store (a farmer at a base with no Food store), trips_off (a Scavenger where the
-- deal writes no trips: Residents_Routines off), a Scavenger home from the trips for one of Ro.keptWhy's reasons (training,
-- keep_home, pending, kept), on_watch (a Worker standing a watch in place of a Work shift). The ones read off the row are
-- only said of an auto row: a locked row is the player's. Text keys IGUI_ALJ_Roster_RoleWhy<Code>.
Ro.roleNotes = { no_post = "IGUI_ALJ_Roster_RoleWhyNoPost", no_store = "IGUI_ALJ_Roster_RoleWhyNoStore",
    no_dropbox = "IGUI_ALJ_Roster_RoleWhyNoDropbox", no_food_store = "IGUI_ALJ_Roster_RoleWhyNoFoodStore", trips_off = "IGUI_ALJ_Roster_RoleWhyTripsOff",
    kept = "IGUI_ALJ_Roster_RoleWhyKept", keep_home = "IGUI_ALJ_Roster_RoleWhyKeepHome", pending = "IGUI_ALJ_Roster_RoleWhyPending",
    training = "IGUI_ALJ_Roster_RoleWhyTraining", on_watch = "IGUI_ALJ_Roster_RoleWhyOnWatch" }

-- An auto row a run of the deal gave the trip pair (RR.tripPair: Trip cells in both): a Scavenger it spared (§2A.4 step 6).
function Ro.hasPair(row)
    if type(row) ~= "table" or row.auto ~= true then return false end
    for _, s in ipairs(RR.tripPair) do
        local c = row[s]
        if type(c) ~= "table" or c.k ~= "trip" then return false end
    end
    return true
end

-- The uids of the Scavengers in a run's people (Ro.autoGather's): a full run tries each of them for the pair.
function Ro.scavengersOf(people)
    local out = {}
    for _, p in ipairs(type(people) == "table" and people or {}) do
        if type(p) == "table" and p.role == "scavenger" and p.uid ~= nil then out[p.uid] = true end
    end
    return out
end

-- Why a Scavenger whose auto row has no Trip cell stays home while the deal writes trips (§2A.3, §2A.4 step 6), read off
-- the rows the way the deal decides it: training (a trainee stays home: no trips until it is done); keep_home (one more
-- out would leave fewer than keepHome at home: step 6's own test, with the Scavengers at home who hold the pair as the ones
-- out); pending (a full run is due at the next call, st.autoSettle, and it will try them as it has not yet: a Scavenger
-- with a row and no pair is tried only by a full run, so one given the role since the last full run (not in
-- st.autoScavs) waits for it, and so does everyone after Deal again, whose call deals fresh; with no full run since a
-- start, or no uid, any Scavenger); kept (the posts need them: the last full run tried them and kept them home, whatever
-- frozen runs came after). Someone away on a mission: kept.
function Ro.keptWhy(base, memory, uid)
    if type(memory) ~= "table" then return "kept" end
    if type(memory.jimmyTraining) == "table" then return "training" end
    if memory.jimmyMission ~= nil then return "kept" end
    local home, out = 0, 0
    for _, p in ipairs(Ro.everyone(base)) do
        if not p.away then
            home = home + 1
            local role = Ro.roleOf(p)
            if role ~= nil and role.k == "scavenger" and type(p.memory) == "table" and type(p.memory.jimmyTraining) ~= "table" and Ro.hasPair(Ro.of(p)) then
                out = out + 1
            end
        end
    end
    if home - out - 1 < Ro.autoOpts(base).keepHome then return "keep_home" end
    local Sh = R.shifts
    local st = Sh and type(Sh.state) == "table" and Sh.state[base.id] or nil   -- (read only: Sh.current would make one)
    if type(st) == "table" and st.autoSettle ~= nil
            and (st.autoSettle == "fresh" or type(st.autoScavs) ~= "table" or uid == nil or st.autoScavs[uid] ~= true) then
        return "pending"
    end
    return "kept"
end

-- uid: theirs (Ro.keptWhy tells a Scavenger the last full run tried from one it has not).
function Ro.roleNote(base, memory, uid)
    local res = type(memory) == "table" and type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    local role = res and type(res.role) == "table" and res.role or nil
    if role == nil or type(base) ~= "table" then return nil end
    local row = res and type(res.roster) == "table" and res.roster or nil
    local auto = row ~= nil and row.auto == true
    local guards, trips, post, onePost = 0, 0, nil, true
    for _, s in ipairs(RR.shifts) do
        local c = row and row[s] or nil
        if type(c) == "table" and c.k == "guard" then
            guards = guards + 1
            local key = RR.postKey(c.post)
            if key == nil or (post ~= nil and key ~= post) then onePost = false end
            post = post or key
        elseif type(c) == "table" and c.k == "trip" then trips = trips + 1 end
    end
    if role.k == "sentry" then
        if auto and not (guards == 2 and onePost) then return "no_post" end
    elseif role.k == "worker" then
        local why = Ro.jobWhy(base, role.job)
        if why ~= nil then return why end
        if auto and guards > 0 then return "on_watch" end
    elseif role.k == "scavenger" then
        if not Ro.autoOpts(base).trips then return "trips_off" end
        if auto and trips == 0 then return Ro.keptWhy(base, memory, uid) end
    end
    return nil
end

-- The report's fields for one base (§3.5, §2A.7): auto = { on, locked (rows a player made, at home and away) }, need
-- (Ro.needReport), doubles (uids with two Guard cells who are not Sentries, at home and away, as text order), kept
-- (Scavengers the posts keep home: trips in the deal, no Trip cell in their auto row, and Ro.keptWhy says kept; the line
-- under the grid names those kept for keepHome from their roleNote), noSchedule (people at home with no row where the
-- switch is off, §2.7: the Overview's prompt; with it on they are dealt in within a game minute, so 0).
function Ro.baseReport(base)
    local out = { auto = { on = Ro.autoOn(base), locked = 0 }, doubles = {}, kept = {}, noSchedule = 0 }
    local trips = Ro.autoOpts(base).trips
    for _, p in ipairs(Ro.everyone(base)) do
        local row, role = Ro.of(p), Ro.roleOf(p)
        if row == nil then
            if not p.away and not out.auto.on then out.noSchedule = out.noSchedule + 1 end
        else
            if row.auto ~= true then out.auto.locked = out.auto.locked + 1 end
            local guards, hasTrip = 0, false
            for _, s in ipairs(RR.shifts) do
                local c = row[s]
                if type(c) == "table" and c.k == "guard" then guards = guards + 1 end
                if type(c) == "table" and c.k == "trip" then hasTrip = true end
            end
            local k = role and role.k or nil
            if guards >= 2 and k ~= "sentry" then out.doubles[#out.doubles + 1] = tostring(p.uid) end
            if k == "scavenger" and trips and row.auto == true and not hasTrip and Ro.keptWhy(base, p.memory, p.uid) == "kept" then out.kept[#out.kept + 1] = tostring(p.uid) end
        end
    end
    table.sort(out.doubles)
    table.sort(out.kept)
    out.need = Ro.needReport(base)
    return out
end

-- The report's fields for one person (FactionPage): their row, role and whether the row is locked.
function Ro.report(memory)
    local res = type(memory) == "table" and type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    if res == nil then return nil, nil, nil end
    local row = type(res.roster) == "table" and res.roster or nil
    return row, type(res.role) == "table" and res.role or nil, row ~= nil and row.auto ~= true or nil
end

-- ---------------------------------------------------------------- roster trips (§2.12, §2A.6; S17a)
-- A Trip cell is run by the roster, not by a routine. At the start of the shift a trip begins in (06:00, 14:00, 22:00: the
-- shift's own hour, not its call) everyone at home whose row has a trip starting in that shift (RR.tripStart), whose
-- `every` divides the day number (so two people on "every 2nd day" go on the same days, and a base's Scavengers as one
-- party), and who is fit leaves: grouped by trip (area patrols by area and length), split into parties of Missions.party
-- (four), one mission each through Missions.startAs, run as the base's owner (the permission was checked when the row was
-- written), with args.backBy = the end of the trip's last shift (Missions turns them for home half-way, never before
-- Missions.turn.min hours out; an area patrol walks until an hour before it). Nothing is stored but
-- R.data().rosterTrips[baseId][trip .. ":" .. shift] = { day, missions } (and `wait`, `pending` below), so a shift fires
-- once a day.
--   When     only on the first tick the engine sees of the shift (st.tripShift: its shift and day, cleared between the
--            call and the hour): at the shift's hour, or, after a load mid-shift, on the first tick after it (the entry is
--            in the save, the engine's state is not), if it had not fired yet. Someone not at home then is not in the
--            party: coming home later in the shift (st.tripHome: who was at home then), or given the Trip cell then, they
--            stay home that day.
--   Day      the day number of the shift's start (Ro.dayOf: whole days of world time at the midnight before it), so a night
--            trip fired late, after midnight, belongs to the day it began.
--   Who      Schedule.lua's S.fit (at this base, alive, no mission, alert or bite, health 50+, no order, conversion,
--            errand or duty). A sleeper goes too: Missions.startAs wakes them (their Sleep shift ends at the trip's hour
--            anyway). Someone in a hand-over at the shift's start (the outgoing guard whose relief still walks) holds the
--            parties of their own trip up to tripGraceHours (other trips leave); then it goes without them. Whoever is
--            left home once a party of the trip left stays home: a shift never fires twice.
--   Waiting  the entry is made on that tick with `wait` (the hour) and keeps it until a party leaves: a trip whose people
--            at home are all busy then (an alert, an order, an errand, a retag, hurt, a hand-over) waits for them up to
--            tripLateHours: the first of them free goes, with whoever else is at home and free then. Nobody by then, or the
--            shift over first: the day is marked, logged and said in the News (IGUI_ALJ_Roster_TripMissed).
--   Retry    a party Missions.startAs refuses as "busy" (A-Life writing a record), or sends short of someone, is tried
--            again the next minute (`pending` on the entry: whoever is still at home and fit; nobody left settles it, and
--            a trip nothing has left on yet goes on waiting); any other refusal is logged, said in the News, and the day
--            is marked.
--   Routines on the schedule a routine never takes someone whose row has a Trip cell (Schedule.lua's S.eligible asks
--            Ro.hasTrip, picked by hand or not): the roster sends them, so the two never send the same person.
--   Off      with Residents_Routines off nothing fires (and the deal writes no trips: Ro.autoOpts).
Ro.tripGraceHours = 20 / 60   -- a hand-over at the shift's start holds that trip's parties this long at most (a hand-over's walk)
Ro.tripLateHours = 1          -- a trip whose people are all busy when it is due waits this long for them, then misses the day
Ro.metrics.trips, Ro.metrics.tripsSent, Ro.metrics.tripsRefused, Ro.metrics.tripsMissed = 0, 0, 0, 0

function Ro.tripData()
    local data = R.data()
    data.rosterTrips = type(data.rosterTrips) == "table" and data.rosterTrips or {}
    return data.rosterTrips
end

-- Their row has a Trip cell in some shift: the roster's to send (a routine never takes them, S.eligible).
function Ro.hasTrip(record)
    local row = Ro.of(record)
    for _, s in ipairs(row and RR.shifts or {}) do
        local c = row[s]
        if type(c) == "table" and c.k == "trip" then return true end
    end
    return false
end

-- The day number of the day that began at the most recent midnight before (nowH, tod): whole days of world time (rounded:
-- world hour 0 is not a midnight).
function Ro.dayOf(nowH, tod) return math.floor((nowH - (tod or 0)) / 24 + 0.5) end

-- A trip cell runs on this day number (its every, 1, 2 or 3, divides it; J.mod, as a day number is never negative in a
-- world but the game's % truncates).
function Ro.tripRuns(cell, day)
    local every = math.max(1, math.floor(tonumber(type(cell) == "table" and cell.every or 1) or 1))
    return J.mod(math.floor(tonumber(day) or 0), every) == 0
end

-- How many shifts in a row the trip starting at `slot` takes in this row (1 or 2; 0 when the cell is no trip).
function Ro.tripSpan(row, slot)
    local k, cell = RR.kindAt(row, slot)
    if k ~= "trip" then return 0 end
    local n, nxt = 1, RR.nextShift(slot)
    local kn, cn = RR.kindAt(row, nxt)
    while kn == "trip" and cn.trip == cell.trip and nxt ~= slot and n < 3 do
        n, nxt = n + 1, RR.nextShift(nxt)
        kn, cn = RR.kindAt(row, nxt)
    end
    return n
end

-- The Trip cell of this row that starts in `slot` and runs on day number `day`, or nil.
local function tripStarting(row, slot, day)
    local k, cell = RR.kindAt(row, slot)
    if k ~= "trip" or RR.trips[cell.trip] == nil or RR.tripStart(row, slot) ~= slot or not Ro.tripRuns(cell, day) then return nil end
    return cell
end

-- The rosterTrips key of a trip starting in `slot`: "scavenge:day".
function Ro.tripKey(cell, slot) return tostring(type(cell) == "table" and cell.trip or cell) .. ":" .. tostring(slot) end

-- The world hour the shift `slot` that is on began at, from the clock (nowH, tod).
function Ro.shiftStart(slot, nowH, tod)
    local from = RR.hours[slot] and RR.hours[slot].from or 6
    return nowH - J.mod(tod - from, 24)
end

local function areaKey(a) return type(a) == "table" and table.concat({ tostring(a.x1), tostring(a.y1), tostring(a.x2), tostring(a.y2) }, ",") or "" end

-- The parties due to leave now (§2.12): { { kind, area, key (trip .. ":" .. slot), uids, backBy, shifts } }, grouped by
-- trip (an area patrol by its area too) and by how many shifts it runs in their row (an area patrol may run one or two:
-- each length is its own party, with its own backBy), in a fixed order (by group, then the people's order at home), four
-- at most each; and the uids of people
-- with such a trip who are in a hand-over this minute (`waiting`), with their keys (`waitingKeys`). base, slot (the shift
-- that is on), day (its day number); home (R.atHome's list), nowH, tod: read when nil.
function Ro.tripsDue(base, slot, day, home, nowH, tod)
    local S, Sh, Ms = R.schedule, R.shifts, R.missions
    local parties, waiting, waitingKeys = {}, {}, {}
    if S == nil or Sh == nil or Ms == nil or not running(base) or not RR.validShift(slot) then return parties, waiting, waitingKeys end
    nowH = nowH or J.worldHours()
    tod = tod or J.timeOfDay() or 0
    local startH = Ro.shiftStart(slot, nowH, tod)
    local groups, order = {}, {}
    for _, r in ipairs(home or R.atHome(base.id)) do
        local row = Ro.of(r)
        local cell = tripStarting(row, slot, day)
        if cell ~= nil then
            local _, _, why = Ro.kindNow(r, base)
            if why == "handover" then
                waiting[#waiting + 1] = r.uid
                waitingKeys[Ro.tripKey(cell, slot)] = true
            elseif S.fit(r, base) then
                local n = Ro.tripSpan(row, slot)
                local gk = Ro.tripKey(cell, slot) .. (RR.trips[cell.trip].area and ("@" .. areaKey(cell.area)) or "") .. "#" .. tostring(n)
                if groups[gk] == nil then
                    groups[gk] = { kind = cell.trip, area = cell.area, key = Ro.tripKey(cell, slot), uids = {}, shifts = n, backBy = startH + n * Sh.hours() }
                    order[#order + 1] = gk
                end
                local g = groups[gk]
                g.uids[#g.uids + 1] = r.uid
            end
        end
    end
    table.sort(order)   -- (distinct strings: Kahlua's unstable sort cannot swap two)
    local size = math.max(1, tonumber(Ms.party) or 4)
    for _, gk in ipairs(order) do
        local g = groups[gk]
        for i = 1, #g.uids, size do
            local party = { kind = g.kind, area = g.area, key = g.key, uids = {}, shifts = g.shifts, backBy = g.backBy }
            for j = i, math.min(#g.uids, i + size - 1) do party.uids[#party.uids + 1] = g.uids[j] end
            parties[#parties + 1] = party
        end
    end
    return parties, waiting, waitingKeys
end

-- The base's owner as Missions.startAs wants a sender: the creator's key, and the faction when the base is a faction's.
function Ro.tripSender(base)
    return { key = base.createdBy or (base.ownerKind == "player" and base.owner) or nil,
        faction = base.ownerKind == "faction" and base.owner or nil, admin = false }
end

-- One party sent (Missions.startAs), its outcome written on the day's entry `e`: a mission started or any refusal but
-- "busy" ends the trip's wait (something left, or the News says why it could not). Returns true when a mission started.
local function sendParty(base, who, p, e)
    local Ms = R.missions
    local id, why = Ms.startAs(who, p.kind, p.uids, { baseId = base.id, backBy = p.backBy, roster = p.key, area = p.area })
    if why ~= "busy" then e.wait = nil end
    if id then
        e.missions[#e.missions + 1] = id
        local m = type(Ms.data) == "function" and Ms.data().list[id] or nil
        local sent = m and #m.members or #p.uids
        if sent < #p.uids then e.pending = true end   -- (someone's record was mid-write: whoever is still home goes next minute)
        Ro.metrics.trips, Ro.metrics.tripsSent = Ro.metrics.trips + 1, Ro.metrics.tripsSent + sent
        -- (the party's News line is the missions' own event, with the due hour: News.lua on missionStarted)
        J.log(string.format("residents: roster trip %s at %s: %d left on a %s trip (%s), due by %s", p.key, tostring(base.id), sent,
            tostring(p.kind), tostring(id), Ms.clockAt and Ms.clockAt(p.backBy) or tostring(p.backBy)))
        return true
    end
    if why == "busy" then
        e.pending = true
        return false
    end
    Ro.metrics.tripsRefused = Ro.metrics.tripsRefused + 1
    J.log(string.format("residents: roster trip %s at %s not sent: %s", p.key, tostring(base.id), tostring(why)))
    -- (keys as arguments: the client that shows the line translates them)
    if R.news ~= nil then R.news.add(base.id, "IGUI_ALJ_Roster_TripSkipped", { "IGUI_ALJ_Roster_Trip_" .. tostring(p.kind), R.explainKey(why) or tostring(why) }) end
    return false
end

-- The trips of this base waiting for their people (`wait` on the entry: nothing has left yet) whose wait is over:
-- tripLateHours since it began, or no longer of the shift that is on (slot nil, between the call and the shift's hour:
-- every one). Each misses the day: logged and said in the News (keys as arguments: the reader's game translates them).
local function missWaits(base, fired, slot, day, nowH)
    local tail = slot ~= nil and (":" .. slot) or nil
    for key, e in pairs(fired) do
        if type(e) == "table" and tonumber(e.wait) ~= nil then
            local mine = tail ~= nil and e.day == day and string.sub(key, -#tail) == tail
            if not mine or nowH - tonumber(e.wait) + 1e-6 >= Ro.tripLateHours then   -- (floats: an hour on can read a hair under)
                e.wait, e.pending = nil, nil
                Ro.metrics.tripsMissed = Ro.metrics.tripsMissed + 1
                J.log(string.format("residents: roster trip %s at %s did not leave on day %s: nobody on it could go within %s h", key,
                    tostring(base.id), tostring(e.day), tostring(Ro.tripLateHours)))
                if R.news ~= nil then
                    R.news.add(base.id, "IGUI_ALJ_Roster_TripMissed", { "IGUI_ALJ_Roster_Trip_" .. (string.match(key, "^([^:]+)") or key), Ro.tripLateHours })
                end
            end
        end
    end
end

-- Each game minute from Sh.tickBase (after the call): fire the trips of the shift that is on, once a day per (trip, shift).
-- st: the base's engine state (st.watch, the shift on, which turns over at the call; st.tripShift, the shift and day of
-- the first tick it saw of the shift, and st.tripHome, who was at home then: both cleared between the call and the hour). day: the day number to fire for (nil: that
-- of the shift's start; the Full test passes one its Scavenger's every divides). home: R.atHome(base.id) when the caller
-- has it. Returns how many missions started.
function Ro.tripTick(base, st, nowH, tod, day, home)
    local Sh, Ms = R.shifts, R.missions
    if type(st) ~= "table" or not RR.validShift(st.watch) or Sh == nil or Ms == nil or not running(base) then return 0 end
    nowH = nowH or J.worldHours()
    tod = tod or J.timeOfDay()
    if tod == nil then return 0 end
    local slot = st.watch
    local since = J.mod(tod - RR.hours[slot].from, 24)
    local data = Ro.tripData()
    local fired = type(data[base.id]) == "table" and data[base.id] or {}
    if since >= Sh.hours() then   -- (between the call and the shift's hour: it has not started, so its hour is a first tick)
        st.tripShift, st.tripHome = nil, nil
        if Ro.routinesOn() then missWaits(base, fired, nil, nil, nowH) end
        return 0
    end
    day = day or Ro.dayOf(nowH - since, RR.hours[slot].from)
    -- (the first tick of this shift: at its hour, or the first after a load. Marked with routines off too, so switching them
    -- on mid-shift sends nobody late)
    local mark = slot .. "@" .. tostring(day)
    local first = st.tripShift ~= mark
    st.tripShift = mark
    if not Ro.routinesOn() then return 0 end
    missWaits(base, fired, slot, day, nowH)
    local function today(key) local e = fired[key] return type(e) == "table" and e.day == day and e or nil end
    -- (may this trip send now: on the shift's first tick when it has no entry today; later only while it waits for its
    -- people or a retry is pending)
    local function mayGo(key)
        local e = today(key)
        if e == nil then return first end
        return e.pending == true or tonumber(e.wait) ~= nil
    end
    -- (a party is drawn from who was at home at the shift's first tick, st.tripHome: someone home later - back from a
    -- mission, or from the last trip - is not in it, waiting or not)
    home = home or R.atHome(base.id)
    if first then
        st.tripHome = {}
        for _, r in ipairs(home) do st.tripHome[r.uid] = true end
    else
        local was, list = type(st.tripHome) == "table" and st.tripHome or {}, {}
        for _, r in ipairs(home) do if was[r.uid] then list[#list + 1] = r end end
        home = list
    end
    -- (the cheap test first, every minute: is anyone at home on a trip that starts now and may go?)
    local due, any = {}, false
    for _, r in ipairs(home) do
        local cell = tripStarting(Ro.of(r), slot, day)
        if cell ~= nil then
            local key = Ro.tripKey(cell, slot)
            if due[key] == nil then due[key] = mayGo(key) end
            if due[key] then any = true end
        end
    end
    if not any then return 0 end
    data[base.id] = fired
    -- (each trip due now with no entry today gets one: due this hour, waiting until a party leaves - sendParty ends it)
    for key, isDue in pairs(due) do
        if isDue and today(key) == nil then fired[key] = { day = day, missions = {}, wait = nowH } end
    end
    local parties, waiting, waitingKeys = Ro.tripsDue(base, slot, day, home, nowH, tod)
    -- (a hand-over holds the parties of the waiting person's own trip; the clock's hours are floats: 06:20 can read a hair
    -- under 20 minutes)
    local hold = {}
    if #waiting > 0 and since + 1e-6 < Ro.tripGraceHours then
        for key in pairs(waitingKeys) do if due[key] then hold[key] = true end end
    end
    local who, started, tried = Ro.tripSender(base), 0, {}
    for _, p in ipairs(parties) do
        if due[p.key] and not hold[p.key] then
            local e = today(p.key)
            if not tried[p.key] then e.pending, tried[p.key] = nil, true end
            if sendParty(base, who, p, e) then started = started + 1 end
        end
    end
    -- (a retry that found nobody left to send is settled - whoever is home stays home; a trip nothing has left on keeps
    -- waiting for its people until missWaits ends it)
    for key, isDue in pairs(due) do
        local e = isDue and not tried[key] and not hold[key] and today(key) or nil
        if e ~= nil and e.pending == true then e.pending = nil end
    end
    return started
end

-- The crew left or is gone: the base's entry goes with it (it lives in R.data(), which nothing else sweeps per base).
local function dropTrips(e)
    if type(e) ~= "table" or e.baseId == nil or ModData == nil then return end
    local t = R.data().rosterTrips
    if type(t) == "table" then t[e.baseId] = nil end
end
J.on("residentsGone", dropTrips)
J.on("residentsLeft", dropTrips)

-- ---------------------------------------------------------------- modes and migration (§4.2-§4.4; S14f, revision 4)
-- One store per mode: on the schedule the facts live in jimmyResident.roster (post and job are nil); by tiredness in post
-- and job, as before (roster is nil). The mode is per base (R.shiftMode: base.shiftMode chosen on the Schedule tab, else
-- the option) and each base remembers the mode it last ran (base.rosterMode, 1 tiredness or 2 the schedule); the world
-- keeps the hour it first went on the schedule (R.data().rosterMigratedH). Ro.modeTick, from R.tick before the bases'
-- ticks, converts a base once on the first tick where its mode differs from its marker - people at home under their
-- revision, people away through Missions.patchSnapshot - and moves the marker once every write went through (a refused
-- write: that base again next minute; each conversion is idempotent, so nobody is converted twice). A world from before
-- revision 4 has one world marker (R.data().rosterMode): the first tick stamps it on every base that has none and drops
-- it, so a world that ran the schedule converts nobody twice.
--   To tiredness    a locked row: post = the named post of its first Guard cell (one pin per post: the first in index
--                   order keeps it), job = its first Work cell's job; an auto row: no pin (the base chose that post), job
--                   = the Worker role's. The row is parked in rosterOff = { row (auto flag included), post, job }, read by
--                   nothing but the flip back; now is cleared; the role stays. The job's progress keeps its units: the
--                   Work cell's hours (jobDone[job]) become the tiredness number.
--   To the schedule rosterOff whose post and job are still what it produced: the row put back as it was. Else
--                   Ro.fromLegacy from the pin, the pick (jimmyResident.shift) and the job (§4.3's table). Then post and
--                   job are cleared (shift stays one release, S18 clears it). At an auto-scheduled base the assigner's
--                   first tick deals the rest in: people with no row are in its signature.
--   The pass        a world that has never run the schedule (rosterMode nil) and is on it now: the same conversion over
--                   everyone (the clock world of §4.3), rosterMigratedH set. A world that has only run tiredness: the
--                   marker alone, nothing written.
Ro.metrics.converted, Ro.metrics.convertRefused = 0, 0

local function copyPost(p) return type(p) == "table" and { x = p.x, y = p.y, z = p.z or 0 } or nil end
local function copyRow(row)
    if type(row) ~= "table" then return nil end
    return { v = row.v or RR.v, auto = row.auto == true or nil, day = copyCell(row.day), evening = copyCell(row.evening), night = copyCell(row.night) }
end
local function firstCell(row, k)
    for _, s in ipairs(RR.shifts) do
        local c = row[s]
        if type(c) == "table" and c.k == k then return c end
    end
    return nil
end

-- The mode this base is on: 2 the schedule, 1 tiredness (the master switch off reads as tiredness: pins and jobs). With
-- no base, the world default.
function Ro.mode(base) return R.scheduleOn(base) and 2 or 1 end

-- The base's own choice (§4.1, revision 4): mode 1 or 2 written on the base record and transmitted with the base data;
-- Ro.modeTick converts the base within the minute. nil clears the choice (the option's default again). Returns true when
-- the stored choice changed.
function Ro.setMode(base, mode)
    if type(base) ~= "table" then return false end
    mode = tonumber(mode)
    if mode ~= 1 and mode ~= 2 then mode = nil end
    if base.shiftMode == mode then return false end
    base.shiftMode = mode
    if B() and type(B().transmit) == "function" then B().transmit() end
    return true
end

-- The Day, Evening or Night guard row (§4.3's table): Guard in that shift (at post, or any), Sleep in the night (the day
-- for a night guard), Free in the third. Manage's bridge buttons use it too.
function Ro.guardRow(shift, post)
    local row = { v = RR.v, day = { k = "free" }, evening = { k = "free" }, night = { k = "free" } }
    row[shift] = { k = "guard", post = copyPost(post) }
    row[shift == "night" and "day" or "night"] = { k = "sleep" }
    return row
end

-- §4.3's table, pure: what today's fields become. res: a jimmyResident table (post, shift, job); opts: { training (a
-- training under way), jobs (Manage.jobs: an unknown job gives no role) }. Returns row or nil, locked (true with a row:
-- what the player chose is theirs), role or nil.
--   a job              the Worker role and no row: the assigner gives Work, Work, Sleep (one Train shift while a training
--                      lasts). The job wins over a pick or a pin, as today: a worker never stood a post (R.offDuty)
--   a pick (shift)     Guard in that shift at the pin (or any post), Sleep in the night - the day for a night guard - Free
--                      in the third; locked. 12 h picks were day or night, which are the matching 8 h shifts
--   a pin, no pick     day Guard at that post, locked
--   training under way a locked row keeps the training: Train in its Free shift. With no row, the assigner places it
--   none of these      nothing: the assigner's (an auto row within a game minute where Auto-schedule is on)
function Ro.fromLegacy(res, opts)
    res = type(res) == "table" and res or {}
    opts = type(opts) == "table" and opts or {}
    local job = type(res.job) == "string" and res.job or nil
    if job ~= nil then
        local jobs = type(opts.jobs) == "table" and opts.jobs or {}
        if jobs[job] ~= nil then return nil, false, { k = "worker", job = job } end
        return nil, false, nil
    end
    local shift = RR.validShift(res.shift) and res.shift or nil
    local post = copyPost(res.post)
    if shift == nil and post == nil then return nil, false, nil end
    local row = Ro.guardRow(shift or "day", post)
    if opts.training == true then
        for _, s in ipairs(RR.shifts) do
            if row[s].k == "free" then
                row[s] = { k = "train" }
                break
            end
        end
    end
    return row, true, nil
end

-- One person's memory flipped to tiredness (§4.2). taken: post key -> uid pinned at this base already (one pin per post;
-- the same uid again keeps it, so a dry run on a copy changes nothing). Returns true when something changed.
function Ro.toTiredness(memory, uid, nowH, taken)
    local res = type(memory) == "table" and type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    if res == nil then return false end
    local changed = false
    local row = type(res.roster) == "table" and res.roster or nil
    if row ~= nil then
        local post, job
        if row.auto ~= true then
            local g, w = firstCell(row, "guard"), firstCell(row, "work")
            post = g and copyPost(g.post) or nil
            job = w and type(w.job) == "string" and w.job or nil
        else
            local role = type(res.role) == "table" and res.role or nil
            job = role and role.k == "worker" and type(role.job) == "string" and role.job or nil
        end
        local key = RR.postKey(post)
        if key ~= nil and type(taken) == "table" then
            if taken[key] ~= nil and taken[key] ~= uid then post = nil else taken[key] = uid end
        end
        res.rosterOff = { row = copyRow(row), post = copyPost(post), job = job }
        res.roster = nil
        res.post, res.job = post, job
        local done = type(res.jobDone) == "table" and res.jobDone or nil
        if job ~= nil then
            res.jobDone, res.jobAt = done and (tonumber(done[job]) or 0) or (tonumber(res.jobDone) or 0), nowH
        else
            res.jobDone, res.jobAt = nil, nil
        end
        changed = true
    end
    if res.now ~= nil then res.now, changed = nil, true end
    return changed
end

-- One person's memory flipped to the schedule (§4.2, §4.3). jobs: Manage.jobs. Returns true when something changed.
function Ro.toSchedule(memory, jobs)
    local res = type(memory) == "table" and type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    if res == nil then return false end
    local changed = false
    local off = type(res.rosterOff) == "table" and res.rosterOff or nil
    local opts = { training = type(memory.jimmyTraining) == "table", jobs = jobs }
    if type(res.roster) ~= "table" then
        if off ~= nil and type(off.row) == "table" and RR.samePost(off.post, res.post) and off.job == res.job then
            res.roster, changed = copyRow(off.row), true
        else
            local row, _, role = Ro.fromLegacy(res, opts)
            if row ~= nil then res.roster, changed = row, true end
            if role ~= nil and type(res.role) ~= "table" then res.role, changed = role, true end
        end
    elseif type(res.role) ~= "table" and type(res.job) == "string" then   -- (a row stored already - the bridge - and a legacy job)
        local _, _, role = Ro.fromLegacy({ job = res.job }, opts)
        if role ~= nil then res.role, changed = role, true end
    end
    if off ~= nil then res.rosterOff, changed = nil, true end
    if res.post ~= nil or res.job ~= nil then
        if type(res.jobDone) == "number" and type(res.job) == "string" then res.jobDone = { [res.job] = res.jobDone } end
        res.post, res.job, res.jobAt, changed = nil, nil, nil, true
    end
    return changed
end

-- Every person of the base converted to `mode`: people at home under their revision, people away through
-- Missions.patchSnapshot; a record is written only when the flip changes it (tried on a copy first). Returns written,
-- refused (a write A-Life refused mid-move: tried again next minute).
function Ro.convertBase(base, mode, nowH, jobs)
    local reg = actors()
    local written, refused, taken = 0, 0, {}
    -- (one pin per post across a retry: someone converted the minute before has no row to put their pin in `taken`, so a
    -- write refused mid-move would let the next trial take the same post; their pin is seeded from the record)
    if mode == 1 then
        for _, p in ipairs(Ro.everyone(base)) do
            local res = R.residentOf(p)
            local key = res ~= nil and type(res.roster) ~= "table" and type(res.rosterOff) == "table" and RR.postKey(res.post) or nil
            if key ~= nil and taken[key] == nil then taken[key] = p.uid end
        end
    end
    local function flip(uid, memory)
        if mode == 2 then return Ro.toSchedule(memory, jobs) end
        return Ro.toTiredness(memory, uid, nowH, taken)
    end
    local function dup(t)
        if type(t) ~= "table" then return t end
        local o = {}
        for k, v in pairs(t) do o[k] = dup(v) end
        return o
    end
    -- (the trial copy: only what a flip reads and writes, jimmyResident, and whether a training is under way)
    local function trial(memory)
        memory = type(memory) == "table" and memory or {}
        return { jimmyResident = dup(memory.jimmyResident), jimmyTraining = memory.jimmyTraining }
    end
    for _, record in ipairs(R.residents(base.id)) do
        if flip(record.uid, trial(record.memory)) then
            local done = reg ~= nil and type(reg.update) == "function" and reg.update(record.uid, record.revision, function(x)
                x.memory = type(x.memory) == "table" and x.memory or {}
                flip(record.uid, x.memory)
            end) or nil
            if done ~= nil then written = written + 1 else refused = refused + 1 end
        end
    end
    local Ms = R.missions
    for _, a in ipairs(Ms and type(Ms.awayRecords) == "function" and Ms.awayRecords(base.id) or {}) do
        if flip(a.uid, trial(a.memory)) then
            if Ms.patchSnapshot(a.uid, function(m) flip(a.uid, m) end) == true then written = written + 1 else refused = refused + 1 end
        end
    end
    return written, refused
end

-- One base each game minute (from Ro.modeTick): nothing while its mode is the one it last ran; else the base converted
-- and its marker moved. Returns true when the marker moved, false when a write was refused (next minute again), nil when
-- there was nothing to do.
function Ro.modeTickBase(base, nowH, data)
    local mode, was = Ro.mode(base), tonumber(base.rosterMode)
    if was == nil then was = tonumber(data.rosterMode) end   -- (a world from before revision 4 whose first tick hasn't stamped the bases yet)
    if was == mode then
        if base.rosterMode == nil and was ~= nil then base.rosterMode = was end
        return nil
    end
    local written, refused = 0, 0
    if not (was == nil and mode == 1) then   -- (a base that has only ever run tiredness: nothing to convert)
        local M = R.manage
        written, refused = Ro.convertBase(base, mode, nowH, M and M.jobs or {})
    end
    Ro.metrics.converted = Ro.metrics.converted + written
    Ro.metrics.convertRefused = Ro.metrics.convertRefused + refused
    local by = mode == 2 and "the schedule" or "tiredness"
    if refused > 0 then
        J.log(string.format("residents: shifts by %s at %s: %d record(s) refused mid-move, the rest converted; tried again next minute", by, tostring(base.id), refused))
        return false
    end
    base.rosterMode = mode
    if mode == 2 and data.rosterMigratedH == nil then data.rosterMigratedH = nowH end
    J.log(string.format("residents: shifts at %s go by %s now (%s): %d record(s) converted", tostring(base.id), by,
        was == nil and (mode == 2 and "the migration" or "first run") or (base.shiftMode ~= nil and "the base's choice" or "the option changed"), written))
    -- (one News line per flip, in the base's feed: the base's people see the change wherever they made it)
    if was ~= nil and R.news ~= nil and type(R.news.add) == "function" then
        R.news.add(base.id, mode == 2 and "IGUI_ALJ_News_ShiftsSchedule" or "IGUI_ALJ_News_ShiftsTiredness", { tostring(base.name or base.id) })
    end
    return true
end

-- Each game minute from R.tick, before the bases' ticks: every base with a site whose mode differs from its marker is
-- converted (Ro.modeTickBase). First, once, the world marker of a world from before revision 4 is stamped on every base
-- that has none and dropped. Returns true when any base's marker moved.
function Ro.modeTick(nowH)
    local data = R.data()
    nowH = nowH or J.worldHours()
    local world = tonumber(data.rosterMode)
    if world ~= nil then
        local n = 0
        for _, base in pairs(B().data().bases) do
            if base.rosterMode == nil then base.rosterMode, n = world, n + 1 end
        end
        data.rosterMode = nil
        J.log(string.format("residents: the shift mode is per base now: %d base(s) marked as running %s", n, world == 2 and "the schedule" or "tiredness"))
    end
    local moved = false
    for _, base in pairs(B().data().bases) do
        if base.siteId ~= nil and Ro.modeTickBase(base, nowH, data) == true then moved = true end
    end
    return moved
end

return Ro
