-- Acts: our own animations on A-Life's NPC bodies (docs/daily-life.md 4.3; Phase 0, the animation spike, docs/acts-spike.md).
-- An NPC's body is a zombie, and a mod can only add nodes to the zombie graph's existing states, so ours are nodes in its
-- "bumped" state (media/AnimSets/zombie/bumped/jimmy_*.xml), picked by the bump type "Jimmy<Name>" and playing vanilla
-- Bob_* clips. A one-shot sets BumpAnimFinished at its end (the state then goes back to idle); a loop holds until we end it.
--   J.Acts.play(shell, id, opts)   start an act (a catalogue id); A-Life's own pose is cleared first
--   J.Acts.stop(shell, reason, opts)   a loop with an out-phase plays it (wake, get out of bed); opts.immediate: now
--   J.Acts.current(shell)   the step of ours playing on that body, or nil
--   J.Acts.renew(shell)     keep a live act's prop in hand and its facing on the furniture
-- A chain (sit down, doze, wake) is entirely ours: a one-shot's end switches to its next step, either when it ends
-- (BumpAnimFinished, or the state back in idle with the bump cleared) or, with opts.switchAt, as its clip passes that
-- fraction while still in the bumped state (so a node's m_Transitions clip can play).
-- A-Life fights this in three places (daily-life.md 2.3): its fence ends every bump whose name doesn't start "ALife" each
-- frame (Fence.exitStandingReaction, wrapped here: a bump we have live is kept; any other, ours orphaned included, is cut
-- as before); its presets overwrite ours (never mixed: play clears A-Life's pose first); and on other MP clients its
-- "normal" sync clears whatever is playing (Animations.applyRemote, wrapped: our live act is put back after it).
-- Multiplayer: the machine running the NPC plays the act and tells the server (command "act"); the server checks the
-- sender runs that NPC and passes it on to everyone ("actSync"); each other client plays it on its copy. A key per message
-- (uid:n:phase:owner) keeps repeats out; the owner sends again every resendMs while the act lasts (late joiners), and
-- another client ends an act it hasn't heard of for remoteSilentMs (an owner gone quiet never leaves it stuck). Props
-- (a book in the secondary hand) are ours to remove: on stop, when A-Life clears the act, and on death.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy

local A = J.Acts or {}
J.Acts = A

A.prefix = "Jimmy"
-- Sitting down and standing up, the game's own clips for a player (AnimSets/player/sitonfurniture, getup/fromSitOnFurniture:
-- Bob_Seated_SitDown, Bob_Seated_StandUp). The game takes their hips' travel off a player's pose and moves the player by
-- it; these bodies can't be moved that way (the engine turned them some of the way and never moved them: "animation snaps
-- around"), so our nodes leave the travel in the clip and the body never moves while seated: sat down 0.2756 clip units
-- in front of the seat (1.5 tiles to the unit, SeatingManager.getAdjacentPosition's own scale), the seated loops moved
-- back by that much (scripts/build_anims.py: Jimmy_SatChair*), the stand-up bringing the hips back to it. Moving the body
-- between steps instead dragged the old pose across the blend ("clips through chair, then slides to sit properly").
A.sitReach = 0.413
-- The stand-up lowers them off the seat's height at this fraction of its clip (the game lowers a player between 0.48 and
-- 0.63 of it, but only in the player's get-up state: ours can only drop it at once, so in the middle of that).
A.lowerAt = 0.55
A.lowerMs = 550    -- (the same by time when the clip's fraction can't be read: the clip lasts 1 s)
-- The node name the game's seat-height lerp looks for (see A.seatOn): "SitOnFurniture" .. this variable.
A.seatVar = "JimmyChairIn"
-- Beds, the game's chain (AnimSets/player/onbed): the get-in, a moment awake (Bob_Awake), the game's awake-to-asleep clip
-- into sleep (Bob_Asleep); stopping plays asleep-to-awake, then the get-out, then the game's idle. The body stays on the
-- lying spot facing the bed's way from getting in to getting out, where the game keeps a player: the renderer sorts a
-- model against the furniture by its origin, and with the origin at the bed's edge (the eighth run) the bed was drawn
-- over half of him ("halfway inside the bed, too low"). The lying clips and the get-outs are the game's; each get-in is
-- turned a quarter back and moved so it ends in Bob_Awake as it is (scripts/build_anims.py: Jimmy_BedIn_HeadL / FootL /
-- HeadR, checked to join to the tenth of a degree), since these bodies can't be moved by its root motion; its node has no
-- blend (the review: the body moves onto the lying spot as it starts, and a blend would drag the walk's pose across the
-- mattress and swing it round into the clip's first frame, which stands beside the bed like the walk). Once standing,
-- the body moves once, onto the spot the get-out left them facing its way, with the game's idle and no blend (the get-out
-- ends in it). Offsets in tiles in the frame named (x to their left, y ahead), from the clips' Bip01 at 1.5 tiles to the
-- unit: the get-in starts 0.274 units back from the lying spot, across the bed (and 0.394 toward the foot beside the
-- foot); the get-out ends 0.220 / -0.287 to the lying pose's side and 0.209 ahead, a quarter turn to that side.
A.bedEntry = { head = { x = 0, y = 0.411 }, footLeft = { x = -0.591, y = 0.411 } }   -- (where they walk to: A.getInStart)
A.bedExit = { left = { x = 0.331, y = 0.314, turn = "left" }, right = { x = -0.430, y = 0.314, turn = "right" } }
A.lieAwakeMs = 2000   -- lying awake before falling asleep
A.wakeMs = 1500       -- waking (the asleep-to-awake clip lasts 1.17 s) before getting out
A.stoodMs = 300       -- standing (the game's idle) on the spot the get-out left them, then the act ends
-- Lying, lifted by the bed's seat height the game's way (A.seatOn), as sitting on its edge is: the game lifts nobody in
-- bed, but its lying clips put the hips about 0.3 tiles below where sitting on the same bed does (the ninth and tenth
-- runs: "halfway inside the bed, too low", the origin on the lying spot changing nothing), and a raised z would make the
-- engine drop them (IsoGameCharacter.shouldBeFalling). Lerped in over the get-in (its node named for the game's lerp, as
-- the chair's sit-down), held while lying, dropped at bedLowerAt of the get-out (bedLowerMs when its fraction can't be
-- read), as their feet reach the floor beside the bed (its hips leave the bed's height between 0.75 and its end).
A.bedVar = "JimmyBedIn"
A.bedLowerAt, A.bedLowerMs = 0.75, 1000
local function sitDown(nextId)
    return { bump = "JimmyChairIn", node = "SitOnFurniture" .. A.seatVar, next = nextId, furniture = "seat", from = "front",
        reach = A.sitReach, liftIn = A.seatVar }
end
-- id -> { bump = node, loop = holds until ended (or, with forMs, moves on to next after that long), next = step after
-- this one-shot, out = what stop plays for this loop, prop = item type in the secondary hand, furniture = "bed" | "seat",
-- from = "front": `reach` tiles in front of the seat facing the seat's way, "exit":
-- off the bed where the get-out left them (`exit` from the lying spot), else on the furniture spot (A.poseOf), entry = where
-- a get-in starts (x to their left, y ahead of the lying spot), node = the node's name when it isn't the bump type,
-- lowerAt = the fraction of its clip where it comes down off the seat's height (lowerMs by time), liftIn = the seat's
-- height lerps in over this step (the variable naming its node for the game's lerp) }
A.catalogue = {
    read = { bump = "JimmyReadBook", loop = true, prop = "Base.Book" },
    pushup = { bump = "JimmyPushUp", loop = true },
    -- eating from an open can (the user, 2026-09-29: "random canned food or something"): vanilla's one-handed eating clip
    -- eating and smoking (the user, 2026-09-29): vanilla's own clips (the ones A-Life's snack, drink and smoke play), our props
    eat_chips = { bump = "JimmyEatChips", loop = true, prop = "Base.Crisps" },
    eat_can = { bump = "JimmyEatCan", loop = true, prop = "Base.OpenBeans", prop2 = "Base.Spoon" },
    drink = { bump = "JimmyDrink", loop = true, prop = "Base.WaterBottle" },
    smoke = { bump = "JimmySmoke", loop = true, prop = "Base.CigaretteSingle" },
    squat = { bump = "JimmySquat", loop = true },
    -- the release sleep: in-node transitions (JimmySitDown -> JimmyDoze plays Bob_SitGround_IdleToSleep, JimmyDoze ->
    -- JimmyWake plays Bob_SitGround_SleepToSitIdle)
    sit_down = { bump = "JimmySitDown", next = "doze" },
    doze = { bump = "JimmyDoze", loop = true, out = "wake" },
    wake = { bump = "JimmyWake" },
    -- (the beds: bedChain below)
    chair_in = sitDown("sat_chair"),
    -- seated activities (the user, 2026-09-30: "sitting while doing other anims"): clips of our own, each the sitting pose's
    -- legs and hips with the activity's upper body, merged offline the way the game layers them for a player
    -- (scripts/merge_anim.py; media/anims_X/Bob/Jimmy_SatChair_*.x); the sit-down chains into them, the stand-up ends them
    chair_in_read = sitDown("seat_read"),
    seat_read = { bump = "JimmySeatRead", loop = true, prop = "Base.Book", out = "chair_out", furniture = "seat" },
    chair_in_smoke = sitDown("seat_smoke"),
    seat_smoke = { bump = "JimmySeatSmoke", loop = true, prop = "Base.CigaretteSingle", out = "chair_out", furniture = "seat" },
    chair_in_eat_chips = sitDown("seat_eat_chips"),
    seat_eat_chips = { bump = "JimmySeatEatChips", loop = true, prop = "Base.Crisps", out = "chair_out", furniture = "seat" },
    chair_in_eat_can = sitDown("seat_eat_can"),
    seat_eat_can = { bump = "JimmySeatEatCan", loop = true, prop = "Base.OpenBeans", prop2 = "Base.Spoon", out = "chair_out", furniture = "seat" },
    chair_in_drink = sitDown("seat_drink"),
    seat_drink = { bump = "JimmySeatDrink", loop = true, prop = "Base.WaterBottle", out = "chair_out", furniture = "seat" },
    -- eating on the floor: the game's own clip of it (Bob_IdleSittingEating_Box), up with the doze's stand-up
    sit_down_eat = { bump = "JimmySitDown", next = "floor_eat" },
    floor_eat = { bump = "JimmyFloorEat", loop = true, prop = "Base.Crisps", out = "wake" },
    -- a meal's second half after eating on the floor (the day plan, S4: A.change at half time): up with the doze's
    -- stand-up, then drinking standing (there's no drinking on the floor)
    up_drink = { bump = "JimmyWake", next = "drink" },
    -- relaxing on the floor (the day plan's filler, S3): the game's own sitting loop (Bob_SitGround_Idle), in and up as
    -- eating on the floor
    sit_down_relax = { bump = "JimmySitDown", next = "floor_sit" },
    floor_sit = { bump = "JimmyFloorSit", loop = true, out = "wake" },
    -- work (Residents_WorkActs, docs/jobs-plan.md): vanilla's own clips for the jobs, the tool in the right hand as the game
    -- holds it (held: the clip of the job's own tool, which shows the one the worker took from the stores)
    chop = { bump = "JimmyChop", loop = true, prop = "Base.Axe", hand = "right", held = true },
    -- (the carpenter: vanilla's SawLogs, the saw in the right hand and the log in the left, as its recipe's Prop1 / Prop2)
    saw = { bump = "JimmySaw", loop = true, prop = "Base.Saw", prop2 = "Base.Log", hand = "right", held = true },
    hammer = { bump = "JimmyHammer", loop = true, prop = "Base.Hammer", hand = "right" },
    forage = { bump = "JimmyForage", loop = true },
    sort = { bump = "JimmySort", loop = true },   -- (the quartermaster at the drop box: vanilla's own transfer clip, Bob_IdleLooting_Mid)
    -- the farmer (J7): vanilla's watering clip (ISWaterPlantAction's, Bob_Water_WaterinCan) with the can in the right hand,
    -- and its harvest clips by the crop's height (ISHarvestPlantAction's LootPosition: Bob_IdleLooting_Low / _High; Mid is sort's)
    water = { bump = "JimmyWater", loop = true, prop = "Base.WateredCan", hand = "right", held = true },
    harvest_low = { bump = "JimmyHarvestLow", loop = true },
    harvest_high = { bump = "JimmyHarvestHigh", loop = true },
    sat_chair = { bump = "JimmySatChair", loop = true, out = "chair_out", furniture = "seat", from = "front", reach = A.sitReach },
    chair_out = { bump = "JimmyChairOut", furniture = "seat", from = "front", reach = A.sitReach, lowerAt = A.lowerAt },
}
for _, a in ipairs({ "read", "smoke", "eat_chips", "eat_can", "drink" }) do   -- (seated: the body where it sat down)
    A.catalogue["seat_" .. a].from, A.catalogue["seat_" .. a].reach = "front", A.sitReach
end

-- A bed's chain for one side: lie awake, asleep, (stop) wake, get out, stand. The get-ins lead into it.
local function bedChain(key, side, exit)
    local function step(id, t)
        t.furniture = "bed"
        A.catalogue[id] = t
    end
    step("lie_" .. key, { bump = "JimmyBedAwake", loop = true, forMs = A.lieAwakeMs, next = "asleep_" .. key, out = "bed_out_" .. key })
    step("asleep_" .. key, { bump = "JimmyBedAsleep", loop = true, out = "wake_" .. key })
    step("wake_" .. key, { bump = "JimmyBedAwake", loop = true, forMs = A.wakeMs, next = "bed_out_" .. key, out = "bed_out_" .. key })
    step("bed_out_" .. key, { bump = "JimmyBedOut" .. side, next = "stood_" .. key, lowerAt = A.bedLowerAt, lowerMs = A.bedLowerMs })
    step("stood_" .. key, { bump = "JimmyStood", loop = true, forMs = A.stoodMs, from = "exit", exit = exit })
end
bedChain("left", "Left", A.bedExit.left)
bedChain("right", "Right", A.bedExit.right)
-- the get-ins: beside the head on either side, or beside the foot on the left (vanilla's own clip for it,
-- GetOnBed_FootLeft; on the right it plays the head's clip too); `entry` is where each starts, back from the lying spot
local function getIn(v, nextId, entry)
    return { bump = "JimmyBedIn" .. v, node = "SitOnFurniture" .. A.bedVar .. v, next = nextId, furniture = "bed", entry = entry,
        liftIn = A.bedVar }
end
A.catalogue.bed_in_left = getIn("HeadL", "lie_left", A.bedEntry.head)
A.catalogue.bed_in_left_foot = getIn("FootL", "lie_left", A.bedEntry.footLeft)
A.catalogue.bed_in_right = getIn("HeadR", "lie_right", A.bedEntry.head)

A.minOneShotMs = 350        -- a one-shot's end counts only after this (A-Life's own oneShotMinimumMs)
A.oneShotTimeoutMs = 15000  -- a one-shot still on after this moves on anyway (a node that didn't load never ends)
A.resendMs = 30000          -- the owner tells the others again while an act lasts (players walking in)
A.quietMs = 30000           -- after A-Life clears an act (a threat, a hit), nothing replays it for this long
A.rateWindowMs, A.rateMax = 1000, 2   -- the server passes on at most rateMax messages per NPC per window (stops always)
A.reentryMs, A.maxReentries = 1500, 2 -- a loop just entered that drops back to idle on its own is entered again
A.remoteGraceMs = 10000     -- another client keeps an act A-Life's sync replaced this long, waiting for the owner's stop
A.remoteSilentMs = 2 * A.resendMs + 5000   -- another client ends an act it hasn't heard of for this long (two missed re-sends)
A.reassertMs = 1000         -- another client puts a cleared act back at most this often
A.handsBusyMs = 5000        -- A-Life keeps the weapon off their hands this long, renewed while our prop is out
-- A pushed body (a player's shove, or walking into them: the engine moves a zombie it collides with, and a shove's knock
-- carries it too). On furniture the body only ever stands where its step put it (ignoreMovement), so further off than
-- driftTiles it was pushed and goes straight back (nobody slides off a bed while lying in it); an act on the floor counts as
-- pushed past pushTiles from where it started. Either way "actPushed" is emitted for whoever played it (DayActs keeps a
-- sleeper asleep and puts a dozer back where they sat).
A.driftTiles = 0.25
A.pushTiles = 0.5
-- A player's blow opens A-Life's hit cleanup on the machine running them (AIFence.hitCleanupWindowMs, 550 ms after its own
-- OnHitZombie handler): every frame of it, Fence.clearHitResidue lets go of any bump not named ALife*, ours included. An act
-- told to ride out a blow (A.holdThroughHit: DayActs' shove wake, so the get-out still plays) keeps its bump this long.
A.hitHoldMs = 1000
A.eventsKept, A.logKept = 200, 40
-- Why play refuses (the spike's menu shows each as text, IGUI_ALJ_Acts_Why_<code>).
A.refusals = { unknown_act = true, server = true, dead = true, body_down = true }
A.fenceWrap = A.fenceWrap ~= false    -- the spike's switch: off, the fence cuts our acts too (test 1 without the wrap)
A.removePropOnDeath = A.removePropOnDeath ~= false   -- the spike's switch for test 7

A.live = A.live or setmetatable({}, { __mode = "k" })   -- shell -> the act playing on it
A.lastKey = A.lastKey or {}          -- uid -> the relay key last applied here (another client)
A.quietUntil = A.quietUntil or {}    -- uid -> ms
A.ended = A.ended or {}              -- uid -> { reason, step, heldS, atMs }: how the last act ended (reports)
A.events = A.events or {}            -- recent lines, every act (reports)
A.rate = A.rate or {}                -- uid -> { since, n } (server)
A.lastRelayed = A.lastRelayed or {}  -- uid -> { id, phase, test, atMs }: the act its owner last said it plays, nil once stopped (server)
A.serverFacing = A.serverFacing or {}   -- uid -> { facing, x, y, z, atMs }: what the server read for a test's furniture
A.serial = A.serial or 0
A.metrics = A.metrics or { played = 0, steps = 0, finished = 0, cleared = 0, alifeCleared = 0, fenceKept = 0, fenceCut = 0,
    sent = 0, received = 0, applied = 0, repeats = 0, refused = 0, limited = 0, relayed = 0, reasserted = 0, reentered = 0,
    propsRemoved = 0, deaths = 0 }
A.metrics.changed = A.metrics.changed or 0

local function lower(s) return string.lower(tostring(s or "")) end

local function animations() return ProjectALife and ProjectALife.Animations end

local function setVar(shell, name, value)
    if not J.call(shell, "SetVariable", name, tostring(value)) then J.call(shell, "setVariable", name, tostring(value)) end
end

function A.isOurs(bump) return type(bump) == "string" and string.sub(bump, 1, #A.prefix) == A.prefix end

function A.def(id) return type(id) == "string" and A.catalogue[id] or nil end

-- The name of the node a bump type plays (the game finds live nodes by name).
function A.nodeOf(bump)
    for _, def in pairs(A.catalogue) do if def.bump == bump and def.node ~= nil then return def.node end end
    return bump
end

-- Every node the catalogue plays (the self-test and the tests check them).
function A.nodes()
    local out, seen = {}, {}
    for _, def in pairs(A.catalogue) do
        if not seen[def.bump] then seen[def.bump] = true out[#out + 1] = def.bump end
    end
    table.sort(out)
    return out
end

function A.dedicated()
    return type(isServer) == "function" and isServer() and not (type(isClient) == "function" and isClient())
end

-- What the body is doing: action state (lower case), bump type, BumpDone, BumpAnimFinished.
function A.read(shell)
    local _, state = J.call(shell, "getActionStateName")
    local _, bump = J.call(shell, "getBumpType")
    local _, done = J.call(shell, "isBumpDone")
    local _, finished = J.call(shell, "GetVariable", "BumpAnimFinished")
    return lower(state), tostring(bump or ""), done == true, lower(finished) == "true"
end

-- A-Life's pose on this body: its preset now (Animations.current) and the held bump it re-stamps each frame.
function A.alifePose(shell)
    local anim = animations()
    local current = anim and type(anim.current) == "table" and shell ~= nil and anim.current[shell] or nil
    local _, data = J.call(shell, "getModData")
    local held = type(data) == "table" and data.ProjectALifeHeldBump or nil
    return current, held
end

function A.bodyDown(shell)
    local anim = animations()
    if shell == nil or anim == nil or type(anim.blocksLocomotion) ~= "function" then return false end
    local ok, down = pcall(anim.blocksLocomotion, shell)
    return ok and down == true
end

A.hitStates = { "hitreaction", "staggerback", "onground", "falldown", "getup", "knockeddown", "fakedead", "ragdoll", "climb" }
function A.hitState(state)
    for _, prefix in ipairs(A.hitStates) do
        if string.find(state or "", prefix, 1, true) == 1 then return true end
    end
    return string.find(state or "", "ragdoll", 1, true) ~= nil
end

-- How far through its clip a node of ours is playing (0 to 1), or nil when it isn't (or can't be asked). The game looks the
-- live node up by name (SeatingManager.getAnimationTrackFraction: LiveAnimNode names starting with it), so this also says
-- whether the node loaded at all.
function A.fraction(shell, node)
    if shell == nil or SeatingManager == nil or type(SeatingManager.getInstance) ~= "function" then return nil end
    local okI, manager = pcall(SeatingManager.getInstance)
    if not okI or manager == nil then return nil end
    local ok, f = J.call(manager, "getAnimationTrackFraction", shell, node)
    f = ok and tonumber(f) or nil
    if f == nil or f < 0 then return nil end
    return f
end

function A.inWorld(shell)
    local okSq, sq = J.call(shell, "getCurrentSquare")
    if okSq then return sq ~= nil end
    local okE, exists = J.call(shell, "isExistInTheWorld")
    if okE then return exists == true end
    return true
end

-- Does this machine run the NPC's AI (so it plays the act and tells the others)? Single player: yes; an MP client: the
-- NPCs A-Life's Executor has adopted; a dedicated server: never (it plays nothing).
function A.runsHere(uid, shell)
    if A.dedicated() then return false end
    if not J.isMultiplayerClient() then return true end
    local executor = ProjectALife and ProjectALife.Executor
    if executor == nil then return false end
    if type(executor.executesUid) == "function" and uid ~= nil then
        local ok, yes = pcall(executor.executesUid, uid)
        if ok and yes == true then return true end
    end
    return shell ~= nil and type(executor.byShell) == "table" and executor.byShell[shell] ~= nil
end

-- A-Life's generation for this NPC (its running actions are keyed on "uid:generation", ActionLedger actorKey): the actor
-- record, else the Executor's or the Watchdog's entry, else the shell's own stamp. nil when none says.
function A.generationOf(uid, shell)
    local alife = ProjectALife
    local registry = alife and alife.ActorRegistry
    local read = registry and (registry.peek or registry.read)
    if uid ~= nil and type(read) == "function" then
        local ok, record = pcall(read, uid)
        if ok and type(record) == "table" and tonumber(record.generation) ~= nil then return tonumber(record.generation) end
    end
    for _, entries in ipairs({ alife and alife.Executor and alife.Executor.executed, alife and alife.Watchdog and alife.Watchdog.bindings }) do
        local entry = type(entries) == "table" and uid ~= nil and entries[uid] or nil
        if type(entry) == "table" and tonumber(entry.generation) ~= nil then return tonumber(entry.generation) end
    end
    local _, data = J.call(shell, "getModData")
    if type(data) == "table" and tonumber(data.ProjectALifeGeneration) ~= nil then return tonumber(data.ProjectALifeGeneration) end
    local _, v = J.call(shell, "GetVariable", "ALifeGeneration")
    return tonumber(v)
end

-- End the A-Life action running this NPC (a walk: while one runs A-Life asks no module, so a hold never starts, and its
-- pathfinding takes the body straight back out of the bumped state: vanilla bumped -> pathfind on bPathfind alone).
-- true when one was cancelled.
function A.cancelAction(uid, shell, reason)
    local ledger = ProjectALife and ProjectALife.ActionLedger
    if uid == nil or ledger == nil or type(ledger.cancelActor) ~= "function" then return false end
    local generation = A.generationOf(uid, shell)
    if generation == nil then return false end
    local ok, n = pcall(ledger.cancelActor, uid, generation, reason or "jimmy_act")
    return ok and (tonumber(n) or 0) > 0
end

-- ---------------------------------------------------------------- log
local function stamp(now) return string.format("%.1f", (now or J.nowMs()) / 1000) end

function A.note(act, text, now, loud)
    now = now or J.nowMs()
    local line = "t=" .. stamp(now) .. " " .. tostring(act and act.uid or "?") .. " " .. tostring(text)
    if act ~= nil then
        act.log = act.log or {}
        act.log[#act.log + 1] = string.format("+%.1fs %s", (now - (act.startedMs or now)) / 1000, tostring(text))
        if #act.log > A.logKept then table.remove(act.log, 1) end
    end
    A.events[#A.events + 1] = line
    if #A.events > A.eventsKept then table.remove(A.events, 1) end
    if loud then J.log("acts: " .. line) end
end

-- ---------------------------------------------------------------- props (on the hands' prop bones)
-- Props are attached items on the hands' prop bones (the character models' own attachments Bip01_Prop2, left, and
-- Bip01_Prop1, right, as locations of the Human group, the way the game declares its own): the bodies A-Life's NPCs use
-- draw attached items (A-Life's holstered weapons) but not an item in the secondary hand - neither our book (twice, once
-- through A-Life's own idle prop) nor A-Life's own chips showed there (spike, 2026-09-29). The book, food, a bottle and a
-- cigarette go in the left hand as the game's own actions hold them (setOverrideHandModels(nil, item)); a spoon for the
-- can in the right. The item is kept in their inventory too (the report, a corpse).
A.propLocations = { left = { name = "JimmyPropLeft", bone = "Bip01_Prop2" }, right = { name = "JimmyPropRight", bone = "Bip01_Prop1" } }

function A.registerPropLocations()
    if AttachedLocations == nil or type(AttachedLocations.getGroup) ~= "function" then return false end
    local ok, group = pcall(AttachedLocations.getGroup, "Human")
    if not ok or group == nil then return false end
    local done = 0
    for _, loc in pairs(A.propLocations) do
        local _, l = J.call(group, "getOrCreateLocation", loc.name)
        if l ~= nil and J.call(l, "setAttachmentName", loc.bone) then done = done + 1 end
    end
    return done == 2
end

local function attach(shell, hand, item) J.call(shell, "setAttachedItem", A.propLocations[hand].name, item) end
function A.attachedAt(shell, hand)
    local _, item = J.call(shell, "getAttachedItem", A.propLocations[hand].name)
    return item
end

-- A tool's item type from a message ("Base.Axe"), or nil: a module and a name, nothing longer than a type is.
function A.cleanTool(t)
    if type(t) ~= "string" or #t > 64 or not string.match(t, "^[%w_]+%.[%w_]+$") then return nil end
    return t
end

-- hand: where the first prop goes, "left" (nil: a book, a cigarette, food) or "right" (a tool: the game holds tools in
-- the primary hand, Bip01_Prop1); the second goes in the other.
local function other(hand) return hand == "right" and "left" or "right" end
function A.giveProp(shell, act, fullType, fullType2, hand)
    hand = hand == "right" and "right" or "left"
    if fullType ~= nil and act.prop ~= nil and act.propType == fullType and act.prop2Type == fullType2 and (act.propHand or "left") == hand then
        local fixed = false
        if A.attachedAt(shell, hand) ~= act.prop then attach(shell, hand, act.prop) fixed = true end
        if act.prop2 ~= nil and A.attachedAt(shell, other(hand)) ~= act.prop2 then attach(shell, other(hand), act.prop2) fixed = true end
        if fixed then J.call(shell, "resetModelNextFrame") end
        return true
    end
    A.takeProp(shell, act, "another prop")
    if fullType == nil or A.dedicated() or type(instanceItem) ~= "function" then return false end
    local _, inventory = J.call(shell, "getInventory")
    -- (a tool in the right hand is only attached, never in their inventory: A-Life arms them from it, Weapons.bestMelee,
    -- and would fight with the prop axe, which goes when the act does)
    local function make(t, held)
        local ok, item = pcall(instanceItem, t)
        if not ok or item == nil then return nil end
        if not held then J.call(inventory, "AddItem", item) end
        return item
    end
    local item = make(fullType, hand == "right")
    if item == nil then return false end
    attach(shell, hand, item)
    act.prop, act.propType, act.propHand = item, fullType, hand
    if fullType2 ~= nil then
        local item2 = make(fullType2)
        if item2 ~= nil then attach(shell, other(hand), item2) act.prop2, act.prop2Type = item2, fullType2 end
    end
    J.call(shell, "resetModelNextFrame")
    return true
end

-- Take our props off their hands and out of their inventory (and wherever they went: a corpse's container). true when
-- there was one.
function A.takeProp(shell, act, why)
    local item, item2 = act and act.prop, act and act.prop2
    if item == nil and item2 == nil then return false end
    act.prop, act.propType, act.prop2, act.prop2Type, act.propHand = nil, nil, nil, nil, nil
    for _, it in ipairs({ item or false, item2 or false }) do
        if it then
            J.call(shell, "removeAttachedItem", it)
            local _, held = J.call(shell, "getSecondaryHandItem")
            if held == it then J.call(shell, "setSecondaryHandItem", nil) end
            local _, primary = J.call(shell, "getPrimaryHandItem")
            if primary == it then J.call(shell, "setPrimaryHandItem", nil) end
            local _, container = J.call(it, "getContainer")
            if container ~= nil then J.removeItem(container, it) end
            local _, inventory = J.call(shell, "getInventory")
            if inventory ~= nil and inventory ~= container then J.removeItem(inventory, it) end
        end
    end
    J.call(shell, "resetModelNextFrame")
    A.metrics.propsRemoved = A.metrics.propsRemoved + 1
    return true
end

-- While our prop is out, A-Life's weapon presentation keeps the weapon at its home slot (holster, back) instead of the
-- hands, the way its own hands-free acts do (presentIdleProp: ProjectALifeIdleHandsBusy + ProjectALifeHandsBusyUntilMs,
-- which presentWeapon lets lapse, so it's renewed while the prop is out). Without it a refresh puts the weapon in the
-- primary hand and a two-hander's grip takes the book out of the secondary.
function A.busyHands(shell, act, now)
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" then return false end
    if act.busyUntil ~= nil and data.ProjectALifeHandsBusyUntilMs == act.busyUntil and act.busyUntil - now > A.handsBusyMs / 2 then return false end
    act.busyUntil = now + A.handsBusyMs
    data.ProjectALifeIdleHandsBusy = true
    data.ProjectALifeHandsBusyUntilMs = act.busyUntil
    return true
end

-- Hands free again (only our own mark: A-Life may have set its own since). true when ours was on.
function A.freeHands(shell, act)
    if act.busyUntil == nil then return false end
    local _, data = J.call(shell, "getModData")
    if type(data) == "table" and data.ProjectALifeHandsBusyUntilMs == act.busyUntil then
        data.ProjectALifeHandsBusyUntilMs, data.ProjectALifeIdleHandsBusy = nil, nil
    end
    act.busyUntil = nil
    return true
end

-- A-Life puts the weapon where it belongs now (its clear does the same after its own acts).
function A.refreshWeapon(shell)
    local anim = animations()
    if anim == nil or type(anim.refreshWeapon) ~= "function" then return false end
    local held = (type(anim.readyCarry) == "table" and anim.readyCarry[shell] == true)
        or (type(anim.combatHold) == "table" and anim.combatHold[shell] == true)
    return (pcall(anim.refreshWeapon, shell, held))
end

-- ---------------------------------------------------------------- furniture placement (beds, seats)
A.facings = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }

-- A bed's head tile and foot tile from any of its tiles: vanilla's bed object is the head (ISGetOnBedAction: facing W,
-- the foot is at x - 1), the foot lies the way the bed faces. A tile with no bed piece either way is its own head (a cot).
-- The spike's first run lay a whole tile short: it used the nearest tile, the foot, as the head.
function A.bedHead(tx, ty, z, facing)
    local f = A.facings[facing] or A.facings.S
    local x, y = math.floor(tx), math.floor(ty)
    local okCell, cell = pcall(getCell)
    local function bedAt(ax, ay)
        local _, sq = J.call(okCell and cell or nil, "getGridSquare", ax, ay, z)
        return sq ~= nil and A.furnitureOn(sq, "bed") ~= nil
    end
    if bedAt(x + f[1], y + f[2]) then return { x = x, y = y }, { x = x + f[1], y = y + f[2] } end
    if bedAt(x - f[1], y - f[2]) then return { x = x - f[1], y = y - f[2] }, { x = x, y = y } end
    return { x = x, y = y }, nil
end

-- Where a body lies on a bed tile facing `facing`: the tile's centre, pushed 0.3 / 0.7 along the facing axis the way the
-- game's own bed state does for a player (PlayerOnBedState.enter, 42.21 jar: facing N y = tile + 0.3, S + 0.7, W x = tile
-- + 0.3, E + 0.7).
function A.bedSpot(tx, ty, z, facing)
    local x, y = math.floor(tx) + 0.5, math.floor(ty) + 0.5
    if facing == "N" then y = math.floor(ty) + 0.3
    elseif facing == "S" then y = math.floor(ty) + 0.7
    elseif facing == "W" then x = math.floor(tx) + 0.3
    elseif facing == "E" then x = math.floor(tx) + 0.7 end
    return { x = x, y = y, z = z or 0, dir = A.facings[facing] and facing or "S" }
end

-- A seat's place on its tile and its height, from the game's seating data (media/seating.txt, per sprite and the way the
-- sitter faces; SeatingManager.getTranslation hands back x and y offsets from the tile's middle, in tiles, and the height
-- the renderer lifts a sitter by, as the game's own ModelSlotRenderData does). nil when the game has none for it.
function A.seatData(object, dir)
    if object == nil or type(dir) ~= "string" or SeatingManager == nil or Vector3f == nil then return nil end
    local _, sprite = J.call(object, "getSprite")
    if sprite == nil then return nil end
    local okI, manager = pcall(SeatingManager.getInstance)
    local okV, v = pcall(Vector3f.new)
    if not okI or manager == nil or not okV or v == nil then return nil end
    local ok, t = J.call(manager, "getTranslation", sprite, dir, v)
    if not ok or t == nil then return nil end
    local _, x = J.call(t, "x")
    local _, y = J.call(t, "y")
    local _, h = J.call(t, "z")
    x, y, h = tonumber(x) or 0, tonumber(y) or 0, tonumber(h) or 0
    if x == 0 and y == 0 and h == 0 then return nil end
    return { x = x, y = y, h = h }
end

-- A seat: where the game seats a player facing `facing` (its seating data), else its tile's centre.
function A.seatSpot(tx, ty, z, facing, object)
    local dir = A.facings[facing] and facing or "S"
    local d = A.seatData(object, dir)
    local x, y = math.floor(tx) + 0.5, math.floor(ty) + 0.5
    if d ~= nil then x, y = x + d.x, y + d.y end
    return { x = x, y = y, z = z or 0, dir = dir, height = d and d.h or nil }
end

-- The seat's height, the game's way: a character flagged as sitting on that object facing that way is drawn lifted by
-- the seat's height (ModelSlotRenderData.adjustForSittingOnFurniture, 42.21 jar, for any character): lerped in over 0.27
-- to 0.43 of a live node whose name starts with "SitOnFurniture" .. its SitOnFurnitureDirection variable (our sit-down's
-- node is named so), fully once SitOnFurnitureStarted is set. The first run sat them without it: on the chair "a little
-- low", on the bed's edge "too low".
function A.seatObject(p)
    local s = p and p.seat
    if type(s) ~= "table" or tonumber(s.x) == nil then return nil end
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(s.x), math.floor(s.y), math.floor(tonumber(s.z) or 0))
    return sq ~= nil and A.furnitureOn(sq, s.kind == "bed" and "bed" or "seat") or nil
end

-- Lying on a bed: the bed tile's seat to take the height from (the game has seats on a bed's sides, or its ends, per
-- sprite): the side they got in from, the other side, then its ends; nil when the game has none for it.
function A.bedLiftDir(p, object)
    local function opposite(d) return A.facings[d] and A.facingToward(-A.facings[d][1], -A.facings[d][2]) or nil end
    -- (false, not nil, for a missing one: ipairs would stop at a nil; in this order)
    local tries = { opposite(p.across) or false, A.facings[p.across] and p.across or false, A.facings[p.dir] and p.dir or false, opposite(p.dir) or false }
    for i = 1, #tries do
        local d = tries[i]
        if d and A.seatData(object, d) ~= nil then return d end
    end
    return nil
end

function A.seatOn(shell, act, started, var)
    local p = act.placed
    local object = A.seatObject(p)
    if object == nil then return false end
    local dir = p.dir
    if p.seat.kind == "bed" and type(p.bed) == "table" then   -- (lying, not sat on its edge)
        if p.liftDir == nil then
            p.liftDir = A.bedLiftDir(p, object) or false
            local d = p.liftDir and A.seatData(object, p.liftDir) or nil
            A.note(act, d and string.format("lying lifted by the bed's seat facing %s (%.2f high)", p.liftDir, d.h)
                or "lying NOT lifted: the game has no seat on this bed tile to read a height from", nil, true)
        end
        dir = p.liftDir or nil
    end
    local iso = IsoDirections ~= nil and dir and IsoDirections[dir] or nil
    if iso == nil then return false end
    J.call(shell, "setSitOnFurnitureObject", object)
    J.call(shell, "setSitOnFurnitureDirection", iso)
    J.call(shell, "setSittingOnFurniture", true)
    setVar(shell, "SitOnFurnitureDirection", var or A.seatVar)
    setVar(shell, "SitOnFurnitureStarted", started == true)
    p.lifted = true
    return true
end

function A.seatOff(shell, act)
    local p = act and act.placed
    if p == nil or not p.lifted then return false end
    p.lifted = false
    J.call(shell, "setSittingOnFurniture", false)
    J.call(shell, "setSitOnFurnitureObject", nil)
    setVar(shell, "SitOnFurnitureStarted", false)
    return true
end

-- The tile beside (tx, ty) on the left or right of someone lying or sitting there facing `facing` (the game's own: in a bed
-- facing N, getting in from the west plays the left-side clip, ISGetOnBedAction "HeadLeft" / "FootLeft").
function A.sideTile(tx, ty, facing, side)
    local f = A.facings[facing] or A.facings.S
    local dx, dy = f[2], -f[1]
    if side == "right" then dx, dy = -dx, -dy end
    return { x = math.floor(tx) + dx, y = math.floor(ty) + dy }
end

-- The tile in front of a seat facing `facing` (where their feet go).
function A.frontTile(tx, ty, facing)
    local f = A.facings[facing] or A.facings.S
    return { x = math.floor(tx) + f[1], y = math.floor(ty) + f[2] }
end

function A.snap(shell, x, y, z)
    J.call(shell, "setX", x) J.call(shell, "setY", y)
    J.call(shell, "setLastX", x) J.call(shell, "setLastY", y)   -- (B42: setLastX, there is no setLx)
    if z ~= nil then J.call(shell, "setZ", z) J.call(shell, "setLastZ", z) end
end

function A.face(shell, dir)
    local f = A.facings[dir]
    if shell == nil or f == nil then return false end
    local iso = IsoDirections ~= nil and IsoDirections[dir] or nil
    if iso ~= nil then J.call(shell, "faceDirection", iso) end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if tonumber(x) == nil or tonumber(y) == nil then return iso ~= nil end
    return (J.call(shell, "faceLocationF", x + f[1] * 2, y + f[2] * 2))
end

-- The body goes on the furniture: not collidable and weapon hidden on every client (each checks its own player against
-- its own copy of the NPC), ignoring movement on the machine running them (the flags the game's own bed state sets on a
-- player; the 42.21 jar reads ignoreMovement only for players, so on a zombie it's kept for parity); each flag as it was
-- is kept for unplace. Where the body stands and faces is each step's (A.pose, from enterStep).
function A.place(shell, act, spot, remote)
    if type(spot) ~= "table" or tonumber(spot.x) == nil or tonumber(spot.y) == nil then return false end
    local _, ignore = J.call(shell, "getIgnoreMovement")
    local _, collide = J.call(shell, "isCollidable")
    local _, hide = J.call(shell, "isHideWeaponModel")
    act.placed = { x = tonumber(spot.x), y = tonumber(spot.y), z = tonumber(spot.z) or 0, dir = spot.dir, across = A.facings[spot.across] and spot.across or nil,
        bedDir = type(spot.bed) == "table" and A.facings[spot.dir] and spot.dir or nil,
        foot = type(spot.foot) == "table" and { x = tonumber(spot.foot.x), y = tonumber(spot.foot.y) } or nil,
        side = type(spot.side) == "table" and { x = tonumber(spot.side.x), y = tonumber(spot.side.y) } or nil,
        bed = type(spot.bed) == "table" and { x = tonumber(spot.bed.x), y = tonumber(spot.bed.y), z = tonumber(spot.bed.z) } or nil,
        seat = type(spot.seat) == "table" and tonumber(spot.seat.x) ~= nil and { x = tonumber(spot.seat.x), y = tonumber(spot.seat.y),
            z = tonumber(spot.seat.z) or 0, kind = spot.seat.kind == "bed" and "bed" or "seat" } or nil,
        remote = remote == true, saved = { ignore = ignore == true, collide = collide ~= false, hide = hide == true } }
    if remote ~= true then J.call(shell, "setIgnoreMovement", true) end
    J.call(shell, "setCollidable", false)
    J.call(shell, "setHideWeaponModel", true)
    return true
end

-- A point `off` (x to the left, y ahead, in tiles) from (x, y) for someone facing `dir`.
function A.offsetFrom(x, y, dir, off)
    local f = A.facings[dir] or A.facings.S
    local lx, ly = f[2], -f[1]   -- (their left: facing N it's W)
    return x + lx * off.x + f[1] * off.y, y + ly * off.x + f[2] * off.y
end

-- Where a get-in starts: `entry` back from the lying spot, across the bed (p.across: from the tile they stand beside
-- toward the bed, the way vanilla faces a player before its bed clips, ISGetOnBedAction.setBeforeSitDirection).
function A.getInStart(x, y, across, entry)
    return A.offsetFrom(x, y, across, { x = -entry.x, y = -entry.y })
end

-- A quarter turn to their left or right.
function A.turn(dir, side)
    local f = A.facings[dir] or A.facings.S
    local lx, ly = f[2], -f[1]
    if side == "right" then lx, ly = -lx, -ly end
    return A.facingToward(lx, ly)
end

-- N / S / E / W from a tile offset (the larger axis), nil for none.
function A.facingToward(dx, dy)
    if dx == 0 and dy == 0 then return nil end
    if math.abs(dx) >= math.abs(dy) then return dx > 0 and "E" or "W" end
    return dy > 0 and "S" or "N"
end

-- Where the body is for a step: a sit-down, the seated loops and the stand-up (from = "front") `reach` in front of the
-- seat, facing the seat's way; standing up off a bed (from = "exit") where the get-out left them; every other step on the
-- spot (a bed's: the lying spot, facing the bed's way). x, y, facing.
function A.poseOf(p, def)
    if def ~= nil and def.from == "front" and tonumber(def.reach) ~= nil then
        local f = A.facings[p.dir] or A.facings.S
        return p.x + f[1] * def.reach, p.y + f[2] * def.reach, p.dir
    end
    if def ~= nil and def.from == "exit" and type(def.exit) == "table" then
        if type(p.exitAt) == "table" then return p.exitAt.x, p.exitAt.y, p.exitAt.dir end
        local x, y = A.offsetFrom(p.x, p.y, p.dir, def.exit)
        return x, y, A.turn(p.dir, def.exit.turn)
    end
    return p.x, p.y, p.dir
end

-- The body where this step starts: snapped there by the machine running them (another client's position comes over the
-- network), turned there everywhere.
function A.pose(shell, act, def)
    local p = act.placed
    if p == nil then return false end
    local x, y, dir = A.poseOf(p, def)
    if not p.remote then A.snap(shell, x, y, p.z) end
    A.face(shell, dir)
    return true
end

A.exitSteps = { 0, 0.25, 0.5, 0.75, 1 }   -- out of bed: stepped out this far (tiles) toward their side until they can stand

-- Where the get-out left them (A.bedExit from the lying spot, a quarter turn), stepped out away from the bed as little as
-- it takes when that point is on it. { x, y, dir }.
function A.exitSpot(p, def)
    local dir = A.turn(p.dir, def.exit.turn)
    local ex, ey = A.offsetFrom(p.x, p.y, p.dir, def.exit)
    local f = A.facings[dir]
    for _, k in ipairs(A.exitSteps) do
        local sx, sy = ex + f[1] * k, ey + f[2] * k
        if J.standable(sx, sy, p.z, true) then return { x = sx, y = sy, dir = dir } end
    end
    return { x = ex, y = ey, dir = dir }
end

-- Every flag back as it was, and the body back on the tile beside the furniture (not for a death).
function A.unplace(shell, act, why)
    local p = act and act.placed
    if p == nil then return false end
    A.seatOff(shell, act)
    act.placed = nil
    local s = p.saved or {}
    J.call(shell, "setHideWeaponModel", s.hide == true)
    J.call(shell, "setCollidable", s.collide ~= false)
    if p.remote then return true end
    J.call(shell, "setIgnoreMovement", s.ignore == true)
    -- (stood up off a seat: where the stand-up left them, in front of it, as the game leaves a player, when they can stand there)
    local def = A.catalogue[act.step]
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if why ~= "dead" and def ~= nil and def.from == "front" and not def.loop and def.next == nil and J.standable(x, y, p.z, true) then return true end
    if why ~= "dead" and def ~= nil and def.from == "exit" then return true end   -- (stood up off the bed: already there)
    if why ~= "dead" and type(p.side) == "table" and tonumber(p.side.x) ~= nil and tonumber(p.side.y) ~= nil then
        A.snap(shell, math.floor(p.side.x) + 0.5, math.floor(p.side.y) + 0.5, p.z)
    end
    return true
end

-- ---------------------------------------------------------------- playing
-- Switch the body to this step's node (the bump type, re-armed), its prop, and on the furniture again.
function A.enterStep(shell, act, id, now, how)
    local def = A.catalogue[id]
    if id ~= act.step then act.reentries = 0 end
    act.step, act.bump, act.stepMs = id, def.bump, now
    J.call(shell, "setBumpType", def.bump)
    J.call(shell, "setBumpDone", false)
    setVar(shell, "BumpDone", false)
    setVar(shell, "BumpAnimFinished", false)
    setVar(shell, "BumpFall", false)
    J.call(shell, "setBumpFall", false)
    if def.prop ~= nil then
        A.busyHands(shell, act, now)
        -- (a tool in the right hand: the one the worker holds from the stores, act.tool, if the play named one and the clip
        -- is that tool's own, def.held: the carpenter's hammering keeps its hammer though they hold the saw)
        A.giveProp(shell, act, (def.hand == "right" and def.held and act.tool) or def.prop, def.prop2, def.hand)
    elseif act.prop ~= nil then
        A.takeProp(shell, act, "step")
        if A.freeHands(shell, act) and not act.remote then A.refreshWeapon(shell) end
    end
    if act.placed ~= nil then
        if def.from == "exit" and not act.placed.remote then act.placed.exitAt = A.exitSpot(act.placed, def) end
        A.pose(shell, act, def)
        -- on a seat or lying on a bed: its height lerped in by the sit-down's or get-in's clip, held while seated or lying
        -- and through the stand-up or get-out until lowerAt; off once standing beside the bed
        -- (every entry lifts again: entering a step, even the same one put back, starts its clip over)
        if act.placed.seat ~= nil and def.from ~= "exit" and (def.furniture == "seat" or def.furniture == "bed") then
            act.lowered = false
            A.seatOn(shell, act, def.liftIn == nil, def.liftIn or act.liftVar)
            if def.liftIn ~= nil then act.liftVar = def.liftIn end
        elseif def.from == "exit" then A.seatOff(shell, act) end
    end
    A.metrics.steps = A.metrics.steps + 1
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    A.note(act, string.format("step %s (%s)%s", id, def.bump, how and (" - " .. tostring(how)) or "")
        .. (tonumber(x) and string.format(" at %.2f,%.2f", x, y) or ""), now)
end

-- Start act `id` on this body. opts: uid, n (serial), remote (another machine runs them: play it here, tell nobody),
-- owner, entry (the act asked for, when id is a later step), switchAt (fraction), place (a spot: A.place), how (for the
-- log), test (what started it). Returns true and the act, or false and why.
function A.play(shell, id, opts)
    opts = type(opts) == "table" and opts or {}
    local def = A.def(id)
    if shell == nil or def == nil then return false, "unknown_act" end
    if A.dedicated() then return false, "server" end
    local _, dead = J.call(shell, "isDead")
    if dead == true then return false, "dead" end
    if A.bodyDown(shell) then return false, "body_down" end
    local now = opts.at or J.nowMs()
    local current, held = A.alifePose(shell)
    if current ~= nil or held ~= nil then
        local anim = animations()
        if anim ~= nil and type(anim.clear) == "function" then pcall(anim.clear, shell) end
        A.metrics.alifeCleared = A.metrics.alifeCleared + 1
    end
    local old = A.live[shell]
    if old ~= nil then A.finish(shell, old, "replaced", { keepBump = true, silent = true, at = now }) end
    A.serial = A.serial + 1
    local act = { uid = opts.uid or J.shellUid(shell), id = opts.entry or id, n = tonumber(opts.n) or A.serial, startedMs = now,
        remote = opts.remote == true, owner = opts.owner, switchAt = tonumber(opts.switchAt), sentMs = 0, test = opts.test,
        heardMs = opts.remote == true and now or nil, fenceKept = 0, fenceCut = 0, reentries = 0, log = {}, tool = A.cleanTool(opts.tool) }
    A.live[shell] = act
    if type(opts.place) == "table" then A.place(shell, act, opts.place, act.remote)
    elseif not act.remote then
        local _, x = J.call(shell, "getX")
        local _, y = J.call(shell, "getY")
        if tonumber(x) ~= nil and tonumber(y) ~= nil then act.anchor = { x = tonumber(x), y = tonumber(y) } end
    end
    A.note(act, "play " .. id .. (act.remote and (" (from " .. tostring(act.owner) .. ")") or "")
        .. (current ~= nil and (" - cleared A-Life's " .. tostring(current)) or (held ~= nil and " - cleared A-Life's held pose" or "")), now, true)
    A.enterStep(shell, act, id, now, opts.how)
    -- (after the step: a prop act has marked the hands busy, so the weapon goes to its home slot, not over the book)
    local anim = animations()
    if not act.remote and anim ~= nil and type(anim.refreshWeapon) == "function" then pcall(anim.refreshWeapon, shell, false) end
    A.metrics.played = A.metrics.played + 1
    if not act.remote then A.send(shell, act, now) end
    return true, act
end

-- Move the live act on to another catalogue step (a meal from eating to drinking: Residents/DayActs.lua, S4). It stays
-- the same act: its id (the entry it started from, which the relay's phase change matches on, so the other clients step
-- it on instead of playing it afresh), its serial, its owner and its placement (on a seat the next step lifts again at
-- once), so the body stays where it is. Another A.play would finish the old act first, and that finish's unplace puts the
-- body back on the tile beside the furniture. Only the machine running them changes an act: the others follow its message.
-- opts: at (ms), how (for the log). Returns true and the act, or false and why (none, unknown_act, remote, stopping,
-- body_down).
function A.change(shell, id, opts)
    opts = type(opts) == "table" and opts or {}
    local act = shell ~= nil and A.live[shell] or nil
    if act == nil then return false, "none" end
    if A.def(id) == nil then return false, "unknown_act" end
    if act.remote then return false, "remote" end
    if act.stopping then return false, "stopping" end
    if A.bodyDown(shell) then return false, "body_down" end
    if act.step == id then return true, act end
    local now = opts.at or J.nowMs()
    A.enterStep(shell, act, id, now, "changed" .. (opts.how and (": " .. tostring(opts.how)) or ""))
    A.metrics.changed = A.metrics.changed + 1
    A.send(shell, act, now)
    return true, act
end

-- The step of ours playing on this body, or nil.
function A.current(shell)
    local act = shell ~= nil and A.live[shell] or nil
    return act and act.step or nil
end

-- The step of ours an NPC plays now, as the side that owns the world can know it: on a multiplayer server what its owner
-- last said (A.onAct; the owner says it again every resendMs, so a word older than remoteSilentMs is a lost owner), in
-- single player the act on its body. nil when none.
function A.stepOf(uid, now)
    if uid == nil then return nil end
    if type(isServer) == "function" and isServer() then
        local r = A.lastRelayed[uid]
        if type(r) ~= "table" or (now or J.nowMs()) - (tonumber(r.atMs) or 0) > A.remoteSilentMs then return nil end
        return r.phase
    end
    return A.current(J.shellOf(uid))
end

function A.quiet(uid, now)
    local untilMs = uid and A.quietUntil[uid]
    return untilMs ~= nil and (now or J.nowMs()) < untilMs
end

-- End it. A loop with an out-phase plays that first (unless opts.immediate, or the body is down): the act ends when it does.
function A.stop(shell, reason, opts)
    opts = type(opts) == "table" and opts or {}
    local act = shell ~= nil and A.live[shell] or nil
    if act == nil then return false, "none" end
    local def = A.catalogue[act.step]
    local now = opts.at or J.nowMs()
    if not opts.immediate and not act.stopping and def ~= nil and def.loop and def.out ~= nil and not A.bodyDown(shell) then
        local _, bump = A.read(shell)
        if bump == act.bump then
            act.stopping, act.stopReason = true, reason
            A.enterStep(shell, act, def.out, now, "stop: " .. tostring(reason))
            if not act.remote then A.send(shell, act, now) end
            return true, "out"
        end
    end
    A.finish(shell, act, tostring(reason or "stopped"), { at = now })
    return true, "done"
end

-- Over: our bump let go (only while it's still ours), the prop taken away, every furniture flag back, the others told.
-- opts: keepBump (someone else's pose is on now, or a new act follows), silent (tell nobody), interrupted (A-Life took
-- the body: nothing replays it for quietMs).
function A.finish(shell, act, reason, opts)
    opts = type(opts) == "table" and opts or {}
    local now = opts.at or J.nowMs()
    if A.live[shell] == act then A.live[shell] = nil end
    local _, bump = A.read(shell)
    if not opts.keepBump and bump == act.bump then
        setVar(shell, "BumpAnimFinished", true)
        J.call(shell, "setBumpDone", true)
        J.call(shell, "setBumpType", "")
    end
    A.takeProp(shell, act, reason)
    if A.freeHands(shell, act) and not act.remote and reason ~= "dead" then A.refreshWeapon(shell) end
    A.unplace(shell, act, reason)
    if opts.interrupted and act.uid ~= nil then A.quietUntil[act.uid] = now + A.quietMs end
    if not act.remote and not opts.silent then A.send(shell, act, now, true) end
    A.metrics.finished = A.metrics.finished + 1
    local heldS = (now - (act.startedMs or now)) / 1000
    if act.uid ~= nil then A.ended[act.uid] = { reason = reason, step = act.step, heldS = heldS, atMs = now, id = act.id } end
    A.note(act, string.format("end: %s (step %s, %.1f s)", tostring(reason), tostring(act.step), heldS), now, not act.remote)
end

-- The one-shot is over: its next step, or the act ends.
function A.advance(shell, act, now, how)
    local def = A.catalogue[act.step]
    if def ~= nil and def.next ~= nil then
        A.enterStep(shell, act, def.next, now, how)
        if not act.remote then A.send(shell, act, now) end
        return true
    end
    A.finish(shell, act, act.stopping and ("stopped: " .. tostring(act.stopReason)) or "done", { at = now, silent = act.remote })
    return false
end

-- Keep a live act as it should be: the prop in hand (and the hands marked busy), the step's facing on the furniture
-- (A-Life's fence turns idle NPCs toward sounds every 1.2 s, Fence.faceHeardSound).
function A.renew(shell, now)
    local act = shell ~= nil and A.live[shell] or nil
    if act == nil then return false end
    if act.prop ~= nil then
        A.giveProp(shell, act, act.propType, act.prop2Type, act.propHand)
        A.busyHands(shell, act, now or J.nowMs())
    end
    local def = A.catalogue[act.step]
    if act.placed == nil and act.faceDir ~= nil then A.face(shell, act.faceDir) end
    if act.placed ~= nil then
        local _, _, dir = A.poseOf(act.placed, def)
        A.face(shell, dir)
    end
    return true
end

-- The machine running them, while our step is on: a body pushed off its step's pose on furniture (A.driftTiles) goes
-- straight back; one on the floor pushed past A.pushTiles from where its act started is noted there. Either way
-- "actPushed" { shell, act, x, y, z (where the push left it), fromX, fromY (where it was) } is emitted. true when it was pushed.
function A.holdPlace(shell, act, def, now)
    local p = act.placed
    if act.remote or (p ~= nil and p.remote) then return false end
    local ax, ay, limit
    if p ~= nil then
        ax, ay = A.poseOf(p, def)
        limit = A.driftTiles
    elseif type(act.anchor) == "table" then
        ax, ay, limit = act.anchor.x, act.anchor.y, A.pushTiles
    else
        return false
    end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil or tonumber(ax) == nil or tonumber(ay) == nil then return false end
    local d2 = (x - ax) ^ 2 + (y - ay) ^ 2
    if d2 <= limit * limit then return false end
    local _, z = J.call(shell, "getZ")
    z = tonumber(z) or (p and p.z) or 0
    if p ~= nil then A.snap(shell, ax, ay, p.z) else act.anchor = { x = x, y = y } end
    A.metrics.pushed = (A.metrics.pushed or 0) + 1
    A.note(act, string.format("pushed %.2f tiles off %s%s", math.sqrt(d2), p ~= nil and "its place" or "where it started",
        p ~= nil and ": put back" or ""), now, true)
    J.emit("actPushed", { shell = shell, act = act, x = x, y = y, z = z, fromX = ax, fromY = ay })
    return true
end

-- Who ended an act that's no longer on (for the log and reports).
function A.whoCleared(shell, act, state, bump, done, current, now)
    if current ~= nil then return "A-Life's " .. tostring(current) end
    if A.hitState(state) or A.bodyDown(shell) then return "a hit or a fall (" .. tostring(state) .. ")" end
    if bump ~= "" and not A.isOurs(bump) then return "another animation (" .. tostring(bump) .. ")" end
    if act.cutMs ~= nil and (now or J.nowMs()) - act.cutMs < 1000 then return "the fence (wrap off)" end
    if done then return "A-Life cleared it (now " .. (state ~= "" and state or "?") .. ")" end
    return "unknown (state " .. tostring(state) .. ", bump '" .. tostring(bump) .. "')"
end

-- One act, once a tick: chains move on, a cleared act ends (the reconcile), the owner re-sends.
function A.update(shell, act, now)
    local _, dead = J.call(shell, "isDead")
    if dead == true then return A.onDeath(shell) end
    if not A.inWorld(shell) then return A.finish(shell, act, "unbound", { at = now, keepBump = true, silent = act.remote }) end
    if J.isMultiplayerClient() and act.uid ~= nil then   -- the NPC changed hands
        local here = A.runsHere(act.uid, shell)
        if act.remote and here then
            act.remote, act.owner, act.sentMs, act.heardMs = false, nil, 0, nil
            if act.placed then act.placed.remote = false end
            A.note(act, "this machine runs them now: carrying on as the owner", now, true)
        elseif not act.remote and not here then
            -- (its position is the new owner's now: no more snapping, and on the end no move to the side tile)
            act.remote, act.heardMs = true, now
            if act.placed then act.placed.remote = true end
            A.note(act, "another machine runs them now", now, true)
        end
    end
    if act.remote and now - (act.heardMs or act.startedMs or now) > A.remoteSilentMs then
        -- the owner re-sends every resendMs while an act lasts: two missed means it's gone (left, or handed on to a machine
        -- that never heard of the act), and an act nobody will stop must not stick here
        return A.finish(shell, act, string.format("the owner went quiet (nothing heard for %.0f s)", (now - (act.heardMs or act.startedMs or now)) / 1000),
            { at = now, silent = true })
    end
    local def = A.catalogue[act.step]
    if def == nil then return A.finish(shell, act, "unknown step " .. tostring(act.step), { at = now }) end
    local state, bump, done, finished = A.read(shell)
    if def.lowerAt ~= nil and not act.lowered and act.placed ~= nil and act.placed.lifted then
        local f = A.fraction(shell, A.nodeOf(act.bump))
        if (f ~= nil and f >= def.lowerAt) or (f == nil and now - (act.stepMs or now) >= (def.lowerMs or A.lowerMs)) then
            act.lowered = true
            A.seatOff(shell, act)
        end
    end
    if bump == act.bump then
        if def.loop and def.forMs ~= nil and now - (act.stepMs or now) >= def.forMs then
            return A.advance(shell, act, now, string.format("after %.1f s", def.forMs / 1000))
        end
        if not def.loop then
            local elapsed = now - (act.stepMs or now)
            if finished and elapsed >= A.minOneShotMs then return A.advance(shell, act, now, "end event, still " .. state) end
            if act.switchAt ~= nil and def.next ~= nil and elapsed >= A.minOneShotMs then
                local f = A.fraction(shell, A.nodeOf(act.bump))
                if f ~= nil and f >= act.switchAt then return A.advance(shell, act, now, string.format("at %.2f of the clip, in %s", f, state)) end
            end
            if elapsed >= A.oneShotTimeoutMs then return A.advance(shell, act, now, "timed out in " .. state) end
        end
        if not act.remote then A.holdPlace(shell, act, def, now) end
        A.renew(shell, now)
    else
        local current = A.alifePose(shell)
        local natural = bump == "" and not done and current == nil and not A.bodyDown(shell) and not A.hitState(state)
        if natural and not def.loop and now - (act.stepMs or now) >= A.minOneShotMs then
            return A.advance(shell, act, now, "after the end, from " .. (state ~= "" and state or "?"))
        end
        if natural and def.loop and act.reentries < A.maxReentries and now - (act.stepMs or now) < A.reentryMs then
            local n = act.reentries + 1
            A.enterStep(shell, act, act.step, now, "entered again: it dropped to " .. (state ~= "" and state or "?"))
            act.reentries = n
            A.metrics.reentered = A.metrics.reentered + 1
            return
        end
        if act.remote then
            -- another client: A-Life's sync or a network update may clear it; the owner says when it's really over
            if current == nil and bump == "" and now - (act.reassertedMs or 0) >= A.reassertMs then
                act.reassertedMs, act.replacedMs = now, nil
                A.enterStep(shell, act, act.step, now, "put back (cleared here, state " .. (state ~= "" and state or "?") .. ")")
                A.metrics.reasserted = A.metrics.reasserted + 1
            elseif current ~= nil then
                if act.replacedMs == nil then A.seatOff(shell, act) end   -- (not drawn lifted under A-Life's own animation)
                act.replacedMs = act.replacedMs or now
                if now - act.replacedMs >= A.remoteGraceMs then
                    A.finish(shell, act, "replaced by A-Life's " .. tostring(current) .. " (no stop came)", { at = now, keepBump = true, silent = true })
                end
            end
            return
        end
        A.metrics.cleared = A.metrics.cleared + 1
        return A.finish(shell, act, "cleared by " .. A.whoCleared(shell, act, state, bump, done, current, now),
            { at = now, keepBump = true, interrupted = true })
    end
    if not act.remote and now - (act.sentMs or 0) >= A.resendMs then A.send(shell, act, now) end
end

-- Is our prop still in their hand? Noted once per act when it isn't (spike: the book didn't show while reading).
function A.watchProp(shell, act, now)
    if act.prop == nil or act.propLost then return end
    local hand = act.propHand or "left"
    local held = A.attachedAt(shell, hand)
    if held == act.prop then return end
    local _, t = J.call(held, "getFullType")
    act.propLost = true
    A.note(act, string.format("prop %s no longer on their %s hand: %s there", tostring(act.propType), hand, tostring(t or "nothing")), now, true)
end

A.registerPropLocations()
if Events ~= nil and Events.OnGameBoot then Events.OnGameBoot.Add(A.registerPropLocations) end

function A.tick(now)
    now = now or J.nowMs()
    for shell, act in pairs(A.live) do
        pcall(A.watchProp, shell, act, now)
        local ok, err = pcall(A.update, shell, act, now)
        if not ok then
            J.log("acts: update failed: " .. tostring(err))
            if A.live[shell] == act then A.live[shell] = nil end
        end
    end
end

-- Died with an act on: the prop out of their inventory (the corpse would keep it), furniture flags back.
function A.onDeath(shell)
    local act = shell ~= nil and A.live[shell] or nil
    if act == nil then return false end
    A.metrics.deaths = A.metrics.deaths + 1
    local had = act.propType
    local carried = false
    if act.prop ~= nil then
        local _, inventory = J.call(shell, "getInventory")
        local _, has = J.call(inventory, "contains", act.prop)
        carried = has == true
    end
    A.note(act, "died" .. (had and (" holding " .. had .. (carried and " (in their inventory)" or " (not in their inventory)")) or ""), nil, true)
    if not A.removePropOnDeath then act.prop, act.propType = nil, nil end   -- (test 7: left for the corpse)
    A.finish(shell, act, "dead", { keepBump = true, silent = true })
    return true
end

-- ---------------------------------------------------------------- the fence and A-Life's sync (wraps)
-- The fence's cut (Fence.exitStandingReaction, run when cutsReaction says a foreign bump in the bumped state must end):
-- false (not cut) for a bump of ours this machine has live; everything else goes to A-Life.
function A.keeps(shell)
    local act = shell ~= nil and A.live[shell] or nil
    if act == nil then return false end
    local state, bump = A.read(shell)
    if state ~= "bumped" or not A.isOurs(bump) or bump ~= act.bump then return false end
    if A.fenceWrap ~= true then
        act.cutMs, act.fenceCut = J.nowMs(), (act.fenceCut or 0) + 1
        A.metrics.fenceCut = A.metrics.fenceCut + 1
        return false
    end
    act.fenceKept = (act.fenceKept or 0) + 1
    A.metrics.fenceKept = A.metrics.fenceKept + 1
    return true
end

-- This act rides out the blow just landed: A-Life's hit cleanup leaves its bump on for A.hitHoldMs (A.hitResidueWrap).
function A.holdThroughHit(shell, now)
    local act = shell ~= nil and A.live[shell] or nil
    if act == nil then return false end
    act.hitHoldUntil = (now or J.nowMs()) + A.hitHoldMs
    return true
end

-- Fence.clearHitResidue: the hit's residue goes as A-Life clears it (hit reaction, stagger, knockdown), but a bump of ours
-- held through the hit (A.holdThroughHit) is put straight back in the same call, before the animation reads it, so the
-- step plays on rather than starting over.
function A.hitResidueWrap(original)
    return function(shell, ...)
        local act = shell ~= nil and A.live[shell] or nil
        local held = act ~= nil and act.hitHoldUntil ~= nil and J.nowMs() < act.hitHoldUntil and act.bump or nil
        if held ~= nil then
            local _, bump = J.call(shell, "getBumpType")
            if tostring(bump or "") ~= held then held = nil end
        end
        local r1, r2 = original(shell, ...)
        if held ~= nil then
            local _, bump = J.call(shell, "getBumpType")
            if tostring(bump or "") ~= held then
                J.call(shell, "setBumpType", held)
                J.call(shell, "setBumpDone", false)
                setVar(shell, "BumpDone", false)
                act.hitHeld = (act.hitHeld or 0) + 1
                A.metrics.hitHeld = (A.metrics.hitHeld or 0) + 1
            end
        end
        return r1, r2
    end
end

-- Another client, after A-Life's "normal" cleared the body: our live act back on it.
function A.reassert(shell, now)
    local act = shell ~= nil and A.live[shell] or nil
    if act == nil then return false end
    local _, bump = J.call(shell, "getBumpType")
    if tostring(bump or "") == act.bump then return false end
    now = now or J.nowMs()
    act.reassertedMs = now
    A.enterStep(shell, act, act.step, now, "put back after A-Life's normal")
    A.metrics.reasserted = A.metrics.reasserted + 1
    return true
end

-- ---------------------------------------------------------------- the relay (multiplayer)
function A.message(shell, act, stop)
    local _, onlineId = J.call(shell, "getOnlineID")
    -- (test: a spike test's act stays one on the other clients, so a new owner after a handoff never takes it for a block's)
    local msg = { uid = act.uid, onlineId = tonumber(onlineId), n = act.n, phase = stop and "stop" or act.step,
        id = (not stop) and act.id or nil, switchAt = act.switchAt, test = act.test ~= nil or nil, tool = (not stop) and act.tool or nil }
    local p = act.placed
    if p ~= nil and not stop then
        msg.placed = { x = p.x, y = p.y, z = p.z, dir = p.dir, across = p.across, bed = p.bed, seat = p.seat }
    end
    return msg
end

-- The owner: tell the server (which passes it on). Single player: nobody to tell.
function A.send(shell, act, now, stop)
    act.sentMs = now or J.nowMs()
    if not J.isMultiplayerClient() or type(sendClientCommand) ~= "function" or act.uid == nil then return false end
    local ok = pcall(sendClientCommand, J.MODULE, "act", A.message(shell, act, stop))
    if ok then A.metrics.sent = A.metrics.sent + 1 end
    return ok
end

function A.key(args)
    return tostring(args.uid) .. ":" .. tostring(args.n) .. ":" .. tostring(args.phase) .. ":" .. tostring(args.owner)
end

-- The player running this NPC's AI, as the server sees it: the engine's owner of the bound shell, else the player A-Life
-- takes its reports from. nil and why when nobody.
function A.ownerOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and uid ~= nil and watchdog.bindings[uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    if shell == nil then return nil, "not_bound" end
    local _, owner = J.call(shell, "getOwnerPlayer")
    if owner ~= nil then return owner, "engine" end
    if binding.reportOwner ~= nil then return binding.reportOwner, "reports" end
    return nil, "no_owner"
end

-- Does this player run the NPC (may they say what it plays)?
function A.senderOwns(player, uid)
    if player == nil then return false, "no_sender" end
    local owner, why = A.ownerOf(uid)
    if owner == nil then return false, why end
    if owner == player then return true, why end
    local a, b = J.username(owner), J.username(player)
    if a ~= nil and a == b then return true, why end
    return false, "not_owner"
end

-- Server: a message only goes through within the rate (stops always do).
function A.rateOk(uid, now, stop)
    local r = A.rate[uid]
    if r == nil or now - r.since >= A.rateWindowMs then
        r = { since = now, n = 0 }
        A.rate[uid] = r
    end
    if stop then return true end
    r.n = r.n + 1
    return r.n <= A.rateMax
end

local function cleanPlaced(p)
    if type(p) ~= "table" or tonumber(p.x) == nil or tonumber(p.y) == nil then return nil end
    local out = { x = tonumber(p.x), y = tonumber(p.y), z = tonumber(p.z) or 0, dir = A.facings[p.dir] and p.dir or nil,
        across = A.facings[p.across] and p.across or nil }
    if type(p.bed) == "table" and tonumber(p.bed.x) ~= nil then out.bed = { x = tonumber(p.bed.x), y = tonumber(p.bed.y), z = tonumber(p.bed.z) or 0 } end
    if type(p.seat) == "table" and tonumber(p.seat.x) ~= nil then
        out.seat = { x = tonumber(p.seat.x), y = tonumber(p.seat.y), z = tonumber(p.seat.z) or 0, kind = p.seat.kind == "bed" and "bed" or "seat" }
    end
    return out
end

-- Server: an owner's message. Refused unless the sender runs that NPC; passed on to every client ("actSync").
function A.onAct(player, args, now)
    if type(args) ~= "table" or type(args.uid) ~= "string" or #args.uid > 64 then return false, "bad_message" end
    local phase = tostring(args.phase or "")
    local stop = phase == "stop"
    if not stop and (A.catalogue[phase] == nil or (args.id ~= nil and A.catalogue[args.id] == nil)) then return false, "bad_phase" end
    local owns, why = A.senderOwns(player, args.uid)
    if not owns then
        A.metrics.refused = A.metrics.refused + 1
        J.log(string.format("acts: refused %s's message about %s (%s)", tostring(J.username(player) or "?"), args.uid, tostring(why)))
        return false, why
    end
    now = now or J.nowMs()
    if not A.rateOk(args.uid, now, stop) then
        A.metrics.limited = A.metrics.limited + 1
        return false, "rate"
    end
    local placed = cleanPlaced(args.placed)
    local seen = A.serverFacing[args.uid]
    if placed ~= nil and placed.dir ~= nil and seen ~= nil then
        J.log(string.format("acts: furniture facing at %s,%s: server %s, owner %s (%s)", tostring(seen.x), tostring(seen.y),
            tostring(seen.facing), placed.dir, seen.facing == placed.dir and "same" or "DIFFERENT"))
        A.serverFacing[args.uid] = nil
    end
    local out = { uid = args.uid, onlineId = tonumber(args.onlineId), n = tonumber(args.n), phase = phase,
        id = (not stop) and args.id or nil, switchAt = tonumber(args.switchAt), placed = placed, owner = J.username(player) or "?",
        test = args.test == true or nil, tool = (not stop) and A.cleanTool(args.tool) or nil }
    if type(sendServerCommand) == "function" then pcall(sendServerCommand, J.MODULE, "actSync", out) end
    A.lastRelayed[args.uid] = (not stop) and { id = out.id, phase = phase, test = out.test, atMs = now } or nil
    A.metrics.relayed = A.metrics.relayed + 1
    return true
end

-- The same furniture placement (a live act's and a message's): none on either, or the same spot and floor.
function A.samePlace(p, q)
    if type(p) ~= "table" or type(q) ~= "table" then return type(p) ~= "table" and type(q) ~= "table" end
    local px, py, qx, qy = tonumber(p.x), tonumber(p.y), tonumber(q.x), tonumber(q.y)
    return px ~= nil and qx ~= nil and math.abs(px - qx) < 0.01 and math.abs(py - qy) < 0.01
        and math.floor(tonumber(p.z) or 0) == math.floor(tonumber(q.z) or 0)
end

-- Another client: what the owner plays, on this machine's copy of the NPC.
function A.receive(args, now)
    if type(args) ~= "table" or type(args.uid) ~= "string" then return false, "bad_message" end
    A.metrics.received = A.metrics.received + 1
    now = now or J.nowMs()
    local shell = J.shellOf(args.uid, args.onlineId)
    if shell == nil then return false, "no_shell" end
    if A.runsHere(args.uid, shell) then return false, "ours" end
    local phase = tostring(args.phase or "stop")
    local key = A.key(args)
    local act = A.live[shell]
    local live = act ~= nil and act.remote
    if key == A.lastKey[args.uid] and live and act.step == phase then
        act.heardMs = now   -- (the owner's re-send: still on there)
        A.metrics.repeats = A.metrics.repeats + 1
        return false, "repeat"
    end
    A.lastKey[args.uid] = key
    if phase == "stop" or args.id == nil then
        if live then A.finish(shell, act, "stopped by " .. tostring(args.owner), { at = now, silent = true }) end
        return true, "stopped"
    end
    if A.catalogue[phase] == nil then return false, "bad_phase" end
    A.metrics.applied = A.metrics.applied + 1
    if live and act.step == phase then
        act.n, act.owner, act.heardMs = tonumber(args.n), args.owner, now
        act.test = args.test == true and "relayed" or nil   -- (the owner's latest word on what it is)
        return true, "same"
    end
    -- a step of the act already on here (a chain's next, an out-phase, an A.change): the same id, serial and placement.
    -- The owner can be a new one: after a handoff the new owner carries the same act on (the day module adopts it), and
    -- a change it makes before its first re-send reached here mustn't play the act afresh (a replay's finish lowers the
    -- seat's lift and makes the props again)
    if live and act.id == args.id and act.n == tonumber(args.n) and A.samePlace(act.placed, args.placed) then
        act.owner, act.heardMs = args.owner, now
        A.enterStep(shell, act, phase, now, "from " .. tostring(args.owner))
        return true, "phase"
    end
    local place = nil
    if type(args.placed) == "table" then
        place = { x = args.placed.x, y = args.placed.y, z = args.placed.z, dir = args.placed.dir, across = args.placed.across, bed = args.placed.bed,
            seat = args.placed.seat }
    end
    local ok, why = A.play(shell, phase, { remote = true, uid = args.uid, n = args.n, owner = args.owner, entry = args.id, tool = args.tool,
        switchAt = args.switchAt, place = place, at = now, how = "from " .. tostring(args.owner), test = args.test == true and "relayed" or nil })
    if ok then return true, "played" end
    return false, why
end

-- ---------------------------------------------------------------- furniture near a spot (beds and seats: J.ActsPlace, the spike's menu)
A.bedWords = J.Residents.bedWords
A.seatWords = { "chair", "couch", "sofa", "bench", "stool", "seat", "pew" }

local function hasWord(name, words)
    local l = lower(name)
    for _, w in ipairs(words) do if string.find(l, w, 1, true) then return true end end
    return false
end

-- "bed", "seat" or nil, from the tile's name (the game flags chairs, couches and benches as beds too: Residents' bed count
-- tells them apart the same way, R.bedPlaces).
function A.furnitureKind(object)
    local _, props = J.call(object, "getProperties")
    if props == nil then return nil end
    local _, name = J.call(props, "get", "CustomName")
    local _, group = J.call(props, "get", "GroupName")
    local label = tostring(name or "") .. " " .. tostring(group or "")
    local flagged = false
    if IsoFlagType ~= nil then
        local _, isBed = J.call(props, "has", IsoFlagType.bed)
        flagged = isBed == true
    end
    if hasWord(label, A.seatWords) then return "seat" end
    if flagged and hasWord(label, A.bedWords) then return "bed" end
    return nil
end

function A.furnitureOn(square, kind)
    local _, objects = J.call(square, "getObjects")
    local _, n = J.call(objects, "size")
    for i = 0, (tonumber(n) or 0) - 1 do
        local _, o = J.call(objects, "get", i)
        if o ~= nil and A.furnitureKind(o) == kind then return o end
    end
    return nil
end

-- The facing the game gives this furniture (SeatingManager: N / S / E / W; "S" when it knows none), or nil.
function A.facingOf(object)
    if object == nil or SeatingManager == nil or type(SeatingManager.getInstance) ~= "function" then return nil end
    local okI, manager = pcall(SeatingManager.getInstance)
    if not okI or manager == nil then return nil end
    local ok, facing = J.call(manager, "getFacingDirection", object)
    if ok and A.facings[facing] then return facing end
    return nil
end

function A.facingAt(x, y, z, kind)
    local okCell, cell = false, nil
    if type(getCell) == "function" then okCell, cell = pcall(getCell) end
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0), J.floorOf(z))
    local o = sq ~= nil and A.furnitureOn(sq, kind) or nil
    return A.facingOf(o), o
end

-- ---------------------------------------------------------------- the spike's debug command (server side)
-- [A-Life Jimmy] > Debug > Animations (spike) sends "actTest": single player runs it here; on a server it goes to the
-- player running that NPC (only their machine can play it). For furniture the server also reads the facing itself, to log
-- beside the owner's (the bed-facing check on the dedicated server, daily-life.md 7.1.6).
function A.onActTest(player, args)
    if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
    if type(args) ~= "table" then return end
    if not J.isMultiplayer() then
        local T = J.ActsTest
        if T ~= nil and type(T.run) == "function" then return T.run(args, player) end
        return J.log("acts: the spike's test runner isn't loaded")
    end
    local furniture = type(args.bed) == "table" and args.bed or (type(args.seat) == "table" and args.seat or nil)
    if furniture ~= nil and type(args.uid) == "string" then
        local kind = type(args.bed) == "table" and "bed" or "seat"
        local facing = A.facingAt(furniture.x, furniture.y, furniture.z, kind)
        A.serverFacing[args.uid] = { facing = facing or "?", x = furniture.x, y = furniture.y, z = furniture.z, atMs = J.nowMs() }
        J.log(string.format("acts: the server reads the %s at %s,%s facing %s", kind, tostring(furniture.x), tostring(furniture.y), tostring(facing or "?")))
    end
    local owner, why = A.ownerOf(args.uid)
    if owner == nil then
        J.log("acts: test for " .. tostring(args.uid) .. " not sent: " .. tostring(why))
        return J.notice(player, "IGUI_ALJ_Acts_NoOwner")
    end
    args.from = J.username(player)
    if type(sendServerCommand) == "function" then pcall(sendServerCommand, owner, J.MODULE, "actTest", args) end
    if owner ~= player then J.notice(player, "IGUI_ALJ_Acts_Sent", J.username(owner) or "?") end
end

-- ---------------------------------------------------------------- reports
function A.describe(shell, uid, now)
    now = now or J.nowMs()
    local lines = {}
    local state, bump, done, finished = A.read(shell)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    local _, dir = J.call(shell, "getDir")
    local current, held = A.alifePose(shell)
    local act = shell ~= nil and A.live[shell] or nil
    lines[#lines + 1] = string.format("%s: state %s, bump '%s' (done %s, anim finished %s), at %s, facing %s",
        tostring(uid or J.shellUid(shell) or "?"), state, bump, tostring(done), tostring(finished),
        tonumber(x) and string.format("%.2f,%.2f,%.1f", x, y, tonumber(z) or 0) or "?", tostring(dir))
    lines[#lines + 1] = "  A-Life: preset " .. tostring(current or "none") .. ", held bump " .. tostring(held or "none")
        .. ", runs here " .. tostring(A.runsHere(uid, shell))
    local _, left = J.call(shell, "getSecondaryHandItem")
    local _, right = J.call(shell, "getPrimaryHandItem")
    local _, lt = J.call(left, "getFullType")
    local _, rt = J.call(right, "getFullType")
    local onLeft, onRight = A.attachedAt(shell, "left"), A.attachedAt(shell, "right")
    local _, alt = J.call(onLeft, "getFullType")
    local _, art = J.call(onRight, "getFullType")
    local mine = act ~= nil and act.prop ~= nil and ((onLeft == act.prop and "on their left hand") or (onRight == act.prop and "on their right hand")
        or "NOT on their hand") or "none"
    lines[#lines + 1] = string.format("  hands: left %s, right %s; on the prop bones: left %s, right %s; our prop %s", tostring(lt or "empty"),
        tostring(rt or "empty"), tostring(alt or "nothing"), tostring(art or "nothing"), mine)
    if A.isOurs(bump) then
        local f = A.fraction(shell, A.nodeOf(bump))
        lines[#lines + 1] = "  node " .. bump .. ": " .. (f ~= nil and string.format("playing, %.2f through its clip", f) or "NOT playing (not loaded, or blending out)")
    end
    if act ~= nil then
        lines[#lines + 1] = string.format("  act %s, step %s, %s, held %.1f s, serial %s%s%s%s, fence kept it %d times, cut %d",
            tostring(act.id), tostring(act.step), act.remote and ("played from " .. tostring(act.owner)) or "owner",
            (now - (act.startedMs or now)) / 1000, tostring(act.n), act.propType and (", prop " .. act.propType) or "",
            act.switchAt and string.format(", switch at %.2f", act.switchAt) or "",
            act.placed and string.format(", on furniture at %.2f,%.2f facing %s", act.placed.x, act.placed.y, tostring(act.placed.dir)) or "",
            act.fenceKept or 0, act.fenceCut or 0)
        for _, l in ipairs(act.log or {}) do lines[#lines + 1] = "    " .. l end
    else
        lines[#lines + 1] = "  no act of ours live"
    end
    local e = uid and A.ended[uid]
    if e ~= nil then
        lines[#lines + 1] = string.format("  last act ended %.1f s ago: %s (step %s, held %.1f s)", (now - e.atMs) / 1000,
            tostring(e.reason), tostring(e.step), e.heldS or 0)
    end
    if uid and A.quiet(uid, now) then lines[#lines + 1] = string.format("  quiet for %.0f s more", (A.quietUntil[uid] - now) / 1000) end
    return lines
end

function A.metricsLine()
    local m = A.metrics
    return string.format("played %d, steps %d, ended %d, cleared by others %d, A-Life poses cleared first %d, fence kept %d / cut %d, "
        .. "relay sent %d received %d applied %d repeats %d refused %d rate-limited %d passed on %d, put back %d, re-entered %d, "
        .. "props removed %d, deaths %d, changed %d; fence wrap %s", m.played, m.steps, m.finished, m.cleared, m.alifeCleared, m.fenceKept,
        m.fenceCut, m.sent, m.received, m.applied, m.repeats, m.refused, m.limited, m.relayed, m.reasserted, m.reentered,
        m.propsRemoved, m.deaths, m.changed or 0, A.fenceWrap and "on" or "off")
end

-- ---------------------------------------------------------------- the feature
J.feature{
    id = "acts",
    diag = function(delta, side)
        if side == "world" then return { acts_refused = delta("acts_refused", A.metrics.refused), acts_relayed = delta("acts_relayed", A.metrics.relayed) } end
        return { acts_played = delta("acts_played", A.metrics.played), acts_cleared = delta("acts_cleared", A.metrics.cleared),
            acts_fence_kept = delta("acts_fence_kept", A.metrics.fenceKept) }
    end,
    commands = {
        act = function(player, args) A.onAct(player, args) end,
        actTest = function(player, args) A.onActTest(player, args) end,
    },
    install = function()
        J.wrap("acts", "ProjectALife.AIFence", "exitStandingReaction", function(original)
            return function(shell, ...)
                local ok, keep = pcall(A.keeps, shell)
                if ok and keep then return false end
                return original(shell, ...)
            end
        end)
        -- (only riding out a blow needs it: without it a blow ends an act at once, as before, and acts carry on)
        local fence = ProjectALife and ProjectALife.AIFence
        if type(fence) == "table" and type(fence.clearHitResidue) == "function" then
            J.wrap("acts", "ProjectALife.AIFence", "clearHitResidue", A.hitResidueWrap)
        end
        J.wrap("acts", "ProjectALife.Animations", "applyRemote", function(original)
            return function(shell, id, serial, ...)
                local r1, r2 = original(shell, id, serial, ...)
                if id == "normal" and shell ~= nil and A.live[shell] ~= nil then pcall(A.reassert, shell) end
                return r1, r2
            end
        end)
    end,
}

J.on("actorDied", function(e) if type(e) == "table" and e.shell ~= nil then pcall(A.onDeath, e.shell) end end)

if Events ~= nil then
    if Events.OnTick then
        Events.OnTick.Add(function()
            if J.isEmpty(A.live) then return end
            A.tick(J.nowMs())
        end)
    end
    if Events.OnZombieDead then Events.OnZombieDead.Add(function(zombie) pcall(A.onDeath, zombie) end) end
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module ~= J.MODULE or command ~= "actSync" then return end
            local ok, err = pcall(A.receive, args)
            if not ok then J.log("acts: relay failed: " .. tostring(err)) end
        end)
    end
end

return A
