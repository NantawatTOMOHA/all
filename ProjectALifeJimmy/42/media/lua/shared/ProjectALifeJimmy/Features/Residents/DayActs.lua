-- Residents' day module (docs/daily-life.md, Phase 2): "jimmy_resident_day", an A-Life decision module at priority 11
-- (after your orders at 10, before the post module at 12), asked on the machine running the NPC's AI. With the day plan
-- on (sandbox Residents_DayPlan, off by default) it plays a resident's block of their day (memory.jimmyDay, which the
-- server writes: Residents/DayPlan.lua while the plan is on) with our own acts (Services/Acts.lua): at the block's spot a
-- sleeper sits down and dozes (sit_down -> doze), someone relaxing sits down on the floor (sit_down_relax -> floor_sit),
-- and both get up (wake, the out-phase) when the block ends or moves. A meal (S4) eats for the first half of its block -
-- chips or a can standing, or on the floor, by the block's pick - and then drinks: the same act moved on at half time
-- (A.change, off the floor through the get-up), so nobody stands up and starts again; a meal played afresh in its second
-- half (after a load, or a threat's quiet) drinks straight away. Smoking and reading stand, exercise is push-ups or squats
-- by the pick; each act ends the way the catalogue says (a loop with no out-phase just stops). While an act plays the module holds them in an
-- idle state, "idle_jd_<act>": an "idle_" intent, which A-Life's passive interrupt clears for a threat they see (asleep at
-- home only a close one: QuietSleep.lua; its clear ends our bump, and Acts ends the act as interrupted, with A.quietMs of quiet before anything plays again). A threat
-- A-Life only remembers (Perception.lastKnownFor: whoever shot at them) or crew contact (the mover's inContact) stops
-- the act here at once, with the same quiet. So does the base alarm (memory.jimmyAlarmUntil ahead, R.alarmed; the
-- server raises it when a real threat gathers, BaseAlarm.lua BA.tick): the act ends at once, nothing plays while it
-- lasts, and the quiet runs on from its end, so a sleeper is up and standing at their spot until the alarm and the quiet
-- are over, then plays their block again. Lighter senses while asleep (D.senses): on the doze step (and lying asleep in a
-- bed, once those play) their stanceAwareness is A-Life's "resting" share, 0.45 - how far they notice a hostile player,
-- the one thing A-Life's perception reads it for - with our mark jimmySleepAware beside it; off that step with the mark
-- set (woken, the block over, an alarm, the plan off) both are cleared. Written with A-Life's context.persistMemory, as
-- its own night hold does. A-Life asks this module only when nothing ranked before it answers: through a follow or a wait
-- order its orders module (priority 10) answers every asking, so a sleeper told to follow would keep the doze's senses
-- for the hours of the order. D.wake, once a second, clears both for anyone this machine marked whose doze is over,
-- straight in the record. Not at the spot yet (the post module's own "there", and the retag's
-- garrisonPost on the block's tile): nil, and the post module walks them there - without sitting anyone whose block this
-- module plays (Mover.lua M.dayActsRun). With the option off (or a
-- Creator "Off" for the module) nothing here plays: Phase 1's sitting pose, as before, once an act of ours still on has
-- played its out-phase (here with the option off; the post module's M.endDayAct with the module off for them).
-- Once the out-phase at a block's end is over, the post module doesn't sit them straight back down (D.justUp) before the
-- server's retag and task catch up.
-- Beds (S6, S7; sandbox Residents_Beds, on by default): with it on the module plays every sleep block, the day plan on or
-- off (R.dayBlock). A block with furniture (day.furn: their own bed place, BedAssign.lua) lies in that bed: at the spot
-- the place is worked out here (D.bedPlan: the column of their place across the bed's facing, ActsPlace's P.plan), they
-- walk to where the get-in starts and play it (bed_in_* -> lie_* -> asleep_*); the block's end, a shift change, an alarm,
-- a threat A-Life remembers and a player talking to them (D.talkWake) all get them up through the get-out (wake_* ->
-- bed_out_* -> stood_*), and anything that takes the body (a threat they see, a hit) ends it at once on the tile beside
-- the bed (Acts' unplace), so nobody is left lying. No place for them, no way in, a player at the bed, a bunk's second
-- place, or a walk over D.bedWalkMs: they sit down and doze (sit_down -> doze) where they are. How their body is goes to
-- memory.jimmySleepPose (D.pose: asleep, dozing, lying, rising), which the task line reads (Tasks.lua) so it says Asleep
-- only while they are.
-- A player's shove or hit wakes a sleeper the same way, with D.shoveQuietMs of quiet before the block plays again (D.onHit;
-- a friendly shove isn't held against anyone). Walking into a sleeper never wakes them: the body goes back on its spot and
-- they sleep on (D.onPushed).
-- Multiplayer: the owner plays and stops, the relay tells the others (Acts.lua). The act we play is known by identity
-- (D.playing[uid].ref), never by serial alone: a block starts again at n = 1 whenever the server drops the old one. Any
-- other live act of the module's on the body (one of a block act's entries, D.ids, not a spike test's) is adopted,
-- whatever the day plan says: after a handoff the last owner played it. It carries on as this block's when it is one of
-- the block act's entries on the block's spot; otherwise it's an old block's, and the flow below stops it (the
-- out-phase). An act keeps the id it started from through A.change (a meal changed to drinking is still its eat_can), so
-- a changed act is recognised, adopted and carried on like any other. Registered lazily by the mover (M.sync), so there
-- is no require loop. Every number is in docs/tuning.md ("Daily life (Phase 2: the day plan)").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Mover"
require "ProjectALifeJimmy/Services/Acts"
local J = ProjectALifeJimmy
local R = J.Residents
local M = R.mover

local D = R.dayActs or {}
R.dayActs = D

D.module, D.priority = "jimmy_resident_day", 11
D.cooldownMs = 4000     -- asked again after this while an act holds
D.stopCheckMs = 500     -- ... and after this while its out-phase plays
D.refuseLogMs = 60000   -- a refused play is logged once per this, per resident
D.upHours = 2 / 60      -- game hours after its out-phase at a block's end in which the post module doesn't sit them down
-- A block's act -> the catalogue entry it plays (sleep: sit down, doze; stopped with wake: the spike's test 2; relax: sit
-- down, sit on the floor, up with the same wake; S4: a meal, smoking, reading, exercise). Several entries share a node
-- (the sit-down's, the wake's): acts are told apart by their id.
D.entries = { sleep = "sit_down", relax = "sit_down_relax", meal = "eat_chips", smoke = "smoke", read = "read", exercise = "pushup",
    work = "forage" }
-- A work block (Residents_WorkActs) plays its job's act (day.job), one of them by the block's pick; a job not listed forages.
D.jobEntries = { woodcutter = { "chop" }, carpenter = { "saw" }, branches = { "forage" }, twigs = { "forage" }, stones = { "forage" },
    quartermaster = { "sort" }, farmer = { "forage" } }   -- (the farmer's own acts come with the block's task, below)
-- A work block's task (a woodcutter's felling phase, Residents/Felling.lua) plays its own act in place of the job's:
-- chopping at the tree, bent down gathering the wood, stowing it and planting the young tree.
D.taskEntries = { chop = { "chop" }, gather = { "forage" }, stow = { "forage" }, plant = { "forage" } }
-- An act with variants plays the one the block's pick (0-99, DayPlan) names: pick mod the count, in this order.
D.variants = { meal = { "eat_chips", "eat_can", "sit_down_eat" }, exercise = { "pushup", "squat" } }
-- The farmer's tasks (Residents/Farmer.lua Fa.taskOf, for the plant at their station): watering with the can, the harvest
-- bent low, at the waist or reaching up by the crop (vanilla's harvestPosition), weeds pulled, pests treated and the rest
-- tended by hand.
D.taskEntries.water, D.taskEntries.cure, D.taskEntries.tend = { "water" }, { "forage" }, { "forage" }
D.taskEntries.weed = { "forage" }
D.taskEntries.harvest, D.taskEntries.harvest_mid, D.taskEntries.harvest_high = { "harvest_low" }, { "sort" }, { "harvest_high" }
-- A block with pose = "stand" (a task block: a meal at the store or on a post, docs/schedule.md §2.9 g) plays only these
-- of its variants: never the floor meal.
D.standing = { meal = { "eat_chips", "eat_can" } }
-- An act with a second half: past `at` of its block it moves on to `to` (from the floor through via[step]); played afresh
-- then, it starts there.
D.halves = { meal = { at = 0.5, to = "drink", via = { sit_down_eat = "up_drink", floor_eat = "up_drink" } } }
D.playing = D.playing or {}       -- uid -> { ref (the act itself), n (its serial), act (the block's), spotKey }: the act we play
D.refusedAt = D.refusedAt or {}   -- uid -> ms of the last refusal logged
D.upH = D.upH or {}               -- uid -> world hours when an act we played for them was over (D.justUp)
-- Steps that are some loop's out-phase (wake): an act adopted on one is on its way up already.
D.outSteps = {}
for _, def in pairs(J.Acts.catalogue) do if def.out ~= nil then D.outSteps[def.out] = true end end
-- Every id an act of the block act's can carry (its entry, its variants, its second half's): act -> { id = true }.
D.ids = {}
for act, entry in pairs(D.entries) do
    local set = { [entry] = true }
    for _, id in ipairs(D.variants[act] or {}) do set[id] = true end
    if D.halves[act] then set[D.halves[act].to] = true end
    D.ids[act] = set
end
for _, list in pairs(D.jobEntries) do for _, id in ipairs(list) do D.ids.work[id] = true end end
for _, list in pairs(D.taskEntries) do for _, id in ipairs(list) do D.ids.work[id] = true end end

-- The entries a work block may play: its task's, else its job's, else the default.
function D.workList(day)
    local list = type(day) == "table" and day.task ~= nil and D.taskEntries[day.task] or nil
    return list or D.jobEntries[day.job] or { D.entries.work }
end
D.metrics = D.metrics or { played = 0, stopped = 0, adopted = 0, refused = 0, threat = 0 }
D.metrics.changed = D.metrics.changed or 0
for _, k in ipairs({ "alarm", "senses" }) do D.metrics[k] = D.metrics[k] or 0 end   -- (S5: stops an alarm caused; awareness writes)
-- S5: the steps they're asleep in (the doze; lying asleep in a bed once the bed chains play, S7), and A-Life's awareness
-- level for them (Awareness.levels[D.awareLevel], 0.45: never Awareness.forRole, which answers 1.0 for a crew's first
-- member, and residents keep groupIndex 1 from their crew).
D.sleepSteps = { doze = true, asleep_left = true, asleep_right = true }
D.awareLevel = "resting"
D.marked = D.marked or {}   -- uid -> true: this machine set their sleep mark (D.senses) and hasn't seen it cleared (D.wake)
D.wakeMs = 1000             -- D.wake looks at the marked this often
D.wakeAtMs = D.wakeAtMs or 0
D.metrics.woken = D.metrics.woken or 0   -- (marks D.wake cleared: the module wasn't asked)
-- Beds (S7): the get-ins a sleep block can start with (P.plan picks one by the side and piece they get in from).
D.bedIns = { "bed_in_left", "bed_in_left_foot", "bed_in_right" }
for _, id in ipairs(D.bedIns) do D.ids.sleep[id] = true end
D.bedWalkMs = 30000        -- walking to the bed's side: over this, the doze where they are
D.bedWalkTimeoutMs = 15000 -- one A-Life walk there gives up after this (started again while D.bedWalkMs lasts)
D.bedTolerance = 0.3       -- the walk there counts as arrived within this (A-Life's movement)
D.bedArrive = 0.6          -- ... and the get-in plays within this of where it starts
D.bedPlayerTiles = 1.5     -- a player this close to where the get-in starts, or to the bed's lying spot: the doze
D.bedReach = 3.5           -- an adopted act on a bed carries on as the block's within this of the block's spot
D.approach = D.approach or {}   -- uid -> { n, key, plan, untilMs, floor (why the doze), done }: the walk to their bed
for _, k in ipairs({ "beds", "floor", "talk", "posed" }) do D.metrics[k] = D.metrics[k] or 0 end
-- How the body is on each step of a sleep block's act (memory.jimmySleepPose, R.sleepPose): asleep in bed, dozing, getting
-- into bed or lying awake, getting up. Any other step (the sit-down) reports nothing.
D.poseOfStep = { doze = "dozing", wake = "rising" }
for _, side in ipairs({ "left", "right" }) do
    D.poseOfStep["asleep_" .. side] = "asleep"
    D.poseOfStep["lie_" .. side] = "lying"
    D.poseOfStep["wake_" .. side] = "rising"
    D.poseOfStep["bed_out_" .. side] = "rising"
    D.poseOfStep["stood_" .. side] = "rising"
end
for _, id in ipairs(D.bedIns) do D.poseOfStep[id] = "lying" end
D.posed = D.posed or {}   -- uid -> true: this machine wrote their sleep pose and hasn't seen it cleared (D.unpose)
-- Why a sleep block isn't lying down (D.note): uid -> { block (n and spot), why, seen = { [reason] = true } }. Each reason
-- is logged once per resident per block, so a night's log says what held each sleeper up without repeating it.
D.why = D.why or {}
D.askedAt = D.askedAt or {}   -- uid -> ms the module was last asked for them (D.watch: A-Life asking another module instead)
D.watchMs = 10000             -- D.watch looks at this machine's sleepers this often ...
D.unaskedMs = 20000           -- ... and notes one whose block the module hasn't been asked about for this long
D.watchAtMs = D.watchAtMs or 0
D.metrics.stranded = D.metrics.stranded or 0   -- (sleep blocks played away from a spot the post module gave up on)

function D.active()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    return type(registry) == "table" and type(registry.modules) == "table" and registry.modules[D.module] ~= nil
end

function D.register()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.register) ~= "function" or D.active() then return false end
    return J.registerModule({ id = D.module, kind = "upkeep", priority = D.priority, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_ResidentDay"), summary = J.t("IGUI_ALJ_Module_ResidentDayHelp"),
        evaluate = function(actor, shell, context) return D.evaluate(actor, shell, context) end })
end

-- Hold them idle (an "idle_" intent: A-Life's passive interrupt clears it for a threat they see).
function D.hold(actor, context, now, intent, ms)
    if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", intent) end
    return { kind = "idle", intent = intent, cooldownUntilMs = now + ms }
end

-- Is this an act the day module plays: one of a block act's entries (D.ids), not a spike test's (act.test, which the
-- relay carries)?
function D.ours(act)
    if type(act) ~= "table" or act.test ~= nil then return false end
    for _, set in pairs(D.ids) do if set[act.id] then return true end end
    return false
end

-- Is it one of this block act's own (any variant, either half)?
function D.isFor(act, dayAct)
    local set = dayAct ~= nil and D.ids[dayAct] or nil
    return type(act) == "table" and set ~= nil and set[act.id] == true
end

-- Is it this block's own: one of its act's, and for a work block one of its task's or job's (a woodcutter turned carpenter
-- on the same spot stops chopping, and so does one whose tree fell and who gathers its wood now)?
function D.isForDay(act, day)
    if type(day) ~= "table" or not D.isFor(act, day.act) then return false end
    if day.act ~= "work" then return true end
    for _, id in ipairs(D.workList(day)) do if act.id == id then return true end end
    return false
end

-- The tile a block faces as a key (D.playing's faceKey: a new one turns the act), or nil.
function D.faceKey(day)
    return type(day) == "table" and type(day.face) == "table" and M.spotKey(day.face) or nil
end

-- The way a work block faces its work (day.face) from where they stand, or nil.
function D.faceFor(day, here)
    if type(day) ~= "table" or type(day.face) ~= "table" or type(here) ~= "table" then return nil end
    return J.Acts.facingToward(math.floor(tonumber(day.face.x) or 0) - math.floor(here.x), math.floor(tonumber(day.face.y) or 0) - math.floor(here.y))
end

-- Past the block's second-half mark (D.halves) at world hours `hours`?
function D.pastHalf(day, hours)
    local h = type(day) == "table" and D.halves[day.act] or nil
    local since, untilH = tonumber(day and day.since), tonumber(day and day.untilH)
    if h == nil or since == nil or untilH == nil then return false end
    return (tonumber(hours) or J.worldHours()) >= since + (untilH - since) * h.at
end

-- Is this step one of the second half's (drinking, or the get-up into it)?
function D.secondHalf(dayAct, step)
    local h = D.halves[dayAct]
    if h == nil or step == nil then return false end
    if step == h.to then return true end
    for _, id in pairs(h.via) do if id == step then return true end end
    return false
end

-- The entry to play for this block now: its second half's once past the mark, else the variant its pick names (a
-- standing block's from D.standing), else the act's one entry.
function D.entryFor(day, hours)
    if day.act == "work" then
        local list = D.workList(day)
        return list[J.mod(math.floor(tonumber(day.pick) or 0), #list) + 1]
    end
    if D.halves[day.act] ~= nil and D.pastHalf(day, hours) then return D.halves[day.act].to end
    local list = D.variants[day.act]
    if day.pose == "stand" and D.standing[day.act] ~= nil then list = D.standing[day.act] end
    if list ~= nil and #list > 0 then return list[J.mod(math.floor(tonumber(day.pick) or 0), #list) + 1] end
    return D.entries[day.act]
end

-- Half time: the act moves on to its second half, the same act (A.change; from the floor through the get-up). Once: a
-- step of the second half is left as it is. true when it changed.
function D.switch(shell, act, day, hours)
    local h = D.halves[day.act]
    if h == nil or type(act) ~= "table" or D.secondHalf(day.act, act.step) or not D.pastHalf(day, hours) then return false end
    local ok = J.Acts.change(shell, h.via[act.step] or h.to, { how = "half time of the " .. tostring(day.act) })
    if ok then D.metrics.changed = D.metrics.changed + 1 end
    return ok == true
end

-- Where the body is, or nil.
local function shellAt(shell)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if not tonumber(x) or not tonumber(y) then return nil end
    return { x = x, y = y, z = z }
end

-- On the block's spot: within the post module's near of the tile's centre, on its floor.
local function onSpot(here, spot)
    if type(here) ~= "table" or type(spot) ~= "table" or tonumber(spot.x) == nil or tonumber(spot.y) == nil then return false end
    local cx, cy = math.floor(spot.x) + 0.5, math.floor(spot.y) + 0.5
    return J.floorOf(here.z) == math.floor(tonumber(spot.z) or 0) and (here.x - cx) ^ 2 + (here.y - cy) ^ 2 <= M.near * M.near
end

-- The act of ours on this body, or nil: the one D.playing holds (the same act: a stale entry from before a handoff and
-- back never claims the act on now, nor keeps it from being adopted). Any other act of the module's is adopted: as this
-- block's when it's one of the block act's entries (any variant, a changed one too) and they're on its spot, else as an
-- old block's (no act, no spot: evaluate stops it).
function D.mine(uid, shell, day)
    local act = shell ~= nil and J.Acts.live[shell] or nil
    local p = D.playing[uid]
    if act ~= nil and p ~= nil and p.ref == act then return act end
    D.playing[uid] = nil
    if not D.ours(act) then return nil end
    local current = type(day) == "table" and D.isForDay(act, day) and (onSpot(shellAt(shell), day.spot) or D.nearSpot(act, day.spot))
    D.playing[uid] = { ref = act, n = act.n, act = current and day.act or nil, spotKey = current and M.spotKey(day.spot) or nil,
        job = current and day.job or nil, task = current and day.task or nil, faceKey = current and D.faceKey(day) or nil }
    if current and act.faceDir == nil then act.faceDir = D.faceFor(day, shellAt(shell)) end   -- (the last owner's facing isn't relayed)
    D.metrics.adopted = D.metrics.adopted + 1
    J.log(string.format("residents: day - %s's %s (serial %s, step %s) is ours here now: %s", tostring(uid), tostring(act.id), tostring(act.n),
        tostring(act.step), current and "carries on (the block's own)" or "an old block's, stopped"))
    return act
end

-- An act on a bed within D.bedReach of the block's spot (the body lies on the bed, beside which the spot is).
function D.nearSpot(act, spot)
    local p = type(act) == "table" and act.placed or nil
    if p == nil or p.bed == nil or type(spot) ~= "table" or tonumber(spot.x) == nil or tonumber(p.x) == nil then return false end
    if J.floorOf(p.z) ~= math.floor(tonumber(spot.z) or 0) then return false end
    return (p.x - (math.floor(spot.x) + 0.5)) ^ 2 + (p.y - (math.floor(spot.y) + 0.5)) ^ 2 <= D.bedReach * D.bedReach
end

-- Lying on a bed (an act placed on one): its stops play the get-out.
function D.inBed(act) return type(act) == "table" and act.placed ~= nil and act.placed.bed ~= nil end

-- Up a moment ago from an act we played for them (within D.upHours game hours): the post module doesn't sit them down
-- yet (at a block's end the server drops the block and retags them on its next game minute, and their task follows).
function D.justUp(uid, hours)
    local h = uid ~= nil and D.upH[uid] or nil
    if h == nil then return false end
    hours = tonumber(hours) or J.worldHours()
    if hours >= h and hours - h < D.upHours then return true end
    D.upH[uid] = nil
    return false
end

-- A threat A-Life only remembers (whoever shot at them, out of sight) or their crew in contact with an enemy.
function D.threat(actor, now)
    local perception = ProjectALife and ProjectALife.Perception
    if perception and type(perception.lastKnownFor) == "function" then
        local ok, last = pcall(perception.lastKnownFor, actor, now)
        if ok and last ~= nil then return true end
    end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    return M.inContact(memory.groupId, now) == true
end

-- At the block's spot: the post module would hold them there (its own arrive / near, same room or a clear line), and
-- their garrisonPost is on the block's tile (a new block whose retag hasn't come yet never plays at the old spot).
-- Returns that, and the post module's key for the hold.
function D.atSpot(actor, here, day, now)
    local order, key = M.wanted(actor, here, now, M.applied[actor.uid])
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local post, s = memory.garrisonPost, day.spot
    local at = order ~= nil and order.kind == "hold" and type(post) == "table" and tonumber(post.x) ~= nil and tonumber(post.y) ~= nil
        and math.floor(post.x) == math.floor(s.x) and math.floor(post.y) == math.floor(s.y)
        and math.floor(tonumber(post.z) or 0) == math.floor(tonumber(s.z) or 0)
    return at == true, key
end

local function validSpot(day)
    local s = type(day) == "table" and day.spot or nil
    return type(s) == "table" and tonumber(s.x) ~= nil and tonumber(s.y) ~= nil
end

-- A-Life's share of their sight while asleep (Awareness.levels.resting), or nil when A-Life has none.
function D.sleepShare()
    local awareness = ProjectALife and ProjectALife.Awareness
    local levels = type(awareness) == "table" and type(awareness.levels) == "table" and awareness.levels or nil
    return levels and tonumber(levels[D.awareLevel]) or nil
end

-- Lighter senses while asleep, after each decision: on a sleep step of the act we play for them, stanceAwareness is
-- A-Life's resting share with our mark beside it; anywhere else with the mark set, both go. The mark says the value is
-- ours: A-Life's own stances write the field too (a camp, a night shelter), so a value there without our mark is never
-- written over nor cleared. A write only when something changes. true when it wrote.
function D.senses(actor, shell, context)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil or actor.uid == nil then return false end
    local p = D.playing[actor.uid]
    local marked = memory.jimmySleepAware == true
    if p == nil and not marked then return false end
    local persist = type(context) == "table" and type(context.persistMemory) == "function" and context.persistMemory or nil
    if persist == nil then return false end
    local live = J.Acts ~= nil and shell ~= nil and J.Acts.live[shell] or nil
    local act = p ~= nil and live ~= nil and live == p.ref and live or nil
    local asleep = act ~= nil and not act.stopping and D.sleepSteps[act.step] == true
    if asleep then
        local share = D.sleepShare()
        if share == nil or (marked and tonumber(memory.stanceAwareness) == share) then return false end
        if not marked and memory.stanceAwareness ~= nil then return false end   -- (A-Life's own: left as it is)
        pcall(persist, actor, "stanceAwareness", share)
        pcall(persist, actor, "jimmySleepAware", true)
        D.marked[actor.uid] = true
    elseif marked then
        pcall(persist, actor, "stanceAwareness", nil)
        pcall(persist, actor, "jimmySleepAware", nil)
        D.marked[actor.uid] = nil
    else
        return false
    end
    D.metrics.senses = D.metrics.senses + 1
    return true
end

-- Still on a sleep step of the act we play for them (whichever body it's on)?
function D.asleep(uid)
    local p = D.playing[uid]
    local ref = p ~= nil and p.ref or nil
    if type(ref) ~= "table" or ref.stopping or D.sleepSteps[ref.step] ~= true then return false end
    for _, act in pairs(J.Acts and J.Acts.live or {}) do if act == ref then return true end end
    return false
end

-- The doze over with nobody asking the module (D.senses runs only when A-Life asks it: its orders module answers first
-- through a follow or a wait order, and a fight comes before every module): for whoever this machine marked and still
-- runs (in single player also once they're stored), off the doze, the mark and the awareness go here - straight in the record, as A-Life's persistMemory writes
-- them (decisions read the record afresh each time; in MP the owner's report carries it to the server, where
-- jimmySleepAware is a client key). A write A-Life's revision check turns away is tried again the next time. Returns
-- how many it cleared.
function D.wake(now)
    if J.isEmpty(D.marked) then return 0 end
    local reg = ProjectALife and ProjectALife.ActorRegistry
    if reg == nil or type(reg.read) ~= "function" or type(reg.updateTransient) ~= "function" then return 0 end
    local runs = {}
    for _, uid in ipairs(J.aiUids()) do runs[uid] = true end
    local n = 0
    for uid in pairs(D.marked) do
        if not runs[uid] and J.isMultiplayerClient() then
            D.marked[uid] = nil   -- (another machine runs them now: its module clears the mark when it's asked)
        elseif not D.asleep(uid) then
            local record = reg.read(uid)
            local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
            if memory == nil or memory.jimmySleepAware ~= true then
                D.marked[uid] = nil
            elseif reg.updateTransient(uid, record.revision, function(r)
                r.memory.stanceAwareness, r.memory.jimmySleepAware = nil, nil
            end) ~= nil then
                D.marked[uid] = nil
                n = n + 1
            end
        end
    end
    D.metrics.woken = D.metrics.woken + n
    return n
end

-- ---------------------------------------------------------------- beds
-- Is a player within reach of (x, y) on floor z (this machine's players: the splitscreen ones, everyone online in MP)?
function D.playerNear(x, y, z, reach)
    local seen, found = {}, false
    local function near(p)
        if found or p == nil or seen[p] then return end
        seen[p] = true
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        local _, pz = J.call(p, "getZ")
        if tonumber(px) ~= nil and J.floorOf(pz) == z and (px - x) ^ 2 + (py - y) ^ 2 <= reach * reach then found = true end
    end
    if type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local ok, p = pcall(getSpecificPlayer, i)
            if ok then near(p) end
        end
    end
    if J.isMultiplayer() and type(getOnlinePlayers) == "function" then
        local ok, list = pcall(getOnlinePlayers)
        local _, size = J.call(ok and list or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local _, p = J.call(list, "get", i)
            near(p)
        end
    end
    return found
end

-- How to lie in the block's bed place (day.furn): its piece of the bed across its facing as this machine reads it (place
-- k in the k-th, Beds.lua Bd.slots), and P.plan for that piece (the get-in for the side free to stand on, the lying
-- spot, where to walk). nil and why: no furniture, no piece for the place (a bunk's second), or P.plan's reason.
function D.bedPlan(day)
    local furn = type(day) == "table" and day.furn or nil
    local P, Bd, A = J.ActsPlace, R.bedGroups, J.Acts
    if type(furn) ~= "table" or furn.kind ~= "bed" or tonumber(furn.x) == nil or tonumber(furn.y) == nil then return nil, "no_place" end
    if P == nil or Bd == nil or type(P.plan) ~= "function" then return nil, "no_placement" end
    local z = math.floor(tonumber(furn.z) or 0)
    local facing = A.facingAt(furn.x, furn.y, z, "bed")
    local tiles = type(furn.tiles) == "table" and #furn.tiles > 0 and furn.tiles or { { x = furn.x, y = furn.y } }
    local cols = Bd.slots(tiles, facing or "S")
    local col = cols[math.max(1, math.floor(tonumber(furn.place) or 1))]
    if col == nil or col[1] == nil then return nil, "no_column" end
    return P.plan("bed", col[1], z, "left")
end

-- The block's bed, on the machine running them, once they're at its spot: "state" and A-Life's movement (walking to where
-- the get-in starts), "play" and the plan (there: play its get-in), or "floor" (the doze instead, and why is kept for the
-- block). Worked out once per block (its serial and spot).
function D.toBed(actor, shell, context, day, here, now, key)
    local uid = actor.uid
    local ap = D.approach[uid]
    if ap == nil or ap.n ~= day.n or ap.key ~= key then
        local plan, why = D.bedPlan(day)
        ap = { n = day.n, key = key, plan = plan, untilMs = now + D.bedWalkMs, floor = plan == nil and tostring(why or "no_plan") or nil }
        D.approach[uid] = ap
    end
    local function floor(why)
        if ap.floor == nil then
            ap.floor = why
            D.metrics.floor = D.metrics.floor + 1
            J.log(string.format("residents: day - %s (%s) dozes instead of lying in their bed: %s", J.nameOf(actor, tostring(uid)), tostring(uid), tostring(why)))
        end
        return "floor"
    end
    if ap.floor ~= nil then
        if not ap.logged then
            ap.logged = true
            D.metrics.floor = D.metrics.floor + 1
            J.log(string.format("residents: day - %s (%s) dozes instead of lying in their bed: %s", J.nameOf(actor, tostring(uid)), tostring(uid), tostring(ap.floor)))
        end
        return "floor"
    end
    local plan = ap.plan
    local w, spot = plan.walkTo, plan.place
    local z = J.floorOf(here.z)
    if D.playerNear(w.x, w.y, z, D.bedPlayerTiles) or D.playerNear(spot.x, spot.y, z, D.bedPlayerTiles) then return floor("a player is at the bed") end
    if (here.x - w.x) ^ 2 + (here.y - w.y) ^ 2 > D.bedArrive * D.bedArrive then
        if now >= ap.untilMs then return floor(string.format("the walk to the bed took over %.0f s", D.bedWalkMs / 1000)) end
        if context ~= nil and type(context.startMovement) == "function" then
            local ok, state = pcall(context.startMovement, actor, shell, { x = w.x, y = w.y, z = w.z or z }, "jd_bed",
                { timeoutMs = D.bedWalkTimeoutMs, tolerance = D.bedTolerance })
            if ok and state ~= nil then return "state", state end
        end
        return "state", D.hold(actor, context, now, "idle_jd_bed", D.stopCheckMs)
    end
    return "play", plan
end

-- A player talking to a sleeper of ours (A-Life's talk hold, memory.talkHoldPlayerKey until talkHoldUntilMs: the module
-- isn't asked while it lasts): up, through the get-out or the doze's stand-up. Each D.wakeMs from D.onTick. Returns how
-- many it got up.
function D.talkWake(now)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local read = reg and (type(reg.peek) == "function" and reg.peek or reg.read) or nil
    if type(read) ~= "function" then return 0 end
    local n = 0
    for shell, act in pairs(J.Acts.live) do
        local p = act.uid ~= nil and D.playing[act.uid] or nil
        if p ~= nil and p.ref == act and p.act == "sleep" and not act.stopping and not act.remote then
            local ok, record = pcall(read, act.uid)
            local m = ok and type(record) == "table" and type(record.memory) == "table" and record.memory or nil
            if m ~= nil and m.talkHoldPlayerKey ~= nil and (tonumber(m.talkHoldUntilMs) or 0) > now then
                J.Acts.stop(shell, "talked to")
                D.approach[act.uid] = nil
                D.metrics.talk = D.metrics.talk + 1
                n = n + 1
            end
        end
    end
    return n
end

-- ---------------------------------------------------------------- a shove wakes them, a push doesn't
-- A player's blow on a sleeper of ours (a shove above all: OnHitZombie, on the hitter's machine) gets them up like a talk:
-- the out-phase when there is one (wake_* -> bed_out_* off a bed, the doze's wake), else at once on the tile beside the bed with
-- every flag back (Acts' unplace), and D.shoveQuietMs of quiet before the block plays again (back to bed, if it's still
-- their sleep). A blow's out-phase rides out A-Life's hit cleanup, which would otherwise let go of our bump within a frame
-- (Acts' holdThroughHit). A shove also emits "sleeperShoved" { uid, key, player }, so friendly fire forgives it without
-- counting it. When another machine runs them (MP) the hitter's client tells the server (command "dayShoved"), which
-- emits the same there for a shove on an NPC whose owner last said it plays a sleep act (before A-Life's own report of the
-- hit: our OnHitZombie handler is added when this file loads, A-Life's when its client fence registers), at most once a
-- D.shoveReportMs per NPC, and passes it on to the client running them.
-- A push that moved the body (Acts' "actPushed": anyone walking into them, a player included) wakes nobody: the body goes
-- back where it was (Acts already puts it back on a bed; dozing on the floor it's put back here) and they sleep on.
D.shoveQuietMs = 30000
D.shoveReach = 3   -- the server passes a shove on only from a player this close to the NPC
D.shoveReportMs = 1000
D.shoveReported = D.shoveReported or {}   -- uid -> ms of the last report taken (server)
D.metrics.shoved = D.metrics.shoved or 0
D.metrics.heldPush = D.metrics.heldPush or 0

-- One of a sleep block's acts (the doze, a get-in, the bed chain), on any machine (the relay's copy too).
function D.sleepAct(act) return type(act) == "table" and act.test == nil and D.isFor(act, "sleep") end

-- Was this blow a shove? A-Life's own reading (AIFence's hit handler): isDoShove, else bare hands.
function D.isShove(attacker, weapon)
    local ok, doShove = J.call(attacker, "isDoShove")
    if doShove == true then return true end
    if weapon == nil then return not ok end
    local _, t = J.call(weapon, "getFullType")
    return tostring(t) == "Base.BareHands"
end

-- Up and quiet for a while (the machine running them). true when it acted.
function D.shoveWake(shell, act, now, why)
    local A = J.Acts
    if shell == nil or act == nil or act.remote or A.live[shell] ~= act then return false end
    now = now or J.nowMs()
    if act.uid ~= nil then
        A.quietUntil[act.uid] = math.max(A.quietUntil[act.uid] or 0, now + D.shoveQuietMs)
        D.approach[act.uid] = nil
    end
    if not act.stopping then A.stop(shell, why or "shoved") end
    D.metrics.shoved = D.metrics.shoved + 1
    J.log(string.format("residents: day - %s woke: %s (step %s)", tostring(act.uid), tostring(why or "shoved"), tostring(act.step)))
    return true
end

-- OnHitZombie(zombie, attacker, bodyPart, weapon) on this machine.
function D.onHit(shell, attacker, _, weapon, now)
    local A = J.Acts
    local act = shell ~= nil and A ~= nil and A.live[shell] or nil
    if not D.sleepAct(act) or act.uid == nil or not J.isa(attacker, "IsoPlayer") then return false end
    local okL, isLocal = J.call(attacker, "isLocalPlayer")
    if okL and isLocal == false then return false end
    local shove = D.isShove(attacker, weapon)
    if shove then J.emit("sleeperShoved", { uid = act.uid, key = J.playerKey(attacker), player = attacker }) end
    if not act.remote then
        local woke = D.shoveWake(shell, act, now, shove and "shoved by a player" or "hit by a player")
        if woke then A.holdThroughHit(shell, now) end
        return woke
    end
    if J.isMultiplayerClient() and type(sendClientCommand) == "function" then
        local _, onlineId = J.call(shell, "getOnlineID")
        pcall(sendClientCommand, J.MODULE, "dayShoved", { uid = act.uid, shove = shove == true, onlineId = tonumber(onlineId) })
    end
    return false
end

-- Acts' "actPushed": the body moved off its place (or from where the doze began). A sleeper stays put and sleeps on: on a
-- bed Acts has already put the body back; on the floor it goes back to where it sat (and the doze's anchor with it). true
-- when it was a sleeper's push held.
function D.onPushed(e)
    local act = type(e) == "table" and e.act or nil
    if not D.sleepAct(act) or act.remote or act.stopping then return false end
    local fx, fy = tonumber(e.fromX), tonumber(e.fromY)
    if act.placed == nil and fx ~= nil and fy ~= nil and e.shell ~= nil then
        J.Acts.snap(e.shell, fx, fy, tonumber(e.z))
        act.anchor = { x = fx, y = fy }
    end
    D.metrics.heldPush = D.metrics.heldPush + 1
    act.heldPushes = (act.heldPushes or 0) + 1
    if act.heldPushes == 1 then   -- (once an act: someone leaning on a dozer pushes them every tick; Acts notes each)
        J.log(string.format("residents: day - %s pushed in their sleep: kept asleep, back on the spot (step %s)", tostring(act.uid), tostring(act.step)))
    end
    return true
end

-- Server: a client's "dayShoved" (it hit a sleeper another machine runs). Emitted here for a shove on an NPC whose owner
-- last relayed a sleep act (Acts' lastRelayed), and passed on to the client running them (which checks for itself). true
-- when passed on.
function D.onShoveReport(player, args, now)
    if player == nil or type(args) ~= "table" or type(args.uid) ~= "string" or #args.uid > 64 then return false end
    now = now or J.nowMs()
    local last = D.shoveReported[args.uid]
    if last ~= nil and now >= last and now - last < D.shoveReportMs then return false end
    local shell = J.shellOf(args.uid)
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    if tonumber(sx) == nil or tonumber(px) == nil or (sx - px) ^ 2 + (sy - py) ^ 2 > D.shoveReach * D.shoveReach then return false end
    D.shoveReported[args.uid] = now
    local relayed = J.Acts and J.Acts.lastRelayed[args.uid] or nil
    local sleeping = type(relayed) == "table" and relayed.test == nil and D.sleepAct({ id = relayed.id })
    if args.shove == true and sleeping then J.emit("sleeperShoved", { uid = args.uid, key = J.playerKey(player), player = player }) end
    local owner = J.Acts and J.Acts.ownerOf(args.uid) or nil
    if owner == nil then return false end
    J.reply(owner, "dayShoved", { uid = args.uid, shove = args.shove == true })
    return true
end

-- The client running them, told by the server.
function D.onShoveTold(args, now)
    local A = J.Acts
    if type(args) ~= "table" or type(args.uid) ~= "string" or A == nil then return false end
    local shell = J.shellOf(args.uid)
    local act = shell ~= nil and A.live[shell] or nil
    if not D.sleepAct(act) or act.remote then return false end
    return D.shoveWake(shell, act, now, (args.shove == true and "shoved" or "hit") .. " by a player (the server says)")
end

J.command("dayShoved", function(player, args) D.onShoveReport(player, args) end)
J.on("actPushed", function(e) D.onPushed(e) end)

-- ---------------------------------------------------------------- how the sleeper is (the task line)
-- Their sleep pose now (R.sleepPoses), from the act we play for them: nil unless it's a sleep block's.
function D.poseNow(uid)
    local p = D.playing[uid]
    local ref = p ~= nil and p.ref or nil
    if type(ref) ~= "table" or not D.isFor(ref, "sleep") then return nil end
    for _, act in pairs(J.Acts and J.Acts.live or {}) do
        if act == ref then return D.poseOfStep[ref.step] end
    end
    return nil
end

-- After each decision: memory.jimmySleepPose as the act we play for them has it (one write when it changes, with
-- A-Life's persistMemory, as D.senses writes). true when it wrote.
function D.pose(actor, context)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil or actor.uid == nil then return false end
    local want = D.poseNow(actor.uid)
    if memory.jimmySleepPose == want then return false end
    local persist = type(context) == "table" and type(context.persistMemory) == "function" and context.persistMemory or nil
    if persist == nil then return false end
    pcall(persist, actor, "jimmySleepPose", want)
    D.posed[actor.uid] = want ~= nil or nil
    D.metrics.posed = D.metrics.posed + 1
    return true
end

-- The pose of someone this machine posed whose act moved on with nobody asking the module (a talk, an order, a fight: the
-- module isn't asked then): written straight in the record, as D.wake writes. Returns how many it changed.
function D.unpose(now)
    if J.isEmpty(D.posed) then return 0 end
    local reg = ProjectALife and ProjectALife.ActorRegistry
    if reg == nil or type(reg.read) ~= "function" or type(reg.updateTransient) ~= "function" then return 0 end
    local runs = {}
    for _, uid in ipairs(J.aiUids()) do runs[uid] = true end
    local n = 0
    for uid in pairs(D.posed) do
        if not runs[uid] and J.isMultiplayerClient() then
            D.posed[uid] = nil
        else
            local want = D.poseNow(uid)
            local record = reg.read(uid)
            local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
            if memory == nil then
                D.posed[uid] = nil
            elseif memory.jimmySleepPose ~= want and reg.updateTransient(uid, record.revision, function(r) r.memory.jimmySleepPose = want end) ~= nil then
                n = n + 1
                if want == nil then D.posed[uid] = nil end
            elseif memory.jimmySleepPose == nil and want == nil then
                D.posed[uid] = nil
            end
        end
    end
    return n
end

-- ---------------------------------------------------------------- why a sleeper isn't in bed (the log)
-- The block's key for D.why: its serial and spot.
function D.blockKey(day)
    return tostring(type(day) == "table" and day.n or "?") .. "@" .. (validSpot(day) and M.spotKey(day.spot) or "?")
end

-- A sleep block's reason for not lying down (or what it plays): logged once per resident, block and reason, and kept as
-- the latest (D.why, read by the release check). Only sleep blocks: the day plan's other blocks aren't asked about.
function D.note(actor, day, why)
    if type(actor) ~= "table" or actor.uid == nil or type(day) ~= "table" or day.act ~= "sleep" then return false end
    local uid, block = actor.uid, D.blockKey(day)
    local w = D.why[uid]
    if w == nil or w.block ~= block then
        w = { block = block, seen = {} }
        D.why[uid] = w
    end
    w.why = why
    local reason = string.match(tostring(why), "^[^:(]+") or tostring(why)
    if w.seen[reason] then return false end
    w.seen[reason] = true
    J.log(string.format("residents: day - %s (%s), sleep block %s: %s", J.nameOf(actor, tostring(uid)), tostring(uid), block, tostring(why)))
    return true
end

-- The post module gave up on the block's spot for now (M.noteUnreachable: A-Life couldn't reach it or the tile tried
-- for it): nobody will walk them there for a while.
function D.stranded(uid, day, now)
    local g = uid ~= nil and M.givenUp[uid] or nil
    return type(g) == "table" and validSpot(day) and g.key == M.spotKey(day.spot) and now < (tonumber(g.untilMs) or 0)
end

-- Where they stand will do to lie down when their spot is given up on (D.stranded): indoors, off a staircase's steps and
-- off either side of a door or doorway (where every other resident's walk through it ends). Anywhere else the post
-- module keeps them: outdoors it walks them indoors to wait (M.shelterFor), and a sleeper on the steps or in a doorway
-- would block the way for the rest. Returns false and why, or true (also when the square isn't loaded: can't tell).
function D.restHere(here)
    if M.outdoors(here) then return false, "outdoors" end
    if M.onStairs(here) then return false, "on a staircase" end
    local okCell, cell = pcall(getCell)
    if okCell and cell ~= nil and M.byDoor(cell, math.floor(here.x), math.floor(here.y), J.floorOf(here.z), {}) then
        return false, "in a doorway"
    end
    return true
end

-- How far they are from the block's spot, for the log ("?" when either is unknown).
local function spotGap(here, spot)
    if type(here) ~= "table" or type(spot) ~= "table" or tonumber(spot.x) == nil then return "?" end
    return string.format("%.1f", math.sqrt((here.x - (math.floor(spot.x) + 0.5)) ^ 2 + (here.y - (math.floor(spot.y) + 0.5)) ^ 2))
end

-- Each D.watchMs: anyone this machine runs in a sleep block the module plays whom A-Life hasn't asked the module about
-- for D.unaskedMs (a module ranked before it answers every time: a fight, an order, a talk) is noted with what A-Life has
-- them doing (the record's activity and intent, an order's kind). Returns how many it noted.
function D.watch(now)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local read = reg and (type(reg.peek) == "function" and reg.peek or reg.read) or nil
    if type(read) ~= "function" then return 0 end
    local decisions = ProjectALife.DecisionLoop
    local orders = decisions and type(decisions.orders) == "table" and decisions.orders or {}
    local n = 0
    for _, uid in ipairs(J.aiUids()) do
        local ok, record = pcall(read, uid)
        local day = ok and type(record) == "table" and record.lifecycle == "active" and R.residentOf(record) ~= nil and R.dayBlock(record) or nil
        if day ~= nil and day.act == "sleep" then
            local asked = D.askedAt[uid]
            if asked == nil then
                D.askedAt[uid] = now   -- (first seen: the clock starts here)
            elseif now - asked >= D.unaskedMs then
                local order = orders[uid]
                if D.note(record, day, string.format("not asked (A-Life runs another module first for %d s): doing %s/%s%s",
                    math.floor((now - asked) / 1000), tostring(record.activity), tostring(record.intent),
                    type(order) == "table" and (", order " .. tostring(order.kind)) or "")) then n = n + 1 end
            end
        else
            D.askedAt[uid] = nil
        end
    end
    return n
end

-- What A-Life asks: the decision (D.decide), then their senses for the step they're left in.
function D.evaluate(actor, shell, context)
    local result = D.decide(actor, shell, context)
    D.senses(actor, shell, context)
    D.pose(actor, context)
    return result
end

function D.decide(actor, shell, context)
    local A = J.Acts
    if not J.enabled("residents") or type(actor) ~= "table" or actor.uid == nil or A == nil or shell == nil then return nil end
    local uid = actor.uid
    local now = (context and context.now) or J.nowMs()
    D.askedAt[uid] = now
    local held = D.playing[uid]
    if held ~= nil and A.live[shell] ~= held.ref then   -- (its act is over, or another is on: a handoff and back)
        if A.live[shell] == nil then D.upH[uid] = J.worldHours() end
        D.playing[uid] = nil
    end
    -- (the block the module plays: any with the day plan on, a sleep block with beds on - R.dayBlock)
    local day = R.residentOf(actor) ~= nil and R.dayBlock(actor) or nil
    if day == nil and R.residentOf(actor) ~= nil then
        local live = R.liveDay(actor)
        if live ~= nil and live.act == "sleep" then D.note(actor, live, "beds and the day plan both off: A-Life's sitting pose (Phase 1)") end
    end
    -- (none, or not a resident, with no act of the module's on them: nothing to stop or play - Phase 1 untouched, and
    -- A-Life's other NPCs, whose chains all list this module, cost nothing here)
    if D.playing[uid] == nil and day == nil and not D.ours(A.live[shell]) then return nil end
    if day ~= nil and not validSpot(day) then
        D.note(actor, day, "the block has no spot")
        day = nil
    end
    local mine = D.mine(uid, shell, day)
    -- (an adopted act can be in its out-phase already: the last owner started it)
    if mine and (mine.stopping or D.outSteps[mine.step]) then return D.hold(actor, context, now, "idle_jd_out", D.stopCheckMs) end
    if A.live[shell] and not mine then   -- a spike test's, or someone else's
        D.note(actor, day, "another act is on the body: " .. tostring(A.live[shell].id))
        return nil
    end
    if A.bodyDown(shell) then
        D.note(actor, day, "the body is down")
        return nil
    end
    -- (the base alarm: every act ends at once, as for a threat, and the quiet runs on from its end)
    local alarm = R.residentOf(actor) ~= nil and R.alarmed(actor)
    local threat = not alarm and D.threat(actor, now)
    if alarm or threat then
        D.note(actor, day, alarm and string.format("the base alarm is up (until %.2f, now %.2f): up and standing", tonumber(actor.memory.jimmyAlarmUntil) or -1,
            J.worldHours()) or "a threat: one A-Life remembers or their crew in contact with an enemy")
        if mine then
            -- (in bed: up through the get-out, a few seconds; anything else at once)
            A.stop(shell, alarm and "alarm" or "threat", { immediate = not D.inBed(mine) })
            D.metrics.stopped = D.metrics.stopped + 1
            if alarm then D.metrics.alarm = D.metrics.alarm + 1 else D.metrics.threat = D.metrics.threat + 1 end
        end
        A.quietUntil[uid] = now + A.quietMs
        D.approach[uid] = nil
        if A.live[shell] and A.live[shell].stopping then return D.hold(actor, context, now, "idle_jd_out", D.stopCheckMs) end
        D.playing[uid] = nil
        return nil
    end
    if day == nil or D.entries[day.act] == nil then
        D.approach[uid] = nil
        if mine then
            A.stop(shell, "block over")
            D.metrics.stopped = D.metrics.stopped + 1
        end
        if A.live[shell] and A.live[shell].stopping then return D.hold(actor, context, now, "idle_jd_out", D.stopCheckMs) end
        if mine then D.upH[uid] = J.worldHours() end   -- (over at once: the sit-down's one-shot has no out-phase)
        D.playing[uid] = nil
        return nil
    end
    if A.quiet(uid, now) then
        D.note(actor, day, string.format("quiet after an alarm, threat or wake (%d s more)", math.ceil(((A.quietUntil[uid] or now) - now) / 1000)))
        return nil
    end
    local key = M.spotKey(day.spot)
    local p = D.playing[uid]
    -- carrying on (a block renewed on the same spot, n + 1 after a load, is still this act); a meal's half time moves it on
    if mine and p ~= nil and p.act == day.act and p.spotKey == key and p.job == day.job and p.task == day.task then
        if p.faceKey ~= D.faceKey(day) then   -- (the same work from the same tile, another thing faced: they turn to it)
            p.faceKey = D.faceKey(day)
            local face = D.faceFor(day, shellAt(shell))
            if face ~= nil then mine.faceDir = face A.face(shell, face) end
        end
        D.switch(shell, mine, day, J.worldHours())
        return D.hold(actor, context, now, "idle_jd_" .. day.act, D.cooldownMs)
    end
    if mine then   -- the block changed (another act, or moved): its out-phase first
        A.stop(shell, "next block")
        D.metrics.stopped = D.metrics.stopped + 1
        if A.live[shell] and A.live[shell].stopping then return D.hold(actor, context, now, "idle_jd_out", D.stopCheckMs) end
        D.playing[uid] = nil
    end
    local here = shellAt(shell)
    if here == nil then return nil end
    local at, holdKey = D.atSpot(actor, here, day, now)
    -- (on the way from the spot to their bed: the walk there carries on away from the spot)
    local ap = D.approach[uid]
    local approaching = ap ~= nil and ap.n == day.n and ap.key == key and ap.floor == nil and not ap.done
    -- (a sleep block whose spot the post module gave up on - A-Life can't reach it or the tile tried for it - plays from
    -- where they are: to their bed if they have one, else the doze here; standing about for the block helps nobody)
    local stranded = not at and not approaching and day.act == "sleep" and D.stranded(uid, day, now)
    if stranded then
        local ok, why = D.restHere(here)
        if not ok then
            D.note(actor, day, "the post module gave up on their spot, and they're " .. why .. ": left to the post module (indoors to wait)")
            return nil
        end
    end
    if not at and not approaching and not stranded then   -- (the post module walks them there)
        D.note(actor, day, string.format("not at their spot yet (%s tiles off): the post module walks them there", spotGap(here, day.spot)))
        return nil
    end
    if stranded then D.note(actor, day, "the post module gave up on their spot (unreachable): playing it from where they are") end
    local entry, place = D.entryFor(day, J.worldHours()), nil
    if day.act == "sleep" and type(day.furn) == "table" and R.bedsOn() then
        local how, v = D.toBed(actor, shell, context, day, here, now, key)
        if how == "state" then
            D.note(actor, day, "walking to their bed")
            return v
        end
        if how == "play" then entry, place = v.act, v.place end
        -- ("floor": the doze, where they are)
    elseif day.act == "sleep" then
        D.note(actor, day, type(day.furn) == "table" and "beds off: the doze" or "no bed in the block (day.furn): the doze")
    end
    if place == nil and not at and not stranded then return nil end   -- (the doze happens at the spot: the post module walks them back)
    if place ~= nil or stranded then A.cancelAction(uid, shell, D.module) end   -- (their walk there ends here: it would pull them off)
    local ok, act = A.play(shell, entry, { uid = uid, n = day.n, place = place, tool = day.tool,
        how = "day " .. tostring(day.act) .. (place and " (bed)" or "") })
    if not ok then
        D.metrics.refused = D.metrics.refused + 1
        if D.refusedAt[uid] == nil or now - D.refusedAt[uid] >= D.refuseLogMs then
            D.refusedAt[uid] = now
            J.log(string.format("residents: day - couldn't play %s for %s (%s): %s", entry, J.nameOf(actor, tostring(uid)), tostring(uid), tostring(act)))
        end
        return nil
    end
    D.playing[uid] = { ref = act, n = act.n, act = day.act, spotKey = key, job = day.job, task = day.task, faceKey = D.faceKey(day) }
    -- (a work block faces its work: the store, the tree; Acts keeps them turned there while the act lasts)
    local face = D.faceFor(day, here)
    if face ~= nil then act.faceDir = face A.face(shell, face) end
    D.metrics.played = D.metrics.played + 1
    if stranded then D.metrics.stranded = D.metrics.stranded + 1 end
    D.note(actor, day, place ~= nil and string.format("lies down in their bed (%s at %s,%s)", tostring(entry), tostring(place.x), tostring(place.y))
        or string.format("dozes (%s)", tostring(entry)))
    if place ~= nil then
        D.metrics.beds = D.metrics.beds + 1
        if ap ~= nil then ap.done = true end
        if D.approach[uid] ~= nil then D.approach[uid].done = true end
    end
    -- held on this spot now (the post module walks them again only past its `near`), and none of its walk left over; a doze
    -- away from the spot holds nothing of the post module's (once it's over, the walk there starts afresh)
    M.applied[uid] = at and holdKey or (place ~= nil and ("hold:" .. key)) or nil
    M.track[uid], M.detours[uid], M.stuckFor[uid], M.via[uid], M.sitAt[uid] = nil, nil, nil, nil, nil
    return D.hold(actor, context, now, "idle_jd_" .. day.act, D.cooldownMs)
end

-- Each tick on every machine: D.watch every D.watchMs; nothing more with nobody marked here; else D.wake, every D.wakeMs.
function D.onTick()
    if not J.enabled("residents") then return end
    local now = J.nowMs()
    if now >= D.watchAtMs then
        D.watchAtMs = now + D.watchMs
        local okW, errW = pcall(D.watch, now)
        if not okW then J.log("residents: day - sleep watch failed: " .. tostring(errW)) end
    end
    if J.isEmpty(D.marked) and J.isEmpty(D.posed) and J.isEmpty(D.playing) then return end
    if now < D.wakeAtMs then return end
    D.wakeAtMs = now + D.wakeMs
    local ok, err = pcall(D.wake, now)
    if not ok then J.log("residents: day - wake failed: " .. tostring(err)) end
    local okT, errT = pcall(D.talkWake, now)
    if not okT then J.log("residents: day - talk wake failed: " .. tostring(errT)) end
    local okP, errP = pcall(D.unpose, now)
    if not okP then J.log("residents: day - pose failed: " .. tostring(errP)) end
end

if Events ~= nil then
    if Events.OnTick then Events.OnTick.Add(function() D.onTick() end) end
    if Events.OnHitZombie then
        Events.OnHitZombie.Add(function(zombie, attacker, bodyPart, weapon)
            if not J.enabled("residents") then return end
            local ok, err = pcall(D.onHit, zombie, attacker, bodyPart, weapon)
            if not ok then J.log("residents: day - shove check failed: " .. tostring(err)) end
        end)
    end
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module ~= J.MODULE or command ~= "dayShoved" then return end
            local ok, err = pcall(D.onShoveTold, args)
            if not ok then J.log("residents: day - shove relay failed: " .. tostring(err)) end
        end)
    end
end

return D
