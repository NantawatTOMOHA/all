-- Roster rules (shared, pure): the schedule's vocabulary, the rules a row must keep (docs/schedule.md §2.1-§2.3,
-- §2.5, §2.11) and the deal that writes auto rows (§2A.4, RR.autoAssign at the end). The server validates and stores
-- rows with them (Residents/Roster.lua, Manage.setRoster); the window greys out the same choices before sending. No game
-- calls, no sandbox options, no records: everything comes in as arguments,
-- so the offline tests call every function directly.
--   A row    jimmyResident.roster = { v = 1, auto = true | nil, day = <cell>, evening = <cell>, night = <cell> }
--            auto: the assigner wrote it (§2A); absent = locked: a player made it. A row from a client never carries auto.
--   A cell   { k = "sleep" } | { k = "guard", post = { x, y, z } | nil (any post) } | { k = "work", job = <Manage.jobs id> }
--            | { k = "train" } | { k = "free" } | { k = "trip", trip = "scavenge" | "patrol" | "patrolArea", every = 1..3,
--            area = { x1, y1, x2, y2 } (patrolArea) }
--   A role   jimmyResident.role = nil (All-rounder) | { k = "sentry" } | { k = "scavenger" } | { k = "worker", job = <id> }
-- Shifts are the three of Sh.watches8 (Shifts.lua): day 06-14, evening 14-22, night 22-06. The call 20 minutes before
-- each is the engine's edge (Sh.rosterAt); here the shift hours themselves split time (hoursIn), and a caller asking for
-- "the slot that is on" passes the shift id the engine says. Every number is in docs/tuning.md ("Daily life (Phase 6)").

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local RR = { v = 1,
    shifts = { "day", "evening", "night" },   -- column order; each shift's next is the one after (night's is day)
    hours = { day = { from = 6, to = 14 }, evening = { from = 14, to = 22 }, night = { from = 22, to = 6 } },
    kinds = { "sleep", "guard", "work", "train", "free", "trip" },
    tasks = { guard = true, work = true, train = true, trip = true },   -- (a task shift; Sleep and Free are not)
    -- trips: how many shifts in a row a trip takes; area: it needs a saved area
    trips = { scavenge = { min = 2, max = 2 }, patrol = { min = 1, max = 1 }, patrolArea = { min = 1, max = 2, area = true } },
    everyMax = 3,   -- a trip cell's every: 1, 2 or 3 days
    roles = { "sentry", "scavenger", "worker" },   -- (nil is All-rounder)
    -- The deal (RR.autoAssign, §2A.4): a slot's importance inside a post, where a new Train / Work shift goes first,
    -- where Sleep goes when it has to move, the Scavenger's pair and rhythm, the two-task cap, the chain search's cap,
    -- how many deals a run may spend trying Scavengers away.
    dealOrder = { "night", "evening", "day" },
    floorOrder = { "day", "evening", "night" },
    sleepOrder = { "night", "day", "evening" },
    tripPair = { "day", "evening" },
    tripEvery = 2,
    maxTasks = 2,
    maxSteps = 20000,
    maxTrials = 8,
    -- Why a cell is refused (validate's a), as a text key the player's machine translates. Those that exist already are
    -- the Residents refusals' own keys.
    whyKeys = { unknown_kind = "IGUI_ALJ_Roster_WhyUnknownKind", one_sleep = "IGUI_ALJ_Roster_WhyOneSleep",
        unknown_job = "IGUI_ALJ_Residents_UnknownJob", no_material_store = "IGUI_ALJ_Residents_NoMaterialStore",
        not_training = "IGUI_ALJ_Roster_WhyNotTraining", unknown_trip = "IGUI_ALJ_Roster_WhyUnknownTrip",
        trip_pair = "IGUI_ALJ_Roster_WhyTripPair", trip_one = "IGUI_ALJ_Roster_WhyTripOne",
        no_area = "IGUI_ALJ_Residents_NoArea", area_too_big = "IGUI_ALJ_Residents_AreaTooBig",
        area_too_small = "IGUI_ALJ_Residents_AreaTooSmall", area_too_far = "IGUI_ALJ_Residents_AreaTooFar",
        no_dropbox = "IGUI_ALJ_Residents_NoDropbox", no_food_store = "IGUI_ALJ_Residents_NoFoodStore",
        no_woodlot = "IGUI_ALJ_Residents_NoWoodlot" },
    whys = { "unknown_kind", "one_sleep", "unknown_job", "no_material_store", "not_training", "unknown_trip", "trip_pair",
        "trip_one", "no_area", "area_too_big", "area_too_small", "area_too_far", "no_dropbox", "no_food_store", "no_woodlot" } }
J.RosterRules = RR

