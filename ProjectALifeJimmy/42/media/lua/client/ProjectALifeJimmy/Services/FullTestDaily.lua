-- Full test station (part 3): daily life at the test base, Phase 1 of docs/daily-life.md: the schedule (docs/schedule.md, S14b:
-- the old Shift... / Guard post... buttons write rows for it).
--   daily  with the schedule switched on for the station: a guard on the evening shift at post 1
--          hands it to a night-watch relief at 22:00 - the clock goes to five minutes before the call, the post is
--          sampled every 2 s and must never be empty for more than 10 s (until the swap only the guard counts, after it
--          only the relief on the post's own tile), and the outgoing guard ends up at their rest spot (a tile in their
--          room: the swap lands before 22:00, when resting turns to beside a bed); then a night-watch resident sleeps by
--          day (08:30, in their 07:30-15:30 window): a sleep block, beside a bed in their room, there, and not wandering off.
--          Phase 2 (the day plan switched on for the station, Residents/DayActs.lua): that sleeper dozes with our own acts
--          (sit_down -> doze, in the bumped state); a zombie 4 tiles off (else 3, else 2, on their side of every wall;
--          none: SKIP) wakes them within 10 s (A-Life clears the act), and once it's gone they doze again within Acts'
--          quiet plus 20 s; at 16:10, past their window, they get up (the out-phase: "stopped: block over") within 20 s
--          and leave the bed side. S14c: that day sleeper has a sleep block at noon and, at 15:30, a meal block - their
--          meals follow their Sleep shift (an hour, six and twelve after it ends), not the clock's. S14e: the base's
--          Auto-schedule switch is off from the first step (so the rows above stay as written) and on for "the deal fills
--          the posts": every row cleared in one Apply, the assigner deals everyone in inside that command, and the guards it
--          names for the day walk to their posts; then (review 2026-10-02) the §5.2 checks that need no UI: "an order
--          survives a deal" (a follow order outlives someone else's Sentry role, no base-wide reassign), "four cells, one
--          Apply" (one setRoster: every row Locked, one light retag, no reassign) and "Fill the gaps deals the newcomer"
--          (the switch off: a cleared row stays empty; Fill the gaps writes an auto row). S17a (after S16's woodcutter): "a
--          Scavenger's party leaves at 06:00" (the role at 05:30, the pair from the 05:40 call, away by 06:01 with the
--          rosterTrips entry and backBy on the mission, then called back) and "a trip never fires twice in one shift" (a second
--          tick and a load stub at 06:01 send nobody); S17b: "the grid shows the party away and back" (a locked patrol row
--          leaves at 06:00; the report and the Schedule tab's rows show it held - "(away)" with 14:00 in the Now column, the
--          Posts row's "(away)", the card's counts - and home again after the call-back). S14f: "a flip parks and restores the schedule" - the shifts option to
--          Tiredness and back through the mode tick: every row parked and the locked one's holder pinned, then every row
--          back with its flags; the S3 steps below hand the rows and the switch back before they flip the option.
--          S3 (the day plan's chooser, Residents/DayPlan.lua, in tiredness mode for the rest of the station): a resident
--          off a post sleeps beside a bed at 23:30 (a sleep block from the none window, on a bed-side tile of their room,
--          dozing: JimmyDoze), relaxes on the floor of their room at 10:00 (a relax block, JimmyFloorSit), and by day
--          nobody off a post goes in and out through the doors while their block holds them (40 samples 2 s apart: at most
--          2 doorway crossings a game hour; D.held; the paths station's "roaming by day" skips while the plan is on).
--          S4 (meals and the free acts): at 07:30 a meal block from the breakfast window, eating (standing or on the floor)
--          then drinking from half time, and Needs fed by its end (hunger down, lastMealH stamped); at 10:00 smoking
--          outdoors on the grounds, reading with the book on the left prop bone in their room, and exercise (push-ups or
--          squats: the loop holds 5 s, and ends cleanly when their block changes - spike test 5). Which free act the plan
--          picks is a weighted draw, so these steps (and S3's relaxing and ping-pong steps) set the act they test through
--          the day plan's hook (DayPlan.lua DP.forced), cleared as each step ends and by the tidy step (an undo entry, so a
--          Stop clears it too).
--          S5 (the base alarm, BaseAlarm.lua BA.tick), last, since it brings zombies and maybe a fight: at 23:30 with a
--          sleeper dozing, 5 zombies 5 tiles from their spot on its floor (else 4 or 3: inside the alarm's 6; none: SKIP).
--          The server raises the alarm within 3 game minutes (else FAIL with the zombies still there, SKIP if the crew
--          dealt with them first); every act of the day module's playing when they came is over within 5 s of the alarm
--          (else FAIL); then the zombies go, and the sleeper dozes again once the alarm (0.25 h from its last write) and
--          Acts' quiet are over, plus 20 s (else WARN). An act of the day module's playing under the alarm for over 5 s
--          is a FAIL (the module's alarm stop isn't working); with no act ended by the alarm (A-Life's own interrupt woke
--          them all first) the step ends as a WARN, not a PASS. The alarm goes with the tidy step (an undo entry).
-- Every change is an undo entry (the sandbox options, the clock, each pin and watch picked - on the schedule as the row
-- they wrote, Mv.rememberRow, put back with its auto flag); the station's tidy step puts them back. Rows a step writes for
-- itself alone ("no relief into Sleep") are its own undo entries too, run as it ends, and the two steps that read the
-- night-watch sleeper's row give the night watch again when a step before changed it. The framework is Services/FullTest.lua;
-- shared helpers FullTestMoves.lua. Every number is in docs/tuning.md ("Full test" and "Daily life (Phase 1: watches)").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
require "ProjectALifeJimmy/Services/FullTestBase"
require "ProjectALifeJimmy/Services/FullTestTrips"   -- (F.undoKinds.mission: a roster trip's party the steps sent)
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv = F.W, F.Mv

local D = F.daily or {}
F.daily = D
D.settleHour = 21       -- the evening watch on, well before its relief is called
D.callHour = 21 + 35 / 60   -- five game minutes before the night watch's call (21:40)
D.sleepHour = 8.5       -- inside every night-watch sleep window (07:30-15:30, moved up to 30 min either way)
D.sampleMs = 2000       -- how often the post is looked at
D.gapMs = 10000         -- the longest it may stand empty
D.handMs = 10000        -- after the swap, no sample this long after it still shows the relief off the post's own tile (else it stalled)
D.onPost = 1.5          -- tiles: the guard is on the post (before the swap)
D.settleMinutes = 40    -- game minutes for the guard to reach post 1 before the clock moves on
D.lateMinutes = 60      -- the hand-over's late swap (Shifts.lateHours)
D.walkMs = 120000       -- real time on top for walks
-- Phase 2 (the day plan, sandbox Residents_DayPlan): the night-watch sleeper dozes by their bed with our own acts
D.wakeMs = 10000        -- a zombie zombieTiles off ends the doze within this
D.zombieTiles = 4
D.zombieNearest = 2     -- ... else 3, then this, on their side of every wall (none: the step skips)
D.redozeMs = 20000      -- once the zombie's gone they doze again within Acts' quiet (A.quietMs) plus this
D.endHour = 16 + 10 / 60   -- past every night-watch sleep window (07:30-15:30, moved up to 30 min either way)
D.settleMs = 15000      -- the sit-down turns into the doze (the out-phase is the doze's) before the clock moves on
D.upMs = 20000          -- after the window, up (the out-phase played: "stopped: block over") within this
D.leaveMs = 60000       -- and off the bed side within this
-- S14c (docs/schedule.md §2.10): the day sleeper's meals follow their Sleep shift
D.noonHour = 12         -- inside every day sleeper's window (06:15-06:45 to 14:00 at the latest)
D.daySleeperMealHour = 15.5   -- inside their first meal window (15-17: an hour after the Sleep shift ends, moved up to 30 min either way)
D.mealBlockMinutes = 10 -- game minutes for the chooser to write the meal block once the clock is there
-- S14e (docs/schedule.md §2A.5): the deal
D.dealHour = 10         -- well inside the day shift: the frozen run names guards for the day column and they walk now
D.workHour = 13         -- inside the day shift, the hour before the evening's call: the worker is at the store (S16)
D.callHour16 = 13 + 41 / 60   -- a minute past the evening's call (13:40): the worker is the evening's guard
-- S17a (docs/schedule.md §2.12): a Scavenger's party
D.tripPrepHour = 5.5          -- before the day shift's call (05:40): the role is set here, dealt as an All-rounder until the call
D.tripCallHour = 5 + 41 / 60  -- a minute past the call: its full run gives the Scavenger the pair
D.tripHour = 6                -- the day shift's start: the pair's party leaves
D.tripLeaveMinutes = 1        -- they are away within this many game minutes
D.tripSettleMinutes = 17      -- game minutes from the 05:41 call for a hand-over its jump opened to finish (to 05:58 at most)
D.tripSettleUntil = 5 + 58 / 60   -- ... and never past this time of day: the step moves the clock to 06:00 itself
-- S3: the day plan's chooser in tiredness mode (Residents/DayPlan.lua)
D.nightHour = 23.5      -- inside every none window (from 22:30, moved up to 30 min either way, 8 h long)
D.dayHour = 10          -- outside every none window: relaxing (a nap for anyone worn out)
D.pingSamples = 40      -- positions read per resident off a post ...
D.pingEveryMs = 2000    -- ... this far apart
D.pingGraceMs = 15000   -- from the clock's move to the first (the walk to their spot and the sit-down)
D.pingPerHour = 2       -- doorway crossings allowed a game hour (a shorter watch allows this many)
-- S4: meals and the free acts
D.mealHour = 7.5        -- inside every breakfast window (07-09, moved up to 30 min either way)
D.mealSlackMs = 30000   -- real time on top of the meal block's game time and the walk (Needs' flush, the relay)
D.holdMs = 5000         -- an exercise loop holds this long (spike test 5: loops)
D.outMs = 20000         -- and has ended this long after their block changed (clean out)
-- S5: the base alarm
D.alarmTiles = { 5, 4, 3 }   -- the zombies go this far from the sleeper's spot (its floor), the first that has an open tile (inside the alarm's 6)
D.alarmRaiseMinutes = 3   -- game minutes for the server to raise the alarm (its tick is each game minute) ...
D.alarmSlackMs = 5000     -- ... plus this
D.alarmMs = 5000          -- every act playing is over this long after the alarm
D.alarmLapseMinutes = 20  -- game minutes for the alarm to lapse once the zombies are gone (0.25 h from its last write, and a margin)

local function R() return J.Residents end
local function S(ctx) return Mv.state(ctx) end

local function setClock(hour)
    local okG, gt = pcall(getGameTime)
    return (J.call(okG and gt or nil, "setTimeOfDay", hour))
end

-- ---------------------------------------------------------------- pure pieces (the offline tests use them)
-- Samples of the post, in order: { atMs, covered }. The longest stretch it stood empty (ms), counted from the first
-- empty sample to the next covered one (or the last sample).
function D.longestGap(samples)
    local worst, since = 0, nil
    for _, s in ipairs(samples or {}) do
        if s.covered then
            if since ~= nil then worst = math.max(worst, s.atMs - since) since = nil end
        elseif since == nil then
            since = s.atMs
        end
    end
    local last = samples and samples[#samples]
    if since ~= nil and last ~= nil then worst = math.max(worst, last.atMs - since) end
    return worst
end

-- Is the NPC on screen and standing on the post's own tile?
function D.onTile(uid, post)
    local x, y, z, shell = W.pos(uid)
    return x ~= nil and shell ~= nil and math.floor(x) == math.floor(post.x) and math.floor(y) == math.floor(post.y)
        and z == math.floor(tonumber(post.z) or 0)
end

-- Is the post covered? Until the swap (swapped false) only the guard counts, on screen within D.onPost of it: the relief
-- waits on a tile beside it, 1 tile from its centre, so counting them hid a guard who left early. After the swap either
-- of them standing on the post's own tile (still beside it isn't on it): a guard on the tile isn't an empty post - the
-- step stopped counting them at the swap and read the first sample, 0.0 s after it with the guard still on the tile, as
-- empty. D.handMs bounds how long the guard may stay there.
function D.covered(post, guard, relief, swapped)
    if swapped then return (relief ~= nil and D.onTile(relief, post)) or (guard ~= nil and D.onTile(guard, post)) end
    return guard ~= nil and Mv.at(guard, post, D.onPost, true) == true
end

-- Has the relief been seen on the post's own tile since the swap (a sample taken after it with `on`, the relief on the
-- tile; a sample without `on` counts when covered)?
function D.steppedOn(samples)
    for _, s in ipairs(samples or {}) do if s.swapped and (s.on == true or (s.on == nil and s.covered)) then return true end end
    return false
end

-- Did the hand-over stall: a sample taken more than D.handMs after the first sample after the swap that still shows the
-- relief off the post's tile (the guard still on the post, or both beside it)? Judged by the last sample before the first
-- one with her on it (or the last sample, while she never was): the samples come D.sampleMs apart and drift, so "the first
-- sample with her on it within D.handMs" failed a relief who stepped on at 9 s when that sample landed at 11 s. Returns the
-- first sample after the swap and that last one off the tile when it did, else nil.
function D.stalled(samples)
    local swap, off
    for _, s in ipairs(samples or {}) do
        if s.swapped then
            swap = swap or s
            if s.on == true or (s.on == nil and s.covered) then break end
            off = s
        end
    end
    if swap ~= nil and off ~= nil and (off.atMs or 0) - (swap.atMs or 0) > D.handMs then return swap, off end
    return nil
end

-- The stall in words (D.stalled), or "".
function D.stallText(samples)
    local swap, last = D.stalled(samples)
    if swap == nil then return "" end
    return string.format("the hand-over stalled: the relief was still off the post's tile %.1f s after the swap (more than %.0f s: guard at %s, relief at %s)",
        ((last.atMs or 0) - (swap.atMs or 0)) / 1000, D.handMs / 1000, tostring(last.g or "?"), tostring(last.n or "?"))
end

-- The step's verdict once they've swapped, or nil to keep sampling. reached: the guard is at their rest spot; late:
-- their walk's time is up (until either, it waits, as it always did: the detail says how the guard ended). FAIL: the
-- post stood empty past D.gapMs. No PASS or WARN before the relief has been seen on the post's own tile: a guard resting
-- within 2 tiles of the post was "there" at the swap, the step ended with no sample after it (longest time empty 0-4 s)
-- and passed with the relief still beside the post (review of the 2026-10-01 fix: she now waits there on purpose
-- until the guard is off the tile). The samples go on meanwhile, so a relief who never steps on runs the gap past
-- D.gapMs: FAIL. A hand-over that stalls (D.stalled: a sample more than D.handMs after the swap with the relief still off the tile) FAILs at once,
-- even with the guard still on the tile: a guard parked on the post with the relief stuck beside it reads as covered.
function D.verdict(samples, reached, late)
    if D.stalled(samples) ~= nil then return "FAIL" end
    if not (reached or late) then return nil end
    if D.longestGap(samples) > D.gapMs then return "FAIL" end
    if not D.steppedOn(samples) then return nil end
    if reached then return "PASS" end
    return "WARN"
end

-- Where the relief stands (a FAIL or WARN says it): their tile, how far from the post's centre, and on the post's tile,
-- in its room (both outdoors counts), on another floor or none of those.
function D.reliefAt(uid, post)
    local x, y, z, shell = W.pos(uid)
    if x == nil or type(post) ~= "table" then return Mv.name(uid) .. ": no position" end
    local px, py, pz = math.floor(post.x), math.floor(post.y), math.floor(tonumber(post.z) or 0)
    local where
    if math.floor(x) == px and math.floor(y) == py and z == pz then where = "on the post's tile"
    elseif z ~= pz then where = "on another floor"
    elseif Mv.roomIdAt(math.floor(x), math.floor(y), z) == Mv.roomIdAt(px, py, pz) then where = "in its room"
    else where = "not in its room" end
    return string.format("%s at %s, %.1f from the post's centre, %s%s", Mv.name(uid), Mv.xyz({ x = x, y = y, z = z }),
        W.dist(x, y, px + 0.5, py + 0.5), where, shell == nil and " (off screen)" or "")
end

-- The tile an NPC stands on ("x,y,z"; "?" with no position), for the hand-over's samples.
function D.tileOf(uid)
    local x, y, z = W.pos(uid)
    if x == nil then return "?" end
    return math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(tonumber(z) or 0)
end

-- What the samples saw of the two (each sample keeps both tiles, D.tileOf): where the relief stood at the first sample
-- after the swap, and both at the first empty one after it (with the seconds since the swap), so a FAIL says who was where
-- without reading the console.
function D.sampleText(samples)
    local swap, empty
    for _, smp in ipairs(samples or {}) do
        if smp.swapped and swap == nil then swap = smp end
        if smp.swapped and not smp.covered and empty == nil then empty = smp end
    end
    if swap == nil then return "no sample after the swap" end
    local out = "relief at " .. tostring(swap.n or "?") .. " at the swap"
    if empty ~= nil then
        out = out .. string.format("; first empty %.1f s after it: guard at %s, relief at %s", ((empty.atMs or 0) - (swap.atMs or 0)) / 1000,
            tostring(empty.g or "?"), tostring(empty.n or "?"))
    end
    return out
end

-- The tiles beside the post someone can stand on ("x,y" each, space-separated; "none"): what the side tile had to choose
-- from. One across a wall or a window from the post (J.edgeBetween; a diagonal: no clear line) says "(wall)": the side tile
-- never takes it, and listing it bare offered tiles outdoors behind the wall.
function D.freeAround(post)
    if type(post) ~= "table" then return "?" end
    local z = math.floor(tonumber(post.z) or 0)
    local px, py = math.floor(post.x), math.floor(post.y)
    local okCell, cell = pcall(getCell)
    local _, a = J.call(okCell and cell or nil, "getGridSquare", px, py, z)
    local M = R().mover
    local out = {}
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
        local x, y = px + d[1], py + d[2]
        if J.standable(x, y, z, z > 0) then
            local walled = false
            if d[1] == 0 or d[2] == 0 then
                local _, b = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
                local kind = a ~= nil and b ~= nil and J.edgeBetween(a, b) or nil
                walled = kind ~= nil and kind ~= "open" and kind ~= "opendoor" and kind ~= "door"
            elseif M ~= nil and type(M.lineClear) == "function" then
                walled = M.lineClear({ x = px, y = py, z = z }, { x = x, y = y, z = z }) ~= true
            end
            out[#out + 1] = x .. "," .. y .. (walled and " (wall)" or "")
        end
    end
    return #out > 0 and table.concat(out, " ") or "none"
end

-- How this base's hand-overs ended since `since` (a copy of Shifts' swapsAt for the base): "arrived +1, late +1", or "?".
-- Shifts' metrics are every base's: base:1's own hand-over at the same call read "arrived +2" (2026-10-01).
function D.swapsText(now, since)
    local how = {}
    for _, k in ipairs({ "arrived", "late", "unseen" }) do
        local d = ((now or {})[k] or 0) - ((since or {})[k] or 0)
        if d > 0 then how[#how + 1] = k .. " +" .. d end
    end
    return #how > 0 and table.concat(how, ", ") or "?"
end

-- A bed-side tile of their room within 1.5 of the spot?
function D.byBed(ctx, record, spot)
    if record == nil or type(spot) ~= "table" then return false end
    local room = R().roomOf(ctx.base, record)
    local c = R().restCandidates(ctx.base, nil, room)
    for _, b in ipairs(c and c.beds or {}) do
        if b.z == math.floor(tonumber(spot.z) or 0) and W.dist(b.x, b.y, math.floor(spot.x), math.floor(spot.y)) <= 1.5 then return true end
    end
    return false
end

-- Is our doze on this body (its sit-down or the doze itself, in the bumped state)? Also the step and the state read.
function D.dozing(shell)
    local A = J.Acts
    if A == nil or shell == nil then return false, nil, "" end
    local step = A.current(shell)
    local state = A.read(shell)
    return (step == "sit_down" or step == "doze") and state == "bumped", step, state
end

-- A tile D.zombieTiles off (x, y) along a row or column, standable and on their side of every wall; else one a tile
-- nearer, down to D.zombieNearest. Returns it and how far off it is, or nil: a zombie behind a wall is one they don't
-- see, and not waking for it would be no bug of ours.
function D.zombieSpot(x, y, z)
    for n = D.zombieTiles, D.zombieNearest, -1 do
        for _, d in ipairs({ { n, 0 }, { -n, 0 }, { 0, n }, { 0, -n } }) do
            local tx, ty = math.floor(x) + d[1] + 0.5, math.floor(y) + d[2] + 0.5
            if J.standable(tx, ty, z) and Mv.sameSide(tx, ty, z, { x = x, y = y, z = z }) then return { x = tx, y = ty, z = z }, n end
        end
    end
    return nil
end

-- Where the alarm step's zombies go: a standable tile on the sleeper's floor z D.alarmTiles off their spot along a row
-- or column (5, else 4, 3: each inside the alarm's 6 tiles). Any side of any wall: the alarm counts tiles, not
-- what they see. Returns it and how far off it is, or nil.
function D.alarmSpot(x, y, z)
    z = math.floor(tonumber(z) or 0)
    for _, n in ipairs(D.alarmTiles) do
        for _, d in ipairs({ { n, 0 }, { -n, 0 }, { 0, n }, { 0, -n } }) do
            local tx, ty = math.floor(x) + d[1] + 0.5, math.floor(y) + d[2] + 0.5
            if J.standable(tx, ty, z, z > 0) then return { x = tx, y = ty, z = z }, n end
        end
    end
    return nil
end

-- How many live zombies (never an NPC's body) are within r tiles of (x, y) on floor z: the alarm's own reading (Sweep's
-- list).
function D.zombiesNear(x, y, r, z)
    local sweep = R() and R().sweep
    local n = 0
    for _, e in ipairs(sweep and sweep.liveZombies() or {}) do
        if (e.x - x) ^ 2 + (e.y - y) ^ 2 <= r * r and sweep.floorOfZombie(e) == math.floor(tonumber(z) or 0) then n = n + 1 end
    end
    return n
end

-- Is the spot one of the bed-side tiles of their room (R.restCandidates, the day plan's sleep spots)?
function D.bedSide(ctx, record, spot)
    if record == nil or type(spot) ~= "table" or tonumber(spot.x) == nil then return false end
    local c = R().restCandidates(ctx.base, nil, R().roomOf(ctx.base, record))
    for _, b in ipairs(c and c.beds or {}) do
        if b.x == math.floor(spot.x) and b.y == math.floor(spot.y) and b.z == math.floor(tonumber(spot.z) or 0) then return true end
    end
    return false
end

-- Is (x, y, z) in their room (their quarters area), or in any quarters area of the base when they have none?
function D.inRoom(ctx, record, x, y, z)
    local B = J.BaseAreas
    if record == nil or x == nil or B == nil then return false end
    local room = R().roomOf(ctx.base, record)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return false end
    for _, a in ipairs(room and { room } or B.quartersOf(ctx.base.id)) do
        if B.tileIn(a, cell, math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)) ~= nil then return true end
    end
    return false
end

-- Doorway crossings in a run of samples (each the room they stood in, "out" outside): how often it changed.
function D.crossings(keys)
    local n, last = 0, nil
    for _, k in ipairs(keys or {}) do
        if last ~= nil and k ~= last then n = n + 1 end
        last = k
    end
    return n
end

-- How many crossings a watch this long (ms) allows: pingPerHour a game hour, and never fewer than that.
function D.crossLimit(ms)
    return D.pingPerHour * math.max(1, (tonumber(ms) or 0) / F.gm(60))
end

-- The residents the day plan gives any block now (off a post, at home, on screen, eligible), in arrival order; the
-- one asked for first. rested: under the nap's tiredness only (they'd nap instead of relaxing).
function D.planned(ctx, prefer, rested)
    local DP = R().dayPlan
    local home = {}
    for _, r in ipairs(F.residents(ctx)) do if type(r.memory) == "table" and r.memory.jimmyMission == nil then home[#home + 1] = r end end
    local ok, lay = pcall(R().layout, ctx.base, home)
    if not ok or type(lay) ~= "table" or DP == nil then return {} end
    local Sh = R().shifts
    local st = Sh and Sh.on(ctx.base) and Sh.current(ctx.base) or nil
    local out = {}
    for _, first in ipairs({ true, false }) do
        for _, r in ipairs(home) do
            if (r.uid == prefer) == first and DP.eligible(ctx.base, r, lay, st) == "all" and W.shell(r.uid) ~= nil
                    and (not rested or R().fatigueOf(r) < DP.napAt) then
                out[#out + 1] = r.uid
            end
        end
    end
    return out
end

-- Is the day plan holding them in their block: a live one, and nothing that rightly walks them off it (an alert, a
-- mission, an order, an errand or its job, clean-up duty, a post given mid-sample, a fight)? The ping-pong step sets the
-- other samples aside: each of those ends the block (DP.eligible), and the walk it makes is no ping-pong.
function D.held(ctx, record, state)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if m == nil or R().liveDay(record) == nil then return false end
    if m.jimmyAlert ~= nil or m.jimmyMission ~= nil or type(m.jimmyOrder) == "table" or m.jimmyJob ~= nil or m.jimmyTargetHold == true then
        return false
    end
    local baseId = type(ctx) == "table" and type(ctx.base) == "table" and ctx.base.id or nil
    if (R().onErrand ~= nil and R().onErrand(record, baseId)) or (R().onDuty ~= nil and R().onDuty(record)) then return false end
    return not (type(state) == "table" and state.kind == "combat")
end

-- How an act ended (Acts' A.ended reason): the clip's own fault - the loop dropped out with its re-entries spent ("cleared
-- by unknown ...") or another bump took over ("cleared by another animation ...") - or anything else: a threat, their block
-- changed or ended (the day module's "next block", "block over"), A-Life's own pose, a hit or a fall, which say nothing
-- about the clip. The exercise step judges only the clip.
function D.clipFault(reason)
    local r = tostring(reason or "")
    return string.find(r, "cleared by unknown", 1, true) == 1 or string.find(r, "cleared by another animation", 1, true) == 1
end

-- ---------------------------------------------------------------- undo
-- A watch picked for a resident (Manage.setShift) back as it was.
F.undoKinds.shift = function(e, player)
    local M = R() and R().manage
    if M == nil or W.record(e.uid) == nil or R().residentOf(W.record(e.uid)) == nil then return true, "not a resident any more" end
    local ok, why = M.setShift(player, e.uid, e.shift or nil)
    return ok == true, why
end

-- (on the schedule Manage.setShift writes a locked guard row: their row is remembered too, Mv.rememberRow, so the schedule
-- steps' undo puts it back before the flip to tiredness, which would otherwise park the row and pin its holder)
local function pickShift(ctx, uid, shift)
    local s = S(ctx)
    s.shifted = s.shifted or {}
    if not s.shifted[uid] then
        s.shifted[uid] = true
        if not Mv.rememberRow(ctx, uid) then   -- (by tiredness the pick is jimmyResident.shift; on the schedule it is the row)
            local res = R().residentOf(W.record(uid))
            F.undo(ctx, { kind = "shift", uid = uid, shift = res and res.shift or false })
        end
    end
    return R().manage.setShift(ctx.player, uid, shift)
end

-- A row written for the schedule steps back as it was: F.undoKinds.roster (FullTestMoves.lua), straight into the record
-- with its auto flag.
-- The base's Auto-schedule switch (Manage.setAutoRoster) back as it was: off for the hand-made rows of the steps above, on
-- for the deal's own step (S14e).
F.undoKinds.autoRoster = function(e, player)
    local M = R() and R().manage
    if M == nil or J.BaseAreas.base(e.baseId) == nil then return true, "no base" end
    local ok, why = M.setAutoRoster(player, e.baseId, e.on)
    return ok == true, why
end
-- The base's own shift mode (revision 4: base.shiftMode, Manage.setShiftMode) back as it was - its choice, or none (the
-- option's default) - straight onto the base record, converted at once as the command does.
F.undoKinds.shiftMode = function(e)
    local Ro, base = R() and R().roster, J.BaseAreas.base(e.baseId)
    if Ro == nil or base == nil then return true, "no base" end
    Ro.setMode(base, type(e.mode) == "number" and e.mode or nil)
    if type(Ro.modeTickBase) == "function" then pcall(Ro.modeTickBase, base, J.worldHours(), R().data()) end
    return true
end
-- The station runs on the schedule: the base follows the world option (set to the schedule by the first step) for the
-- station, whatever it chose on its Schedule tab; put back by the undo.
local function followOption(ctx)
    local Ro = R().roster
    if Ro == nil or type(Ro.setMode) ~= "function" then return false end
    local s = S(ctx)
    if not s.modeCleared then
        s.modeCleared = true
        F.undo(ctx, { kind = "shiftMode", baseId = ctx.base.id, mode = ctx.base.shiftMode or false })
    end
    local had = ctx.base.shiftMode
    Ro.setMode(ctx.base, nil)
    if type(Ro.modeTickBase) == "function" then pcall(Ro.modeTickBase, ctx.base, J.worldHours(), R().data()) end
    return had ~= nil
end

local function autoSwitch(ctx, on)
    local s, Ro = S(ctx), R().roster
    if Ro == nil then return false end
    if not s.autoSwitched then
        s.autoSwitched = true
        F.undo(ctx, { kind = "autoRoster", baseId = ctx.base.id, on = Ro.autoOn(ctx.base) })
    end
    return R().manage.setAutoRoster(ctx.player, ctx.base.id, on) == true
end

local function setRow(ctx, uid, row)
    Mv.rememberRow(ctx, uid)
    local base = R().residentOf(W.record(uid)) and ctx.base or nil
    if base == nil then return nil, "not a resident" end
    local ok, why, errs = R().manage.setRoster(ctx.player, base.id, { [uid] = row })
    if ok and type(errs) == "table" and errs[uid] ~= nil then return nil, errs[uid] end
    return ok, why
end

-- A row's three cells in words ("sleep/free/guard post 1": day, evening, night; "no row"), for a step's detail.
function D.rowText(row, posts)
    if type(row) ~= "table" then return "no row" end
    local parts = {}
    for _, sh in ipairs({ "day", "evening", "night" }) do
        local c = row[sh]
        local text = type(c) == "table" and tostring(c.k) or "?"
        if type(c) == "table" and type(c.post) == "table" then
            local i = F.postIndex({ posts = posts }, c.post.x, c.post.y, c.post.z)
            text = text .. " post " .. tostring(i or "?")
        end
        parts[#parts + 1] = text
    end
    return table.concat(parts, "/") .. (row.auto == true and " (auto)" or "")
end

-- A row written for one step only (the step's undo entry, `tag` = true on it, beside the station's Mv.rememberRow): the
-- step's end puts it back with F.runUndo, so the next steps get the rows they were written for. Left in place, "no relief
-- into Sleep"'s day rows had the night-watch sleeper standing a post by day: the day plan gives no block to a post holder,
-- so "the sleeper dozes" waited out its timeout and "the day sleeper eats" read a guard at noon.
local function stepRow(ctx, uid, row, tag)
    local res = R().residentOf(W.record(uid))
    F.undo(ctx, { kind = "roster", uid = uid, row = res and type(res.roster) == "table" and Mv.copy(res.roster) or false, [tag] = true })
    return setRow(ctx, uid, row)
end

-- The night-watch sleeper's row sleeps by day, as "night guard sleeps by day" left it: given again (the night watch) when an
-- earlier step changed it, so the steps that read it test the day plan, not a leftover row. Returns true and a note for the
-- detail (nil when the row was as it should be), or nil and why.
local function daySleeper(ctx)
    local s = S(ctx)
    local function row() local res = R().residentOf(W.record(s.sleeper)) return res and res.roster or nil end
    local function byDay(r) return type(r) == "table" and type(r.day) == "table" and r.day.k == "sleep" end
    local was = row()
    if byDay(was) then return true, nil end
    local ok, why = pickShift(ctx, s.sleeper, "night")
    if not ok then return nil, "couldn't give the sleeper the night watch again: " .. tostring(why) end
    if not byDay(row()) then return nil, "the sleeper's row isn't Sleep by day: " .. D.rowText(row(), ctx.base.posts) end
    return true, "their row had changed to " .. D.rowText(was, ctx.base.posts) .. ": the night watch given again"
end

-- What the schedule has them on and where (a FAIL or WARN about the sleeper says it): "now = guard, holds post 1".
local function dutyText(ctx, record)
    if record == nil then return "no record" end
    local res = R().residentOf(record)
    local i = R().heldPost(ctx.base, record)
    return string.format("now = %s, %s", tostring(res and res.now), i and ("holds post " .. i) or "off duty")
end

local function sandbox(ctx, key, value)
    local vars = SandboxVars and SandboxVars.ALifeJimmy
    if type(vars) ~= "table" then return false end
    F.undo(ctx, { kind = "sandbox", key = key, value = vars[key] })
    vars[key] = value
    return true
end

-- The base's watches start afresh now (whoever is on watch takes the posts), and a minute's tick after that; then the day
-- plan's (with the plan on it writes the blocks, DayPlan.lua; off, it does nothing where it never ran).
local function restart(ctx)
    local Sh = R().shifts
    Sh.state[ctx.base.id] = nil
    pcall(Sh.tickBase, ctx.base, J.worldHours())
    pcall(Sh.tickBase, ctx.base, J.worldHours())
    if R().dayPlan then pcall(R().dayPlan.tick, ctx.base, J.worldHours()) end
end

-- The day plan on in tiredness mode (both undone by the tidy step); then a minute's tick now: the watches' (switched
-- off: Shifts.off relays the base out once) and the day plan's own.
local function tirednessPlan(ctx)
    -- (the schedule steps' rows and the Auto-schedule switch go back first, while the schedule is still on: the mode flip to
    -- tiredness, S14f, would otherwise park the rows and pin their holders for the rest of the station)
    F.runUndo(ctx.player, function(e) return e.kind == "roster" or e.kind == "autoRoster" end)
    return sandbox(ctx, "Residents_DayPlan", true) and sandbox(ctx, "Residents_ShiftMode", 1)
end
local function planTick(ctx)
    pcall(R().shifts.tickBase, ctx.base, J.worldHours())
    if R().dayPlan then pcall(R().dayPlan.tick, ctx.base, J.worldHours()) end
end

-- The day plan's Full test hook (DayPlan.lua DP.forced): this resident's block is that act from the next tick on (the
-- free act is otherwise a weighted draw). Cleared as the step ends (unforce), and all of it by the station's tidy step: the
-- first force records an undo entry (one at a time), and the tidy step runs even after a Stop, when the step waiting ends
-- without its check or timeout (a crash: it's plain Lua, so a restart clears it).
F.singleKinds.dayForced = true
F.undoKinds.dayForced = function()
    local DP = R() and R().dayPlan
    if DP ~= nil and type(DP.forced) == "table" then for uid in pairs(DP.forced) do DP.forced[uid] = nil end end
    return true
end
local function force(ctx, uid, act)
    local DP = R().dayPlan
    if DP == nil or type(DP.forced) ~= "table" or uid == nil then return false end
    local s = S(ctx)
    s.forced = s.forced or {}
    s.forced[uid] = true
    F.undo(ctx, { kind = "dayForced" })
    DP.forced[uid] = act
    return true
end
local function unforce(ctx)
    local DP, s = R().dayPlan, S(ctx)
    for uid in pairs(s.forced or {}) do if DP ~= nil and type(DP.forced) == "table" then DP.forced[uid] = nil end end
    s.forced = {}
end
D.force, D.unforce = force, unforce

-- The base alarm the alarm step raised (memory.jimmyAlarmUntil on everyone at the base): cleared by the tidy step, so
-- nothing after the station meets a base still under it (one undo entry; single player: this machine owns the records).
F.singleKinds.dayAlarm = true
F.undoKinds.dayAlarm = function(e)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    if R() == nil or reg == nil or type(reg.update) ~= "function" then return true, "nothing to clear" end
    local n, left = 0, 0
    for _, r in ipairs(R().residents(e.baseId)) do
        if type(r.memory) == "table" and r.memory.jimmyAlarmUntil ~= nil then
            local record = reg.read(r.uid)
            if record ~= nil and reg.update(r.uid, record.revision, function(x) x.memory.jimmyAlarmUntil = nil end) ~= nil then n = n + 1 else left = left + 1 end
        end
    end
    if left > 0 then return false, left .. " record(s) busy", true end
    return true, n .. " alarm(s) cleared"
end

-- The base's roster-trip entry (R.data().rosterTrips[baseId], Roster.tripTick: the day each trip and shift last fired and
-- its missions) back as it was before the trip steps fired one (false: none).
F.undoKinds.rosterTrips = function(e)
    local data = R() and R().data() or nil
    if data == nil then return true, "no residents data" end
    data.rosterTrips = type(data.rosterTrips) == "table" and data.rosterTrips or {}
    data.rosterTrips[e.baseId] = type(e.saved) == "table" and Mv.copy(e.saved) or nil
    return true
end

-- A Scavenger's row has the pair (Scavenge by day and in the evening, RosterRules.tripPair) - what the deal writes.
function D.hasPair(row)
    local RR = J.RosterRules
    if type(row) ~= "table" or RR == nil then return false end
    for _, sh in ipairs(RR.tripPair) do
        local c = row[sh]
        if type(c) ~= "table" or c.k ~= "trip" or c.trip ~= "scavenge" then return false end
    end
    return true
end

-- The day number a trip of this `every` runs on, from `day` (that of today's shift): today's when every divides it, else
-- the next that it does (the step can't move the clock a day on).
function D.tripDay(day, every)
    every = math.max(1, math.floor(tonumber(every) or 1))
    local d = math.floor(tonumber(day) or 0)
    while J.mod(d, every) ~= 0 do d = d + 1 end
    return d
end

-- The base's entry for one trip and shift ("scavenge:day"), or nil.
function D.tripEntry(base, key)
    local data = R() and R().data() or nil
    local t = data and type(data.rosterTrips) == "table" and data.rosterTrips[base.id] or nil
    return type(t) == "table" and t[key] or nil
end

-- The hand-over (Shifts' state st) uid is in, as the outgoing guard or the relief, or nil.
function D.handoverOf(st, uid)
    for _, h in pairs(type(st) == "table" and type(st.handovers) == "table" and st.handovers or {}) do
        if h.out == uid or h.inn == uid then return h end
    end
    return nil
end

-- The cover (overtime, early relief, stand-in) that holds uid on a post (Shifts' state st), or nil.
function D.coverOf(st, uid)
    for _, c in pairs(type(st) == "table" and type(st.covers) == "table" and st.covers or {}) do
        if c.uid == uid then return c end
    end
    return nil
end

-- The base's open hand-overs (Shifts' state), 0 with none or no state.
function D.openHandovers(base)
    local Sh = R() and R().shifts
    local st = Sh and type(base) == "table" and Sh.state[base.id] or nil
    local n = 0
    for _ in pairs(st and st.handovers or {}) do n = n + 1 end
    return n
end

-- Who the deal named for each post in the shift that is on: namedFor(i, post) gives the uids whose rows name it (Roster.namedFor:
-- people away on a mission too, whose held Guard cell the deal keeps beside someone at home named for the same slot), the
-- first of them at home (home: uid -> true; nil: everyone counts) stands it. coverage: Roster.coverage, for how each post is
-- held live (named, handover, any, ...). Returns { { uid, post, i, how } } for the posts the rows name a guard at home for,
-- and the live reading in words ("post 1: handover, post 2: nobody (named away: zed)").
function D.dealNamed(posts, coverage, namedFor, home)
    local dealt, live = {}, {}
    local now = type(coverage) == "table" and coverage.now or "day"
    for i, p in ipairs(posts or {}) do
        local c = type(coverage) == "table" and type(coverage.posts) == "table" and coverage.posts[i] and coverage.posts[i][now] or false
        local how = type(c) == "table" and tostring(c.how) or "nobody"
        local uid, away = nil, {}
        for _, u in ipairs(namedFor(i, p) or {}) do
            if home == nil or home[u] then
                uid = uid or u
            else
                away[#away + 1] = Mv.name(u)
            end
        end
        live[#live + 1] = "post " .. i .. ": " .. how .. (uid == nil and #away > 0 and " (named away: " .. table.concat(away, ", ") .. ")" or "")
        if uid ~= nil then dealt[#dealt + 1] = { uid = uid, post = { x = p.x, y = p.y, z = p.z or 0 }, i = i, how = how } end
    end
    return dealt, table.concat(live, ", ")
end

-- S17b: the row "the grid shows the party away and back" gives its resident (locked): Patrol by day every day, Guard at
-- post `post` in `shift` (evening or night: a watch to come while they are out, the Posts row's "(away)"), Sleep in the
-- other.
function D.awayRow(post, shift)
    local row = { day = { k = "trip", trip = "patrol", every = 1 }, evening = { k = "sleep" }, night = { k = "sleep" } }
    row[shift] = { k = "guard", post = { x = post.x, y = post.y, z = post.z or 0 } }
    return row
end

-- A post and a shift to come (evening, then night) where no one else's locked row stands guard - at that post, or at any
-- post - so the Posts row can only read the held guard: the first such, as post index, shift; nil when every one is taken.
-- (A locked row naming the post would be turned to "any post" by the step's Apply, for good; an auto row is dealt again.)
-- rows: { { uid, row } } of the base's people.
function D.awaySlot(posts, rows, who)
    local RR = J.RosterRules
    for _, sh in ipairs({ "evening", "night" }) do
        for i, p in ipairs(posts or {}) do
            local free = true
            for _, e in ipairs(rows or {}) do
                local row = type(e.row) == "table" and e.row or nil
                local c = row and row[sh] or nil
                if e.uid ~= who and row ~= nil and row.auto ~= true and type(c) == "table" and c.k == "guard"
                    and (c.post == nil or RR.postKey(c.post) == RR.postKey(p)) then free = false end
            end
            if free then return i, sh end
        end
    end
    return nil
end

-- What the Schedule tab would show for the test base now: the server's report (FactionPage) and its grid rows as the tab
-- builds them (FactionCards.scheduleRows): { base (the report's row), row (uid's grid row), posts (the Posts rows by post
-- index), person (uid's report row) }, or nil and why.
function D.gridRead(ctx, uid)
    local page, FC = R() and R().page, J.FactionCards
    if page == nil or FC == nil then return nil, "no faction window here" end
    local ok, report = pcall(page.report, ctx.player)
    if not ok or type(report) ~= "table" then return nil, "no report: " .. tostring(report) end
    local out = { report = report, posts = {} }
    for _, b in ipairs(type(report.bases) == "table" and report.bases or {}) do if b.id == ctx.base.id then out.base = b end end
    if out.base == nil then return nil, "the report has no row for the test base" end
    for _, row in ipairs(FC.scheduleRows(out.base, report)) do
        if row.k == "person" and row.uid == uid then out.row = row end
        if row.k == "post" then out.posts[row.i] = row end
    end
    for _, p in ipairs(type(out.base.people) == "table" and out.base.people or {}) do if p.uid == uid then out.person = p end end
    return out
end

-- How many the report counts in a quarters area (nil: no such area).
function D.roomPeople(b, roomId)
    for _, room in ipairs(type(b) == "table" and type(b.rooms) == "table" and b.rooms or {}) do
        if room.id == roomId then return tonumber(room.people) or 0 end
    end
    return nil
end

-- One Posts cell's text from a reading (D.gridRead), or "?".
function D.postText(reading, i, shift)
    local row = reading and reading.posts and reading.posts[i] or nil
    local cell = row and row.cells and row.cells[shift] or nil
    return cell and tostring(cell.text) or "?"
end

-- The verdict of "the grid shows the party away and back" from two readings (D.gridRead): away - their row with their own
-- cells (Patrol by day, Guard at the post in its shift, Sleep in the other), "(away)" with the due clock in the Now column,
-- "<name> (away)" in the post's cell for that shift, one more away and one fewer here on the base card, their room's count
-- as before; back - the row not away, no "(away)" in the Now column, their plain name in that Posts cell, the counts as
-- before. want: { due (the clock they are due home: "14:00"), post, shift (their Guard cell), postCheck (false: someone
-- else stood that post in the reading before they left, so its cell isn't theirs to check), away0, here0 (the base card's
-- counts before), roomId, room0 (that room's count before) }. Returns ok, the reading in words.
function D.gridVerdict(away, back, want)
    local bad = {}
    local function need(ok, what) if not ok then bad[#bad + 1] = what end end
    local awayMark = J.t("IGUI_ALJ_Roster_CellAway", "")
    local function cellK(row, s) return row and row.cells and row.cells[s] and row.cells[s].kind or "?" end
    local other = want.shift == "evening" and "night" or "evening"
    local ar, br = away and away.row or nil, back and back.row or nil
    need(ar ~= nil, "no grid row while away")
    need(ar == nil or ar.away == true, "the row isn't marked away")
    need(ar == nil or (cellK(ar, "day") == "trip" and cellK(ar, want.shift) == "guard" and ar.cells[want.shift].post == want.post and cellK(ar, other) == "sleep"),
        "their cells aren't their own row (" .. cellK(ar, "day") .. "/" .. cellK(ar, "evening") .. "/" .. cellK(ar, "night") .. ")")
    local nowA = ar and ar.now and tostring(ar.now.text) or ""
    need(string.find(nowA, awayMark, 1, true) ~= nil or (away and away.person and away.person.away == true), "no (away) in the Now column ('" .. nowA .. "')")
    need(string.find(nowA, tostring(want.due), 1, true) ~= nil, "the Now column doesn't say they are due " .. tostring(want.due) .. " ('" .. nowA .. "')")
    local postA, postB = D.postText(away, want.post, want.shift), D.postText(back, want.post, want.shift)
    if want.postCheck ~= false then
        need(ar ~= nil and postA == J.t("IGUI_ALJ_Roster_CellAway", ar.name), "the post's " .. tostring(want.shift) .. " cell reads '" .. postA .. "' while they are away")
        need(br ~= nil and postB == br.name, "the post's " .. tostring(want.shift) .. " cell reads '" .. postB .. "' once they are home")
    end
    local ba, bb = away and away.base or {}, back and back.base or {}
    need(ba.away == (want.away0 or 0) + 1 and ba.here == (want.here0 or 0) - 1, string.format("the base card counts %s here, %s away (before %s, %s)",
        tostring(ba.here), tostring(ba.away), tostring(want.here0), tostring(want.away0)))
    if want.roomId ~= nil then need(D.roomPeople(ba, want.roomId) == want.room0, "their room counts " .. tostring(D.roomPeople(ba, want.roomId)) .. " (before " .. tostring(want.room0) .. ")") end
    need(br ~= nil and br.away == false, "the row is still away after the call-back")
    local nowB = br and br.now and tostring(br.now.text) or ""
    need(br == nil or string.find(nowB, awayMark, 1, true) == nil, "the Now column still says away ('" .. nowB .. "')")
    need(bb.away == want.away0 and bb.here == want.here0, string.format("home again the card counts %s here, %s away", tostring(bb.here), tostring(bb.away)))
    local text = string.format("away: Now '%s', post %s %s '%s', card %s here / %s away; back: Now '%s', post '%s'%s", nowA, tostring(want.post), tostring(want.shift),
        postA, tostring(ba.here), tostring(ba.away), nowB, postB, want.postCheck == false and " (the post's cell not checked: someone else stood it before)" or "")
    if #bad > 0 then return false, table.concat(bad, "; ") .. " (" .. text .. ")" end
    return true, text
end

-- A role back as it was (Manage.setRole; false = All-rounder).
F.undoKinds.role = function(e, player)
    local M = R() and R().manage
    if M == nil or W.record(e.uid) == nil or R().residentOf(W.record(e.uid)) == nil then return true, "not a resident any more" end
    local ok, why = M.setRole(player, e.uid, type(e.role) == "table" and e.role or nil)
    return ok == true, why
end

-- ---------------------------------------------------------------- steps
local function dailySteps()
    local steps = {}

    steps[#steps + 1] = { id = "clock watches on", sectionRequired = true, needs = "residents", start = function(ctx)
        if R().shifts == nil then return "FAIL", "Residents' watches (Shifts.lua) aren't loaded" end
        local posts = ctx.base and ctx.base.posts or {}
        local list = F.residents(ctx)
        if #posts == 0 then return "SKIP", "the test base has no guard posts" end
        if #list < 2 then return "SKIP", "fewer than 2 residents at the base" end
        if J.timeOfDay() == nil then return "SKIP", "no game clock here" end
        local s = S(ctx)
        s.tod = J.timeOfDay()
        F.undo(ctx, { kind = "time", hours = s.tod })
        if not (sandbox(ctx, "Residents_Shifts", true) and sandbox(ctx, "Residents_ShiftMode", 2)) then
            return "SKIP", "no sandbox options here"
        end
        s.on = true
        local hadOwn = followOption(ctx)   -- (the mode is per base: the test base follows the option for the station)
        local switched = autoSwitch(ctx, false)   -- (the steps write rows by hand: the assigner must not deal around them until its own step)
        return "PASS", string.format("clock watches on (8 hours) for the station; %d post(s), %d resident(s)%s%s", #posts, #list,
            switched and "; Auto-schedule off for the hand-made rows" or "; (no Auto-schedule switch to turn off)",
            hadOwn and "; the base's own Shifts by choice set aside for the station" or "")
    end }

    local function notOn(ctx) if not S(ctx).on then return "clock watches weren't switched on (see the first step)" end end

    -- Phase 1: "watch change hands over". G (evening, pinned to post 1) is relieved by N (night, pinned to post 1).
    steps[#steps + 1] = { id = "watch change hands over", needs = "residents", timeoutStatus = "WARN", skipIf = notOn,
        timeoutMs = math.max(300000, F.gm(D.settleMinutes + 5 + D.lateMinutes) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            local list = F.residents(ctx)
            local post = ctx.base.posts[1]
            local g, n = list[1] and list[1].uid, list[2] and list[2].uid
            for _, r in ipairs(list) do if R().heldPost(ctx.base, r) == 1 then g = r.uid end end
            if g == n then n = list[1].uid end
            s.G, s.N, s.post = g, n, { x = post.x, y = post.y, z = post.z or 0 }
            local okG, whyG = pickShift(ctx, g, "evening")
            local okN, whyN = pickShift(ctx, n, "night")
            if not (okG and okN) then return "SKIP", "couldn't pick their watches: " .. tostring(whyG or whyN) end
            Mv.rememberPin(ctx, g) Mv.rememberPin(ctx, n)
            local p1, e1 = R().manage.pin(ctx.player, g, 1)
            local p2, e2 = R().manage.pin(ctx.player, n, 1)
            if not (p1 and p2) then return "SKIP", "couldn't pin them to post 1: " .. tostring(e1 or e2) end
            setClock(D.settleHour)
            restart(ctx)
            s.phase, s.phaseMs, s.samples, s.nextSample = "settle", J.nowMs(), {}, 0
            s.m0 = {}
            for k, v in pairs(R().shifts.swapsAt[ctx.base.id] or {}) do s.m0[k] = v end
        end,
        sample = function(ctx)
            local s = S(ctx)
            local now = J.nowMs()
            if (s.phase ~= "watch" and s.phase ~= "handover" and s.phase ~= "off") or now < (s.nextSample or 0) then return end
            s.nextSample = now + D.sampleMs
            local swapped = s.phase == "off"
            s.samples[#s.samples + 1] = { atMs = now, covered = D.covered(s.post, s.G, s.N, swapped), swapped = swapped, g = D.tileOf(s.G), n = D.tileOf(s.N),
                on = swapped and s.N ~= nil and D.onTile(s.N, s.post) == true }
        end,
        check = function(ctx)
            local s = S(ctx)
            local Sh, now = R().shifts, J.nowMs()
            if s.phase == "settle" then
                if Mv.at(s.G, s.post, D.onPost, true) then
                    setClock(D.callHour)
                    s.phase, s.phaseMs = "watch", now
                elseif now - s.phaseMs > F.gm(D.settleMinutes) + D.walkMs then
                    setClock(s.tod or 12)
                    return "SKIP", Mv.name(s.G) .. " never reached post 1 for the evening watch (the set-up, not the hand-over)"
                end
                return nil
            end
            local relieving, h = Sh.relieving(ctx.base, W.record(s.N) or { uid = s.N })
            if s.phase == "watch" and relieving then s.phase, s.side = "handover", h.side end
            if s.phase == "handover" and relieving == nil then
                local nRec = W.record(s.N)
                if nRec and R().heldPost(ctx.base, nRec) == 1 then s.phase, s.phaseMs = "off", now end
            end
            if s.phase ~= "off" then return nil end
            local gRec = W.record(s.G)
            local spot, hasPost = Mv.layoutSpot(ctx, s.G)
            local there = spot and not hasPost and Mv.at(s.G, spot, 2, true)
            local verdict = D.verdict(s.samples, there == true, now - s.phaseMs >= F.gm(20) + D.walkMs)
            if verdict == nil then return nil end
            setClock(s.tod or 12)
            local gap = D.longestGap(s.samples)
            local detail = string.format("%s relieved %s at post 1 (%s; relief waited at %s); longest time empty %.1f s over %d samples; %s %s",
                Mv.name(s.N), Mv.name(s.G), D.swapsText(Sh.swapsAt[ctx.base.id], s.m0), s.side and Mv.xyz(s.side) or "?", gap / 1000, #s.samples,
                Mv.name(s.G), there and ((D.byBed(ctx, gRec, spot) and "is by a bed" or "is at their rest spot") .. " " .. Mv.xyz(spot))
                    or ("didn't reach their spot " .. (spot and Mv.xyz(spot) or "?")))
            if verdict ~= "PASS" then
                local stall = D.stallText(s.samples)
                return verdict, (stall ~= "" and stall .. "; " or "") .. detail .. "; " .. D.reliefAt(s.N, s.post) .. "; " .. D.sampleText(s.samples)
                    .. "; free beside the post: " .. D.freeAround(s.post)
            end
            return "PASS", detail
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            setClock(s.tod or 12)
            return string.format("stuck at '%s' (%d samples, longest time empty %.1f s); %s; %s; free beside the post: %s", tostring(s.phase), #(s.samples or {}),
                D.longestGap(s.samples) / 1000, s.N and s.post and D.reliefAt(s.N, s.post) or "no relief picked", D.sampleText(s.samples), D.freeAround(s.post))
        end }

    -- Phase 1: "night guard sleeps by day". A night-watch resident, 08:30: a sleep block by a bed, there, not roaming.
    steps[#steps + 1] = { id = "night guard sleeps by day", needs = "residents", timeoutStatus = "WARN", skipIf = notOn,
        timeoutMs = math.max(120000, F.gm(30) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            local list = F.residents(ctx)
            local who = s.N
            if who == nil or W.record(who) == nil then who = list[#list] and list[#list].uid end
            if who == nil then return "SKIP", "nobody at the base" end
            local ok, why = pickShift(ctx, who, "night")
            if not ok then return "SKIP", "couldn't give them the night watch: " .. tostring(why) end
            s.sleeper = who
            setClock(D.sleepHour)
            restart(ctx)
            s.sleepMs = J.nowMs()
        end,
        check = function(ctx)
            local s = S(ctx)
            local record = W.record(s.sleeper)
            local day = record and R().liveDay(record) or nil
            local spot = day and day.spot or nil
            local there = spot and Mv.at(s.sleeper, spot, 2, true)
            local task = record and type(record.memory.jimmyTask) == "table" and record.memory.jimmyTask.kind or nil
            local x, y, z = W.pos(s.sleeper)
            local roaming = x and record and R().mover.roaming(record, { x = x, y = y, z = z }, J.nowMs()) or false
            s.parts = string.format("%s: %s, %s, %s, task %s%s", Mv.name(s.sleeper), day and ("sleep block until " .. string.format("%.1f", day.untilH)) or "no sleep block",
                spot and (D.byBed(ctx, record, spot) and "by a bed" or "not by a bed") or "no spot", there and "there" or "not there yet",
                tostring(task), roaming and ", ROAMING" or "")
            if day and day.act == "sleep" and there and D.byBed(ctx, record, spot) and task == "sleep" and not roaming then
                setClock(s.tod or 12)
                return "PASS", "at 08:30 " .. s.parts
            end
            return nil
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            setClock(s.tod or 12)
            return tostring(s.parts or "no reading")
        end }

    -- S14b (docs/schedule.md §5.2): "a 16 h guard keeps the post through the call". G's row is Guard at post 1 in the evening and
    -- the night: at 21:40 no relief is called for post 1 and G is still holding it a minute later.
    local function noRelief(baseId)
        local n = 0
        for _, it in ipairs(R().data().news and R().data().news[baseId] or {}) do if it.k == "IGUI_ALJ_Shifts_NoRelief" then n = n + 1 end end
        return n
    end
    local function postKey(p) return math.floor(p.x) .. "," .. math.floor(p.y) .. "," .. math.floor(tonumber(p.z) or 0) end
    -- (G's 16 h row is the step's own, stepRow guard16Step, put back on every way out: left in place, G stayed a 16 h guard
    -- at post 1, asleep by day, for every step after it)
    local function guard16Done(ctx, status, detail)
        F.runUndo(ctx.player, function(e) return e.guard16Step == true end)
        return status, detail
    end
    steps[#steps + 1] = { id = "a 16 h guard keeps the post through the call", needs = "residents", timeoutStatus = "WARN", skipIf = notOn,
        timeoutMs = math.max(300000, F.gm(D.settleMinutes + 10) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            if s.G == nil or W.record(s.G) == nil then return "SKIP", "no evening guard (see 'watch change hands over')" end
            local post = ctx.base.posts[1]
            local cell = { k = "guard", post = { x = post.x, y = post.y, z = post.z or 0 } }
            local ok, why = stepRow(ctx, s.G, { day = { k = "sleep" }, evening = cell, night = cell }, "guard16Step")
            if not ok then return guard16Done(ctx, "SKIP", "couldn't write the 16 h row: " .. tostring(why)) end
            s.post = { x = post.x, y = post.y, z = post.z or 0 }
            setClock(D.settleHour)
            restart(ctx)
            s.phase, s.phaseMs = "settle", J.nowMs()
        end,
        check = function(ctx)
            local s = S(ctx)
            local Sh, now = R().shifts, J.nowMs()
            if s.phase == "settle" then
                if Mv.at(s.G, s.post, D.onPost, true) then
                    setClock(D.callHour)
                    s.phase, s.phaseMs = "call", now
                elseif now - s.phaseMs > F.gm(D.settleMinutes) + D.walkMs then
                    setClock(s.tod or 12)
                    return guard16Done(ctx, "SKIP", Mv.name(s.G) .. " never reached post 1 for the evening shift (the set-up, not the call)")
                end
                return nil
            end
            local st = Sh.state[ctx.base.id]
            local tod = J.timeOfDay() or 0
            if tod < 21 + 42 / 60 and tod > 20 then return nil end   -- (the call at 21:40, then a minute's tick)
            local gRec = W.record(s.G)
            local h = st and st.handovers[postKey(s.post)] or nil
            local holds = gRec ~= nil and R().heldPost(ctx.base, gRec) == 1
            local there = Mv.at(s.G, s.post, D.onPost, true)
            setClock(s.tod or 12)
            local detail = string.format("%s at 21:42: %s post 1, %s, now = %s, hand-over for post 1: %s, shift on: %s", Mv.name(s.G),
                holds and "holds" or "doesn't hold", there and "on it" or "off it", tostring(gRec and gRec.memory.jimmyResident.now),
                h and (h.out .. " -> " .. h.inn) or "none", tostring(st and st.watch))
            if holds and there and h == nil and st and st.watch == "night" then return guard16Done(ctx, "PASS", detail) end
            return guard16Done(ctx, "FAIL", detail)
        end,
        onTimeout = function(ctx)
            setClock(S(ctx).tod or 12)
            local _, detail = guard16Done(ctx, nil, "stuck at '" .. tostring(S(ctx).phase) .. "'")
            return detail
        end }

    -- S14b (§5.2, decision 2): "no relief into Sleep". G's night is Sleep and nobody else stands the night: at the call G goes off
    -- on time (no overtime cover), post 1 stands empty with one "no relief" note, and G is off to bed. The rows it writes are
    -- the step's own (stepRow, nightStep): every way out of it puts them back, the night-watch sleeper's included.
    local function nightDone(ctx, status, detail)
        F.runUndo(ctx.player, function(e) return e.nightStep == true end)
        return status, detail
    end
    steps[#steps + 1] = { id = "no relief into Sleep", needs = "residents", timeoutStatus = "WARN", skipIf = notOn,
        timeoutMs = math.max(300000, F.gm(D.settleMinutes + 10) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            if s.G == nil or W.record(s.G) == nil then return "SKIP", "no evening guard (see 'watch change hands over')" end
            local post = ctx.base.posts[1]
            local okG, whyG = stepRow(ctx, s.G, { day = { k = "free" }, evening = { k = "guard", post = { x = post.x, y = post.y, z = post.z or 0 } }, night = { k = "sleep" } }, "nightStep")
            if not okG then return nightDone(ctx, "SKIP", "couldn't write the row: " .. tostring(whyG)) end
            -- nobody else on the night shift: everyone with a row that guards at night is given a day row for the step
            for _, r in ipairs(F.residents(ctx)) do
                local res = R().residentOf(r)
                local night = res and type(res.roster) == "table" and res.roster.night or nil
                if r.uid ~= s.G and type(night) == "table" and night.k == "guard" then
                    local ok, why = stepRow(ctx, r.uid, { day = { k = "guard" }, evening = { k = "free" }, night = { k = "sleep" } }, "nightStep")
                    if not ok then return nightDone(ctx, "SKIP", "couldn't move " .. Mv.name(r.uid) .. " off the night shift: " .. tostring(why)) end
                end
            end
            s.post = { x = post.x, y = post.y, z = post.z or 0 }
            s.notes0 = noRelief(ctx.base.id)
            setClock(D.settleHour)
            restart(ctx)
            s.phase, s.phaseMs = "settle", J.nowMs()
        end,
        check = function(ctx)
            local s = S(ctx)
            local Sh, now = R().shifts, J.nowMs()
            if s.phase == "settle" then
                if Mv.at(s.G, s.post, D.onPost, true) then
                    setClock(D.callHour)
                    s.phase, s.phaseMs = "call", now
                elseif now - s.phaseMs > F.gm(D.settleMinutes) + D.walkMs then
                    setClock(s.tod or 12)
                    return nightDone(ctx, "SKIP", Mv.name(s.G) .. " never reached post 1 for the evening shift (the set-up, not the call)")
                end
                return nil
            end
            local tod = J.timeOfDay() or 0
            if tod < 21 + 42 / 60 and tod > 20 then return nil end
            local st = Sh.state[ctx.base.id]
            local gRec = W.record(s.G)
            local cover = st and st.covers[postKey(s.post)] or nil
            local holds = gRec ~= nil and R().heldPost(ctx.base, gRec) ~= nil
            local notes = noRelief(ctx.base.id) - (s.notes0 or 0)
            setClock(s.tod or 12)
            local detail = string.format("%s at 21:42: %s, now = %s, cover on post 1: %s, 'no relief' notes: %d, shift on: %s", Mv.name(s.G),
                holds and "still holds a post" or "off the post", tostring(gRec and gRec.memory.jimmyResident.now), cover and cover.kind or "none", notes,
                tostring(st and st.watch))
            if not holds and cover == nil and gRec and gRec.memory.jimmyResident.now == "sleep" and notes == 1 and st and st.watch == "night" then
                return nightDone(ctx, "PASS", detail)
            end
            return nightDone(ctx, "FAIL", detail)
        end,
        onTimeout = function(ctx)
            setClock(S(ctx).tod or 12)
            nightDone(ctx)
            return "stuck at '" .. tostring(S(ctx).phase) .. "'"
        end }

    -- Phase 2: the day plan on (Residents/DayActs.lua). The same sleeper, 08:30 again: they doze with our own acts.
    local function endedText(uid)
        local e = J.Acts and J.Acts.ended[uid]
        if e == nil then return "no act of ours has ended for them" end
        return string.format("their last act ended %.1f s ago: %s (step %s, held %.1f s)", (J.nowMs() - (e.atMs or 0)) / 1000,
            tostring(e.reason), tostring(e.step), e.heldS or 0)
    end
    -- (with what the schedule has them on and the post they hold: the day plan gives no block to a post holder)
    local function dozeText(s, ctx)
        local record = W.record(s.sleeper)
        local day = record and R().liveDay(record) or nil
        local _, step, state = D.dozing(W.shell(s.sleeper))
        return string.format("%s: %s, act %s, state %s, %s", Mv.name(s.sleeper),
            day and string.format("%s block until %.1f", tostring(day.act), day.untilH) or "no block", tostring(step or "none"), tostring(state or "?"),
            dutyText(ctx, record))
    end
    local function notDozing(ctx) if not S(ctx).dozing then return "the sleeper never dozed (see 'the sleeper dozes (day plan)')" end end

    steps[#steps + 1] = { id = "the sleeper dozes (day plan)", needs = "residents", timeoutStatus = "WARN", skipIf = notOn,
        timeoutMs = math.max(90000, F.gm(10) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            if J.Acts == nil or R().dayActs == nil then return "SKIP", "Services/Acts or the day module (Residents/DayActs.lua) isn't loaded" end
            if s.sleeper == nil or W.record(s.sleeper) == nil then return "SKIP", "no night-watch sleeper (see 'night guard sleeps by day')" end
            local okRow, note = daySleeper(ctx)
            if not okRow then return "FAIL", note end
            s.dozeNote = note
            if not sandbox(ctx, "Residents_DayPlan", true) then return "SKIP", "no sandbox options here" end
            setClock(D.sleepHour)
            restart(ctx)
        end,
        check = function(ctx)
            local s = S(ctx)
            s.dozeParts = dozeText(s, ctx) .. (s.dozeNote and ("; " .. s.dozeNote) or "")
            if not D.dozing(W.shell(s.sleeper)) then return nil end
            local record = W.record(s.sleeper)
            local day = record and R().liveDay(record) or nil
            s.dozing, s.dozeSpot = true, day and day.spot or nil
            return "PASS", "at 08:30 " .. s.dozeParts
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            return tostring(s.dozeParts or "no reading") .. "; " .. endedText(s.sleeper)
        end }

    -- A zombie 4 tiles off: A-Life clears the act (its passive interrupt), then quiet; gone again, they doze again.
    steps[#steps + 1] = { id = "a zombie wakes the dozer", needs = "residents", zombies = true, timeoutStatus = "WARN",
        timeoutMs = D.wakeMs + (J.Acts and J.Acts.quietMs or 30000) + D.redozeMs + 15000,
        skipIf = function(ctx)
            if ctx.ft.noZombies then return "no zombies can be made in this world" end
            return notDozing(ctx)
        end,
        start = function(ctx)
            local s = S(ctx)
            local x, y, z, shell = W.pos(s.sleeper)
            if shell == nil then return "SKIP", "the sleeper isn't on screen" end
            if not D.dozing(shell) then return "SKIP", "not dozing any more: " .. dozeText(s, ctx) end
            local spot, off = D.zombieSpot(x, y, z)
            if spot == nil then
                return "SKIP", string.format("no open tile %d-%d tiles off along a row or column on their side of the walls", D.zombieNearest, D.zombieTiles)
            end
            local list = W.testZombies(ctx, spot.x, spot.y, spot.z, 1)
            if #list == 0 then return "SKIP", "the zombie didn't spawn" end
            s.zspot, s.zoff, s.woke, s.zombieMs, s.clearedMs = spot, off, nil, J.nowMs(), nil
        end,
        check = function(ctx)
            local s = S(ctx)
            local now = J.nowMs()
            local shell = W.shell(s.sleeper)
            if shell == nil then return nil end   -- (off screen for a moment: the timeout says so)
            if s.clearedMs == nil then
                if J.Acts.current(shell) ~= nil then
                    if now - s.zombieMs <= D.wakeMs then return nil end
                    W.clearZombies(s.zspot.x, s.zspot.y, D.zombieTiles * 3)
                    return "FAIL", string.format("still %s %.0f s after a zombie %d tiles off", dozeText(s, ctx), (now - s.zombieMs) / 1000, s.zoff or D.zombieTiles)
                end
                local e = J.Acts.ended[s.sleeper]
                local fresh = e ~= nil and (tonumber(e.atMs) or 0) >= s.zombieMs
                s.woke = { reason = fresh and tostring(e.reason) or "?", s = (now - s.zombieMs) / 1000 }
                W.clearZombies(s.zspot.x, s.zspot.y, D.zombieTiles * 3)
                s.clearedMs = now
                return nil
            end
            local cleared = string.sub(s.woke.reason, 1, 10) == "cleared by"
            local woke = string.format("woken %.1f s after the zombie (%s)", s.woke.s, s.woke.reason)
            if D.dozing(shell) then
                local detail = string.format("%s; dozing again %.1f s after it was gone", woke, (now - s.clearedMs) / 1000)
                if not cleared then return "WARN", detail .. " (not ended by A-Life's clear: another way)" end
                return "PASS", detail
            end
            if now - s.clearedMs <= J.Acts.quietMs + D.redozeMs then return nil end
            return "WARN", string.format("%s; not dozing again %.0f s after it was gone: %s; %s", woke, (now - s.clearedMs) / 1000, dozeText(s, ctx), endedText(s.sleeper))
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            if s.zspot and s.clearedMs == nil then W.clearZombies(s.zspot.x, s.zspot.y, D.zombieTiles * 3) end
            return dozeText(s, ctx) .. "; " .. endedText(s.sleeper)
        end }

    -- The window over (16:10): the server drops the block, and the module plays the out-phase (wake) before they walk. With
    -- the day plan's chooser (S3) the next block (relaxing) can reach them first: the out-phase then ends the doze as "next
    -- block", and relaxing where they are (the tile they slept on is one of their room's) counts as up too.
    steps[#steps + 1] = { id = "up at the block's end", needs = "residents", timeoutStatus = "WARN",
        timeoutMs = D.settleMs + D.upMs + D.leaveMs + 10000, skipIf = notDozing,
        start = function(ctx)
            local s = S(ctx)
            s.upPhase, s.upMs, s.upWhy = "settle", J.nowMs(), nil
        end,
        check = function(ctx)
            local s = S(ctx)
            local now = J.nowMs()
            local shell = W.shell(s.sleeper)
            local A = J.Acts
            if shell == nil then return nil end   -- (off screen for a moment: the timeout says so)
            if s.upPhase == "settle" then   -- (dozing: the sit-down is a one-shot with no out-phase of its own)
                if A.current(shell) == "doze" then
                    local record = W.record(s.sleeper)
                    local day = record and R().liveDay(record) or nil
                    s.upSpot = day and day.spot or s.dozeSpot
                    s.upAct = A.live[shell]
                    setClock(D.endHour)
                    s.upPhase, s.upMs = "up", now
                elseif now - s.upMs > D.settleMs then
                    return "SKIP", "not dozing when the clock was to move on: " .. dozeText(s, ctx)
                end
                return nil
            end
            if s.upPhase == "up" then
                if A.live[shell] ~= nil and (s.upAct == nil or A.live[shell] == s.upAct) then   -- (the doze's act, not the next block's)
                    if now - s.upMs <= D.upMs then return nil end
                    -- (worn out, the day plan's next block is a nap on the same bed side: the doze rightly carries on)
                    local record, DP = W.record(s.sleeper), R().dayPlan
                    local day = record and R().liveDay(record) or nil
                    local tired = record and R().fatigueOf(record) or 0
                    if (day ~= nil and day.nap == true) or (DP ~= nil and tired >= DP.napAt) then
                        return "SKIP", string.format("napping (tiredness %.0f, a nap from %d): %s", tired, DP and DP.napAt or 0, dozeText(s, ctx))
                    end
                    return "FAIL", string.format("still %s %.0f s after their window ended (16:10)", dozeText(s, ctx), (now - s.upMs) / 1000)
                end
                local e = A.ended[s.sleeper]
                s.upWhy = e ~= nil and (tonumber(e.atMs) or 0) >= s.upMs and tostring(e.reason) or "?"
                if s.upWhy ~= "stopped: block over" and s.upWhy ~= "stopped: next block" then
                    return "WARN", string.format("the act ended %.1f s after 16:10 as '%s', not 'stopped: block over' or 'next block' (the out-phase)",
                        (now - s.upMs) / 1000, s.upWhy)
                end
                s.upPhase, s.upAt = "leave", (now - s.upMs) / 1000
                return nil
            end
            local x, y = W.pos(s.sleeper)
            local spot = s.upSpot
            local off = x ~= nil and spot ~= nil and W.dist(x, y, math.floor(spot.x) + 0.5, math.floor(spot.y) + 0.5) > 1.0
            local record = W.record(s.sleeper)
            local post = record and record.memory.garrisonPost or nil
            local st = W.stateOf(s.sleeper)
            local ours = type(st) == "table" and string.sub(tostring(st.intent or ""), 1, 8) == "idle_jd_"
            local moved = spot ~= nil and type(post) == "table" and tonumber(post.x) ~= nil
                and (math.floor(post.x) ~= math.floor(spot.x) or math.floor(post.y) ~= math.floor(spot.y))
            local up = string.format("up %.1f s after 16:10 (%s)", s.upAt or 0, s.upWhy)
            local nextDay = record and R().liveDay(record) or nil
            if off then return "PASS", up .. "; off the bed side, at " .. Mv.xyz({ x = x, y = y, z = 0 }) end
            if nextDay ~= nil and nextDay.act ~= "sleep" then return "PASS", up .. "; the day plan's next block: " .. tostring(nextDay.act) .. " at " .. Mv.xyz(nextDay.spot) end
            if moved and not ours then return "PASS", up .. "; their spot is " .. Mv.xyz(post) .. " now, and the day module lets them be" end
            if now - s.upMs <= D.upMs + D.leaveMs then return nil end
            return "WARN", up .. "; still at the bed side " .. (spot and Mv.xyz(spot) or "?") .. (ours and ", held by the day module" or "")
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            return string.format("stuck at '%s': %s; %s", tostring(s.upPhase), dozeText(s, ctx), endedText(s.sleeper))
        end }

    -- S14c (docs/schedule.md §2.10, §5.2): "the day sleeper sleeps at noon and eats at 15:00". The night-watch sleeper (Sleep by
    -- day) has a sleep block at 12:00, and at 15:30 - an hour after their Sleep shift ends, inside their first meal window -
    -- the chooser writes them a meal block: their meals follow their shift, not the clock's 07-09 / 12-13 / 18-20.
    steps[#steps + 1] = { id = "the day sleeper eats at 15:00", needs = "residents", timeoutStatus = "WARN", skipIf = notOn,
        timeoutMs = math.max(120000, F.gm(D.mealBlockMinutes + 5) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            if s.sleeper == nil or W.record(s.sleeper) == nil then return "SKIP", "no night-watch sleeper (see 'night guard sleeps by day')" end
            if R().dayPlan == nil then return "SKIP", "the day plan (Residents/DayPlan.lua) isn't loaded" end
            if not R().dayPlanOn() and not sandbox(ctx, "Residents_DayPlan", true) then return "SKIP", "no sandbox options here" end
            if ctx.base.hungry == true then return "SKIP", "the test base is out of food: no meals at a hungry base" end
            local okRow, note = daySleeper(ctx)
            if not okRow then return "FAIL", note end
            setClock(D.noonHour)
            planTick(ctx)
            local record = W.record(s.sleeper)
            local day = record and R().liveDay(record) or nil
            local res = record and R().residentOf(record) or nil
            s.noon = string.format("%s (row %s) at noon: %s, now = %s%s", Mv.name(s.sleeper), D.rowText(res and res.roster, ctx.base.posts),
                day and string.format("%s block until %.1f", tostring(day.act), day.untilH) or "no block",
                tostring(record and record.memory.jimmyResident and record.memory.jimmyResident.now), note and ("; " .. note) or "")
            s.noonAsleep = day ~= nil and day.act == "sleep"
            setClock(D.daySleeperMealHour)
            planTick(ctx)
            s.mealPhaseMs = J.nowMs()
        end,
        check = function(ctx)
            local s = S(ctx)
            local record = W.record(s.sleeper)
            local day = record and R().liveDay(record) or nil
            local now = record and record.memory.jimmyResident and record.memory.jimmyResident.now or nil
            s.daySleeperParts = string.format("%s; at 15:30: %s, now = %s", s.noon, day and string.format("%s block until %.1f", tostring(day.act), day.untilH) or "no block", tostring(now))
            if day ~= nil and day.act == "meal" then
                setClock(s.tod or 12)
                if not s.noonAsleep then return "FAIL", s.daySleeperParts .. " (awake at noon)" end
                return "PASS", s.daySleeperParts
            end
            if J.nowMs() - s.mealPhaseMs < F.gm(D.mealBlockMinutes) then return nil end
            setClock(s.tod or 12)
            return "FAIL", s.daySleeperParts .. " (no meal block within " .. D.mealBlockMinutes .. " game minutes of 15:30)"
        end,
        onTimeout = function(ctx)
            setClock(S(ctx).tod or 12)
            return tostring(S(ctx).daySleeperParts or "no reading")
        end }

    -- S14e (docs/schedule.md §2A.5, §5.2): "the deal fills the posts". At 10:00, with Auto-schedule switched on, every row the
    -- station wrote is cleared in one Apply: the assigner deals everyone in inside that command (Roster.autoNow, a frozen run of
    -- the day), names a guard for each post it can cover by day, and those guards walk to their posts within the walk time;
    -- everyone at home has an auto row by the end. First, with the switch off, the rows are cleared and a minute's tick runs at
    -- 10:00, so the Free day of no row ends the sleep blocks the station's rows wrote (the deal names nobody asleep:
    -- Roster.tied); a deal that names nobody says how many at home were tied and asleep, and that the set-up failed when all of them slept. The clock's move from the step before (the evening) into the day calls the
    -- day shift on the station's own rows, so the hand-overs that call opens are let finish first (D.openHandovers, at most the
    -- late swap and a walk); who the deal named is read from the rows (Roster.namedFor, the first of them at home: an away
    -- row's held Guard cell can name the same post), the live layout only reported beside it: a post a hand-over holds reads
    -- "handover" there, never "named", whoever the rows name. The detail gives the hand-overs the clock's move opened and
    -- those still open at the Apply (the settle time can run out first).
    local function dealApply(ctx)
        local s, Ro = S(ctx), R().roster
        s.dealStillOpen = D.openHandovers(ctx.base)
        local rows, home, n = {}, {}, 0
        for _, r in ipairs(F.residents(ctx)) do
            if type(r.memory) == "table" and r.memory.jimmyMission == nil then
                Mv.rememberRow(ctx, r.uid)
                rows[r.uid], home[r.uid], n = false, true, n + 1
            end
        end
        if n == 0 then setClock(s.tod or 12) return "SKIP", "nobody at home" end
        if not autoSwitch(ctx, true) then setClock(s.tod or 12) return "SKIP", "couldn't switch Auto-schedule on" end
        local runs0 = Ro.metrics.runs
        local ok, why = R().manage.setRoster(ctx.player, ctx.base.id, rows)
        if not ok then setClock(s.tod or 12) return "SKIP", "couldn't clear the rows: " .. tostring(why) end
        if Ro.metrics.runs == runs0 then setClock(s.tod or 12) return "FAIL", "the Apply that cleared every row ran no deal (Roster.autoNow)" end
        local cov = Ro.coverage(ctx.base)
        local shift = cov.now or "day"
        local dealt, live = D.dealNamed(ctx.base.posts, cov, function(i, p) return Ro.namedFor(ctx.base, shift, p) end, home)
        s.dealt, s.dealLive = dealt, live
        if #dealt == 0 then
            -- (the deal names nobody it can't walk to a post now, Roster.tied: asleep among them. Read at 10:00, before the
            -- clock goes back. Everyone at home still asleep means the step's own set-up tick didn't end their blocks)
            local Sh, nowH, tied, asleep = R().shifts, J.worldHours(), 0, 0
            for _, r in ipairs(F.residents(ctx)) do
                if home[r.uid] then
                    if Ro.tied(r, ctx.base, nowH) then tied = tied + 1 end
                    if Sh.asleep(r, nowH) then asleep = asleep + 1 end
                end
            end
            setClock(s.tod or 12)
            local text = string.format("the deal named nobody for a post by day (%d at home, %d of them tied - %d asleep; %d post(s); live: %s)", n, tied, asleep,
                #ctx.base.posts, live)
            if asleep == n then
                return "FAIL", text .. ": everyone at home is still asleep after the step's set-up (the rows cleared with Auto-schedule off and a tick at 10:00 should have ended their sleep blocks)"
            end
            return "FAIL", text
        end
        s.dealPhase, s.dealMs = "walk", J.nowMs()
        return nil
    end
    steps[#steps + 1] = { id = "the deal fills the posts", needs = "residents", timeoutStatus = "WARN", skipIf = notOn,
        timeoutMs = math.max(300000, F.gm(D.lateMinutes + D.settleMinutes) + 2 * D.walkMs),
        start = function(ctx)
            local s, Ro = S(ctx), R().roster
            if Ro == nil or type(Ro.autoNow) ~= "function" or type(Ro.namedFor) ~= "function" then return "SKIP", "the assigner (Residents/Roster.lua) isn't loaded" end
            setClock(D.dealHour)
            -- (the station's rows cleared first, the switch off, and a minute's tick at 10:00 on that: the Free day of no row
            -- replaces the sleep blocks those rows wrote. Cleared in the Apply itself, the deal read the blocks still in place
            -- and named nobody - everyone at home asleep, Roster.tied)
            if not autoSwitch(ctx, false) then setClock(s.tod or 12) return "SKIP", "couldn't switch Auto-schedule off" end
            local rows, any = {}, false
            for _, r in ipairs(F.residents(ctx)) do
                if type(r.memory) == "table" and r.memory.jimmyMission == nil then
                    Mv.rememberRow(ctx, r.uid)
                    rows[r.uid], any = false, true
                end
            end
            if any then
                local ok, why = R().manage.setRoster(ctx.player, ctx.base.id, rows)
                if not ok then setClock(s.tod or 12) return "SKIP", "couldn't clear the station's rows: " .. tostring(why) end
            end
            planTick(ctx)
            s.dealPhase, s.dealMs, s.dealSettled = "settle", J.nowMs(), D.openHandovers(ctx.base)
            if s.dealSettled == 0 then return dealApply(ctx) end
        end,
        check = function(ctx)
            local s = S(ctx)
            if s.dealPhase == "settle" then
                if D.openHandovers(ctx.base) > 0 and J.nowMs() - s.dealMs < F.gm(D.lateMinutes) + D.walkMs then return nil end
                return dealApply(ctx)
            end
            local there, parts = 0, {}
            for _, d in ipairs(s.dealt) do
                local at = Mv.at(d.uid, d.post, D.onPost, true)
                if at then there = there + 1 end
                parts[#parts + 1] = string.format("%s -> post %d%s", Mv.name(d.uid), d.i, at and " (on it)" or "")
            end
            local autoRows, noRow = 0, 0
            for _, r in ipairs(F.residents(ctx)) do
                local res = R().residentOf(r)
                if type(r.memory) == "table" and r.memory.jimmyMission == nil then
                    if res and type(res.roster) == "table" and res.roster.auto == true then autoRows = autoRows + 1 else noRow = noRow + 1 end
                end
            end
            s.dealParts = string.format("%s; %d auto row(s), %d without; %d dealt in %s (live after the Apply: %s; %d hand-over(s) opened by the clock move, %d still open at the Apply)",
                table.concat(parts, ", "), autoRows, noRow, #s.dealt, F.fmtTime(J.nowMs() - (s.dealMs or J.nowMs())), tostring(s.dealLive), s.dealSettled or 0,
                s.dealStillOpen or 0)
            if there < #s.dealt then return nil end
            setClock(s.tod or 12)
            if noRow > 0 then return "FAIL", s.dealParts .. " (someone at home has no auto row)" end
            return "PASS", s.dealParts
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            setClock(s.tod or 12)
            if s.dealPhase == "settle" then return string.format("still settling: %d hand-over(s) open", D.openHandovers(ctx.base)) end
            return tostring(s.dealParts or "no reading")
        end }

    -- Everyone at home, with the crew the deal left them (uids not in `except`), active first.
    local function homeUids(ctx, except)
        local out = {}
        for _, r in ipairs(F.residents(ctx)) do
            if type(r.memory) == "table" and r.memory.jimmyMission == nil and r.lifecycle == "active" and not (except and except[r.uid]) then out[#out + 1] = r.uid end
        end
        for _, r in ipairs(F.residents(ctx)) do
            if type(r.memory) == "table" and r.memory.jimmyMission == nil and r.lifecycle ~= "active" and not (except and except[r.uid]) then out[#out + 1] = r.uid end
        end
        return out
    end

    -- S14e (docs/schedule.md §2A.5, §5.2): "an order survives". One resident is under a follow order (jimmyOrder, as a player's
    -- "Follow me" writes it); someone else is made a Sentry: that command's run of the assigner and its light retag
    -- (Sh.retagChanged) must leave the follower's order alone - a base-wide reassign would end it. Checked at once and
    -- again after a minute's tick (Sh.ordersEnded retags them only once the order is over). The order and the role are
    -- undo entries.
    steps[#steps + 1] = { id = "an order survives a deal", needs = "residents", skipIf = notOn, start = function(ctx)
        local s, Ro, M = S(ctx), R().roster, R().manage
        if Ro == nil or M == nil or type(M.setRole) ~= "function" then return "SKIP", "the roster commands (Residents/Manage.lua) aren't loaded" end
        local list = homeUids(ctx)
        if #list < 2 then return "SKIP", "fewer than two people at home" end
        local follower, other = list[1], list[2]
        local key = J.playerKey(ctx.player)
        if not Mv.setField(ctx, follower, "jimmyOrder", { kind = "follow", player = key, untilHours = J.worldHours() + 2 }) then
            return "SKIP", "couldn't write " .. Mv.name(follower) .. "'s follow order"
        end
        local res = R().residentOf(W.record(other))
        F.undo(ctx, { kind = "role", uid = other, role = res and type(res.role) == "table" and Mv.copy(res.role) or false })
        local reassigns, realReassign = 0, R().reassign
        R().reassign = function(...) reassigns = reassigns + 1 return realReassign(...) end
        local ok, why = M.setRole(ctx.player, other, { k = "sentry" })
        R().reassign = realReassign
        -- (the order goes at the step's end, so the follower doesn't trail the player through the rest of the station; the
        -- memoryField entry puts back what was there before at the tidy)
        local function clearOrder()
            local reg = ProjectALife and ProjectALife.ActorRegistry
            local record = reg and reg.read(follower)
            if record then pcall(reg.update, follower, record.revision, function(r) if type(r.memory) == "table" then r.memory.jimmyOrder = nil end end) end
        end
        if not ok then clearOrder() return "SKIP", "couldn't make " .. Mv.name(other) .. " a Sentry: " .. tostring(why) end
        local record = W.record(follower)
        local order = record and type(record.memory) == "table" and record.memory.jimmyOrder or nil
        if type(order) ~= "table" then return "FAIL", string.format("%s's follow order was gone right after the role command (%d reassign(s))", Mv.name(follower), reassigns) end
        planTick(ctx)
        record = W.record(follower)
        order = record and type(record.memory) == "table" and record.memory.jimmyOrder or nil
        clearOrder()
        if type(order) ~= "table" then return "FAIL", string.format("%s's follow order was gone after the tick that followed the role command (%d reassign(s))", Mv.name(follower), reassigns) end
        if reassigns > 0 then return "FAIL", string.format("the role command ran a base-wide reassign (%d): a player's order would not survive one", reassigns) end
        local rres = R().residentOf(W.record(other))
        return "PASS", string.format("%s kept the follow order through %s's Sentry role (%s) and a tick; no base-wide reassign", Mv.name(follower), Mv.name(other),
            rres and type(rres.role) == "table" and tostring(rres.role.k) or "no role stored")
    end }

    -- S15 (docs/schedule.md §2.5, §5.2): "edit four cells, Apply once". Four people's rows in one Manage.setRoster: the
    -- rows read Locked, one light retag (Sh.retagChanged, once) and no base-wide reassign (R.reassign, none), and the
    -- assigner's run inside the command (Roster.autoNow, once). With fewer than four at home, as many as there are (two at
    -- least). The rows are undo entries (Mv.rememberRow), put back before the flip to tiredness.
    steps[#steps + 1] = { id = "four cells, one Apply", needs = "residents", skipIf = notOn, start = function(ctx)
        local s, Ro, M, Sh = S(ctx), R().roster, R().manage, R().shifts
        if Ro == nil or M == nil or Sh == nil or type(Sh.retagChanged) ~= "function" then return "SKIP", "the roster commands (Residents/Manage.lua) aren't loaded" end
        local post = ctx.base.posts[1]
        if post == nil then return "SKIP", "no guard post" end
        local list = homeUids(ctx)
        if #list < 2 then return "SKIP", "fewer than two people at home" end
        local tile = { x = post.x, y = post.y, z = post.z or 0 }
        local rows, n = {}, 0
        local shapes = { { day = { k = "guard", post = tile }, evening = { k = "free" }, night = { k = "sleep" } },
            { day = { k = "free" }, evening = { k = "guard", post = tile }, night = { k = "sleep" } },
            { day = { k = "sleep" }, evening = { k = "free" }, night = { k = "guard", post = tile } },
            { day = { k = "free" }, evening = { k = "sleep" }, night = { k = "free" } } }
        for i = 1, math.min(4, #list) do
            Mv.rememberRow(ctx, list[i])
            rows[list[i]], n = shapes[i], n + 1
        end
        local retags, reassigns, runs0 = 0, 0, Ro.metrics.runs
        local realRetag, realReassign = Sh.retagChanged, R().reassign
        Sh.retagChanged = function(...) retags = retags + 1 return realRetag(...) end
        R().reassign = function(...) reassigns = reassigns + 1 return realReassign(...) end
        local ok, why, errs, written = M.setRoster(ctx.player, ctx.base.id, rows)
        Sh.retagChanged, R().reassign = realRetag, realReassign
        if not ok then return "FAIL", "the Apply was refused: " .. tostring(why) .. (type(errs) == "table" and errs[list[1]] and (" (" .. tostring(errs[list[1]].a or errs[list[1]]) .. ")") or "") end
        local locked = 0
        for uid in pairs(rows) do
            local res = R().residentOf(W.record(uid))
            if res and type(res.roster) == "table" and res.roster.auto ~= true then locked = locked + 1 end
        end
        local parts = string.format("%d row(s) sent, %d written, %d read Locked; %d light retag(s), %d reassign(s), %d run(s) of the assigner", n, tonumber(written) or 0, locked, retags, reassigns, Ro.metrics.runs - runs0)
        if (tonumber(written) or 0) < n then return "FAIL", parts .. " (not every row was written)" end
        if locked < n then return "FAIL", parts .. " (an edited row doesn't read Locked)" end
        if retags ~= 1 then return "FAIL", parts .. " (one Apply is one light retag)" end
        if reassigns > 0 then return "FAIL", parts .. " (an Apply must never run a base-wide reassign)" end
        if Ro.autoOn(ctx.base) and Ro.metrics.runs - runs0 ~= 1 then return "WARN", parts .. " (the assigner should run once inside the Apply)" end
        return "PASS", parts
    end }

    -- S15 (docs/schedule.md §2.7, §2A.7, §5.2): "switch Auto-schedule off ... Fill the gaps". With the switch off a row
    -- cleared is nobody's business: no row, the report counts them under "no schedule"; Fill the gaps (Manage.deal with the
    -- switch off) deals them in once (an auto row), the locked rows untouched; the switch back on. The switch and the rows
    -- are undo entries.
    steps[#steps + 1] = { id = "Fill the gaps deals the newcomer", needs = "residents", skipIf = notOn, start = function(ctx)
        local s, Ro, M = S(ctx), R().roster, R().manage
        if Ro == nil or M == nil or type(M.deal) ~= "function" or type(Ro.baseReport) ~= "function" then return "SKIP", "the roster commands (Residents/Manage.lua) aren't loaded" end
        local list = homeUids(ctx)
        if #list < 1 then return "SKIP", "nobody at home" end
        local who = list[#list]
        if not autoSwitch(ctx, false) then return "SKIP", "couldn't switch Auto-schedule off" end
        Mv.rememberRow(ctx, who)
        local lockedBefore = {}
        for _, uid in ipairs(list) do
            local res = R().residentOf(W.record(uid))
            if uid ~= who and res and type(res.roster) == "table" and res.roster.auto ~= true then lockedBefore[uid] = Mv.copy(res.roster) end
        end
        local ok, why = M.setRoster(ctx.player, ctx.base.id, { [who] = false })
        if not ok then return "SKIP", "couldn't clear " .. Mv.name(who) .. "'s row: " .. tostring(why) end
        planTick(ctx)
        local res = R().residentOf(W.record(who))
        if res and type(res.roster) == "table" then
            autoSwitch(ctx, true)
            return "FAIL", Mv.name(who) .. " got a row with Auto-schedule off (" .. (res.roster.auto == true and "auto" or "locked") .. ")"
        end
        local okRep, report = pcall(Ro.baseReport, ctx.base)
        local noSchedule = okRep and type(report) == "table" and tonumber(report.noSchedule) or -1
        local okFill, whyFill, _, written = M.deal(ctx.player, ctx.base.id)
        res = R().residentOf(W.record(who))
        local dealt = res and type(res.roster) == "table" and res.roster.auto == true
        local untouched = true
        for uid, row in pairs(lockedBefore) do
            local r2 = R().residentOf(W.record(uid))
            if not (r2 and type(r2.roster) == "table" and J.RosterRules.sameRow(row, r2.roster) and r2.roster.auto ~= true) then untouched = false end
        end
        autoSwitch(ctx, true)
        local parts = string.format("switch off: %s has no row, the report counts %d with no schedule; Fill the gaps: %s, %d row(s) written, %s %s", Mv.name(who), noSchedule,
            okFill and "ok" or ("refused: " .. tostring(whyFill)), tonumber(written) or 0, dealt and "an auto row for them" or "no auto row for them",
            untouched and "and the locked rows as they were" or "and a locked row changed")
        if not okFill then return "FAIL", parts end
        if noSchedule < 1 then return "FAIL", parts .. " (the report's no-schedule count should be at least 1)" end
        if not dealt then return "FAIL", parts end
        if not untouched then return "FAIL", parts end
        return "PASS", parts
    end }

    -- S16 (docs/schedule.md §2.11, §5.2): "the woodcutter leaves the store at 13:40 and stands the Gate". A spare resident's
    -- locked row: Work (woodcutter) by day, Guard at post 1 in the evening, Sleep at night. At 13:00 they stand beside the
    -- materials store (the layout's spot, now = work); at the call (13:40) they are the evening's named guard: now = guard,
    -- on post 1 within the walk. The job's hours: the two ticks of Manage.tickJobs around the call credit the Work shift's
    -- 40 minutes at 1.5 (one of today's woodcutting hours), nothing from the Guard shift.
    steps[#steps + 1] = { id = "the woodcutter leaves the store at the call", needs = "residents", timeoutStatus = "WARN", skipIf = notOn,
        timeoutMs = math.max(300000, F.gm(D.settleMinutes + 5) + 2 * D.walkMs),
        start = function(ctx)
            local s, Ro = S(ctx), R().roster
            if Ro == nil or R().manage == nil then return "SKIP", "the roster (Residents/Roster.lua) isn't loaded" end
            if type(ctx.base.materialStore) ~= "table" then return "SKIP", "no materials store at the test base" end
            local post = ctx.base.posts[1]
            if post == nil then return "SKIP", "no guard post" end
            local who
            for _, r in ipairs(F.residents(ctx)) do
                if who == nil and type(r.memory) == "table" and r.memory.jimmyMission == nil and r.uid ~= s.G and r.uid ~= s.N and r.lifecycle == "active"
                        and type(r.memory.jimmyTraining) ~= "table" then who = r.uid end
            end
            if who == nil then return "SKIP", "no spare resident on screen" end
            if not autoSwitch(ctx, false) then return "SKIP", "couldn't switch Auto-schedule off" end
            local ok, why = setRow(ctx, who, { day = { k = "work", job = "woodcutter" }, evening = { k = "guard", post = { x = post.x, y = post.y, z = post.z or 0 } }, night = { k = "sleep" } })
            if not ok then return "SKIP", "couldn't write the worker's row: " .. tostring(why) end
            s.worker16, s.post = who, { x = post.x, y = post.y, z = post.z or 0 }
            setClock(D.workHour)
            restart(ctx)
            pcall(R().manage.tickJobs, ctx.base, J.worldHours())   -- (the stamp: the hours count from here)
            local res = R().residentOf(W.record(who))
            s.doneBefore = res and type(res.jobDone) == "table" and tonumber(res.jobDone.woodcutter) or 0
            s.storeSpot = Mv.layoutSpot(ctx, who)
            if s.storeSpot == nil then
                setClock(s.tod or 12)
                return "FAIL", Mv.name(who) .. " got no spot from the layout in their Work shift"
            end
            local st = ctx.base.materialStore
            if math.abs(s.storeSpot.x - st.x) > 3 or math.abs(s.storeSpot.y - st.y) > 3 then
                setClock(s.tod or 12)
                return "FAIL", string.format("%s's Work-shift spot %s isn't beside the materials store %s", Mv.name(who), Mv.xyz(s.storeSpot), Mv.xyz(st))
            end
            s.phase, s.phaseMs = "store", J.nowMs()
        end,
        check = function(ctx)
            local s = S(ctx)
            local now = J.nowMs()
            local record = W.record(s.worker16)
            local res = record and R().residentOf(record) or nil
            if s.phase == "store" then
                if Mv.at(s.worker16, s.storeSpot, 2.5, true) then
                    s.atStore = string.format("at the store %s at 13:00 (now = %s)", Mv.xyz(s.storeSpot), tostring(res and res.now))
                    setClock(D.callHour16)
                    planTick(ctx)
                    pcall(R().manage.tickJobs, ctx.base, J.worldHours())
                    s.phase, s.phaseMs = "call", now
                elseif now - s.phaseMs > F.gm(D.settleMinutes) + D.walkMs then
                    setClock(s.tod or 12)
                    return "SKIP", Mv.name(s.worker16) .. " never reached the store spot for their Work shift (the set-up, not the call)"
                end
                return nil
            end
            local there = Mv.at(s.worker16, s.post, D.onPost, true)
            if not there and now - s.phaseMs < F.gm(5) + D.walkMs then return nil end
            local done = res and type(res.jobDone) == "table" and tonumber(res.jobDone.woodcutter) or 0
            local credited = done - (s.doneBefore or 0)
            setClock(s.tod or 12)
            local detail = string.format("%s: %s; at 13:41: now = %s, %s post 1; the Work shift's 40 min credited %.2f h of woodcutting (1.5 x 0.67 = 1.0 expected)",
                Mv.name(s.worker16), tostring(s.atStore), tostring(res and res.now), there and "on" or "off", credited)
            if there and res ~= nil and res.now == "guard" and math.abs(credited - 1) < 0.1 then return "PASS", detail end
            return "FAIL", detail
        end,
        onTimeout = function(ctx) setClock(S(ctx).tod or 12) return "stuck at '" .. tostring(S(ctx).phase) .. "': " .. tostring(S(ctx).atStore) end }

    -- S17a (docs/schedule.md §2.12, §5.2): "a Scavenger's party leaves at 06:00". A spare resident at home is made a Scavenger
    -- at 05:30 (Manage.setRole: the frozen run inside it deals them as an All-rounder until the next call, §2A.4 step 6); the
    -- 05:40 call's full run gives them the pair (Scavenge by day and in the evening, every 2nd day); at 06:00 the roster's trip
    -- tick sends them - the minute's own tick on a day their every divides, and Roster.tripTick for such a day either way
    -- (today's when it divides, else the next: the clock can't skip a day here). Within a game minute they are away
    -- (memory.jimmyMission), the base's R.data().rosterTrips entry for "scavenge:day" names that day and their mission, and
    -- the mission carries backBy (the evening's end, 22:00) and the roster key. Daily routines on and the routines' keep-home
    -- 0 for the step, the base's Auto-schedule on: the posts still come first, and a Scavenger the deal keeps home SKIPs the
    -- step with the reason. The party is called back while still leaving (straight home, before anyone walks off for 16
    -- hours); the role, the row, the entry and the mission are undo entries. Every row at home is cleared for the step in one
    -- Apply: with the rows the steps before left locked (the four cells, the woodcutter's) holding three of the four people,
    -- the deal could move nobody but the Scavenger, who then had to stay home for the posts. The rows come back with the
    -- step's undo (run by the next step), before the grid and flip steps read them. The 05:30 jump from the evening leaves
    -- the evening guard's night hand-over to walk in no time at all, so the 05:40 call can find the Scavenger still the
    -- outgoing guard of an open hand-over, which holds their trip (Roster.tripsDue's `waiting`): the step waits it out before
    -- 06:00 (D.tripSettleMinutes, never past D.tripSettleUntil), and a hand-over still open at 06:00 - which the trip waits
    -- for - gets its window from when it ended (the swap, then the next minute's tick). The clock only moves forward to 06:00.
    steps[#steps + 1] = { id = "a Scavenger's party leaves at 06:00", needs = "residents", timeoutStatus = "FAIL", skipIf = notOn,
        timeoutMs = math.max(60000, F.gm(D.tripSettleMinutes + D.tripLeaveMinutes + 1) + 30000),
        start = function(ctx)
            local s, Ro, M, Ms = S(ctx), R().roster, R().manage, R().missions
            if Ro == nil or type(Ro.tripTick) ~= "function" or M == nil or type(M.setRole) ~= "function" or Ms == nil then
                return "SKIP", "the roster trips (Residents/Roster.lua) aren't loaded"
            end
            local who
            for _, uid in ipairs(homeUids(ctx)) do
                local r = W.record(uid)
                if who == nil and uid ~= s.G and uid ~= s.N and uid ~= s.worker16 and r and type(r.memory.jimmyTraining) ~= "table" then who = uid end
            end
            if who == nil then return "SKIP", "no spare resident at home" end
            if not (sandbox(ctx, "Residents_Routines", true) and sandbox(ctx, "Residents_RoutineKeepHome", 0)) then return "SKIP", "no sandbox options here" end
            if not autoSwitch(ctx, true) then return "SKIP", "couldn't switch Auto-schedule on" end
            -- every row at home cleared for the step (its own undo entries, recorded before the role's: F.runUndo goes newest
            -- first, so the next step's done() ends the trip and the role and then puts these back as they were), so the calls
            -- below deal everyone afresh
            local rows = {}
            for _, uid in ipairs(homeUids(ctx)) do
                Mv.rememberRow(ctx, uid)
                local r0 = R().residentOf(W.record(uid))
                F.undo(ctx, { kind = "roster", uid = uid, row = r0 and type(r0.roster) == "table" and Mv.copy(r0.roster) or false, tripStep = true })
                rows[uid] = false
            end
            local okRows, whyRows = M.setRoster(ctx.player, ctx.base.id, rows)
            if not okRows then return "SKIP", "couldn't clear the rows for the deal: " .. tostring(whyRows) end
            local res = R().residentOf(W.record(who))
            F.undo(ctx, { kind = "role", uid = who, role = res and type(res.role) == "table" and Mv.copy(res.role) or false, tripStep = true })
            local data = R().data()
            F.undo(ctx, { kind = "rosterTrips", baseId = ctx.base.id, saved = type(data.rosterTrips) == "table" and Mv.copy(data.rosterTrips[ctx.base.id]) or false })
            setClock(D.tripPrepHour)
            planTick(ctx)
            local ok, why = M.setRole(ctx.player, who, { k = "scavenger" })
            if not ok then
                setClock(s.tod or 12)
                return "SKIP", "couldn't make " .. Mv.name(who) .. " a Scavenger: " .. tostring(why)
            end
            setClock(D.tripCallHour)
            planTick(ctx)   -- (the 05:40 call: its full run gives the pair)
            local rres = R().residentOf(W.record(who))
            local row = rres and type(rres.roster) == "table" and rres.roster or nil
            if not D.hasPair(row) then
                local rec = W.record(who)
                local note = rec ~= nil and Ro.roleNote(ctx.base, rec.memory, who) or nil
                setClock(s.tod or 12)
                if note == "kept" then
                    return "SKIP", string.format("%s is kept home from scavenging after the 05:40 call: the posts need them (%d post(s), %d at home)",
                        Mv.name(who), #ctx.base.posts, #homeUids(ctx))
                end
                return "FAIL", string.format("%s has no Scavenge pair after the 05:40 call's deal (day %s, evening %s; role note %s)", Mv.name(who),
                    tostring(row and type(row.day) == "table" and row.day.k), tostring(row and type(row.evening) == "table" and row.evening.k), tostring(note))
            end
            s.trip, s.tripEvery = who, row.day.every
            s.tripPhase, s.tripSettleMs, s.handAt6, s.handEndMs, s.tripRearmed = "settle", J.nowMs(), nil, nil, nil
        end,
        check = function(ctx)
            local s, Ms, Ro, Sh = S(ctx), R().missions, R().roster, R().shifts
            local now = J.nowMs()
            if s.tripPhase == "settle" then
                local st = Sh.current(ctx.base)
                local busy = D.handoverOf(st, s.trip) ~= nil or D.coverOf(st, s.trip) ~= nil
                if busy and now - (s.tripSettleMs or now) < F.gm(D.tripSettleMinutes) and (J.timeOfDay() or D.tripHour) < D.tripSettleUntil then return nil end
                if (J.timeOfDay() or D.tripHour) < D.tripHour then setClock(D.tripHour) end
                local nowH, tod = J.worldHours(), J.timeOfDay() or D.tripHour
                s.tripStartH = nowH - J.mod(tod - D.tripHour, 24)
                s.tripDay = D.tripDay(Ro.dayOf(s.tripStartH, D.tripHour), s.tripEvery)
                s.tripRealDay = Ro.dayOf(s.tripStartH, D.tripHour)
                planTick(ctx)   -- (the minute's own tick: on a day their every divides it sends them itself)
                st = Sh.current(ctx.base)
                if st ~= nil then Ro.tripTick(ctx.base, st, J.worldHours(), J.timeOfDay(), s.tripDay) end
                local h = D.handoverOf(st, s.trip)
                s.handAt6 = h ~= nil and (h.out == s.trip and h.inn or h.out) or nil
                s.tripMs, s.tripPhase = J.nowMs(), "leave"
                return nil
            end
            local function missionOf()
                local record = W.record(s.trip)
                return record and type(record.memory) == "table" and type(record.memory.jimmyMission) == "table" and record.memory.jimmyMission or nil
            end
            local mission = missionOf()
            local st = Sh.current(ctx.base)
            local open = D.handoverOf(st, s.trip)
            if open == nil and s.handAt6 ~= nil and s.handEndMs == nil then s.handEndMs = now end
            -- (the hand-over over: the trip for the step's own day. On a day their every doesn't divide the step fires the next
            -- one's, and the minute's own tick, for today, ends that day's wait (Roster's missWaits: not this shift's day), so
            -- once the hand-over held them at 06:00 nothing sent them and a relief arriving after it FAILed "did not leave".
            -- The wait is put back once, as at 06:00 - the rosterTrips undo restores the entry)
            if mission == nil and open == nil and s.handAt6 ~= nil and st ~= nil then
                local e = D.tripEntry(ctx.base, "scavenge:day")
                if s.tripDay ~= s.tripRealDay and not s.tripRearmed and e ~= nil and e.day == s.tripDay and tonumber(e.wait) == nil
                        and (type(e.missions) ~= "table" or #e.missions == 0) then
                    e.wait, s.tripRearmed = J.worldHours(), true
                end
                Ro.tripTick(ctx.base, st, J.worldHours(), J.timeOfDay(), s.tripDay)
                mission = missionOf()
            end
            local window = F.gm(D.tripLeaveMinutes) + 5000
            if mission == nil and now - (s.handEndMs or s.tripMs or 0) < window then return nil end
            local e = D.tripEntry(ctx.base, "scavenge:day")
            local m = mission and Ms.data().list[mission.id] or nil
            if m ~= nil then
                F.undo(ctx, { kind = "mission", id = m.id })
                s.tripMission = m.id
            end
            local named = false
            for _, id in ipairs(e and type(e.missions) == "table" and e.missions or {}) do if m ~= nil and id == m.id then named = true end end
            local due = s.tripStartH and (s.tripStartH + 16) or nil
            local detail = string.format("%s %s at 06:00 of day %s (today %s)%s; rosterTrips scavenge:day = %s; mission %s, backBy %s (due %s), roster key %s",
                Mv.name(s.trip), m and "left" or "did not leave", tostring(s.tripDay), tostring(s.tripRealDay),
                s.handAt6 ~= nil and string.format(" - in a hand-over at 06:00 (relief %s)%s", Mv.name(s.handAt6), open ~= nil and ", still open" or "") or "",
                e and string.format("{ day %s, %d mission(s)%s }", tostring(e.day), type(e.missions) == "table" and #e.missions or 0, e.pending and ", pending" or "") or "none",
                tostring(m and m.id), m and m.backBy and Ms.clockAt(m.backBy) or "none", due and Ms.clockAt(due) or "?", tostring(m and m.roster))
            -- (called back while still leaving: nobody has walked off the map yet, so they come straight home)
            if m ~= nil then pcall(Ms.recall, ctx.player, m.id) end
            s.tripDetail = detail
            if m == nil then return "FAIL", detail end
            if not (e ~= nil and e.day == s.tripDay and named and due ~= nil and math.abs((tonumber(m.backBy) or 0) - due) < 0.05 and m.roster == "scavenge:day") then
                return "FAIL", detail
            end
            return "PASS", detail
        end,
        onTimeout = function(ctx) local s = S(ctx) setClock(s.tod or 12) return tostring(s.tripDetail or ("no party left for " .. tostring(s.trip and Mv.name(s.trip)))) end }

    -- S17a (docs/schedule.md §2.12, §5.1): "a trip never fires twice in one shift". The Scavenger of the step before is home
    -- again (called back) at 06:01 with their trip still starting in the shift that is on: a second tick (Sh.tickBase) and
    -- Roster.tripTick for the same day send nobody; then a load, as far as the trips go - the engine's state dropped (what a
    -- load loses; R.data() is in the save) and the ticks a load starts with (a fresh relayout, then a tick), with
    -- Roster.tripTick for that day again - sends nobody either, and the entry still names the one mission. Then their role
    -- goes back as it was (its undo entry, run now) and the clock.
    steps[#steps + 1] = { id = "a trip never fires twice in one shift", needs = "residents", skipIf = notOn, start = function(ctx)
        local s, Ro, Ms = S(ctx), R().roster, R().missions
        local function done(status, text)
            F.runUndo(ctx.player, function(e) return e.tripStep == true end)
            setClock(s.tod or 12)
            return status, text
        end
        if s.trip == nil or s.tripDay == nil or s.tripMission == nil then return done("SKIP", "no party left in the step before") end
        local record = W.record(s.trip)
        if record == nil or type(record.memory) ~= "table" or record.memory.jimmyMission ~= nil then
            return done("SKIP", Mv.name(s.trip) .. " isn't home again (the call-back didn't land)")
        end
        local e0 = D.tripEntry(ctx.base, "scavenge:day")
        local n0 = e0 and type(e0.missions) == "table" and #e0.missions or 0
        local started0 = Ms.metrics.started
        setClock(D.tripHour + 1 / 60)
        planTick(ctx)
        local st = R().shifts.current(ctx.base)
        local again = st ~= nil and Ro.tripTick(ctx.base, st, J.worldHours(), J.timeOfDay(), s.tripDay) or 0
        local afterTick = Ms.metrics.started - started0
        R().shifts.state[ctx.base.id] = nil   -- (the load: the engine's memory is gone, the missions and R.data() stay)
        restart(ctx)
        st = R().shifts.current(ctx.base)
        local reload = st ~= nil and Ro.tripTick(ctx.base, st, J.worldHours(), J.timeOfDay(), s.tripDay) or 0
        local e1 = D.tripEntry(ctx.base, "scavenge:day")
        local n1 = e1 and type(e1.missions) == "table" and #e1.missions or 0
        record = W.record(s.trip)
        local away = record ~= nil and type(record.memory) == "table" and type(record.memory.jimmyMission) == "table" and record.memory.jimmyMission or nil
        if away ~= nil then pcall(Ms.recall, ctx.player, away.id) end
        local detail = string.format("%s home at 06:01 with the trip due: the next tick and tripTick sent %d (%d started), after the load stub %d (%d started in all); the entry names %d mission(s), %d before",
            Mv.name(s.trip), again, afterTick, reload, Ms.metrics.started - started0, n1, n0)
        if again ~= 0 or reload ~= 0 or Ms.metrics.started ~= started0 or away ~= nil or n1 ~= n0 or e1 == nil or e1.day ~= s.tripDay then return done("FAIL", detail) end
        return done("PASS", detail)
    end }

    -- S17b (docs/schedule.md §2A.5, §3.2, §5.2): "the grid shows the party away and back". A spare resident at home (one not
    -- on a post now, if there is one) gets a locked row at 05:41 - Patrol by day every day, Guard in a shift to come at a post
    -- no one else's locked row stands then (D.awaySlot: post 1 in the evening, as a rule), Sleep in the other - with
    -- Auto-schedule on (the rest are dealt around it) and Daily routines on; at 06:00 the minute's tick and Roster.tripTick
    -- send them. Once they are away (within a game minute), the Schedule tab as it would draw the base - the server's report
    -- and FactionCards' grid rows - shows them held: their row with their own cells, "(away)" and the clock they are due home
    -- in the Now column (14:00, the day shift's end: a roster trip is due by the end of its last shift), "<name> (away)" in
    -- that post's cell for their Guard shift, one more away and one fewer here on the base card, their room's count unchanged.
    -- Then they are called back while still leaving, and the grid shows them home: no "(away)", their plain name in that
    -- Posts cell, the card's counts as before (D.gridVerdict). The row, the rosterTrips entry and the mission are undo
    -- entries run at the end of the step (the option and the switch go with the tidy step); then the clock.
    steps[#steps + 1] = { id = "the grid shows the party away and back", needs = "residents", timeoutStatus = "FAIL", skipIf = notOn,
        timeoutMs = math.max(60000, F.gm(D.tripLeaveMinutes + 1) + 30000),
        start = function(ctx)
            local s, Ro, Ms = S(ctx), R().roster, R().missions
            local function stop(status, text)
                F.runUndo(ctx.player, function(e) return e.gridStep == true end)
                setClock(s.tod or 12)
                return status, text
            end
            if Ro == nil or type(Ro.tripTick) ~= "function" or Ms == nil or type(Ms.dueBy) ~= "function" then
                return "SKIP", "the roster trips (Residents/Roster.lua) aren't loaded"
            end
            if R().page == nil or J.FactionCards == nil then return "SKIP", "no faction window here" end
            local who, onPost
            for _, uid in ipairs(homeUids(ctx)) do
                local r = W.record(uid)
                if r and uid ~= s.G and uid ~= s.N and uid ~= s.worker16 and uid ~= s.trip and type(r.memory.jimmyTraining) ~= "table" then
                    if Ro.kindNow(r, ctx.base) ~= "guard" then who = who or uid else onPost = onPost or uid end
                end
            end
            -- (last, the Scavenger of the trip steps: home again, their role and rows back; on a base of four nobody else is spare)
            local tripper = s.trip and W.record(s.trip) or nil
            if tripper ~= nil and type(tripper.memory) == "table" and tripper.memory.jimmyMission == nil and type(tripper.memory.jimmyTraining) ~= "table"
                    and R().residentOf(tripper) ~= nil then
                who = who or onPost or s.trip
            end
            who = who or onPost
            if who == nil then return "SKIP", "no spare resident at home" end
            local rows = {}
            for _, r in ipairs(F.residents(ctx)) do
                local res = R().residentOf(r)
                rows[#rows + 1] = { uid = r.uid, row = res and res.roster or nil }
            end
            local postIdx, shift = D.awaySlot(ctx.base.posts, rows, who)
            if postIdx == nil then return "SKIP", "every post has a locked guard row in the evening and at night (or there are no posts)" end
            Mv.rememberRow(ctx, who)
            local res = R().residentOf(W.record(who))
            F.undo(ctx, { kind = "roster", uid = who, row = res and type(res.roster) == "table" and Mv.copy(res.roster) or false, gridStep = true })
            local data = R().data()
            F.undo(ctx, { kind = "rosterTrips", baseId = ctx.base.id, saved = type(data.rosterTrips) == "table" and Mv.copy(data.rosterTrips[ctx.base.id]) or false, gridStep = true })
            if not (sandbox(ctx, "Residents_Routines", true) and autoSwitch(ctx, true)) then return stop("SKIP", "no sandbox options or Auto-schedule switch here") end
            setClock(D.tripCallHour)
            planTick(ctx)
            local ok, why = setRow(ctx, who, D.awayRow(ctx.base.posts[postIdx], shift))
            if not ok then return stop("SKIP", "couldn't give " .. Mv.name(who) .. " the patrol row: " .. tostring(why)) end
            planTick(ctx)
            local before, whyB = D.gridRead(ctx, who)
            if before == nil then return stop("FAIL", whyB) end
            local roomId = before.person and before.person.room or nil
            s.grid = { who = who, post = postIdx, shift = shift, due = string.format("%02d:00", (D.tripHour + 8) % 24),
                away0 = before.base.away or 0, here0 = before.base.here or 0, roomId = roomId, room0 = roomId ~= nil and D.roomPeople(before.base, roomId) or nil,
                postCheck = before.row ~= nil and D.postText(before, postIdx, shift) == before.row.name }
            setClock(D.tripHour)
            planTick(ctx)   -- (the minute's own tick sends them: a Patrol cell of every day runs today)
            local st = R().shifts.current(ctx.base)
            if st ~= nil then Ro.tripTick(ctx.base, st, J.worldHours(), J.timeOfDay()) end
            s.grid.ms = J.nowMs()
        end,
        check = function(ctx)
            local s, Ms = S(ctx), R().missions
            local g = s.grid or {}
            local function stop(status, text)
                F.runUndo(ctx.player, function(e) return e.gridStep == true end)
                setClock(s.tod or 12)
                return status, text
            end
            local record = W.record(g.who)
            local mission = record and type(record.memory) == "table" and type(record.memory.jimmyMission) == "table" and record.memory.jimmyMission or nil
            if mission == nil and J.nowMs() - (g.ms or 0) < F.gm(D.tripLeaveMinutes) + 5000 then return nil end
            if mission == nil then
                local _, _, why = R().roster.kindNow(record or {}, ctx.base)
                return stop("FAIL", Mv.name(g.who) .. " didn't leave on their Patrol cell at 06:00 (" .. tostring(why or "home") .. ")")
            end
            F.undo(ctx, { kind = "mission", id = mission.id, gridStep = true })
            local away, whyA = D.gridRead(ctx, g.who)
            pcall(Ms.recall, ctx.player, mission.id)   -- (still leaving: they turn round and are home at once)
            local back, whyB = D.gridRead(ctx, g.who)
            if away == nil or back == nil then return stop("FAIL", tostring(whyA or whyB)) end
            local ok, detail = D.gridVerdict(away, back, g)
            return stop(ok and "PASS" or "FAIL", Mv.name(g.who) .. " on a roster patrol, due " .. tostring(g.due) .. ": " .. detail)
        end,
        onTimeout = function(ctx)
            F.runUndo(ctx.player, function(e) return e.gridStep == true end)
            setClock(S(ctx).tod or 12)
            return "no reading of the grid for " .. tostring(S(ctx).grid and Mv.name(S(ctx).grid.who))
        end }

    -- S14f (docs/schedule.md §4.2, §5.1): "a flip parks and restores the schedule". With the rows the steps above left (the
    -- deal's auto rows, the woodcutter's locked one) plus one locked row of this step's (Guard post 1 by day, Free, Sleep),
    -- the base goes to Tiredness and back: every row is parked in rosterOff, the locked row's holder is pinned to post 1 (one
    -- pin per post: the first by index) and nobody with an auto row is pinned; back on The schedule the rows are back as they
    -- were, auto flags included, with no pin, job or parked copy left, and the base's marker follows each flip. Two steps
    -- run it: through the sandbox option (the base follows it: Roster.modeTick, what R.tick does each game minute) and
    -- through the base's own Shifts by (revision 4: Manage.setShiftMode, the Schedule tab's button, which converts at once;
    -- the choice is cleared again at the end so the station's later tiredness steps flip the base with the option).
    local function flipStep(id, toTired, toSchedule)
        return { id = id, needs = "residents", skipIf = notOn, start = function(ctx)
            local Ro, RR = R().roster, J.RosterRules
            if Ro == nil or type(Ro.modeTick) ~= "function" or RR == nil then return "SKIP", "the migration (Residents/Roster.lua) isn't loaded" end
            local post = ctx.base.posts[1]
            if post == nil then return "SKIP", "no guard post" end
            if type(SandboxVars) ~= "table" or type(SandboxVars.ALifeJimmy) ~= "table" then return "SKIP", "no sandbox options here" end
            local who
            for _, r in ipairs(F.residents(ctx)) do
                if who == nil and type(r.memory) == "table" and r.memory.jimmyMission == nil and r.lifecycle == "active" then who = r.uid end
            end
            if who == nil then return "SKIP", "nobody at home" end
            local tile = { x = post.x, y = post.y, z = post.z or 0 }
            local ok, why = setRow(ctx, who, { day = { k = "guard", post = tile }, evening = { k = "free" }, night = { k = "sleep" } })
            if not ok then return "SKIP", "couldn't write the locked row: " .. tostring(why) end
            local before, rows = {}, 0
            for _, r in ipairs(F.residents(ctx)) do
                local res = R().residentOf(r)
                if res ~= nil and r.memory.jimmyMission == nil then
                    before[r.uid] = { row = type(res.roster) == "table" and Mv.copy(res.roster) or false, auto = type(res.roster) == "table" and res.roster.auto == true }
                    if before[r.uid].row ~= false then rows = rows + 1 end
                end
            end
            -- to tiredness: parked, the locked row's holder pinned, no auto row pinned
            local okT, whyT = toTired(ctx)
            if not okT then return "FAIL", "the flip to tiredness was refused: " .. tostring(whyT) end
            local parked, left, pinned, autoPinned = 0, 0, false, 0
            for uid, b in pairs(before) do
                local res = R().residentOf(W.record(uid))
                if res ~= nil then
                    if type(res.roster) == "table" then left = left + 1 end
                    if b.row ~= false and type(res.rosterOff) == "table" and RR.sameRow(res.rosterOff.row, b.row) then parked = parked + 1 end
                    if uid == who and type(res.post) == "table" and math.floor(res.post.x) == math.floor(tile.x) and math.floor(res.post.y) == math.floor(tile.y) then pinned = true end
                    if b.auto and res.post ~= nil then autoPinned = autoPinned + 1 end
                end
            end
            local mode1, on1 = ctx.base.rosterMode, Ro.on(ctx.base)
            -- and back: the rows as they were, flags included, nothing left over
            local okS, whyS = toSchedule(ctx)
            if not okS then return "FAIL", "the flip back was refused: " .. tostring(whyS) end
            local restored, flags, leftovers = 0, true, 0
            for uid, b in pairs(before) do
                local res = R().residentOf(W.record(uid))
                if res ~= nil then
                    if b.row ~= false and type(res.roster) == "table" and RR.sameRow(res.roster, b.row) then restored = restored + 1 end
                    if b.row ~= false and (type(res.roster) == "table" and res.roster.auto == true) ~= b.auto then flags = false end
                    if res.post ~= nil or res.job ~= nil or res.rosterOff ~= nil then leftovers = leftovers + 1 end
                end
            end
            local mode2, on2 = ctx.base.rosterMode, Ro.on(ctx.base)
            local detail = string.format("%d row(s): to tiredness %d parked, %d left, %s pinned to post 1%s, %d auto-row holder(s) pinned, marker %s (schedule %s); back: %d restored, flags %s, %d leftover(s), marker %s (schedule %s)",
                rows, parked, left, Mv.name(who), pinned and "" or " NOT", autoPinned, tostring(mode1), on1 and "on" or "off", restored, flags and "kept" or "changed", leftovers,
                tostring(mode2), on2 and "on" or "off")
            if parked == rows and left == 0 and pinned and autoPinned == 0 and mode1 == 1 and not on1 and restored == rows and flags and leftovers == 0 and mode2 == 2 and on2 then
                return "PASS", detail
            end
            return "FAIL", detail
        end }
    end
    steps[#steps + 1] = flipStep("a flip parks and restores the schedule",
        function(ctx) sandbox(ctx, "Residents_ShiftMode", 1) R().roster.modeTick(J.worldHours()) return true end,
        function(ctx) sandbox(ctx, "Residents_ShiftMode", 2) R().roster.modeTick(J.worldHours()) return true end)
    -- the base's own switch: the command as the Schedule tab sends it (Manage.setShiftMode), the base converted inside it; a
    -- News line each way; the choice cleared again at the end (base.shiftMode nil: the option's), the undo covering a crash
    local function ownSwitch(mode)
        return function(ctx)
            local M = R().manage
            if M == nil or type(M.setShiftMode) ~= "function" then return nil, "no Manage.setShiftMode" end
            local s = S(ctx)
            if not s.modeSwitched then
                s.modeSwitched = true
                F.undo(ctx, { kind = "shiftMode", baseId = ctx.base.id, mode = ctx.base.shiftMode or false })
            end
            local n0 = 0
            local key = mode == 1 and "IGUI_ALJ_News_ShiftsTiredness" or "IGUI_ALJ_News_ShiftsSchedule"
            for _, it in ipairs(R().data().news and R().data().news[ctx.base.id] or {}) do if it.k == key then n0 = n0 + 1 end end
            local ok, why = M.setShiftMode(ctx.player, ctx.base.id, mode)
            if not ok then return nil, why end
            local n1 = 0
            for _, it in ipairs(R().data().news and R().data().news[ctx.base.id] or {}) do if it.k == key then n1 = n1 + 1 end end
            if n1 ~= n0 + 1 then return nil, "no News line for the switch (" .. key .. ")" end
            if mode == 2 then   -- (back on the schedule: the choice goes, the base follows the option for the rest of the station)
                R().roster.setMode(ctx.base, nil)
                if ctx.base.rosterMode ~= 2 then return nil, "the marker didn't follow the switch back" end
            end
            return true
        end
    end
    steps[#steps + 1] = flipStep("the base's own Shifts by parks and restores the schedule", ownSwitch(1), ownSwitch(2))

    -- S3: the day plan's chooser (Residents/DayPlan.lua) in tiredness mode. A resident off a post, 23:30: a sleep block
    -- from the none window, on a bed-side tile of their room, dozing.
    local function planText(uid)
        local record = W.record(uid)
        local day = record and R().liveDay(record) or nil
        local _, step, state = D.dozing(W.shell(uid))
        return string.format("%s: %s, act %s, state %s", Mv.name(uid),
            day and string.format("%s block until %.1f at %s", tostring(day.act), day.untilH, Mv.xyz(day.spot)) or "no block",
            tostring(step or "none"), tostring(state or "?")), record, day, step, state
    end
    local function planSkip(ctx)
        if J.Acts == nil or R().dayActs == nil or R().dayPlan == nil then return "Services/Acts, the day module or the day plan (Residents/DayPlan.lua) isn't loaded" end
        return notOn(ctx)
    end

    steps[#steps + 1] = { id = "sleeps at night beside a bed", needs = "residents", timeoutStatus = "WARN", skipIf = planSkip,
        timeoutMs = math.max(120000, F.gm(10) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            if not tirednessPlan(ctx) then return "SKIP", "no sandbox options here" end
            setClock(D.nightHour)
            planTick(ctx)
            s.night = D.planned(ctx, s.sleeper)[1]
            if s.night == nil then
                setClock(s.tod or 12)
                return "SKIP", "nobody off a post on screen for the day plan (tiredness mode)"
            end
        end,
        check = function(ctx)
            local s = S(ctx)
            local text, record, day, step, state = planText(s.night)
            local bed = day ~= nil and D.bedSide(ctx, record, day.spot)
            s.nightParts = text .. (day and (bed and ", a bed-side tile" or ", not a bed-side tile") or "")
            if not (day and day.act == "sleep" and step == "doze" and state == "bumped") then return nil end
            setClock(s.tod or 12)
            if not bed then return "WARN", "at 23:30 " .. s.nightParts .. " (dozing, but not beside a bed: no free bed side in their room?)" end
            return "PASS", "at 23:30 " .. s.nightParts
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            setClock(s.tod or 12)
            return tostring(s.nightParts or "no reading") .. "; " .. endedText(s.night)
        end }

    -- 10:00: out of the window, a relax block, sitting on the floor (JimmyFloorSit) in their room.
    steps[#steps + 1] = { id = "relaxes on the floor by day", needs = "residents", timeoutStatus = "WARN", skipIf = planSkip,
        timeoutMs = math.max(120000, F.gm(10) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            if not tirednessPlan(ctx) then return "SKIP", "no sandbox options here" end
            setClock(D.dayHour)
            planTick(ctx)
            s.relaxer = D.planned(ctx, s.night, true)[1]
            if s.relaxer == nil then
                setClock(s.tod or 12)
                return "SKIP", string.format("nobody off a post on screen under %d tiredness for the day plan (tiredness mode)", R().dayPlan.napAt)
            end
            force(ctx, s.relaxer, "relax")   -- (S4: the free act is a draw; this step tests relaxing)
            planTick(ctx)
        end,
        check = function(ctx)
            local s = S(ctx)
            local text, record, day, step, state = planText(s.relaxer)
            local x, y, z = W.pos(s.relaxer)
            local inRoom = D.inRoom(ctx, record, x, y, z)
            s.relaxParts = text .. (inRoom and ", in their room" or ", not in their room")
            if not (day and day.act == "relax" and step == "floor_sit" and state == "bumped") then return nil end
            unforce(ctx)
            setClock(s.tod or 12)
            if not inRoom then return "WARN", "at 10:00 " .. s.relaxParts end
            return "PASS", "at 10:00 " .. s.relaxParts
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            unforce(ctx)
            setClock(s.tod or 12)
            return tostring(s.relaxParts or "no reading") .. "; " .. endedText(s.relaxer)
        end }

    -- By day, everyone off a post: which room they're in, every 2 s; at most 2 doorway crossings a game hour (their
    -- block holds them in their room: the day plan's answer to "Why do they keep going inside then outside?").
    steps[#steps + 1] = { id = "no door ping-pong", needs = "residents", timeoutStatus = "WARN", skipIf = planSkip,
        timeoutMs = D.pingGraceMs + D.pingSamples * D.pingEveryMs + 30000,
        start = function(ctx)
            local s = S(ctx)
            if not tirednessPlan(ctx) then return "SKIP", "no sandbox options here" end
            setClock(D.dayHour)
            planTick(ctx)
            s.ping, s.pingRounds = {}, 0
            for _, uid in ipairs(D.planned(ctx)) do s.ping[uid] = { keys = {}, busy = 0 } force(ctx, uid, "relax") end   -- (S4: relaxing, as S3 tested it)
            if J.isEmpty(s.ping) then
                setClock(s.tod or 12)
                return "SKIP", "nobody off a post on screen for the day plan (tiredness mode)"
            end
            planTick(ctx)
            s.pingNext, s.pingFirst, s.pingLast = J.nowMs() + D.pingGraceMs, nil, nil
        end,
        sample = function(ctx)
            local s = S(ctx)
            local now = J.nowMs()
            if s.ping == nil or now < (s.pingNext or 0) or s.pingRounds >= D.pingSamples then return end
            s.pingNext, s.pingRounds = now + D.pingEveryMs, s.pingRounds + 1
            s.pingFirst, s.pingLast = s.pingFirst or now, now
            for uid, e in pairs(s.ping) do
                if not D.held(ctx, W.record(uid), W.stateOf(uid)) then
                    e.busy = e.busy + 1   -- (no block, or a zombie to clear, an order, an errand, a post or a fight: doors are right then)
                else
                    local x, y, z = W.pos(uid)
                    if x ~= nil then e.keys[#e.keys + 1] = Mv.roomIdAt(math.floor(x), math.floor(y), z or 0) or "out" end
                end
            end
        end,
        check = function(ctx)
            local s = S(ctx)
            if (s.pingRounds or 0) < D.pingSamples then return nil end
            unforce(ctx)
            setClock(s.tod or 12)
            local span = (s.pingLast or 0) - (s.pingFirst or 0)
            local limit = D.crossLimit(span)
            local bad, measured, parts = 0, 0, {}
            for uid, e in pairs(s.ping) do
                local n = D.crossings(e.keys)
                local enough = #e.keys >= D.pingSamples / 2
                if enough then measured = measured + 1 end
                if n > limit then bad = bad + 1 end
                parts[#parts + 1] = string.format("%s %d crossing(s) in %d sample(s)%s%s", Mv.name(uid), n, #e.keys,
                    e.busy > 0 and string.format(" (%d set aside: no block, or an alert, order, errand, duty, post or fight)", e.busy) or "", enough and "" or " (not measured)")
            end
            local text = string.format("%.1f game hour(s), at most %.1f crossing(s) each: %s", span / F.gm(60), limit, table.concat(parts, "; "))
            if bad > 0 then return "FAIL", text end
            if measured == 0 then return "SKIP", "nobody measured: " .. text end
            return "PASS", text
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            unforce(ctx)
            setClock(s.tod or 12)
            return string.format("only %d of %d sample round(s)", s.pingRounds or 0, D.pingSamples)
        end }

    -- S4: meals and the free acts (DayPlan.lua, DayActs.lua), still in tiredness mode with the plan on. Each reading: the
    -- block, the step playing and the state.
    local function actText(uid)
        local record = W.record(uid)
        local day = record and R().liveDay(record) or nil
        local shell = W.shell(uid)
        local A = J.Acts
        local step = shell ~= nil and A ~= nil and A.current(shell) or nil
        local state = shell ~= nil and A ~= nil and A.read(shell) or "?"
        return string.format("%s: %s, act %s, state %s", Mv.name(uid),
            day and string.format("%s block until %.2f at %s", tostring(day.act), day.untilH, Mv.xyz(day.spot)) or "no block",
            tostring(step or "none"), tostring(state)), record, day, step, state
    end
    local function needsOf(record) return record and type(record.memory) == "table" and type(record.memory.jimmyNeeds) == "table" and record.memory.jimmyNeeds or nil end
    -- Someone off a post on screen under the nap's tiredness (and under `below`, when given), or nil.
    local function freeOne(ctx, below)
        for _, uid in ipairs(D.planned(ctx, nil, true)) do
            if below == nil or R().fatigueOf(W.record(uid)) < below then return uid end
        end
        return nil
    end

    -- 07:30, inside every breakfast window: a meal block (from the window; forced, and at best a WARN, when nobody got one),
    -- eating (a standing eat or on the floor), drinking from half time (the same act, changed), and by the block's end
    -- Needs has fed them (lastMealH stamped, hunger down).
    steps[#steps + 1] = { id = "eats at meal time", needs = "residents", timeoutStatus = "WARN", skipIf = planSkip,
        timeoutMs = math.max(180000, F.gm(30) + D.walkMs + D.mealSlackMs),
        start = function(ctx)
            local s = S(ctx)
            if not tirednessPlan(ctx) then return "SKIP", "no sandbox options here" end
            if ctx.base.hungry == true then return "SKIP", "the test base is out of food: no meals at a hungry base" end
            setClock(D.mealHour)
            planTick(ctx)
            s.eater, s.mealHow, s.meal = nil, nil, nil
            for _, uid in ipairs(D.planned(ctx, nil, true)) do
                local day = R().liveDay(W.record(uid))
                if s.eater == nil and day ~= nil and day.act == "meal" then s.eater, s.mealHow = uid, "from the breakfast window" end
            end
            if s.eater == nil then
                s.eater = freeOne(ctx)
                if s.eater == nil then
                    setClock(s.tod or 12)
                    return "SKIP", string.format("nobody off a post on screen under %d tiredness for the day plan", R().dayPlan.napAt)
                end
                local needs = needsOf(W.record(s.eater))
                s.mealHow = string.format("forced: nobody got one from the window (%s's last meal ended at world hour %s)", Mv.name(s.eater),
                    tostring(needs and needs.lastMealH))
                force(ctx, s.eater, "meal")
                planTick(ctx)
            end
            local needs = needsOf(W.record(s.eater))
            s.hunger0 = needs and tonumber(needs.hunger) or nil
            s.mealPhase, s.ate, s.drank = "eat", nil, nil
        end,
        check = function(ctx)
            local s = S(ctx)
            local text, record, day, step, state = actText(s.eater)
            s.mealParts = text
            if day ~= nil and day.act == "meal" and s.meal == nil then
                s.meal = day
                unforce(ctx)   -- (a live meal runs its time; kept, the hook would start another the moment it ends)
            end
            if s.meal == nil then return nil end
            local bumped = state == "bumped"
            if s.mealPhase == "eat" then
                if bumped and (step == "eat_chips" or step == "eat_can" or step == "floor_eat") then s.ate, s.mealPhase = step, "drink"
                elseif bumped and (step == "drink" or step == "up_drink") then s.ate, s.mealPhase = "nothing (they reached the spot after half time)", "drink" end
                return nil
            end
            if s.mealPhase == "drink" then
                if bumped and step == "drink" then
                    local shell = W.shell(s.eater)
                    local act = shell ~= nil and J.Acts.live[shell] or nil
                    s.drank, s.mealPhase = string.format("drank (still the act %s, serial %s)", tostring(act and act.id), tostring(act and act.n)), "fed"
                end
                return nil
            end
            local needs = needsOf(record)
            local stamped = needs ~= nil and tonumber(needs.lastMealH) ~= nil and needs.lastMealH >= (tonumber(s.meal.untilH) or 0) - 0.02
            if not stamped then return nil end
            unforce(ctx)
            setClock(s.tod or 12)
            local h1 = tonumber(needs.hunger)
            local detail = string.format("%s, %s: ate %s, then %s; hunger %s -> %s, last meal at world hour %.2f", Mv.name(s.eater), s.mealHow,
                tostring(s.ate), tostring(s.drank), tostring(s.hunger0), tostring(h1), needs.lastMealH)
            if string.sub(tostring(s.ate), 1, 7) == "nothing" or string.sub(s.mealHow, 1, 6) == "forced" then return "WARN", detail end
            if s.hunger0 ~= nil and h1 ~= nil and s.hunger0 > 0 and h1 >= s.hunger0 then return "WARN", detail .. " (hunger not down)" end
            return "PASS", "at 07:30 " .. detail
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            unforce(ctx)
            setClock(s.tod or 12)
            local needs = needsOf(W.record(s.eater))
            return string.format("stuck at '%s' (%s; ate %s, %s; Needs %s): %s; %s", tostring(s.mealPhase), tostring(s.mealHow), tostring(s.ate),
                tostring(s.drank or "no drink seen"), J.enabled("needs") and ("hunger " .. tostring(needs and needs.hunger)) or "off",
                tostring(s.mealParts or "no reading"), endedText(s.eater))
        end }

    -- 10:00: smoking outdoors on the base's grounds (07-20). With no outdoor tile there (DP.outdoorCandidates) they smoke in
    -- their room, and the step can't say more: SKIP.
    steps[#steps + 1] = { id = "smokes outside by day", needs = "residents", timeoutStatus = "WARN", skipIf = planSkip,
        timeoutMs = math.max(120000, F.gm(10) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            if not tirednessPlan(ctx) then return "SKIP", "no sandbox options here" end
            setClock(D.dayHour)
            s.outTiles = #R().dayPlan.outdoorCandidates(ctx.base)
            s.smoker = freeOne(ctx)
            if s.smoker == nil then
                setClock(s.tod or 12)
                return "SKIP", string.format("nobody off a post on screen under %d tiredness for the day plan", R().dayPlan.napAt)
            end
            force(ctx, s.smoker, "smoke")
            planTick(ctx)
        end,
        check = function(ctx)
            local s = S(ctx)
            local text, _, day, step, state = actText(s.smoker)
            local x, y, z = W.pos(s.smoker)
            local out = x ~= nil and W.outdoor(W.square(math.floor(x), math.floor(y), z or 0))
            s.smokeParts = text .. (out and ", outdoors" or ", indoors")
            if not (day and day.act == "smoke" and step == "smoke" and state == "bumped") then return nil end
            unforce(ctx)
            setClock(s.tod or 12)
            local tiles = string.format(" (%d outdoor tile(s) for smoking on the grounds)", s.outTiles or 0)
            if out then return "PASS", "at 10:00 " .. s.smokeParts .. tiles end
            if (s.outTiles or 0) == 0 then return "SKIP", "no outdoor tile on the test base's grounds: smoking in their room - " .. s.smokeParts end
            return "WARN", "smoking, but not outdoors: " .. s.smokeParts .. tiles
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            unforce(ctx)
            setClock(s.tod or 12)
            return tostring(s.smokeParts or "no reading") .. "; " .. endedText(s.smoker)
        end }

    -- 10:00: reading in their room (06-20), the book on the left prop bone (the bodies draw attached items, not the
    -- secondary hand: Acts.lua).
    steps[#steps + 1] = { id = "reads by day", needs = "residents", timeoutStatus = "WARN", skipIf = planSkip,
        timeoutMs = math.max(120000, F.gm(10) + D.walkMs),
        start = function(ctx)
            local s = S(ctx)
            if not tirednessPlan(ctx) then return "SKIP", "no sandbox options here" end
            setClock(D.dayHour)
            s.reader = freeOne(ctx)
            if s.reader == nil then
                setClock(s.tod or 12)
                return "SKIP", string.format("nobody off a post on screen under %d tiredness for the day plan", R().dayPlan.napAt)
            end
            force(ctx, s.reader, "read")
            planTick(ctx)
        end,
        check = function(ctx)
            local s = S(ctx)
            local text, record, day, step, state = actText(s.reader)
            local x, y, z = W.pos(s.reader)
            local shell = W.shell(s.reader)
            local A = J.Acts
            local act = shell ~= nil and A.live[shell] or nil
            local book = act ~= nil and act.prop ~= nil and act.propType == "Base.Book" and A.attachedAt(shell, "left") == act.prop
            local inRoom = D.inRoom(ctx, record, x, y, z)
            s.readParts = text .. (book and ", the book on the left prop bone" or ", NO book on the left prop bone") .. (inRoom and ", in their room" or ", not in their room")
            if not (day and day.act == "read" and step == "read" and state == "bumped") then return nil end
            unforce(ctx)
            setClock(s.tod or 12)
            if not book then return "FAIL", "at 10:00 " .. s.readParts end
            if not inRoom then return "WARN", "at 10:00 " .. s.readParts end
            return "PASS", "at 10:00 " .. s.readParts
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            unforce(ctx)
            setClock(s.tod or 12)
            return tostring(s.readParts or "no reading") .. "; " .. endedText(s.reader)
        end }

    -- 10:00: exercise (push-ups or squats by the block's pick), never run in game before (spike test 5): the loop holds
    -- D.holdMs in the bumped state, then their block changes (relaxing) and the act is over within D.outMs, the body out
    -- of the exercise (a loop with no out-phase just stops). Only the clip is judged: out of the bumped state no longer than
    -- a re-entry takes (Acts enters a loop that dropped to idle again within A.reentryMs), and an act ended for an outside
    -- reason (D.clipFault: a threat, their block changed) is waited for again; the timeout says so.
    steps[#steps + 1] = { id = "exercises", needs = "residents", timeoutStatus = "WARN", skipIf = planSkip,
        timeoutMs = math.max(150000, F.gm(10) + D.walkMs + D.holdMs + D.outMs),
        start = function(ctx)
            local s = S(ctx)
            if not tirednessPlan(ctx) then return "SKIP", "no sandbox options here" end
            setClock(D.dayHour)
            s.athlete = freeOne(ctx, R().dayPlan.exerciseBelow)
            if s.athlete == nil then
                setClock(s.tod or 12)
                return "SKIP", string.format("nobody off a post on screen under %d tiredness (exercise's limit) for the day plan", R().dayPlan.exerciseBelow)
            end
            force(ctx, s.athlete, "exercise")
            planTick(ctx)
            s.exPhase, s.exStep, s.exAct = "start", nil, nil
        end,
        check = function(ctx)
            local s = S(ctx)
            local A = J.Acts
            local now = J.nowMs()
            local text, _, day, step, state = actText(s.athlete)
            local shell = W.shell(s.athlete)
            s.exParts = text
            if shell == nil then return nil end   -- (off screen for a moment: the timeout says so)
            if s.exPhase == "start" then
                if day and day.act == "exercise" and (step == "pushup" or step == "squat") and state == "bumped" then
                    s.exPhase, s.exStep, s.exAct, s.exMs, s.exRe0 = "hold", step, A.live[shell], now, A.metrics.reentered
                end
                return nil
            end
            if s.exPhase == "hold" then
                if A.live[shell] ~= s.exAct then
                    local e = A.ended[s.athlete]
                    local why = (e ~= nil and (tonumber(e.atMs) or 0) >= (s.exMs or 0)) and tostring(e.reason) or "replaced (no end seen)"
                    if D.clipFault(why) then
                        unforce(ctx)
                        setClock(s.tod or 12)
                        return "FAIL", string.format("the %s loop didn't hold: ended as '%s' after %.1f s; %s", tostring(s.exStep), why, (now - s.exMs) / 1000, text)
                    end
                    -- (an outside reason: nothing about the clip; wait for the exercise to play again)
                    s.exPhase, s.exOff, s.exOutside, s.exWhy = "start", nil, (s.exOutside or 0) + 1, why
                    return nil
                end
                if step ~= s.exStep or state ~= "bumped" then
                    -- the same act: a re-entry's frame, or the one before the bump shows; a FAIL only when it stays out longer
                    s.exOff = s.exOff or now
                    if now - s.exOff <= A.reentryMs then return nil end
                    unforce(ctx)
                    setClock(s.tod or 12)
                    return "FAIL", string.format("the %s loop didn't hold: out of the bumped state for %.1f s (longer than a re-entry, %.1f s), after %.1f s; %s",
                        tostring(s.exStep), (now - s.exOff) / 1000, A.reentryMs / 1000, (now - s.exMs) / 1000, text)
                end
                s.exOff = nil
                if now - s.exMs < D.holdMs then return nil end
                s.exHeld = (now - s.exMs) / 1000
                force(ctx, s.athlete, "relax")
                planTick(ctx)
                s.exPhase, s.outAt = "out", now
                return nil
            end
            if A.live[shell] == s.exAct then
                if now - s.outAt <= D.outMs then return nil end
                unforce(ctx)
                setClock(s.tod or 12)
                return "FAIL", string.format("still in the %s %.0f s after their block changed: %s", tostring(s.exStep), (now - s.outAt) / 1000, text)
            end
            unforce(ctx)
            setClock(s.tod or 12)
            local e = A.ended[s.athlete]
            local _, bump = A.read(shell)
            local stuck = bump == A.catalogue[s.exStep].bump
            local detail = string.format("%s held %.1f s in the bumped state (re-entered %d time(s)), then over as '%s' %.1f s after their block changed; now %s%s",
                s.exStep, s.exHeld or 0, A.metrics.reentered - (s.exRe0 or A.metrics.reentered), tostring(e and e.reason), (now - s.outAt) / 1000, text,
                (s.exOutside or 0) > 0 and string.format(" (ended for an outside reason %d time(s) before, last '%s')", s.exOutside, tostring(s.exWhy)) or "")
            if stuck then return "FAIL", detail .. " (the bump is still the exercise's)" end
            return "PASS", detail
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            unforce(ctx)
            setClock(s.tod or 12)
            return string.format("stuck at '%s': %s; %s%s", tostring(s.exPhase), tostring(s.exParts or "no reading"), endedText(s.athlete),
                (s.exOutside or 0) > 0 and string.format(" (the exercise ended for an outside reason %d time(s), last '%s': nothing about the clip)", s.exOutside, tostring(s.exWhy)) or "")
        end }

    -- S5: the base alarm (BaseAlarm.lua BA.tick), last of the day plan's steps: it brings zombies, and maybe a fight.
    -- 23:30, a sleeper dozing; 5 zombies D.alarmTiles from their spot. The server's own tick raises the alarm (each game
    -- minute); every act of the day module's that was playing is over within D.alarmMs of it (the alarm's stop, or
    -- A-Life's own interrupt for whoever saw them first); with the zombies gone the alarm lapses, and after Acts' quiet
    -- the sleeper dozes again. Nothing of the module's may play under the alarm meanwhile (FAIL), and with no act ended
    -- by the alarm itself the step proved nothing about the module's stop (WARN, as "a zombie wakes the dozer" does).
    -- Someone of the base's playing an act of the day module's (not its get-up) with their alarm on, for over D.alarmMs:
    -- "name (step)", or nil. s.alarmUnder: uid -> ms it was first seen.
    local function underAlarm(ctx, s, now)
        local A, DA = J.Acts, R().dayActs
        s.alarmUnder = s.alarmUnder or {}
        local found
        for _, r in ipairs(F.residents(ctx)) do
            local record = W.record(r.uid)
            local sh = W.shell(r.uid)
            local act = sh ~= nil and A.live[sh] or nil
            if record ~= nil and R().alarmed(record) and act ~= nil and DA.ours(act) and not act.stopping and not DA.outSteps[act.step] then
                s.alarmUnder[r.uid] = s.alarmUnder[r.uid] or now
                if found == nil and now - s.alarmUnder[r.uid] > D.alarmMs then found = string.format("%s (%s)", Mv.name(r.uid), tostring(act.step)) end
            else
                s.alarmUnder[r.uid] = nil
            end
        end
        return found
    end
    local function alarmOn(uid)
        local record = W.record(uid)
        return record ~= nil and R().alarmed(record) == true, record
    end
    local function alarmDone(ctx, clear)
        local s = S(ctx)
        if clear and s.alarmSpot then W.clearZombies(s.alarmSpot.x, s.alarmSpot.y, R().baseAlarm.alarm.zombieTiles * 2) end
        setClock(s.tod or 12)
    end
    steps[#steps + 1] = { id = "an alarm wakes and resumes", needs = "residents", zombies = true, timeoutStatus = "WARN",
        timeoutMs = math.max(120000, F.gm(10) + D.walkMs) + F.gm(D.alarmRaiseMinutes + D.alarmLapseMinutes) + D.alarmSlackMs + D.alarmMs
            + (J.Acts and J.Acts.quietMs or 30000) + D.redozeMs + 15000,
        skipIf = function(ctx)
            if ctx.ft.noZombies then return "no zombies can be made in this world" end
            return planSkip(ctx)
        end,
        start = function(ctx)
            local s = S(ctx)
            if not tirednessPlan(ctx) then return "SKIP", "no sandbox options here" end
            for _, r in ipairs(F.residents(ctx)) do
                if R().alarmed(r) then return "SKIP", "an alarm is already on at the base (" .. Mv.name(r.uid) .. "): this step's couldn't be told from it" end
            end
            setClock(D.nightHour)
            planTick(ctx)
            s.alarmWho = D.planned(ctx, s.night)[1]
            if s.alarmWho == nil then
                setClock(s.tod or 12)
                return "SKIP", "nobody off a post on screen for the day plan (tiredness mode)"
            end
            F.undo(ctx, { kind = "dayAlarm", baseId = ctx.base.id })
            s.alarmPhase, s.alarmSpot, s.alarmActs, s.alarmUp, s.alarmOverMs = "doze", nil, {}, nil, nil
            s.alarmUnder, s.alarmByAlarm = {}, nil
        end,
        check = function(ctx)
            local s = S(ctx)
            local A, DP, now = J.Acts, R().dayPlan, J.nowMs()
            local who = s.alarmWho
            local on, record = alarmOn(who)
            local shell = W.shell(who)
            local text, _, day = planText(who)
            s.alarmParts = text .. (on and string.format(", alarm on for %.0f more game minute(s)", (record.memory.jimmyAlarmUntil - J.worldHours()) * 60) or ", no alarm")
            if s.alarmPhase == "doze" then
                if on then
                    alarmDone(ctx)
                    return "SKIP", "an alarm came up before the test's zombies (a fight, or zombies about): " .. s.alarmParts
                end
                local dozing, step = D.dozing(shell)
                if not (day and day.act == "sleep" and dozing and step == "doze") then return nil end
                local spot, off = D.alarmSpot(day.spot.x, day.spot.y, day.spot.z)
                if spot == nil then
                    alarmDone(ctx)
                    return "SKIP", "no open tile 3-5 tiles from the sleeper's spot along a row or column on its floor"
                end
                local want = R().baseAlarm.alarm.zombieCount
                s.alarmSpot, s.alarmOff = spot, off
                local list = W.testZombies(ctx, spot.x, spot.y, spot.z, want)
                if #list < want then
                    alarmDone(ctx, true)
                    return "SKIP", string.format("only %d of %d zombies spawned", #list, want)
                end
                for _, r in ipairs(F.residents(ctx)) do
                    local sh = W.shell(r.uid)
                    local act = sh ~= nil and A.live[sh] or nil
                    if act ~= nil and R().dayActs.ours(act) then s.alarmActs[r.uid] = act end
                end
                s.alarmPhase, s.alarmZMs = "raise", now
                return nil
            end
            if s.alarmPhase == "raise" then
                if not on then
                    if now - s.alarmZMs <= F.gm(D.alarmRaiseMinutes) + D.alarmSlackMs then return nil end
                    local near = D.zombiesNear(day and day.spot.x or s.alarmSpot.x, day and day.spot.y or s.alarmSpot.y, R().baseAlarm.alarm.zombieTiles, s.alarmSpot.z)
                    alarmDone(ctx, true)
                    local waited = string.format("no alarm %.0f s after %d zombies %d tiles from %s's spot", (now - s.alarmZMs) / 1000, R().baseAlarm.alarm.zombieCount,
                        s.alarmOff or 0, Mv.name(who))
                    if day == nil or near < R().baseAlarm.alarm.zombieCount then
                        return "SKIP", string.format("%s: only %d still within %d tiles of it%s (the crew dealt with them, or they wandered off)", waited, near,
                            R().baseAlarm.alarm.zombieTiles, day == nil and ", and their sleep block ended" or "")
                    end
                    return "FAIL", string.format("%s, %d still within %d tiles of it: %s", waited, near, R().baseAlarm.alarm.zombieTiles, s.alarmParts)
                end
                s.alarmPhase, s.alarmAtMs = "up", now
            end
            if s.alarmPhase == "up" then
                local still = {}
                for uid, act in pairs(s.alarmActs) do
                    local sh = W.shell(uid)
                    if sh ~= nil and A.live[sh] == act then still[#still + 1] = string.format("%s (%s)", Mv.name(uid), tostring(A.current(sh))) end
                end
                if #still > 0 then
                    if now - s.alarmAtMs <= D.alarmMs then return nil end
                    alarmDone(ctx, true)
                    return "FAIL", string.format("still playing %.0f s after the alarm: %s", (now - s.alarmAtMs) / 1000, table.concat(still, ", "))
                end
                local n, byAlarm, other = 0, 0, {}
                for uid in pairs(s.alarmActs) do
                    local e = A.ended[uid]
                    local why = e ~= nil and (tonumber(e.atMs) or 0) >= s.alarmZMs and tostring(e.reason) or "?"
                    n = n + 1
                    if why == "alarm" then byAlarm = byAlarm + 1 else other[#other + 1] = Mv.name(uid) .. ": " .. why end
                end
                s.alarmUp = string.format("alarm %.1f s after %d zombies %d tiles from %s's spot; %d act(s) over %.1f s after it (%d ended by the alarm%s)",
                    (s.alarmAtMs - s.alarmZMs) / 1000, R().baseAlarm.alarm.zombieCount, s.alarmOff or 0, Mv.name(who), n, (now - s.alarmAtMs) / 1000, byAlarm,
                    #other > 0 and ("; " .. table.concat(other, ", ")) or "")
                W.clearZombies(s.alarmSpot.x, s.alarmSpot.y, R().baseAlarm.alarm.zombieTiles * 2)
                s.alarmPhase, s.alarmClearMs, s.alarmByAlarm = "resume", now, byAlarm
                return nil
            end
            -- the zombies gone: the alarm lapses (0.25 h from its last write), then Acts' quiet, then they doze again.
            -- Meanwhile nobody under the alarm plays anything of the day module's
            local playing = underAlarm(ctx, s, now)
            if playing ~= nil then
                alarmDone(ctx)
                return "FAIL", string.format("%s; playing under the alarm for over %.0f s: %s (the day module's alarm stop isn't holding): %s", s.alarmUp,
                    D.alarmMs / 1000, playing, s.alarmParts)
            end
            if on then
                s.alarmOverMs = nil
                if now - s.alarmClearMs <= F.gm(D.alarmLapseMinutes) then return nil end
                alarmDone(ctx)
                return "WARN", string.format("%s; the alarm is still up %.0f s after the zombies went (kept up: a fight, or more zombies about): %s",
                    s.alarmUp, (now - s.alarmClearMs) / 1000, s.alarmParts)
            end
            s.alarmOverMs = s.alarmOverMs or now
            if D.dozing(shell) then
                alarmDone(ctx)
                local detail = string.format("%s; dozing again %.1f s after the alarm ended", s.alarmUp, (now - s.alarmOverMs) / 1000)
                if (s.alarmByAlarm or 0) == 0 then return "WARN", detail .. " (no act was ended by the alarm: woken another way, so its stop wasn't shown)" end
                return "PASS", detail
            end
            if now - s.alarmOverMs <= A.quietMs + D.redozeMs then return nil end
            alarmDone(ctx)
            return "WARN", string.format("%s; not dozing again %.0f s after the alarm ended: %s; %s", s.alarmUp, (now - s.alarmOverMs) / 1000,
                s.alarmParts, endedText(who))
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            alarmDone(ctx, s.alarmPhase == "raise" or s.alarmPhase == "up")
            return string.format("stuck at '%s': %s; %s", tostring(s.alarmPhase), tostring(s.alarmParts or "no reading"),
                s.alarmUp or endedText(s.alarmWho))
        end }

    -- The clock back; the tidy step puts the options, pins and watches back: with clock watches off again the next
    -- minute's tick ends any Phase 1 sleep block and relays the base out (Shifts.off), and with the day plan off again its
    -- sweep ends the day plan's blocks (DayPlan.lua).
    steps[#steps + 1] = { id = "clock back", needs = "residents", start = function(ctx)
        local s = S(ctx)
        local DP = R().dayPlan
        if DP ~= nil and type(DP.forced) == "table" then for uid in pairs(DP.forced) do DP.forced[uid] = nil end end   -- (the hook; a Stop skips this step, and the tidy step's undo clears it)
        if s.tod == nil then return "SKIP", "the clock wasn't moved" end
        setClock(s.tod)
        return "INFO", "the clock back at " .. string.format("%.1f", s.tod) .. "; the sandbox options, pins and watches go back with the tidy step"
    end }
    return steps
end

F.station{ id = "daily", nameKey = "IGUI_ALJ_FullTest_Station_Daily", order = 32, part = 3, needs = { "base" }, residents = true, minutes = 24, player = "visible",
    build = function() return dailySteps() end }

return D
