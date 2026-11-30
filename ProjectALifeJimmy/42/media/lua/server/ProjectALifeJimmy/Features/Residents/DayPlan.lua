-- The day plan (Residents, server or single player; docs/daily-life.md §6.2, steps S3-S5). With sandbox Residents_DayPlan
-- on it is the one writer of memory.jimmyDay, the block of their day the day module plays on the NPC's machine
-- (Residents/DayActs.lua); Phase 1's sleep tick stands aside (Shifts.lua). Every game minute from R.tick, after the
-- watches' tick and in either shift mode, also at a base with no posts:
--   Who     off a post and at home, with no alert, order, errand, job, training, clean-up duty or hand-over (DP.eligible);
--           on screen any block, off screen only sleep (Needs rests them by it; nobody sees them relax). On the schedule
--           someone in their Work or Train shift on screen gets task blocks only (DP.taskWant, docs/schedule.md §2.9 "the
--           same mechanism at the store", §2.11; S16): a meal when one is due, standing where the layout sends them (the
--           store, their room), and for a trainee the book (the read act, at any hour) - never a nap or a free act. A
--           task block carries at = "task" and pose = "stand" (Needs rests nothing by it, the retag keeps it while its
--           spot is where they are sent, the day module plays standing entries only).
--   What    their sleep window: their Sleep shift's on the schedule (Sh.sleepWindowFor; docs/schedule.md §2.10), else the
--           "none" window from 22:30 (8 h, moved up to 30 min by uid); else a 2-hour nap at 85 tiredness; else (DP.want, pure):
--           a meal (S4) in a meal window they haven't eaten in yet (moved up to 30 min by uid; it cuts a free block
--           short) - on the schedule the windows follow their Sleep shift (DP.mealsFor, docs/schedule.md §2.10: 1-3, 6-8
--           and 12-14 h after it ends, so a day sleeper eats at 15-17, 20-22 and 02-04), in a tiredness world the clock's
--           07-09, 12-13 and 18-20 - or once their block is over when hunger or thirst is 70 or more - never at a
--           hungry base, nor within 2 h of their last meal; else a free act for 1 to 2 hours, by weight (relax 4, read 2,
--           smoke 2, exercise 1; smoking's doubled at 60 stress), never the one they did last (day.last), relaxing only
--           while grieving, reading 06-20, exercise under 60 tiredness, smoking outdoors 07-20 (else in their room); a
--           block kept to hours (reading, smoking outdoors) ends with them, and every free block ends where the next meal
--           window's meal or their sleep window would cut it (DP.nextCut); with under half an hour to that, the meal now
--           when it's a window's and the gap allows, else relaxing in place until then (a filler, nobody's last act). The
--           variant (chips or a can, push-ups or squats) is the block's pick, from hash01(uid .. n).
--   When    only at a block's edges: the act changes, it ends (renewed DP.renewHours before its end when the next one is
--           the same act, so the NPC's machine never sees a gap and gets up), a load left a stale one (n + 1), or they
--           can't have one any more (it ends). A write A-Life's revision check turns away is simply tried the next minute.
--           A meal or smoke block that runs out (not one cut short) tells Needs: J.emit("residentActivity", { uid, act,
--           hours }) once its block's write went through (Needs eats it, or eases their stress).
--   Where   one resident per tile (DP.claims: every live block's spot, then everyone's target, first come in arrival
--           order): sleep beside a bed in their room, smoking outdoors on the grounds by day (DP.outdoorCandidates), the
--           rest on a tile of their room, each keeping its old tile while it's still one and free (DP.spotFor).
-- The blocks go one record each, then only whoever moved is retagged (Sh.retagChanged, which also stores the layout's
-- signature: no half-hourly reassign; never anyone under an order, whose order R.retag would clear). With the plan off, a base where it ran this session has every block cleared once
-- (DP.sweep), and Phase 1's sleep tick writes the clock watches' sleeps again a minute later.
-- The base alarm (Residents/BaseAlarm.lua, its own option, on with the plan off too): under it DP.eligible answers "hold"
-- for anyone who could have a block, whatever their kind (a trainee or a worker too): the chooser writes nothing for them
-- - a live block stays as it is (the NPC's machine stops its act at once and plays it again after the alarm and Acts'
-- quiet, DayActs.lua; they stand at its spot meanwhile), one that ran out is replaced in the minute after the alarm -
-- while anything that ends a block anyway (a post, an alert, an order, an errand) still ends it. Every number is in
-- docs/tuning.md ("Daily life (Phase 2: the day plan)").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Server"
require "ProjectALifeJimmy/Features/Residents/Shifts"
require "ProjectALifeJimmy/Features/Residents/Sweep"
require "ProjectALifeJimmy/Services/AnimalPens"
local J = ProjectALifeJimmy
local R = J.Residents
local Sh = R.shifts

local DP = R.dayPlan or {}
R.dayPlan = DP

DP.noneWatch = { id = "none", sleep = 22.5 }   -- off any watch: asleep from 22:30, Sh.sleepHours long, moved by Sh.jitter
DP.napAt, DP.napHours = 85, 2                   -- a nap at this tiredness or more, this long
DP.freeHours = { min = 1, max = 2 }             -- a free block's length, picked by hash01(uid .. ":" .. n)
DP.renewHours = 5 / 60                          -- a block followed by the same act is renewed this long before its end
DP.edgeHours = 1 / 60                           -- a sleep window with less than this left is over (no block of seconds)
DP.snapHours = 1e-6                             -- hours since a clock hour a hair under 24 are 0 (DP.hoursSince)
-- S4: meals and the free acts
DP.meals = { { from = 7, to = 9 }, { from = 12, to = 13 }, { from = 18, to = 20 } }   -- meal windows, clock hours (a tiredness world)
DP.mealOffsets = { { from = 1, to = 3 }, { from = 6, to = 8 }, { from = 12, to = 14 } }   -- ... on the schedule: hours after their Sleep shift ends
DP.mealJitterHours = 0.5                        -- each resident's windows moved by up to this either way (hash01(uid .. ":meal"))
DP.mealHours = 0.5                              -- a meal block (eat for half, then drink: DayActs D.halves)
DP.mealAt = 70                                  -- hunger or thirst this high: a meal once their block is over
DP.mealGapHours = 2                             -- no meal block within this of the last one's end
DP.weights = { relax = 4, read = 2, smoke = 2, exercise = 1 }   -- the free acts' weights
DP.freeActs = { "relax", "read", "smoke", "exercise" }          -- (the order the weighted pick walks: fixed, so a hash picks alike everywhere)
DP.readHours = { from = 6, to = 20 }            -- reading, in their room
DP.smokeOutHours = { from = 7, to = 20 }        -- smoking outdoors (else in their room)
DP.minLeftHours = 0.5                           -- an act kept to hours (reading, smoking outdoors) needs this much of them left
DP.exerciseBelow = 60                           -- exercise only under this tiredness
DP.stressSmokeAt, DP.stressSmokeFactor = 60, 2  -- this stressed, smoking's weight times this
DP.activityActs = { meal = true, smoke = true } -- a block of these that runs out tells Needs (residentActivity)
DP.endGraceHours = 1                            -- ... when it ran out within this (an older stale block is no meal had)
DP.outdoor = DP.outdoor or { cache = {} }       -- DP.outdoorCandidates: rebuilt this often, this far from home, this many
DP.outdoor.rebuildHours, DP.outdoor.reach, DP.outdoor.max = 0.5, 20, 12
DP.free = { relax = true, read = true, smoke = true, exercise = true }
DP.forced = DP.forced or {}                     -- uid -> act: the Full test's hook (FullTestDaily.lua); empty otherwise
DP.ran = DP.ran or {}                           -- baseId -> true: the plan ran there since the last sweep (DP.sweep)
DP.metrics = DP.metrics or { written = 0, renewed = 0, ended = 0, sleep = 0, naps = 0, relax = 0, lost = 0, noSpot = 0, swept = 0 }
for _, k in ipairs({ "meal", "smoke", "read", "exercise", "activities" }) do DP.metrics[k] = DP.metrics[k] or 0 end

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function valid(p) return type(p) == "table" and tonumber(p.x) ~= nil and tonumber(p.y) ~= nil end
local function tile(p) return { x = math.floor(p.x), y = math.floor(p.y), z = math.floor(tonumber(p.z) or 0) } end
-- The same thing faced: the same tile, or none on both (a work block's face; a station moved to another target turns them).
local function sameFace(a, b)
    if not valid(a) or not valid(b) then return not valid(a) and not valid(b) end
    local ta, tb = tile(a), tile(b)
    return ta.x == tb.x and ta.y == tb.y and ta.z == tb.z
end
function DP.key(p) return math.floor(p.x) .. "," .. math.floor(p.y) .. "," .. math.floor(tonumber(p.z) or 0) end

-- The hour their sleep window starts, how long it is, and whose it is: their Sleep shift's on the schedule (st: the base's
-- shift state), else the none window.
function DP.window(base, st, r)
    if st ~= nil then
        local from, len, shift = Sh.sleepWindowFor(base, r)
        if from ~= nil then return from, len, shift end
    end
    return J.mod(DP.noneWatch.sleep + Sh.jitter(r.uid), 24), Sh.sleepHours, DP.noneWatch.id
end

-- Who can have a block: "all" on screen, "sleep" off screen, or nil (then any block they have ends): not placed, on a
-- post, on an alert, an order, an errand, a job or training, clean-up duty, or in a hand-over. Under the base alarm
-- (BaseAlarm.lua, R.alarmed at world hours nowH) anyone off a post, whatever their kind (asked before it): "hold" - nothing is written for them, so a live block stays
-- as it is and no new one starts until the alarm is over (DP.tick). On the schedule someone in their Work or Train shift
-- (docs/schedule.md §2.9 "the same mechanism at the store", §2.11; S16) on screen: "task", and the kind as a second
-- result - task blocks only (DP.taskWant); off screen nothing, as for anyone else.
function DP.eligible(base, r, lay, st, nowH)
    local m = type(r) == "table" and type(r.memory) == "table" and r.memory or nil
    local p = m ~= nil and type(lay) == "table" and lay[r.uid] or nil
    if p == nil or p.hasPost or r.lifecycle == "dead" or m.jimmyMission ~= nil then return nil end
    if m.jimmyAlert ~= nil or type(m.jimmyOrder) == "table" or R.onErrand(r, base.id) or R.onDuty(r) then return nil end
    -- (the alarm before the kinds: a trainee or a worker off the schedule is up for it too)
    if R.alarmed(r, nowH) and not (st ~= nil and Sh.inHandover(st, r.uid)) then return "hold" end
    if p.trade == true then   -- (a resident trader at the stall: task blocks only, as at the store - a meal standing there)
        if r.lifecycle ~= "active" then return nil end
        return "task", "trade"
    end
    local task = nil
    if R.roster ~= nil and R.scheduleOn(base) then
        local k = R.roster.kindNow(r, base)
        if k == "work" or k == "train" then task = k end
    elseif R.offDuty(r, base) then
        return nil
    end
    if st ~= nil and Sh.inHandover(st, r.uid) then return nil end
    if task ~= nil then
        if r.lifecycle ~= "active" then return nil end
        return "task", task
    end
    return r.lifecycle == "active" and "all" or "sleep"
end

-- A free block's length for their n-th block (hours).
function DP.freeLength(uid, n)
    local f = DP.freeHours
    return f.min + J.hash01(tostring(uid) .. ":" .. tostring(n)) * (f.max - f.min)
end

-- The block's variant (chips or a can or the floor, push-ups or squats: DayActs), 0-99, from hash01(uid .. n).
function DP.pick(uid, n) return math.floor(J.hash01(tostring(uid) .. tostring(n)) * 100) end

-- Hours from clock hour `from` to clock hour tod, 0 to 24 (J.mod: the game's % truncates, and windows run past midnight).
-- A hair under 24 is 0: a block cut to a window's start ends in world hours, which land on the clock a rounding error short
-- of it, and the window it was cut for must be open then (else a filler of a minute comes first).
function DP.hoursSince(tod, from)
    local into = J.mod((tonumber(tod) or 0) - (tonumber(from) or 0), 24)
    if into > 24 - DP.snapHours then return 0 end
    return into
end

-- How far their meal windows are moved (hours, either way).
function DP.mealShift(uid) return (J.hash01(tostring(uid) .. ":meal") * 2 - 1) * DP.mealJitterHours end

-- Their meal windows ({ { from, to } }, clock hours): by the Sleep shift their sleep window is (DP.window's third result):
-- DP.mealOffsets from the hour that shift ends; the none window (a tiredness world), or no shift: the clock's DP.meals.
function DP.mealsFor(shift)
    local w = shift ~= nil and shift ~= DP.noneWatch.id and Sh.watch(shift) or nil
    if w == nil then return DP.meals end
    local out = {}
    for i, o in ipairs(DP.mealOffsets) do out[i] = { from = J.mod(w.to + o.from, 24), to = J.mod(w.to + o.to, 24) } end
    return out
end

-- The meal window they're in at clock hour tod (of `meals`, DP.meals by default): the hours into it, and its length; nil
-- outside them all. J.mod: the game's % truncates, and the window's start can be after tod.
function DP.mealWindow(uid, tod, meals)
    local shift = DP.mealShift(uid)
    for _, w in ipairs(meals or DP.meals) do
        local from, len = J.mod(w.from + shift, 24), J.mod(w.to - w.from, 24)
        local into = DP.hoursSince(tod, from)
        if into < len then return into, len end
    end
    return nil
end

-- A meal due now: "window" (in a meal window they haven't eaten in yet), "needs" (hunger or thirst at DP.mealAt), or nil:
-- never at a hungry base, nor within DP.mealGapHours of their last meal's end (ctx.lastMealH).
function DP.mealDue(r, ctx)
    if ctx.hungryBase == true then return nil end
    local nowH, last = tonumber(ctx.nowH) or 0, tonumber(ctx.lastMealH)
    if last ~= nil and nowH - last < DP.mealGapHours then return nil end
    local into = DP.mealWindow(r.uid, ctx.tod, ctx.meals)
    if into ~= nil and (last == nil or last < nowH - into) then return "window" end
    if math.max(tonumber(ctx.hunger) or 0, tonumber(ctx.thirst) or 0) >= DP.mealAt then return "needs" end
    return nil
end

-- Hours left of `hours` ({ from, to }) at clock hour tod, or nil outside them or with under DP.minLeftHours left.
function DP.leftIn(hours, tod)
    if not J.inHours(tonumber(tod) or 0, hours.from, hours.to) then return nil end
    local left = J.mod(hours.to - (tonumber(tod) or 0), 24)
    if left < DP.minLeftHours then return nil end
    return left
end

-- The free acts open now, with their weights (in DP.freeActs order): grief leaves relaxing only; reading in its hours;
-- exercise under DP.exerciseBelow; smoking's weight doubled when stressed; never the one they did last.
function DP.freeChoices(ctx)
    local out = {}
    for _, act in ipairs(DP.freeActs) do
        local w = tonumber(DP.weights[act]) or 0
        if ctx.grief == true and act ~= "relax" then w = 0 end
        if act == "read" and DP.leftIn(DP.readHours, ctx.tod) == nil then w = 0 end
        if act == "exercise" and (tonumber(ctx.fatigue) or 0) >= DP.exerciseBelow then w = 0 end
        if act == "smoke" and (tonumber(ctx.stress) or 0) >= DP.stressSmokeAt then w = w * DP.stressSmokeFactor end
        if act == ctx.last then w = 0 end
        if w > 0 then out[#out + 1] = { act = act, w = w } end
    end
    return out
end

-- Their free act for block n: a weighted pick from hash01(uid:n:act); relaxing (the filler, even again) when nothing
-- else is open.
function DP.pickFree(r, ctx)
    local list = DP.freeChoices(ctx)
    if #list == 0 then return "relax" end
    local total = 0
    for _, e in ipairs(list) do total = total + e.w end
    local u = J.hash01(tostring(r.uid) .. ":" .. tostring(ctx.n) .. ":act") * total
    for _, e in ipairs(list) do
        if u < e.w then return e.act end
        u = u - e.w
    end
    return list[#list].act
end

-- Hours from now to what would end a free block drawn now: their sleep window's start, or the meal of a meal window they
-- haven't eaten in yet (at its opening, or once DP.mealGapHours from their last meal allow it, while it's still open; none
-- at a hungry base). Also which: "sleep", "window" (the meal comes as the window opens) or "gap". Pure. (Asked outside the
-- sleep window: its start is 24 h less the hours since it.)
function DP.nextCut(r, ctx)
    local tod, nowH = tonumber(ctx.tod) or 0, tonumber(ctx.nowH) or 0
    local best, kind = nil, nil
    if (tonumber(ctx.len) or 0) > 0 then best, kind = 24 - DP.hoursSince(tod, ctx.from), "sleep" end
    if ctx.hungryBase == true then return best, kind end
    local last, shift = tonumber(ctx.lastMealH), DP.mealShift(r.uid)
    for _, w in ipairs(ctx.meals or DP.meals) do
        local from, len = J.mod(w.from + shift, 24), J.mod(w.to - w.from, 24)
        local into = DP.hoursSince(tod, from)
        local opens = into < len and -into or 24 - into   -- (hours to its opening; open now: minus the hours into it)
        if last == nil or last < nowH + opens then
            local ready = last ~= nil and math.max(opens, last + DP.mealGapHours - nowH) or opens
            if ready > 0 and ready < opens + len and (best == nil or ready < best) then
                best, kind = ready, ready == opens and "window" or "gap"
            end
        end
    end
    return best, kind
end

-- A new block of `act` from now: a meal DP.mealHours long; a free act DP.freeLength, ending with its hours (reading, and
-- smoking outdoors, which it is whenever its hours are open: `outdoor`) and by what would cut it short (DP.nextCut).
function DP.block(r, ctx, act)
    local nowH = tonumber(ctx.nowH) or 0
    if act == "meal" then return { act = "meal", since = nowH, untilH = nowH + DP.mealHours } end
    local untilH = nowH + DP.freeLength(r.uid, ctx.n)
    local outdoor = nil
    local limit = (act == "read" and DP.leftIn(DP.readHours, ctx.tod)) or (act == "smoke" and DP.leftIn(DP.smokeOutHours, ctx.tod)) or nil
    if limit ~= nil then untilH = math.min(untilH, nowH + limit) end
    if act == "smoke" and limit ~= nil then outdoor = true end
    local cut = DP.nextCut(r, ctx)
    if cut ~= nil then untilH = math.min(untilH, nowH + math.max(cut, DP.edgeHours)) end
    return { act = act, since = nowH, untilH = untilH, outdoor = outdoor }
end

-- No free act fits before what comes next (DP.nextCut under DP.minLeftHours away): the meal now when it's a window's and the
-- gap allows it (a little early: never a sit-down and up again minutes before it), else relaxing in their room until then,
-- a filler that isn't anyone's last free act (DP.lastFree).
function DP.beforeCut(r, ctx, cut, kind)
    local nowH, last = tonumber(ctx.nowH) or 0, tonumber(ctx.lastMealH)
    if kind == "window" and (last == nil or nowH - last >= DP.mealGapHours) then return DP.block(r, ctx, "meal") end
    return { act = "relax", since = nowH, untilH = nowH + math.max(cut, DP.edgeHours), filler = true }
end

local function carry(day) return { act = day.act, since = day.since, untilH = day.untilH, nap = day.nap } end
DP.workHours = 0.5   -- a work block's length (renewed near its end, as any block that goes on)

-- A task block (docs/schedule.md §2.9, §2.11): at = "task" (Needs rests nothing by it; the retag keeps it while its spot
-- is where they are sent; DP.tick puts it on the layout's own spot), pose = "stand" (the day module plays standing entries
-- only: never the floor meal).
local function task(b)
    if b ~= nil then b.at, b.pose = "task", "stand" end
    return b
end

-- What someone in a Work or Train shift would be doing now (ctx.eligible == "task", ctx.task = "work" | "train"): a meal
-- when one is due (a window of theirs, or hunger / thirst at DP.mealAt: at once, standing where they are sent - the store,
-- or their room), else for a trainee the book (the `read` act, a free-length block cut at the next meal or the sleep
-- window; not kept to DP.readHours, so an evening or night Train shift has its act), else nil: a worker works. Never a
-- nap, never a free act. Pure.
function DP.taskWant(r, ctx)
    local nowH = tonumber(ctx.nowH) or 0
    local day = ctx.day
    local live = type(day) == "table" and day.at == "task" and day or nil
    if live ~= nil and live.act == "meal" then return task(carry(live)) end   -- (a meal runs its time)
    if DP.mealDue(r, ctx) ~= nil then return task(DP.block(r, ctx, "meal")) end
    if ctx.task == "work" then
        -- (work you can see, Residents_WorkActs: their job's act at the work, WorkActs.lua's block; off, a worker just works)
        if not R.workActsOn() or ctx.job == nil then return nil end
        if ctx.workReady == false then return nil end   -- (nothing to work with: no act, Manage.lua M.workReady)
        -- (the tool they hold from the stores is the act's prop: Tools.lua; a new one starts a new block)
        local tool = R.workActs ~= nil and type(R.workActs.toolFor) == "function" and R.workActs.toolFor(r, ctx.job) or nil
        -- (ctx.workTask: a felling's phase, Felling.lua, the act it plays; a new one starts a new block too)
        if live ~= nil and live.act == "work" and live.job == ctx.job and live.tool == tool and live.task == ctx.workTask
                and sameFace(live.face, ctx.workFace) then
            local b = carry(live)
            b.job, b.tool, b.task = live.job, live.tool, live.task
            return task(b)
        end
        return task({ act = "work", job = ctx.job, tool = tool, task = ctx.workTask, since = nowH, untilH = nowH + DP.workHours })
    end
    if ctx.task ~= "train" then return nil end
    if live ~= nil and live.act == "read" then return task(carry(live)) end
    local untilH = nowH + DP.freeLength(r.uid, ctx.n)
    local cut = DP.nextCut(r, ctx)
    if cut ~= nil then untilH = math.min(untilH, nowH + math.max(cut, DP.edgeHours)) end
    return task({ act = "read", since = nowH, untilH = untilH })
end

-- What they'd be doing now: { act, since, untilH, nap, outdoor, filler, at, pose } or nil. Pure. ctx = { nowH, tod (the clock's hour),
-- from, len (their sleep window), meals (their meal windows, DP.mealsFor; nil: DP.meals), eligible ("all" / "sleep" / "task"), task
-- (the shift's kind with "task"), fatigue, day (their live block, or nil), n (the next block's serial), hunger, thirst, stress, grief,
-- hungryBase, lastMealH, last (the previous free act), forced (the Full test's) }.
-- DP.hoursSince for the hours into the window: the game's % truncates, and the none window runs past midnight.
function DP.want(r, ctx)
    if ctx.eligible == "task" then return DP.taskWant(r, ctx) end   -- (before the sleep window and the nap: a task shift has neither)
    local nowH = tonumber(ctx.nowH) or 0
    local into = DP.hoursSince(ctx.tod, ctx.from)
    local len = tonumber(ctx.len) or 0
    if into < len - DP.edgeHours then return { act = "sleep", since = nowH - into, untilH = nowH - into + len } end
    local day = ctx.day
    if type(day) == "table" and day.act == "sleep" and day.nap == true then   -- (a nap runs its time, rested or not)
        return { act = "sleep", since = day.since, untilH = day.untilH, nap = true }
    end
    if (tonumber(ctx.fatigue) or 0) >= DP.napAt then return { act = "sleep", since = nowH, untilH = nowH + DP.napHours, nap = true } end
    if ctx.eligible ~= "all" then return nil end
    local live = type(day) == "table" and (DP.free[day.act] or day.act == "meal") and day or nil
    local forced = ctx.forced
    if forced ~= nil and (DP.free[forced] or forced == "meal") then
        if live ~= nil and live.act == forced then return carry(live) end
        return DP.block(r, ctx, forced)
    end
    if live ~= nil and live.act == "meal" then return carry(live) end   -- (a meal runs its time)
    local meal = DP.mealDue(r, ctx)
    if meal == "window" or (meal == "needs" and live == nil) then return DP.block(r, ctx, "meal") end
    if live ~= nil then return carry(live) end   -- (a free block runs its time: only a meal window cuts it short)
    local cut, kind = DP.nextCut(r, ctx)
    if cut ~= nil and cut < DP.minLeftHours then return DP.beforeCut(r, ctx, cut, kind) end
    return DP.block(r, ctx, DP.pickFree(r, ctx))
end

-- The previous free act, carried on in each block (`last`): the old block's when it was one, else what it carried. A
-- filler (DP.beforeCut) isn't one, nor a free block replaced (at nowH, before its end) under DP.minLeftHours in: it barely
-- ran, and shouldn't keep that act out of the next draw.
function DP.lastFree(old, nowH)
    if type(old) ~= "table" then return nil end
    local since, untilH, h = tonumber(old.since), tonumber(old.untilH), tonumber(nowH)
    local barely = h ~= nil and since ~= nil and untilH ~= nil and h < untilH and h - since < DP.minLeftHours
    -- (a task block isn't a free act: the trainee's book doesn't keep reading out of their next Free shift)
    if DP.free[old.act] and old.filler ~= true and old.at ~= "task" and not barely then return old.act end
    return old.last
end

-- The old block (the one stored) ran out - a meal or a smoke whose end has passed, within DP.endGraceHours - rather than
-- being cut short (dropped, or replaced before its end: then it's still live).
function DP.endedNaturally(old, day, nowH)
    if type(old) ~= "table" or day ~= nil or not DP.activityActs[old.act] then return false end
    local untilH = tonumber(old.untilH)
    return untilH ~= nil and nowH >= untilH and nowH - untilH < DP.endGraceHours
end

-- The end of their last meal (world hours), or nil: Needs' stamp (jimmyNeeds.lastMealH, read as fatigue is), the day
-- plan's own (the block's mealH: Needs' stamp comes a second after the event, and the next block is chosen at once),
-- and the meal block just over.
function DP.lastMeal(r, old, ended)
    local needs = type(r.memory) == "table" and r.memory.jimmyNeeds or nil
    local best = type(needs) == "table" and tonumber(needs.lastMealH) or nil
    local function take(h) h = tonumber(h) if h ~= nil and (best == nil or h > best) then best = h end end
    if type(old) == "table" then take(old.mealH) end
    if ended and old.act == "meal" then take(old.untilH) end
    return best
end

-- Grieving (Residents/Grief.lua: memory.jimmyGrief until untilHours)?
function DP.grieving(r, nowH)
    local g = type(r.memory) == "table" and r.memory.jimmyGrief or nil
    return type(g) == "table" and (tonumber(nowH) or 0) < (tonumber(g.untilHours) or 0)
end

-- Tiles taken: tile key -> uid, from every live block's spot, then everyone's target (and an errand's spot to go back
-- to), first come in arrival order (R.residents order: no sort, whose order Kahlua wouldn't keep).
function DP.claims(base, home, nowH)
    local claims = {}
    local function claim(p, uid)
        if not valid(p) then return end
        local k = DP.key(p)
        if claims[k] == nil then claims[k] = uid end
    end
    for _, r in ipairs(home) do
        local day = R.liveDay(r, nowH)
        if day ~= nil then claim(day.spot, r.uid) end
    end
    for _, r in ipairs(home) do
        local m = type(r.memory) == "table" and r.memory or {}
        claim(m.jimmyTarget, r.uid)
        claim(m.jimmyPost, r.uid)
    end
    return claims
end

-- The tile they'd keep: their last block's (even one that's over), else where they're sent now when it isn't a post.
function DP.oldSpot(r)
    local m = type(r.memory) == "table" and r.memory or {}
    if type(m.jimmyDay) == "table" and valid(m.jimmyDay.spot) then return m.jimmyDay.spot end
    if m.jimmyTargetHold ~= true and valid(m.jimmyTarget) then return m.jimmyTarget end
    return nil
end

-- Outdoor tiles to smoke on: free floor (as resting spots: solid, nothing in the way), not a guard post nor water, on the
-- base's grounds where the game calls the square outside, not in an animal pen nor beside one (J.AnimalPens); nearest first, in square rings out to DP.outdoor.reach tiles
-- from the crew's home (the first quarters' middle, R.home: they step out of the house), at most DP.outdoor.max of them.
-- Kept for DP.outdoor.rebuildHours game hours; a scan that found nothing loaded isn't kept (tried again next time).
function DP.outdoorCandidates(base, hours)
    local o = DP.outdoor
    hours = tonumber(hours) or J.worldHours()
    local c = o.cache[base.id]
    if c ~= nil and hours >= c.at and hours - c.at < o.rebuildHours then return c.tiles end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return {} end
    local B = J.BaseAreas
    local grounds = {}
    for _, a in ipairs(B.areasOf(base.id)) do if a.role == "grounds" then grounds[#grounds + 1] = a end end
    local hx, hy = R.home(base.id)
    if #grounds == 0 or hx == nil then
        o.cache[base.id] = { at = hours, tiles = {} }
        return {}
    end
    local posts = {}
    for _, p in ipairs(base.posts or {}) do posts[DP.key(p)] = true end
    local tiles, loaded = {}, false
    local function consider(x, y)
        if posts[x .. "," .. y .. ",0"] then return end
        for _, a in ipairs(grounds) do
            local sq = B.tileIn(a, cell, x, y, 0)
            if sq ~= nil then
                loaded = true
                local _, out = J.call(sq, "isOutside")
                if out == true and R.restFloor(sq) and not J.isWater(sq) and not J.AnimalPens.offLimits(x, y, 0) then
                    tiles[#tiles + 1] = { x = x, y = y, z = 0 }
                end
                return
            end
        end
    end
    for d = 0, o.reach do
        if d == 0 then
            consider(hx, hy)
        else
            for x = hx - d, hx + d do consider(x, hy - d) consider(x, hy + d) end
            for y = hy - d + 1, hy + d - 1 do consider(hx - d, y) consider(hx + d, y) end
        end
        if #tiles >= o.max then break end
    end
    while #tiles > o.max do table.remove(tiles) end
    if loaded then o.cache[base.id] = { at = hours, tiles = tiles } end
    return tiles
end

-- Where a block's act goes, or nil (every tile taken). Sleep: a bed-side tile of their room (R.restCandidates); smoking
-- outdoors (`outdoor`): a tile of DP.outdoorCandidates, else as below; the rest: a tile of their room; each keeps its old
-- tile while that's still one of those and free, else takes the first free one from their uid's seed (as R.restSpotFor
-- seeds); sleep with no bed side free takes a room tile. Their room not loaded (or Residents_RestSpots off): the old tile
-- while free, else the first free one of R.restSpot's tiles about the room's middle.
function DP.spotFor(base, r, act, claims, old, outdoor)
    local function free(t)
        local owner = claims[DP.key(t)]
        return owner == nil or owner == r.uid
    end
    local seed = math.floor(J.hash01(tostring(r.uid)) * 997)
    local function pick(list)
        local n = #list
        if n == 0 then return nil end
        if valid(old) then
            local k = DP.key(old)
            for _, t in ipairs(list) do if DP.key(t) == k and free(t) then return tile(t) end end
        end
        for i = 0, n - 1 do
            local t = list[(seed + i) % n + 1]
            if free(t) then return tile(t) end
        end
        return nil
    end
    if act == "smoke" and outdoor == true then
        local s = pick(DP.outdoorCandidates(base))
        if s ~= nil then return s end
    end
    local room = R.roomOf(base, r)
    -- (Residents_RestSpots off: about the room's middle, as R.restSpotFor places everyone then)
    local c = J.opt("Residents_RestSpots", true) == true and R.restCandidates(base, nil, room) or nil
    if c ~= nil then
        if act == "sleep" then
            local s = R.bedSideTiles ~= nil and pick(R.bedSideTiles(r, c.beds or {})) or nil   -- (beside their own bed first: BedAssign.lua)
            if s ~= nil then return s end
            s = pick(c.beds or {})
            if s ~= nil then return s end
        end
        local tiles = {}
        for _, list in ipairs(c.rooms or {}) do for _, t in ipairs(list) do tiles[#tiles + 1] = t end end
        return pick(tiles)
    end
    if valid(old) and free(old) then return tile(old) end
    for k = 0, 8 do
        local t = R.restSpot(base, k, room)
        if t == nil then return nil end
        if free(t) then return tile(t) end
    end
    return nil
end

-- A meal or smoke block ran out: Needs takes it from here (it eats, or eases their stress).
function DP.activity(uid, old)
    DP.metrics.activities = DP.metrics.activities + 1
    J.emit("residentActivity", { uid = uid, act = old.act, hours = tonumber(old.untilH) })
end

-- One base, one game minute: each resident's block checked, new ones written at their edges, then the light retag.
-- Returns how many records were written.
function DP.tick(base, nowH)
    if not R.dayPlanOn() then return DP.sweep(base) end
    local reg = actors()
    if type(base) ~= "table" or reg == nil or type(reg.update) ~= "function" or type(reg.read) ~= "function" then return 0 end
    local tod = J.timeOfDay()
    if tod == nil then return 0 end
    nowH = nowH or J.worldHours()
    DP.ran[base.id] = true
    local home = R.atHome(base.id)
    local lay = R.layout(base, home)
    local st = Sh.on(base) and Sh.current(base, nowH, tod) or nil
    local claims = DP.claims(base, home, nowH)
    local writes = {}
    for _, r in ipairs(home) do
        local old = type(r.memory.jimmyDay) == "table" and r.memory.jimmyDay or nil
        local day = R.liveDay(r, nowH)
        local ended = DP.endedNaturally(old, day, nowH)
        local lastMeal = DP.lastMeal(r, old, ended)
        local elig, taskKind = DP.eligible(base, r, lay, st, nowH)
        local new, renew
        local w
        if elig ~= nil and elig ~= "hold" then
            local from, len, shift = DP.window(base, st, r)
            local ctx = { nowH = nowH, tod = tod, from = from, len = len, meals = DP.mealsFor(shift), eligible = elig, task = taskKind, fatigue = R.fatigueOf(r), day = day,
                n = (tonumber(old and old.n) or 0) + 1, hunger = R.needOf(r, "hunger"), thirst = R.needOf(r, "thirst"),
                stress = R.needOf(r, "stress"), grief = DP.grieving(r, nowH), hungryBase = base.hungry == true,
                lastMealH = lastMeal, last = DP.lastFree(old, nowH), forced = DP.forced[r.uid],
                job = lay[r.uid] and lay[r.uid].work or nil, workTask = lay[r.uid] and lay[r.uid].task or nil,
                workFace = lay[r.uid] and lay[r.uid].face or nil }
            if ctx.job ~= nil and R.manage ~= nil then ctx.workReady = R.manage.workReady(base, r, ctx.job, lay[r.uid], nowH) == true end
            w = DP.want(r, ctx)
            if w ~= nil and day ~= nil and day.act == w.act and day.job == w.job and day.tool == w.tool and day.task == w.task
                    and (w.act ~= "work" or sameFace(day.face, ctx.workFace)) then
                -- carrying on; near its end, what comes next is asked now (the clock at its end, the block over): the same act
                -- is written now, so the NPC's machine goes on with it instead of getting up in the gap. Never a meal or a
                -- smoke: those end (and count), and a meal never follows a meal
                local left = (tonumber(day.untilH) or nowH) - nowH
                if left <= DP.renewHours and not DP.activityActs[day.act] then
                    ctx.nowH, ctx.tod, ctx.day = nowH + left, J.mod(tod + left, 24), nil
                    ctx.last = DP.lastFree(day) or ctx.last
                    local nxt = DP.want(r, ctx)
                    if nxt ~= nil and nxt.act == day.act then new, renew = nxt, true end
                end
            elseif w ~= nil then
                new = w
            end
        end
        if elig == "hold" then
            -- (the base alarm: nothing written - a live block stays and plays again after the alarm, one that ran out is
            -- replaced, and counted when it was a meal or a smoke, in the minute after it)
        elseif w == nil and old ~= nil then
            writes[#writes + 1] = { uid = r.uid, day = false, ended = ended and old or nil }
        elseif new ~= nil then
            -- (a task block stands where the layout sends them - the store, their room - so the retag keeps it; §2.9 d)
            local spot
            -- (a rest spot the hand-over moved off a post's way, Sh.restAtFor, counts as their old tile for the slot: the block keeps it)
            if new.at == "task" then spot = tile(lay[r.uid].spot) else spot = DP.spotFor(base, r, new.act, claims, Sh.restAtFor(st, r.uid) or DP.oldSpot(r), new.outdoor) end
            if spot == nil then
                DP.metrics.noSpot = DP.metrics.noSpot + 1
            else
                claims[DP.key(spot)] = r.uid
                local n = (tonumber(old and old.n) or 0) + 1
                -- (a renewal isn't a cut: the block it carries on counts as their last free act, however short)
                writes[#writes + 1] = { uid = r.uid, renew = renew, ended = ended and old or nil, day = { act = new.act, spot = spot,
                    since = new.since, untilH = new.untilH, n = n, last = DP.lastFree(old, not renew and nowH or nil), nap = new.nap,
                    filler = new.filler, pick = DP.pick(r.uid, n), mealH = lastMeal, at = new.at, pose = new.pose,
                    job = new.job, tool = new.tool, task = new.task, face = new.act == "work" and lay[r.uid].face and tile(lay[r.uid].face) or nil } }
                if new.act == "sleep" and R.bedFurn ~= nil then   -- (lying in their own bed: BedAssign.lua, DayActs.lua)
                    local d = writes[#writes].day
                    d.furn = R.bedFurn(r, spot)
                    if d.furn ~= nil then d.pose = "bed" end
                end
            end
        end
    end
    local n = 0
    for _, e in ipairs(writes) do
        local record = reg.read(e.uid)
        if record ~= nil and reg.update(e.uid, record.revision, function(x) x.memory.jimmyDay = e.day or nil end) ~= nil then
            n = n + 1
            local m = DP.metrics
            if e.day then
                m.written = m.written + 1
                if e.renew then m.renewed = m.renewed + 1 end
                if e.day.nap then m.naps = m.naps + 1 end
                if type(m[e.day.act]) == "number" then m[e.day.act] = m[e.day.act] + 1 end
            else
                m.ended = m.ended + 1
            end
            if e.ended then DP.activity(e.uid, e.ended) end   -- (once: the block it ran out is replaced now)
        else
            DP.metrics.lost = DP.metrics.lost + 1   -- (A-Life had the record: the edge is still there next minute)
        end
    end
    if n > 0 then Sh.retagChanged(base) end
    return n
end

-- The plan off: once, at a base where it ran since the last sweep, every block there ends (Phase 1's sleep tick writes the
-- clock watches' sleeps again a minute later) and whoever moved is retagged. A record A-Life turned away keeps the sweep
-- due for the next minute. Nothing at all where the plan never ran: the day plan off changes nothing.
function DP.sweep(base)
    if type(base) ~= "table" or not DP.ran[base.id] then return 0 end
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" or type(reg.read) ~= "function" then return 0 end
    local n, left = 0, 0
    for _, r in ipairs(R.residents(base.id)) do
        if type(r.memory.jimmyDay) == "table" and not R.workBlock(r.memory.jimmyDay) then   -- (work blocks: WorkActs.lua's)
            local record = reg.read(r.uid)
            if record ~= nil and reg.update(r.uid, record.revision, function(x) x.memory.jimmyDay = nil end) ~= nil then n = n + 1 else left = left + 1 end
        end
    end
    if left == 0 then DP.ran[base.id] = nil end
    DP.metrics.swept = DP.metrics.swept + n
    if n > 0 then
        Sh.retagChanged(base)
        J.log(string.format("residents: the day plan is off: %d block(s) of the day ended at %s%s", n, tostring(base.id),
            left > 0 and string.format(" (%d left for the next minute)", left) or ""))
    end
    return n
end

return DP
