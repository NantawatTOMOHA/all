-- Resident tasks: what each resident is meant to be doing, in words, and where, so you
-- can see when someone isn't doing it. Shown only to people who manage the base (hover
-- tag, faction window).
--   memory.jimmyTask = { text, key, args, x, y, z, kind, detail, job }   (x nil: no particular spot;
--   text: worded here; key/args: the same as a text key, for a client to word in its own language;
--   kind/detail: what sort of task, for the lines they say when it changes - Announce.lua)
-- Worked out each game minute from the rest of Residents (missions, bodies, weapon fetch,
-- clean-up duty, training, jobs, posts, clock watches, the day plan's blocks) and written only when it changes. Relayed
-- to the client running the NPC in MP (Relay.keys).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Announce"
local J = ProjectALifeJimmy
local R = J.Residents

local T = { metrics = { written = 0 } }
R.tasks = T

-- A block of their day (memory.jimmyDay: a watch's sleep window, the day plan's blocks) -> its task's text; each act is
-- its own kind (Announce.lua says nothing between the day plan's free acts and meals: A.alike).
T.dayKeys = { sleep = "IGUI_ALJ_Tasks_Sleeping", relax = "IGUI_ALJ_Tasks_Relaxing", meal = "IGUI_ALJ_Tasks_Eating",
    smoke = "IGUI_ALJ_Tasks_Smoking", read = "IGUI_ALJ_Tasks_Reading", exercise = "IGUI_ALJ_Tasks_Exercising" }

-- A sleep block says what the body is really doing, as the machine running them reports it (R.sleepPose: DayActs.lua
-- D.pose): asleep only lying asleep in bed; dozing for the sit-and-doze; getting into bed, getting up; anything else
-- (walking to bed, sitting down, A-Life's sitting pose with beds off) resting. Off screen (stored) the block is all
-- there is of them: asleep. The kind stays "sleep" whatever the words, so nobody says a line as the pose changes.
T.sleepKeys = { asleep = "IGUI_ALJ_Tasks_Sleeping", dozing = "IGUI_ALJ_Tasks_Dozing", lying = "IGUI_ALJ_Tasks_GoingToBed",
    rising = "IGUI_ALJ_Tasks_GettingUp" }
function T.sleepKey(record)
    if type(record) == "table" and record.lifecycle ~= nil and record.lifecycle ~= "active" then return T.sleepKeys.asleep end
    return T.sleepKeys[R.sleepPose(record)] or "IGUI_ALJ_Tasks_Resting"
end

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function spotOf(p)
    if type(p) ~= "table" or tonumber(p.x) == nil or tonumber(p.y) == nil then return nil end
    return { x = math.floor(p.x), y = math.floor(p.y), z = math.floor(tonumber(p.z) or 0) }
end

local function task(key, args, spot, kind, detail, job)
    local s = spotOf(spot)
    -- (args: keys and J.keyed texts where they are ours, so the hover tag and People tab word them in the reader's language)
    return { text = J.t(key, unpack(J.noticeArgs(args or {}))), key = key, args = args, x = s and s.x, y = s and s.y, z = s and s.z,
        kind = kind, detail = detail, job = job }
end

-- How a resident would name a post: "the Gate", or "my post".
local function spokenPost(base, spot)
    local s = spotOf(spot)
    for _, p in ipairs(s and base.posts or {}) do
        if p.x == s.x and p.y == s.y and (p.z or 0) == s.z and type(p.name) == "string" and p.name ~= "" then
            local lower = string.lower(p.name)
            return (string.sub(lower, 1, 4) == "the " or string.sub(lower, 1, 3) == "my ") and p.name or J.t("IGUI_ALJ_Tasks_SpokenPostThe", p.name)
        end
    end
    return J.t("IGUI_ALJ_Tasks_SpokenPostMine")
end

local function itemName(fullType)
    if type(fullType) ~= "string" then return nil end
    if type(getItemNameFromFullType) == "function" then
        local ok, name = pcall(getItemNameFromFullType, fullType)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return (string.gsub(fullType, "^.*%.", ""))
end

local function postName(base, spot)
    local s = spotOf(spot)
    if s == nil then return "IGUI_ALJ_Tasks_AGuardPost" end
    for i, p in ipairs(base.posts or {}) do
        if p.x == s.x and p.y == s.y and (p.z or 0) == s.z then return J.BaseAreas.postLabelKeyed(p, i) end
    end
    return "IGUI_ALJ_Tasks_AGuardPost"
end

-- What this resident of base is doing: { text, x, y, z }.
function T.describe(record, base)
    local m = type(record.memory) == "table" and record.memory or {}
    -- (with a player as A-Life 1.5's companion: whose, by their key; CompanionAway.lua)
    if J.alifeCompanion(m) then return task("IGUI_ALJ_Tasks_Companion", { tostring(m.companion.owner) }, nil, "companion") end
    local target = type(m.jimmyTarget) == "table" and m.jimmyTarget or m.garrisonPost
    local order = type(m.jimmyOrder) == "table" and m.jimmyOrder or nil
    if order then
        if order.source == "mission" then return task("IGUI_ALJ_Tasks_Escorting", nil, nil, "escort") end
        if order.kind == "follow" then return task("IGUI_ALJ_Tasks_Following", nil, nil, "follow") end
        return task("IGUI_ALJ_Tasks_Waiting", nil, order.anchor, "wait")
    end
    local mission = type(m.jimmyMission) == "table" and m.jimmyMission or nil
    if mission then
        local missions = R.missions
        local data = missions and type(missions.data) == "function" and missions.data().list[mission.id] or nil
        local label = missions and missions.labelText and missions.labelText(mission.kind) or tostring(mission.kind)
        local labelKey = missions and missions.labelKeys and missions.labelKeys[mission.kind] or label
        if data and data.phase == "patrolling" and type(data.waypoints) == "table" then
            local i = tonumber(data.step and data.step[record.uid]) or 1
            return task("IGUI_ALJ_Tasks_PatrollingArea", { i, #data.waypoints }, data.waypoints[i], "patrol")
        end
        if data and data.phase == "leaving" then return task("IGUI_ALJ_Tasks_HeadingOut", { labelKey }, target, "mission_out", label) end
        return task("IGUI_ALJ_Tasks_OnMission", { labelKey }, target, "mission", label)
    end
    if m.jimmyAlert then return task("IGUI_ALJ_Tasks_ClearingZombie", nil, target, "alert") end
    local bodies = R.bodies
    local job = bodies and bodies.jobs and bodies.jobs[base.id] or nil
    if job and job.uid == record.uid then
        if job.item ~= nil then return task("IGUI_ALJ_Tasks_CarryingBody", nil, bodies.dumpOf(base), "body_carry") end
        return task("IGUI_ALJ_Tasks_GettingBody", nil, job.body, "body_get")
    end
    local manage = R.manage
    local resident = R.residentOf(record) or {}
    if manage and manage.fetching and manage.fetching[record.uid] then
        return task("IGUI_ALJ_Tasks_Fetching", nil, target, "fetch", itemName(resident.loadout))
    end
    if R.onDuty and R.onDuty(record) then return task("IGUI_ALJ_Tasks_CleanupDuty", nil, target, "cleanup") end   -- (a routine, Schedule.lua)
    -- On the schedule (docs/schedule.md §2.4) training and work are shifts: the lines only in theirs, the job the Work cell's.
    local Ro = R.roster
    local sched = Ro ~= nil and type(base) == "table" and R.scheduleOn(base) or false
    local now, cell
    if sched then now, cell = Ro.kindNow(record, base) end
    -- (the base alarm, BaseAlarm.lua: off a post nobody trains or works through it - both pause, Manage.lua - and the
    -- text says so; the kind stays the shift's, so nobody says a line at the alarm or after it)
    local alarmed = m.jimmyTargetHold ~= true and R.alarmed(record)
    local training = type(m.jimmyTraining) == "table" and m.jimmyTraining or nil
    if training and (not sched or now == "train") then
        local pct = math.floor(100 * math.min(1, (tonumber(training.done) or 0) / math.max(1, tonumber(training.need) or 1)))
        local name = R.specialtyLabel(training.conduct)
        if alarmed then return task("IGUI_ALJ_Tasks_Alarm", nil, target, "train", name) end
        return task("IGUI_ALJ_Tasks_Training", { R.specialtyKeys[training.conduct] or name, pct .. "%" }, target, "train", name)
    end
    if resident.trading == true and R.traderOf(record) ~= nil then   -- (a resident trader at the stall, R.layout)
        if alarmed then return task("IGUI_ALJ_Tasks_Alarm", nil, target, "trade") end
        return task("IGUI_ALJ_Tasks_Trading", nil, target, "trade")
    end
    local jobs = manage and manage.jobs or {}
    local jobId = resident.job
    if sched then jobId = now == "work" and type(cell) == "table" and cell.job or nil end
    if jobId and jobs[jobId] then
        if alarmed then return task("IGUI_ALJ_Tasks_Alarm", nil, target, "work", string.lower(jobs[jobId].name), jobId) end
        return task("IGUI_ALJ_Tasks_Working", { jobs[jobId].nameKey or jobs[jobId].name }, target, "work", string.lower(jobs[jobId].name), jobId)
    end
    -- The schedule (Shifts.lua): on the way to relieve a guard (they stand beside the post: held, so before "guard"),
    -- staying on past their shift, asleep in their Sleep shift's window.
    local shifts = R.shifts
    local relieving, handover = nil, nil
    if shifts then relieving, handover = shifts.relieving(base, record) end
    if relieving then
        local post = base.posts[relieving]
        return task("IGUI_ALJ_Tasks_Relieving", { J.BaseAreas.postLabelKeyed(post, relieving) }, handover.side, "relieving", spokenPost(base, post))
    end
    if m.jimmyTargetHold == true then
        local key = shifts and shifts.overtime(base, record) and "IGUI_ALJ_Tasks_Overtime" or "IGUI_ALJ_Tasks_OnGuard"
        return task(key, { postName(base, target) }, target, "guard", spokenPost(base, target))
    end
    local lost = type(m.jimmyGrief) == "table" and J.worldHours() < (tonumber(m.jimmyGrief.untilHours) or 0) and m.jimmyGrief.name or nil
    if lost then return task("IGUI_ALJ_Tasks_Mourning", { tostring(lost) }, target, "grieve", tostring(lost)) end
    local day = R.liveDay(record)
    -- The base alarm (BaseAlarm.lua BA.tick): off a post they're up until it's over, and the text says so. The kind stays
    -- what it was (their block's act, or rest): nobody says a line at the alarm or after it (Announce.lua speaks when the
    -- kind changes), and the mover reads the same kind.
    local alarm = alarmed and "IGUI_ALJ_Tasks_Alarm" or nil
    if day and day.act == "sleep" then return task(alarm or T.sleepKey(record), nil, day.spot, day.act) end
    if day and T.dayKeys[day.act] then return task(alarm or T.dayKeys[day.act], nil, day.spot, day.act) end   -- (the kind is the block's act)
    return task(alarm or "IGUI_ALJ_Tasks_Resting", nil, target, "rest")
end

local function same(a, b)
    return type(a) == "table" and type(b) == "table" and a.text == b.text and a.x == b.x and a.y == b.y and a.z == b.z
        and a.kind == b.kind and a.detail == b.detail
end

function T.tick()
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" then return 0 end
    local n = 0
    for _, base in pairs(J.BaseAreas.data().bases) do
        if base.siteId ~= nil then
            for _, record in ipairs(R.residents(base.id)) do
                local want = T.describe(record, base)
                local before = record.memory.jimmyTask
                if not same(before, want) then
                    if reg.update(record.uid, record.revision, function(r) r.memory.jimmyTask = want end) ~= nil then
                        if R.announce then pcall(R.announce.taskChanged, record, before, want) end
                        n = n + 1
                        T.metrics.written = T.metrics.written + 1
                    end
                end
            end
        end
    end
    return n
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() then return end
        local ok, err = pcall(T.tick)
        if not ok then J.log("residents tasks failed: " .. tostring(err)) end
    end)
end

return T
