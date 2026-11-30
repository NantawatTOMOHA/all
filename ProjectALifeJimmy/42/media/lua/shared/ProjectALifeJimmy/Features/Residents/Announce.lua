-- Residents say what they're off to do: when a resident's task (memory.jimmyTask, Tasks.lua)
-- changes to a different kind of work - a new post, a body to move, a weapon to fetch, a
-- job - they say one short line ("Heading to the Gate.", "I'll deal with that body."). Not
-- while they walk, not for each patrol point, not on the first task they're given.
--   text   the server says it (A-Life's Speech.say: everyone within earshot sees it)
--   voice  the machine running the NPC plays A-Life's "order acknowledged" clip (no caption,
--          so the text isn't doubled)
--   stuck  once when they start stepping round an obstacle: "Can't get through here..."
--   watch  a clock watch's hand-over: the guard going off and the relief each say a line, and the relief salutes
-- At most one line per resident every cooldownMs, only with a player within `near` tiles,
-- and several at once are spaced out. Sandbox Residents_Announce: off / text / text and voice.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local A = { cooldownMs = 45000, near = 20, earshot = 25, spacingMs = 1200, voiceEveryMs = 1000,
    lastAt = {}, queue = {}, seen = {}, mourned = {}, voicedAt = {}, kinds = {}, nextVoice = 0,
    metrics = { said = 0, voiced = 0, stuck = 0, handovers = 0, saluted = 0 } }
R.announce = A

-- Each kind of line is a set of variations in Translate/EN/IG_UI.json (IGUI_ALJ_Announce_<Kind>_1..n,
-- %1 = the post, weapon, job, place or name). A.lines[kind] reads them in the current language.
A.linePrefix = {
    guard = "Guard",
    body_get = "BodyGet",
    body_carry = "BodyCarry",
    cleanup = "Cleanup",
    fetch = "Fetch",
    fetch_any = "FetchAny",
    train = "Train",
    work = "Work",
    woodcutter = "Woodcutter",
    carpenter = "Carpenter",
    patrol = "Patrol",
    mission_out = "MissionOut",
    alert = "Alert",
    follow = "Follow",
    wait = "Wait",
    escort = "Escort",
    rest = "Rest",
    grieve = "Grieve",
    stuck = "Stuck",
    relieving = "Relieving",       -- clock watches (Residents/Shifts.lua): off to relieve a guard,
    sleep = "Sleep",               -- to their sleep window,
    handover_out = "HandoverOut",  -- and the swap: the guard going off ("Your watch.")
    handover_in = "HandoverIn",    -- and the relief ("Get some rest.")
    relax = "Rest",                -- the day plan's filler (DayPlan.lua): off a post to relax, the same lines as resting,
    meal = "Rest",                 -- and its meals and other free acts (S4): off a post to eat, smoke, read or exercise
    smoke = "Rest",
    read = "Rest",
    exercise = "Rest",
    trade = "Trade",               -- a resident trader to their stall (Residents/TraderShop.lua)
}
A.lines = setmetatable({}, { __index = function(_, kind)
    local name = A.linePrefix[kind]
    return name and J.lines("IGUI_ALJ_" .. "Announce_" .. name) or nil
end })

-- A random pick (the game's), else one that still varies.
local function roll(now)
    if type(ZombRand) == "function" then
        local ok, n = pcall(ZombRand, 1000)
        if ok and tonumber(n) then return n end
    end
    return A.metrics.said + #A.queue + math.floor((now or 0) / 1000)
end

local function mode()
    local value = tonumber(J.opt("Residents_Announce", 3)) or 3
    return value <= 1 and "off" or value == 2 and "text" or "voice"
end
A.mode = mode

-- A line for this task, picked by a number (varies it without randomness in tests).
function A.lineFor(task, pick)
    if type(task) ~= "table" or task.kind == nil then return nil end
    local key, detail = task.kind, task.detail
    if key == "work" and A.lines[tostring(task.job)] then key = tostring(task.job) end
    if key == "fetch" and (detail == nil or detail == "") then key = "fetch_any" end
    local list = A.lines[key]
    if list == nil or #list == 0 then return nil end
    local line = list[((tonumber(pick) or 0) % #list) + 1]
    if string.find(line, "%1", 1, true) then
        if detail == nil or detail == "" then return nil end
        line = string.gsub(line, "%%1", function() return tostring(detail) end)
        line = string.gsub(line, " a ([AEIOUaeiou])", " an %1")   -- "an Ambusher"
        line = string.gsub(line, "^%l", string.upper)            -- "The Gate. Got it."
    end
    return line
end

-- Kinds that are the same task in other words: no line between them (the day plan switched on or off turned every
-- resting resident's "rest" into "relax" or back; its meals and free acts follow each other every hour or two, and a
-- line or the voice clip at each would be chatter). Going to sleep, or off a post, still speaks.
A.alike = { relax = "rest", meal = "rest", smoke = "rest", read = "rest", exercise = "rest" }

-- Worth saying: a different kind of task (or a different post/job/weapon), not the first.
function A.changed(before, after)
    if type(before) ~= "table" or type(after) ~= "table" or after.kind == nil then return false end
    local b, a = A.alike[before.kind] or before.kind, A.alike[after.kind] or after.kind
    return b ~= a or before.detail ~= after.detail
end

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    if type(binding) == "table" and binding.shell ~= nil then return binding.shell end
    local speech = ProjectALife and ProjectALife.Speech
    if speech and type(speech.findShell) == "function" then
        local ok, shell = pcall(speech.findShell, uid)
        if ok then return shell end
    end
    return nil
end

local function playerNear(x, y)
    local positions = R.playerPositions and R.playerPositions() or {}
    for _, p in ipairs(positions) do
        if (p.x - x) ^ 2 + (p.y - y) ^ 2 <= A.near * A.near then return true end
    end
    return false
end

-- Server / single player: the task changed; queue its line (spaced out, cooled down).
function A.taskChanged(record, before, after, now)
    if mode() == "off" or not A.changed(before, after) then return false end
    now = now or J.nowMs()
    if now < (A.lastAt[record.uid] or 0) + A.cooldownMs then return false end
    if after.kind == "grieve" then   -- one of them speaks for each loss, not all of them
        if A.mourned[tostring(after.detail)] then return false end
        A.mourned[tostring(after.detail)] = true
    end
    if type(R.livePosition) ~= "function" then return false end
    local x, y = R.livePosition(record)
    if x == nil or y == nil or not playerNear(x, y) then return false end
    local text = A.lineFor(after, roll(now))
    if text == nil then return false end
    A.lastAt[record.uid] = now
    local last = A.queue[#A.queue]
    local at = math.max(now, last and last.atMs + A.spacingMs or now)
    A.queue[#A.queue + 1] = { uid = record.uid, text = text, atMs = at }
    return true
end

-- Server / single player: a clock watch's hand-over (Residents/Shifts.lua): the guard going off says their line, then
-- the relief theirs. Past the cooldown (it's the moment that matters), which then keeps their task-change lines back.
function A.handover(outRecord, inRecord, now)
    if mode() == "off" or type(R.livePosition) ~= "function" then return false end
    now = now or J.nowMs()
    local x, y = R.livePosition(outRecord)
    if x == nil or y == nil or not playerNear(x, y) then return false end
    local queued = false
    for _, e in ipairs({ { outRecord, "handover_out" }, { inRecord, "handover_in" } }) do
        local text = A.lineFor({ kind = e[2] }, roll(now))
        if text ~= nil then
            A.lastAt[e[1].uid] = now
            local last = A.queue[#A.queue]
            A.queue[#A.queue + 1] = { uid = e[1].uid, text = text, atMs = math.max(now, last and last.atMs + A.spacingMs or now) }
            queued = true
        end
    end
    if queued then A.metrics.handovers = A.metrics.handovers + 1 end
    return queued
end

local function say(uid, text)
    local speech = ProjectALife and ProjectALife.Speech
    local shell = shellOf(uid)
    if shell == nil or speech == nil or type(speech.say) ~= "function" then return false end
    local ok, done = pcall(speech.say, shell, text, { earshot = A.earshot })
    return ok and done ~= false
end

function A.flush(now)
    local keep = {}
    for _, entry in ipairs(A.queue) do
        if now >= entry.atMs then
            if say(entry.uid, entry.text) then A.metrics.said = A.metrics.said + 1 end
        else
            keep[#keep + 1] = entry
        end
    end
    A.queue = keep
end

-- The machine running the NPC: stepping round something, say so once.
function A.stuck(uid, shell, now)
    if mode() == "off" then return false end
    now = now or J.nowMs()
    if now < (A.lastAt[uid] or 0) + A.cooldownMs then return false end
    local speech = ProjectALife and ProjectALife.Speech
    if shell == nil or speech == nil or type(speech.say) ~= "function" then return false end
    A.lastAt[uid] = now
    A.metrics.stuck = A.metrics.stuck + 1
    return pcall(speech.say, shell, A.lineFor({ kind = "stuck" }, roll(now)), { earshot = A.earshot })
end

-- The machine running the NPC: the task changed, play the acknowledgement clip.
local function relayed(memory, key)
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end

function A.voiceTick(now)
    if mode() ~= "voice" then return 0 end
    local actors, voice = ProjectALife and ProjectALife.ActorRegistry, ProjectALife and ProjectALife.Voice
    if actors == nil then return 0 end
    local n, live = 0, {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local record = actors.read(uid)
        local memory = record and type(record.memory) == "table" and record.memory or {}
        local task = relayed(memory, "jimmyTask")
        local before = A.seen[uid]
        if type(task) == "table" then
            A.seen[uid] = { kind = task.kind, detail = task.detail }
            if A.changed(before, task) and now >= (A.voicedAt[uid] or 0) + A.cooldownMs and relayed(memory, "jimmyResident") ~= nil then
                local shell = shellOf(uid)
                if shell ~= nil and voice ~= nil and type(voice.play) == "function"
                        and pcall(voice.play, shell, "ORDER_ACK", { textEnabled = false }) then
                    A.voicedAt[uid] = now
                    A.metrics.voiced = A.metrics.voiced + 1
                    n = n + 1
                end
            end
        end
    end
    for uid in pairs(A.seen) do if not live[uid] then A.seen[uid] = nil end end
    return n
end

-- The machine running the NPC: a relief taking over the post (their task goes "relieving" -> "guard", Residents/Shifts.lua)
-- salutes once (A-Life's salute). Only where the schedule can run (the master switch: nobody is "relieving" at a base by
-- tiredness, so no base need be looked up), and reading the live record (peek): it runs every second for every NPC this
-- machine runs, and read deep-copies each one.
function A.saluteTick()
    local actors, animations = ProjectALife and ProjectALife.ActorRegistry, ProjectALife and ProjectALife.Animations
    if actors == nil or not R.scheduleAnywhere() then
        for uid in pairs(A.kinds) do A.kinds[uid] = nil end
        return 0
    end
    local look = type(actors.peek) == "function" and actors.peek or actors.read
    local n, live = 0, {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local record = look(uid)
        local task = relayed(record and type(record.memory) == "table" and record.memory or {}, "jimmyTask")
        local kind = type(task) == "table" and task.kind or nil
        if A.kinds[uid] == "relieving" and kind == "guard" then
            local shell = shellOf(uid)
            if shell ~= nil and animations ~= nil and type(animations.apply) == "function" and pcall(animations.apply, shell, "salute") then
                n = n + 1
                A.metrics.saluted = A.metrics.saluted + 1
            end
        end
        A.kinds[uid] = kind
    end
    for uid in pairs(A.kinds) do if not live[uid] then A.kinds[uid] = nil end end
    return n
end

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if not J.enabled("residents") then return end
        local now = J.nowMs()
        if #A.queue > 0 then pcall(A.flush, now) end
        if now >= A.nextVoice then
            A.nextVoice = now + A.voiceEveryMs
            pcall(A.voiceTick, now)
            pcall(A.saluteTick)
        end
    end)
end

return A