-- May this job be worked at the base (ctx / opts of validate and the deal)? jobOk: job -> true or why it can't
-- (Manage's jobsOk); without it, store (the materials store) stands for every job, as before jobs had their own needs.
-- Returns true, or nil and why.
function RR.jobAllowed(ctx, job)
    ctx = type(ctx) == "table" and ctx or {}
    if type(ctx.jobOk) == "table" then
        local v = ctx.jobOk[job]
        if v == true then return true end
        return nil, type(v) == "string" and v or "unknown_job"
    end
    if ctx.store == true then return true end
    return nil, "no_material_store"
end

local kindSet, shiftIndex = {}, {}
for _, k in ipairs(RR.kinds) do kindSet[k] = true end
for i, s in ipairs(RR.shifts) do shiftIndex[s] = i end

-- ---------------------------------------------------------------- shifts
function RR.validShift(id) return shiftIndex[id] ~= nil end
function RR.shiftIndex(id) return shiftIndex[id] end
function RR.validKind(k) return kindSet[k] == true end
function RR.isTask(cell) return type(cell) == "table" and RR.tasks[cell.k] == true end

-- The shift after / before this one (night -> day, day -> night: a trip pair may run night to day).
function RR.nextShift(id)
    local i = shiftIndex[id]
    return i and RR.shifts[i == #RR.shifts and 1 or i + 1] or nil
end
function RR.prevShift(id)
    local i = shiftIndex[id]
    return i and RR.shifts[i == 1 and #RR.shifts or i - 1] or nil
end

-- The shift on at hour tod, across midnight (J.mod: the game's % truncates, so an hour just under 0 went wrong).
function RR.shiftAt(tod)
    tod = J.mod(tonumber(tod) or 0, 24)
    for _, id in ipairs(RR.shifts) do
        if J.inHours(tod, RR.hours[id].from, RR.hours[id].to) then return id end
    end
    return "night"
end

-- ---------------------------------------------------------------- posts
-- A post as its tile key ("x,y,z"), or nil. Rows store a post as its tile (post numbers change when posts are removed).
function RR.postKey(p)
    if type(p) ~= "table" or tonumber(p.x) == nil or tonumber(p.y) == nil then return nil end
    return math.floor(p.x) .. "," .. math.floor(p.y) .. "," .. math.floor(tonumber(p.z) or 0)
end

-- Which of these posts (base.posts, in order) a tile is, or nil: a post that is gone reads as "any post".
function RR.postIndex(posts, p)
    local key = RR.postKey(p)
    if key == nil then return nil end
    for i, post in ipairs(type(posts) == "table" and posts or {}) do
        if RR.postKey(post) == key then return i end
    end
    return nil
end

function RR.samePost(a, b)
    local ka, kb = RR.postKey(a), RR.postKey(b)
    return ka == kb
end

-- ---------------------------------------------------------------- reading a row
-- The kind of the cell for a slot (a shift id, or an hour of the day resolved across midnight), and the cell. nil for no
-- row or no cell: the server's Roster.kindNow (S14b) adds the fall-backs (a trip that does not run today, a Work cell
-- with no store...).
function RR.kindAt(roster, slot)
    if type(roster) ~= "table" then return nil end
    local id = type(slot) == "number" and RR.shiftAt(slot) or slot
    local cell = id ~= nil and roster[id] or nil
    if type(cell) ~= "table" or cell.k == nil then return nil end
    return cell.k, cell
end

-- The first shift of a trip in this row holding this slot: the one whose previous shift is not the same trip (§2.3).
-- nil when the slot is not a trip cell.
function RR.tripStart(roster, slot)
    local k, cell = RR.kindAt(roster, slot)
    if k ~= "trip" then return nil end
    local id = type(slot) == "number" and RR.shiftAt(slot) or slot
    local prev = RR.prevShift(id)
    local pk, pc = RR.kindAt(roster, prev)
    if pk == "trip" and pc.trip == cell.trip and prev ~= id then return prev end
    return id
end

-- The trip runs of a row: { { from = <shift>, shifts = { <shift>, ... }, trip = <trip id> } }, a run of the same trip
-- counted from a cell whose previous one is not the same trip (cells are a cycle of three, so night to day counts), three
-- cells at most. A row of three cells of one trip has no first cell, so no run (one Sleep rules it out anyway).
function RR.tripRunsOf(row)
    local out = {}
    if type(row) ~= "table" then return out end
    for _, s in ipairs(RR.shifts) do
        local c = row[s]
        if type(c) == "table" and c.k == "trip" then
            local prev = row[RR.prevShift(s)]
            if not (type(prev) == "table" and prev.k == "trip" and prev.trip == c.trip) then
                local run, at = { from = s, shifts = { s }, trip = c.trip }, s
                local nxt = row[RR.nextShift(at)]
                while type(nxt) == "table" and nxt.k == "trip" and nxt.trip == c.trip and #run.shifts < 3 do
                    at = RR.nextShift(at)
                    run.shifts[#run.shifts + 1] = at
                    nxt = row[RR.nextShift(at)]
                end
                out[#out + 1] = run
            end
        end
    end
    return out
end

-- Why a run (RR.tripRunsOf) breaks its trip's length (RR.trips: min, max): "trip_pair" too short, "trip_one" too long;
-- nil when it fits, or for a trip that isn't one (validate says unknown_trip for that).
function RR.tripRunWhy(run)
    local kind = type(run) == "table" and RR.trips[run.trip] or nil
    if kind == nil then return nil end
    if #run.shifts < kind.min then return "trip_pair" end
    if #run.shifts > kind.max then return "trip_one" end
    return nil
end

function RR.sameCell(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    if a.k ~= b.k then return false end
    if a.k == "guard" then return RR.samePost(a.post, b.post) end
    if a.k == "work" then return a.job == b.job end
    if a.k == "trip" then
        if a.trip ~= b.trip or (tonumber(a.every) or 1) ~= (tonumber(b.every) or 1) then return false end
        local aa, ba = type(a.area) == "table" and a.area or nil, type(b.area) == "table" and b.area or nil
        if aa == nil or ba == nil then return aa == ba end
        return aa.x1 == ba.x1 and aa.y1 == ba.y1 and aa.x2 == ba.x2 and aa.y2 == ba.y2
    end
    return true
end

-- The same three cells (auto and v aside).
function RR.sameRow(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for _, s in ipairs(RR.shifts) do if not RR.sameCell(a[s], b[s]) then return false end end
    return true
end

-- Hours of `kind` shifts inside [fromH, toH) world hours, split at the shift edges (06, 14, 22), so a server that was
-- down a day credits only the shifts in it (§2.11). job: only Work cells of that job.
-- offset: the clock's hour at world hour 0 (J.clockOffset; a world starts at its start time, not midnight), 0 when nil.
function RR.hoursIn(roster, kind, fromH, toH, job, offset)
    fromH, toH = tonumber(fromH), tonumber(toH)
    if type(roster) ~= "table" or fromH == nil or toH == nil or toH <= fromH then return 0 end
    offset = tonumber(offset) or 0
    local total, h, steps = 0, fromH, 0
    while h < toH and steps < 200000 do
        steps = steps + 1
        local tod = J.mod(h + offset, 24)
        local id = RR.shiftAt(tod + 1e-6)   -- (on an edge, the shift that starts there)
        local left = J.mod(RR.hours[id].to - tod, 24)
        if left <= 1e-6 then left = 8 end
        local edge = math.min(toH, h + left)
        local cell = roster[id]
        if type(cell) == "table" and cell.k == kind and (job == nil or cell.job == job) then total = total + (edge - h) end
        h = edge
    end
    return total
end

-- ---------------------------------------------------------------- validation (§2.5)
-- row: the three cells as a client sends them. ctx: { posts (base.posts), store (the base has a materials store),
-- jobs (Manage.jobs: id -> job), training (they have a training under way), areaOk(area) -> true | nil, why }.
-- Returns the row as it will be stored (a copy: auto stripped so any edit locks, v set, a post that is not one of the
-- base's as any post, z filled in, every clamped to 1..everyMax, a trip's second cell taking the first's every and area),
-- or nil, errors: { { slot, k, a } } with a one of RR.whys, the kinds' errors first, then one Sleep, then the trips. Nothing
-- is refused for a missing post: it is stored as any post.
function RR.validate(row, ctx)
    ctx = type(ctx) == "table" and ctx or {}
    local errors = {}
    local function bad(slot, k, a) errors[#errors + 1] = { slot = slot, k = k, a = a } end
    if type(row) ~= "table" then
        bad(nil, nil, "unknown_kind")
        return nil, errors
    end
    local fixed, sleeps = { v = RR.v }, 0
    for _, s in ipairs(RR.shifts) do
        local c = row[s]
        if type(c) ~= "table" or not RR.validKind(c.k) then
            bad(s, type(c) == "table" and c.k or nil, "unknown_kind")
        else
            local out = { k = c.k }
            if c.k == "sleep" then
                sleeps = sleeps + 1
            elseif c.k == "guard" then
                local i = RR.postIndex(ctx.posts, c.post)
                if i ~= nil then
                    local p = ctx.posts[i]
                    out.post = { x = math.floor(p.x), y = math.floor(p.y), z = math.floor(tonumber(p.z) or 0) }
                end
            elseif c.k == "work" then
                if type(ctx.jobs) ~= "table" or c.job == nil or ctx.jobs[c.job] == nil then bad(s, c.k, "unknown_job")
                else
                    local ok, why = RR.jobAllowed(ctx, c.job)
                    if not ok then bad(s, c.k, why) end
                end
                out.job = c.job
            elseif c.k == "train" then
                if ctx.training ~= true then bad(s, c.k, "not_training") end
            elseif c.k == "trip" then
                local kind = RR.trips[c.trip]
                if kind == nil then bad(s, c.k, "unknown_trip") end
                out.trip = c.trip
                out.every = math.max(1, math.min(RR.everyMax, math.floor(tonumber(c.every) or 1)))
                if kind ~= nil and kind.area and type(c.area) == "table" then
                    -- (checked below, once a pair's second cell has taken the first's)
                    out.area = { x1 = c.area.x1, y1 = c.area.y1, x2 = c.area.x2, y2 = c.area.y2 }
                end
            end
            fixed[s] = out
        end
    end
    if #errors > 0 then return nil, errors end
    if sleeps ~= 1 then
        bad(nil, "sleep", "one_sleep")
        return nil, errors
    end
    -- Trips: a run of the same trip (RR.tripRunsOf), as long as that trip asks; the run's later cells take its first's
    -- every and area.
    for _, run in ipairs(RR.tripRunsOf(fixed)) do
        local c = fixed[run.from]
        for i = 2, #run.shifts do
            local nxt = fixed[run.shifts[i]]
            nxt.every, nxt.area = c.every, c.area and { x1 = c.area.x1, y1 = c.area.y1, x2 = c.area.x2, y2 = c.area.y2 } or nil
        end
        local why = RR.tripRunWhy(run)
        if why ~= nil then bad(run.from, "trip", why) end
    end
    if #errors > 0 then return nil, errors end
    -- An area patrol needs a saved area the base can reach (the caller's test: Missions.prepare, through ctx.areaOk).
    for _, s in ipairs(RR.shifts) do
        local c = fixed[s]
        if c.k == "trip" and RR.trips[c.trip].area then
            local ok, why = false, "no_area"
            if c.area ~= nil and type(ctx.areaOk) == "function" then ok, why = ctx.areaOk(c.area) end
            if ok ~= true then bad(s, "trip", RR.whyKeys[why] and why or "no_area") end
        end
    end
    if #errors > 0 then return nil, errors end
    return fixed
end

-- A role as stored, or nil, false: not one of RR.roles, or a Worker with no job.
function RR.validRole(role, jobs)
    if role == nil then return nil end
    if type(role) ~= "table" then return nil, false end
    local known = false
    for _, k in ipairs(RR.roles) do if k == role.k then known = true end end
    if not known then return nil, false end
    if role.k == "worker" then
        if type(jobs) ~= "table" or role.job == nil or jobs[role.job] == nil then return nil, false end
        return { k = "worker", job = role.job }
    end
    return { k = role.k }
end

-- ---------------------------------------------------------------- the deal (§2A.4)
-- plan = RR.autoAssign(people, posts, opts): rows for everyone unlocked, from the posts and the rows they have now.
-- Ported from docs/schedule-proto/autoassign_proto.lua, which passed the design's checks over 23,000 generated bases;
-- the tests in tests/run.lua are those checks. Steps 1-5b and 7 of §2A.4 came with S14d; S14d2 added step 6 (the
-- Scavengers' trials), held rows (`away`), `back`, `tied`, `opts.fresh` and RR.need. Nothing calls it before S14e.
--   people = { { uid, since = <world hours recruited>, role = nil | "sentry" | "scavenger" | "worker", job, locked = <bool>,
--              roster = <their row or nil>, training = <bool>, stay = <bool> (a medic or a leader),
--              away = <bool> (held: out on a mission; their row is copied, their named watches kept, nothing new taken,
--              never in plan.rows), back = <bool> (home again since this base's last run),
--              tied = <bool> (cannot walk to a post this minute) }, ... }   in any order
--   posts  = base.posts, post 1 first (a slot is keyed by the post's tile, as rows are)
--   opts   = { frozen = nil | <shift id> (the shift that is on, for a run between two calls), store = <bool>,
--              trips = <bool>, keepHome = <n>, fresh = <bool> ("Deal again": an unlocked row's earlier cells count only in
--              the running column), maxTrials = <n>, maxSteps = <n> }
--   plan   = { rows = { [uid] = row } (a full row, auto = true, for every unlocked person at home),
--              changed = { uid, ... } (whose row differs from `roster`: the only ones to write, in the fixed order),
--              cover = { night = { [i] = uid | false }, evening, day } (who is named for post i, locked and held rows
--              included; false = open: read it with `for i = 1, #posts`), steps = <candidate checks>, capped = <bool>
--              (maxSteps hit), trials = <deals run for the Scavengers> }
-- Pure and deterministic: the list is put in one order first (since, then uid as text: no two compare equal, so Kahlua's
-- unstable sort is safe), every other order is a slot index or that list, and nothing is walked with pairs. Each slot is
-- offered to its last holder first, so the plan fed back in gives itself.
local dealRank = { night = 1, evening = 2, day = 3 }

-- Steps 5 and 5b of a deal, after every slot that can be covered is: even out who stands what. Its own function so
-- the deal stays under the game's limit on locals per function.
local function evenOut(d)
    local list, info, P, holder, fixed, work, cap = d.list, d.info, d.P, d.holder, d.fixed, d.work, d.cap
    local shiftOf, postOf, canTake, load, take, drop = d.shiftOf, d.postOf, d.canTake, d.load, d.take, d.drop
    local dealOrder = RR.dealOrder
    -- 5. even out, the covered slots staying covered: a Worker's watch to someone who is not one (idle first); the less
    -- important watch of someone with two task shifts to someone with none
    local moved, rounds = true, 0
    while moved and rounds < 200 do
        moved, rounds = false, rounds + 1
        for idx = 1, 3 * P do
            local u = holder[idx]
            if not moved and u ~= nil and not fixed[idx] and info[u].isWorker then
                local s = shiftOf(idx)
                local best
                for _, p in ipairs(list) do
                    local e, w = info[p.uid], work[p.uid]
                    if p.uid ~= u and not e.isWorker and canTake(p, s) and w.cells[s] == nil and w.guards < cap[p.uid] then
                        if best == nil or load(p.uid) < load(best.uid) then best = p end
                    end
                end
                if best ~= nil then drop(info[u].p, idx) take(best, idx) moved = true end
            end
        end
        for idx = 3 * P, 1, -1 do
            local u = holder[idx]
            if not moved and u ~= nil and not fixed[idx] and not info[u].isWorker and load(u) >= 2 then
                local s = shiftOf(idx)
                local best
                for _, p in ipairs(list) do
                    local e, w = info[p.uid], work[p.uid]
                    if best == nil and p.uid ~= u and not e.isWorker and canTake(p, s) and w.cells[s] == nil and load(p.uid) == 0 then best = p end
                end
                if best ~= nil then drop(info[u].p, idx) take(best, idx) moved = true end
            end
        end
    end
    -- 5b. tidy: two people on watch in the same shift exchange posts when that leaves fewer people standing two
    -- different posts. Only slots new in this run (not fixed, not kept by their last holder), so a run with nothing
    -- changed exchanges nothing. Each exchange kept lowers that count, so it ends.
    local function isNew(idx) return idx ~= nil and not fixed[idx] and info[holder[idx]].prevGuard[shiftOf(idx)] ~= idx end
    local function split(uid)   -- 1 when their watches are on two different posts
        local first
        for _, s in ipairs(dealOrder) do
            local idx = work[uid].held[s]
            if idx ~= nil then
                if first == nil then first = postOf(idx) elseif postOf(idx) ~= first then return 1 end
            end
        end
        return 0
    end
    moved, rounds = true, 0
    while moved and rounds < 200 do
        moved, rounds = false, rounds + 1
        for _, s in ipairs(dealOrder) do
            for a = 1, #list do
                for b = a + 1, #list do
                    local p, q = list[a], list[b]
                    local ip, iq = work[p.uid].held[s], work[q.uid].held[s]
                    if not moved and isNew(ip) and isNew(iq) then
                        local before = split(p.uid) + split(q.uid)
                        drop(p, ip) drop(q, iq) take(p, iq) take(q, ip)
                        if split(p.uid) + split(q.uid) < before then moved = true
                        else drop(p, iq) drop(q, ip) take(p, ip) take(q, iq) end
                    end
                end
            end
        end
    end
end

-- One deal with the Scavengers in `spared` out on their trips. work[uid] = { cells, tasks, guards, held }, holder[idx] = uid.
local function deal(list, info, posts, opts, spared)
    local frozen, P, dealOrder = opts.frozen, #posts, RR.dealOrder
    local maxSteps = tonumber(opts.maxSteps) or RR.maxSteps
    local function slotOf(i, s) return (i - 1) * 3 + dealRank[s] end
    local function postOf(idx) return math.floor((idx - 1) / 3) + 1 end
    local function shiftOf(idx) return dealOrder[idx - (postOf(idx) - 1) * 3] end
    local function postTile(i) local p = posts[i] return { x = math.floor(p.x), y = math.floor(p.y), z = math.floor(tonumber(p.z) or 0) } end
    local holder, fixed, work = {}, {}, {}   -- slot -> uid; slot -> true when this run may not move it; uid -> their cells
    -- 1a. locked rows of people at home are copied whole; a named Guard cell holds its slot
    for _, p in ipairs(list) do
        local w = { cells = {}, tasks = 0, guards = 0, held = {} }   -- held: shift -> the slot they stand in this run
        work[p.uid] = w
        if p.locked and not p.away and type(p.roster) == "table" then
            for _, s in ipairs(dealOrder) do
                local c = p.roster[s]
                w.cells[s] = c
                if RR.isTask(c) then w.tasks = w.tasks + 1 end
                local i = type(c) == "table" and c.k == "guard" and info.postIndex[RR.postKey(c.post)] or nil
                if i ~= nil and holder[slotOf(i, s)] == nil then holder[slotOf(i, s)], fixed[slotOf(i, s)] = p.uid, true end
            end
        end
    end
    -- 1b. a held row (someone away) is copied like a locked one and its named Guard cells hold their slots, except a slot
    -- that a row at home names: the one at home has it (their watch came up with them out and was dealt to that person).
    -- A held row takes nothing new and is never written.
    for _, p in ipairs(list) do
        local e, w = info[p.uid], work[p.uid]
        if p.away and e.hasRow then
            for _, s in ipairs(dealOrder) do
                local c = p.roster[s]
                w.cells[s] = c
                if RR.isTask(c) then w.tasks = w.tasks + 1 end
                local idx = e.prevGuard[s]
                if idx ~= nil and holder[idx] == nil and not info.namedHome[idx] then holder[idx], fixed[idx] = p.uid, true end
            end
        end
    end
    -- 1c. between two calls the column of the shift that is on stays as it is, except a Free cell or a Guard cell whose
    -- post is gone: those people are "free now". Two rows naming one slot: the one who is `back` (home again since the
    -- last run: their watch was dealt to the other meanwhile) gives way, so nobody standing a post is taken off it; with
    -- neither marked (after a restart) the senior keeps it (the list order).
    if frozen ~= nil then
        for pass = 1, 2 do
            for _, p in ipairs(list) do
                local e, w = info[p.uid], work[p.uid]
                if not e.fixedRow and e.hasRow and ((pass == 1) == (p.back ~= true)) then
                    local c = p.roster[frozen]
                    local keepIt = false
                    if type(c) == "table" and c.k == "guard" then
                        local idx = e.prevGuard[frozen]
                        if idx ~= nil and holder[idx] == nil then
                            holder[idx], fixed[idx] = p.uid, true
                            w.held[frozen] = idx
                            w.guards = w.guards + 1
                            keepIt = true
                        end
                    elseif type(c) == "table" and (c.k == "sleep" or c.k == "work" or c.k == "train") then keepIt = true
                    elseif type(c) == "table" and c.k == "trip" and spared[p.uid] then keepIt = true end
                    if keepIt then
                        w.cells[frozen] = c
                        if RR.isTask(c) then w.tasks = w.tasks + 1 end
                    else
                        w.freeNow = true
                    end
                end
            end
        end
    end
    -- 1d. a locked "any post" Guard cell of someone at home holds the lowest post of its shift nobody is fixed on (where
    -- R.fillPosts puts them)
    for _, p in ipairs(list) do
        if p.locked and not p.away and type(p.roster) == "table" then
            for _, s in ipairs(dealOrder) do
                local c = p.roster[s]
                if type(c) == "table" and c.k == "guard" and info.postIndex[RR.postKey(c.post)] == nil then
                    for i = 1, P do
                        local idx = slotOf(i, s)
                        if holder[idx] == nil then holder[idx], fixed[idx] = p.uid, true break end
                    end
                end
            end
        end
    end
    -- may this run put something new in their cell for shift s? In the running column only someone free now or new, and
    -- not `tied` (under an order, on an alert or an errand, asleep: they could not walk to the post the row would name)
    local function canUse(p, s)
        local e, w = info[p.uid], work[p.uid]
        if e.fixedRow or w.cells[s] ~= nil then return false end
        if s == frozen and (p.tied == true or (e.hasRow and not w.freeNow)) then return false end
        return true
    end
    -- 2. a trainee's Train shift stays where it was. With none yet (a recruit, a training just begun) it is only counted
    -- here and placed in step 7, so it never stands in the way of a slot they could cover. (A Worker's Work shifts are
    -- not pinned: they stand one watch at most, so one Work shift is always left, and step 7 puts it where it was.)
    local owed = {}
    for _, p in ipairs(list) do
        local e, w = info[p.uid], work[p.uid]
        if not e.fixedRow and not spared[p.uid] and p.training then
            local has = false
            for _, s in ipairs(dealOrder) do if w.cells[s] ~= nil and w.cells[s].k == "train" then has = true end end
            if not has and e.prevTrain ~= nil and canUse(p, e.prevTrain) and not (e.prevTrain == frozen and e.hasRow) and w.tasks < RR.maxTasks then
                w.cells[e.prevTrain] = { k = "train" }
                w.tasks = w.tasks + 1
                has = true
            end
            if not has then owed[p.uid] = { k = "train" } end
        end
    end
    -- a spared Scavenger: the pair is theirs
    for _, p in ipairs(list) do
        local w = work[p.uid]
        if spared[p.uid] then
            for _, s in ipairs(RR.tripPair) do
                if w.cells[s] == nil then w.cells[s] = { k = "trip", trip = "scavenge", every = RR.tripEvery } w.tasks = w.tasks + 1 end
            end
        end
    end
    -- how many guard slots each may stand: two task shifts in all, a Worker one watch at most
    local cap = {}
    for _, p in ipairs(list) do
        local e, w = info[p.uid], work[p.uid]
        local other = w.tasks - w.guards + (owed[p.uid] and 1 or 0)
        if e.fixedRow or spared[p.uid] then cap[p.uid] = 0
        elseif e.isWorker then cap[p.uid] = math.min(1, RR.maxTasks - other)
        else cap[p.uid] = RR.maxTasks - other end
    end
    local function load(uid) return work[uid].tasks + (owed[uid] and 1 or 0) end   -- task shifts, the Train shift still to place counted
    local function take(p, idx)
        local w, s = work[p.uid], shiftOf(idx)
        holder[idx] = p.uid
        w.held[s] = idx
        w.cells[s] = { k = "guard", post = postTile(postOf(idx)) }
        w.tasks, w.guards = w.tasks + 1, w.guards + 1
    end
    local function drop(p, idx)
        local w, s = work[p.uid], shiftOf(idx)
        holder[idx] = nil
        w.held[s] = nil
        w.cells[s] = nil
        w.tasks, w.guards = w.tasks - 1, w.guards - 1
    end
    -- may they be dealt a slot of shift s (beside one they hold there, for a chain)?
    local function canTake(p, s)
        local e, w = info[p.uid], work[p.uid]
        return cap[p.uid] > 0 and not e.fixedRow and not spared[p.uid] and (w.cells[s] == nil or w.held[s] ~= nil)
            and not (s == frozen and (p.tied == true or (e.hasRow and not w.freeNow)))
    end
    -- 3. Sentries, most senior first: up to two slots on one post, theirs for this run. The post they stood before if
    -- it still has room for them, else the lowest with two free slots, else one with one. An auto row that held one of
    -- those slots is not in `holder` yet, so it simply loses it and is dealt again in step 4.
    for _, p in ipairs(list) do
        local e, w = info[p.uid], work[p.uid]
        if p.role == "sentry" and not e.fixedRow and P > 0 and cap[p.uid] > w.guards then
            local prevPost
            for _, s in ipairs(dealOrder) do
                local idx = e.prevGuard[s]
                if idx ~= nil and (prevPost == nil or postOf(idx) < prevPost) then prevPost = postOf(idx) end
            end
            local function room(i)
                local c = 0
                for _, s in ipairs(dealOrder) do
                    local idx = slotOf(i, s)
                    if holder[idx] == p.uid then c = c + 1
                    elseif holder[idx] == nil and canUse(p, s) then c = c + 1 end
                end
                return c
            end
            local best
            for pass = math.min(2, cap[p.uid]), 1, -1 do
                if best == nil then
                    if prevPost ~= nil and room(prevPost) >= pass then best = prevPost end
                    for i = 1, P do if best == nil and room(i) >= pass then best = i end end
                end
            end
            if best ~= nil then
                local order = {}   -- the cells they had first, then night, evening, day
                for _, s in ipairs(dealOrder) do if e.prevGuard[s] == slotOf(best, s) then order[#order + 1] = s end end
                for _, s in ipairs(dealOrder) do if e.prevGuard[s] ~= slotOf(best, s) then order[#order + 1] = s end end
                for _, s in ipairs(order) do
                    local idx = slotOf(best, s)
                    if w.guards < cap[p.uid] and holder[idx] == nil and canUse(p, s) then take(p, idx) fixed[idx] = true end
                end
            end
        end
    end
    -- 4. each slot, the most important first: its last holder if they can, else the best of the others; when nobody
    -- can directly, a chain: someone who could stand it hands one of theirs to someone else (an augmenting path, so a
    -- slot stays open only when no arrangement of the people covers it together with the more important ones).
    local function candidates(idx)
        local i, s = postOf(idx), shiftOf(idx)
        local out = {}
        for _, p in ipairs(list) do
            local e, w = info[p.uid], work[p.uid]
            if canTake(p, s) then
                local rung
                if e.isWorker then rung = 3 elseif load(p.uid) == 0 then rung = 1 else rung = 2 end
                local lose = 0   -- the most important of their earlier slots still waiting (the less they have to lose, the sooner)
                for _, s2 in ipairs(dealOrder) do
                    local j = e.prevGuard[s2]
                    if j ~= nil and j > idx and holder[j] == nil then
                        local v = 3 * P + 1 - j
                        if v > lose then lose = v end
                    end
                end
                local same = 1
                for _, s2 in ipairs(dealOrder) do
                    local j = w.held[s2]
                    if j ~= nil and postOf(j) == i then same = 0 end
                end
                out[#out + 1] = { p = p, key = { e.prevGuard[s] == idx and 0 or 1, rung, lose, same, e.n } }
            end
        end
        table.sort(out, function(a, b)   -- (e.n is unique: no two keys compare equal)
            for k = 1, 5 do if a.key[k] ~= b.key[k] then return a.key[k] < b.key[k] end end
            return false
        end)
        return out
    end
    local pending = {}   -- uid -> a slot they are about to take further up the chain (it counts against their two)
    local steps, capped = 0, false
    local place
    place = function(idx, seenSeat, seenPerson)
        local s = shiftOf(idx)
        local cands = candidates(idx)
        steps = steps + #cands
        for _, c in ipairs(cands) do   -- someone who can simply take it
            local p = c.p
            local w = work[p.uid]
            local seat = tostring(p.uid) .. "/" .. s
            if not seenSeat[seat] and w.held[s] == nil and w.guards + (pending[p.uid] or 0) < cap[p.uid] then
                seenSeat[seat] = true
                take(p, idx)
                return true
            end
        end
        if steps > maxSteps then capped = true return false end
        for _, c in ipairs(cands) do   -- nobody: a chain. Someone hands one of theirs on to make room
            local p = c.p
            local w = work[p.uid]
            local seat = tostring(p.uid) .. "/" .. s
            if not seenSeat[seat] and (pending[p.uid] or 0) == 0 then
                seenSeat[seat] = true
                local there = w.held[s]
                if there == nil then
                    if not seenPerson[p.uid] then
                        seenPerson[p.uid] = true
                        for k = 3, 1, -1 do   -- full: one of theirs goes to someone else, the least important first
                            local theirs = w.held[dealOrder[k]]
                            if theirs ~= nil and not fixed[theirs] then
                                seenSeat[tostring(p.uid) .. "/" .. dealOrder[k]] = true   -- (not straight back to them)
                                drop(p, theirs)
                                pending[p.uid] = 1
                                local ok = place(theirs, seenSeat, seenPerson)
                                pending[p.uid] = nil
                                if ok then take(p, idx) return true end
                                take(p, theirs)
                            end
                        end
                    end
                elseif not fixed[there] then   -- busy in this shift on another post: that slot to someone else, this one to them
                    drop(p, there)
                    pending[p.uid] = 1
                    local ok = place(there, seenSeat, seenPerson)
                    pending[p.uid] = nil
                    if ok then take(p, idx) return true end
                    take(p, there)
                end
            end
        end
        return false
    end
    local left = 0   -- watches still to give: a chain can only end at someone who has one
    for _, p in ipairs(list) do left = left + math.max(0, cap[p.uid] - work[p.uid].guards) end
    for idx = 1, 3 * P do
        if holder[idx] == nil and left > 0 then
            if place(idx, {}, {}) then left = left - 1 end
        end
    end
    evenOut({ list = list, info = info, P = P, holder = holder, fixed = fixed, work = work, cap = cap,
        shiftOf = shiftOf, postOf = postOf, canTake = canTake, load = load, take = take, drop = drop })
    return { work = work, holder = holder, canUse = canUse, owed = owed, steps = steps, capped = capped }
end

function RR.autoAssign(people, posts, opts)
    opts = type(opts) == "table" and opts or {}
    posts = type(posts) == "table" and posts or {}
    local frozen = RR.validShift(opts.frozen) and opts.frozen or nil
    local fresh = opts.fresh == true
    opts = { frozen = frozen, fresh = fresh, store = opts.store == true, jobOk = type(opts.jobOk) == "table" and opts.jobOk or nil, trips = opts.trips == true, keepHome = tonumber(opts.keepHome) or 0,
        maxSteps = opts.maxSteps, maxTrials = tonumber(opts.maxTrials) or RR.maxTrials }
    local P, dealOrder = #posts, RR.dealOrder
    -- 0. one fixed order: since, then uid as text (no two compare equal)
    local list = {}
    for _, p in ipairs(type(people) == "table" and people or {}) do if type(p) == "table" and p.uid ~= nil then list[#list + 1] = p end end
    table.sort(list, function(a, b)
        local sa, sb = tonumber(a.since) or 0, tonumber(b.since) or 0
        if sa ~= sb then return sa < sb end
        return tostring(a.uid) < tostring(b.uid)
    end)
    local info = { postIndex = {}, namedHome = {} }
    for i, post in ipairs(posts) do
        local key = RR.postKey(post)
        if key ~= nil and info.postIndex[key] == nil then info.postIndex[key] = i end
    end
    for n, p in ipairs(list) do
        -- fixedRow: a row this run copies and never writes (locked, or held while they are away)
        local e = { p = p, n = n, prevGuard = {}, prevWork = {}, hasRow = type(p.roster) == "table", fixedRow = p.locked == true or p.away == true }
        local r = e.hasRow and p.roster or {}
        for _, s in ipairs(dealOrder) do
            local c = r[s]
            -- Deal again (fresh): an unlocked row's earlier cells count only in the running column, so a full fresh deal
            -- is the deal of a base with no rows
            if type(c) == "table" and (not fresh or e.fixedRow or s == frozen) then
                if c.k == "guard" then
                    local i = info.postIndex[RR.postKey(c.post)]
                    if i ~= nil then e.prevGuard[s] = (i - 1) * 3 + dealRank[s] end
                elseif c.k == "sleep" then e.prevSleep = s
                elseif c.k == "work" then e.prevWork[s] = true
                elseif c.k == "train" then e.prevTrain = e.prevTrain or s end
            end
        end
        local a, b = r[RR.tripPair[1]], r[RR.tripPair[2]]
        e.prevPair = type(a) == "table" and a.k == "trip" and type(b) == "table" and b.k == "trip"
        -- (a trainee stays home for their Train shift: no trips until the training is done)
        e.isScav = p.role == "scavenger" and opts.trips and not e.fixedRow and not p.training
        e.isWorker = p.role == "worker" and p.job ~= nil and RR.jobAllowed(opts, p.job) == true and not e.fixedRow
        -- between two calls a Scavenger who does not have the pair yet waits for the next call
        e.canPair = e.isScav and (frozen == nil or e.prevPair or not e.hasRow)
        info[p.uid] = e
        if not p.away then for _, s in ipairs(dealOrder) do if e.prevGuard[s] ~= nil then info.namedHome[e.prevGuard[s]] = true end end end
    end
    -- 6. Scavengers, by trial: one who went before starts out spared, a new one too (and everyone on Deal again); one kept
    -- home before starts at home. First keepHome: people away do not count as at home. Then, while a slot is open, a
    -- spared Scavenger is brought home if that covers a slot (a medic or leader first, then the most junior). Then each
    -- Scavenger at home is tried, the most senior first and a medic or leader last: with them away, are the same slots
    -- still covered and keepHome people still at home? Then they go. At most maxTrials deals a run.
    local spared, nHome = {}, 0
    for _, p in ipairs(list) do
        local e = info[p.uid]
        if not p.away then nHome = nHome + 1 end
        if e.canPair and (e.prevPair or not e.hasRow or fresh) then spared[p.uid] = true end
    end
    local function count() local c = 0 for _, p in ipairs(list) do if spared[p.uid] then c = c + 1 end end return c end
    local keep = math.max(0, opts.keepHome)
    local function homeOrder()   -- who comes home first: a medic or leader, then the most junior
        local out = {}
        for pass = 1, 2 do
            for k = #list, 1, -1 do
                local p = list[k]
                if spared[p.uid] and ((pass == 1) == (p.stay == true)) then out[#out + 1] = p end
            end
        end
        return out
    end
    while nHome - count() < keep and count() > 0 do spared[homeOrder()[1].uid] = nil end
    local function covered(holder) local c = {} for idx = 1, 3 * P do c[idx] = holder[idx] ~= nil end return c end
    local function gains(a, b) for idx = 1, 3 * P do if a[idx] and not b[idx] then return true end end return false end   -- a covers a slot b does not
    local d = deal(list, info, posts, opts, spared)
    local trials, steps = 0, d.steps
    local again = true
    while again and trials < opts.maxTrials do   -- coverage first
        again = false
        local open = false
        for idx = 1, 3 * P do if d.holder[idx] == nil then open = true end end
        if open then
            for _, p in ipairs(homeOrder()) do
                if not again and trials < opts.maxTrials then
                    trials = trials + 1
                    spared[p.uid] = nil
                    local d2 = deal(list, info, posts, opts, spared)
                    steps = steps + d2.steps
                    if gains(covered(d2.holder), covered(d.holder)) then d, again = d2, true
                    else spared[p.uid] = true end
                end
            end
        end
    end
    for pass = 1, 2 do   -- then the role: a Scavenger at home goes when every slot covered now stays covered without them
        for _, p in ipairs(list) do
            local e = info[p.uid]
            if e.canPair and not spared[p.uid] and ((pass == 1) == (p.stay ~= true)) and trials < opts.maxTrials and nHome - count() - 1 >= keep then
                trials = trials + 1
                spared[p.uid] = true
                local d2 = deal(list, info, posts, opts, spared)
                steps = steps + d2.steps
                if not gains(covered(d.holder), covered(d2.holder)) then d = d2
                else spared[p.uid] = nil end
            end
        end
    end
    local work, holder, canUse, owed = d.work, d.holder, d.canUse, d.owed
    -- 7. finish the rows: a new Train shift (day, evening, night); Sleep where it was if that shift is empty, else night,
    -- day, evening (between two calls not in the shift that is on, unless it is the only one left); a Worker's empty
    -- shifts up to two tasks: Work, where it was first; the rest Free
    local rows = {}
    for _, p in ipairs(list) do
        local e, w = info[p.uid], work[p.uid]
        if not e.fixedRow then
            if owed[p.uid] ~= nil then
                for _, s in ipairs(RR.floorOrder) do
                    if owed[p.uid] ~= nil and w.tasks < RR.maxTasks and w.cells[s] == nil and canUse(p, s) and not (s == frozen and e.hasRow) then
                        w.cells[s] = owed[p.uid]
                        w.tasks = w.tasks + 1
                        owed[p.uid] = nil
                    end
                end
            end
            local has
            for _, s in ipairs(dealOrder) do if w.cells[s] ~= nil and w.cells[s].k == "sleep" then has = s end end
            if has == nil then
                local order = {}
                if e.prevSleep then order[1] = e.prevSleep end
                for _, s in ipairs(RR.sleepOrder) do order[#order + 1] = s end
                for _, s in ipairs(order) do
                    if has == nil and w.cells[s] == nil and not (s == frozen and e.hasRow) then w.cells[s] = { k = "sleep" } has = s end
                end
                for _, s in ipairs(order) do
                    if has == nil and w.cells[s] == nil then w.cells[s] = { k = "sleep" } has = s end
                end
            end
            if e.isWorker and not spared[p.uid] then
                local order = {}
                for _, s in ipairs(RR.floorOrder) do if e.prevWork[s] then order[#order + 1] = s end end
                for _, s in ipairs(RR.floorOrder) do order[#order + 1] = s end
                for _, s in ipairs(order) do
                    if w.tasks < RR.maxTasks and w.cells[s] == nil and canUse(p, s) and not (s == frozen and e.hasRow) then
                        w.cells[s] = { k = "work", job = p.job }
                        w.tasks = w.tasks + 1
                    end
                end
            end
            local row = { v = RR.v, auto = true }
            for _, s in ipairs(dealOrder) do row[s] = w.cells[s] or { k = "free" } end
            rows[p.uid] = row
        end
    end
    local changed = {}
    for _, p in ipairs(list) do
        local row = rows[p.uid]
        if row ~= nil and not (type(p.roster) == "table" and p.roster.auto == true and RR.sameRow(p.roster, row)) then changed[#changed + 1] = p.uid end
    end
    -- a held row's named slot that a row at home named but nobody at home took goes back to being held: cover says so
    for _, p in ipairs(list) do
        if p.away then
            for _, s in ipairs(dealOrder) do
                local idx = info[p.uid].prevGuard[s]
                if idx ~= nil and holder[idx] == nil then holder[idx] = p.uid end
            end
        end
    end
    local cover = {}
    for _, s in ipairs(dealOrder) do
        cover[s] = {}
        for i = 1, P do
            local u = holder[(i - 1) * 3 + dealRank[s]]
            cover[s][i] = u ~= nil and u or false
        end
    end
    return { rows = rows, changed = changed, cover = cover, steps = steps, capped = d.capped, trials = trials }
end

-- How many more people would cover every post (§2A.4): n, open = RR.need(people, posts, opts, plan). With o open slots
-- in `plan` (the deal of these inputs; dealt here when not given) at least ceil(o / 2) more are needed (a newcomer stands
-- two watches at most) and max(ceil(o / 2), the most open slots in any one shift) always suffice (one watch a shift
-- each). It deals again with that many extra All-rounders, from the lower number up, and returns the first count that
-- leaves no slot open, and o. 0, 0 with nothing open. The caller asking for a hand-made schedule's count passes every
-- row as locked.
RR.needUid = "+need"   -- the extra people's uids, this and a number: no resident's uid starts with "+"
local autoAssign = RR.autoAssign   -- (the deals inside need are part of one run: a spy on RR.autoAssign counts runs, not these)
function RR.need(people, posts, opts, plan)
    opts = type(opts) == "table" and opts or {}
    posts = type(posts) == "table" and posts or {}
    if type(plan) ~= "table" or type(plan.cover) ~= "table" then plan = autoAssign(people, posts, opts) end
    local function openIn(pl)
        local open, most = 0, 0
        for _, s in ipairs(RR.dealOrder) do
            local col, n = pl.cover[s] or {}, 0
            for i = 1, #posts do if col[i] == false or col[i] == nil then n = n + 1 end end
            open = open + n
            if n > most then most = n end
        end
        return open, most
    end
    local open, most = openIn(plan)
    if open == 0 then return 0, 0 end
    local lower = math.ceil(open / 2)
    local upper = math.max(lower, most)
    local list = {}
    for _, p in ipairs(type(people) == "table" and people or {}) do list[#list + 1] = p end
    for k = 1, upper do
        list[#list + 1] = { uid = RR.needUid .. k, since = 1e15 }   -- (the most junior of all, in a fixed order)
        if k >= lower then
            local still = openIn(autoAssign(list, posts, opts))
            if still == 0 then return k, open end
        end
    end
    return upper, open
end

return RR
