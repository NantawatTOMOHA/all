-- Faction page (server): everything a player's faction has - its bases, the people
-- living at them, stores and standing - as one report for the client window.
-- "Faction" is the player's vanilla faction, or just the player when they have none;
-- the bases are the ones they may manage. Actions: send one person away, move one
-- to another base, pin to a guard post, pick a weapon, train, pick a watch (Manage.lua).
-- For the person panel and the base card (docs/schedule.md §3.3-3.5, steps S12a-S12c):
--   each person   needs { h, t, f, s } (a need whose sandbox option is off is left out), mealAgo, state (a code for what
--                 they're doing now: P.states), kit (the weapon in hand and the rounds on them: P.kit); and the schedule
--                 (S14a, §2.2): roster (their three shifts, RosterRules.lua), role, locked (a row a player made) - for
--                 someone away too, from their snapshot; roleNote (why the role is not met, S14e2); trainNoShift (training
--                 with no Train cell, S16); due (S17b: on a mission, the clock they are due home by, Missions.dueBy). factionAction
--                 { op = "roster" } is one Apply (Manage.setRoster); { op = "role" / "lock" / "autoRoster" / "deal" } the
--                 auto-schedule's four (S14e2), each with the assigner's frozen run inside, the reply saying how many rows
--                 it changed and "the schedule follows when the alarm is over" when the alarm kept it
--   each base     food (supplies, the Food store's count and its age; days left only while Residents_NeedFood is on) and
--                 ammo by calibre (in the stores, with the count's age, nil while a store isn't counted; and on people);
--                 on the schedule (S14e2) auto = { on, locked }, need = { open, people, slots } (the last run's count,
--                 nil before the first), doubles and kept (uids), noSchedule (people at home with no row where
--                 Auto-schedule is off: a warning on the Overview, S14f) - Roster.baseReport; for the Schedule tab (S15a)
--                 mode ("schedule" / "tiredness" / "off"), postShort / postTiles (each post's own name and tile), and on
--                 the schedule cover (the Posts rows per shift from Roster.coverage, with asleep / free counts of the
--                 people at home and, in the shift on, how many are away: P.cover)
--                 and gaps (the open slots), the first gap also a warning on the Overview; patrolAreas (S17a: the base's
--                 grounds and buildings an area-patrol trip can walk, from the cell menu, each with the missions'
--                 refusal if any: P.patrolAreas)
--   factionPulse  the people of one base again, light (no own weapons, no rooms, no store or bed count): the window asks
--                 every 10 s while it shows them

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Features/Residents/News"
local J = ProjectALifeJimmy
local R = J.Residents

local P = {}
R.page = P

local function factionName(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    return ok and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or tostring(factionId)
end

-- Every A-Life faction, { id, name } by name, for the admins' "set standing" picker. Our player factions (jimmy_*) and
-- deleted ones are left out, except, with key, that player's own, listed first.
-- Why a job of theirs made nothing on the last tick (jimmyResident.jobWhy: Manage.lua M.equipped, the farmer's doWork), as
-- a keyed line: the tool it lacks (for the farmer's can, that watering is skipped), the farmer's nothing to tend (and what they do instead), a plot
-- they left for you to clear (a tree, a bush or vines), the carpenter's missing logs, the woodcutter's woodlot felled
-- bare, or what the base lacks for the job (no woodlot marked). nil: nothing to say.
function P.toolWhy(resident)
    local M = R.manage
    for _, id in ipairs(M and M.jobOrder or {}) do
        local why = type(resident) == "table" and type(resident.jobWhy) == "table" and resident.jobWhy[id] or nil
        local job = why ~= nil and M.jobs[id] or nil
        local fb = job ~= nil and job.fallback ~= nil and M.jobs[job.fallback] or nil
        if why == "nothing_to_tend_fallback" and fb ~= nil then
            return J.keyed("IGUI_ALJ_Jobs_NothingToTendFallback", J.keyed(fb.nameKey))
        elseif why == "nothing_to_tend" or why == "nothing_to_tend_fallback" then
            return J.keyed("IGUI_ALJ_Jobs_NothingToTend")
        elseif why == "needs_clearing" then
            return J.keyed("IGUI_ALJ_Jobs_NeedsClearing")
        elseif why == "no_input" then
            return J.keyed("IGUI_ALJ_Jobs_NoLogs")
        elseif why == "no_tree" then
            return J.keyed("IGUI_ALJ_Jobs_NoTree")
        elseif why ~= nil and J.RosterRules ~= nil and J.RosterRules.whyKeys[why] ~= nil then
            return J.keyed(J.RosterRules.whyKeys[why])   -- (the base can't run it: no woodlot marked, ...)
        elseif job ~= nil and job.tool ~= nil then
            local skips = job.toolFor ~= nil and "Skips" or ""   -- (the farmer's can: only watering stops, "watering skipped")
            return J.keyed((why == "no_tool_store" and "IGUI_ALJ_Jobs_NoToolStore" or "IGUI_ALJ_Jobs_NoTool") .. skips, J.keyed("IGUI_ALJ_Jobs_Tool_" .. job.tool))
        end
    end
    return nil
end

function P.allFactions(key)
    local catalog = ProjectALife and ProjectALife.Catalog
    local out, seen, sources = {}, {}, {}   -- (not a literal list: a nil first entry would stop ipairs)
    if catalog and type(catalog.network) == "table" and type(catalog.network.factions) == "table" then sources[#sources + 1] = catalog.network.factions end
    if catalog and type(catalog.current) == "table" and type(catalog.current.factions) == "table" then sources[#sources + 1] = catalog.current.factions end
    local deleted = catalog and type(catalog.current) == "table" and type(catalog.current.deletedFactions) == "table"
        and catalog.current.deletedFactions or {}
    for _, source in ipairs(sources) do
        for id in pairs(source) do
            if not seen[id] and not deleted[id] and string.sub(tostring(id), 1, 6) ~= "jimmy_" then
                seen[id] = true
                out[#out + 1] = { id = id, name = factionName(id) }
            end
        end
    end
    table.sort(out, function(a, b) return string.lower(a.name) < string.lower(b.name) end)
    -- The admin's own people first (the factions our residents join for them), so their opinions can be set or cleared too.
    if key ~= nil and catalog and type(catalog.faction) == "function" then
        local own = J.ownFactionIds(key, J.isMultiplayer() and J.factionOfKey(key) or nil)
        for i = #own, 1, -1 do
            local ok, faction = pcall(catalog.faction, own[i])
            if ok and faction ~= nil and not deleted[own[i]] then table.insert(out, 1, { id = own[i], name = factionName(own[i]) }) end
        end
    end
    return out
end

local function healthOf(record)
    local s = type(record.memory) == "table" and type(record.memory.shellState) == "table" and record.memory.shellState or nil
    if s == nil or tonumber(s.health) == nil then return nil end
    local max = tonumber(s.maximumHealth) or 100
    return math.floor(100 * tonumber(s.health) / (max > 0 and max or 100) + 0.5)
end

-- How far along a zombie bite is (0-100, percent to turning), or nil if not bitten.
function P.bitten(memory, hours)
    local inf = J.infectionOf(memory)   -- (ours, or A-Life 1.4's own turn time)
    if type(inf) ~= "table" then return nil end
    local at, turn = tonumber(inf.atHours) or 0, tonumber(inf.turnAtHours) or 0
    if turn <= at then return 100 end
    return math.max(0, math.min(100, math.floor(100 * ((hours or J.worldHours()) - at) / (turn - at))))
end

-- A person's needs for the panel, { h = hunger, t = thirst, f = tiredness, s = stress } (0-100, whole numbers) as Needs
-- keeps them (memory.jimmyNeeds, through R.needOf), or nil: Needs off, nothing kept for them yet, or every need switched
-- off. A need whose sandbox option is off is left out (R.needOf alone would say 0, which reads as "not hungry").
P.needKeys = { { "h", "hunger" }, { "t", "thirst" }, { "f", "fatigue" }, { "s", "stress" } }
function P.needs(record)
    local needs = type(record) == "table" and type(record.memory) == "table" and record.memory.jimmyNeeds or nil
    if type(needs) ~= "table" or not J.enabled("needs") then return nil end
    local out
    for _, k in ipairs(P.needKeys) do
        if J.opt(R.needOptions[k[2]], true) == true then
            out = out or {}
            out[k[1]] = math.floor(R.needOf(record, k[2]) + 0.5)
        end
    end
    return out
end

-- Hours since their last meal ended (Needs' stamp, jimmyNeeds.lastMealH: the day plan's meals), to a tenth, or nil: no
-- meal stamped (the plan off, or they eat the flat meal off screen), Needs off, or hunger and thirst both switched off.
function P.mealAgo(record, hours)
    local needs = type(record) == "table" and type(record.memory) == "table" and record.memory.jimmyNeeds or nil
    local last = type(needs) == "table" and tonumber(needs.lastMealH) or nil
    if last == nil or not J.enabled("needs") then return nil end
    if J.opt("Needs_Hunger", true) ~= true and J.opt("Needs_Thirst", true) ~= true then return nil end
    return math.floor(math.max(0, (tonumber(hours) or J.worldHours()) - last) * 10 + 0.5) / 10
end

-- What they're doing now, as a code the window words and colours ("IGUI_ALJ_FactionPage_State_<code>"; it used to match
-- the English of post / where, W.status). From their task's kind (Tasks.lua writes memory.jimmyTask each game minute),
-- several kinds under one code; with no task yet, from the same facts post / where are made of. "walking": at home with
-- a spot to be at and still more than 30 tiles from it. Someone away on a mission is "away" (Missions.awayPeople).
P.states = { "away", "escort", "follow", "wait", "patrol", "heading", "mission", "alert", "body", "fetch", "cleanup", "train",
    "work", "relief", "guard", "walking", "grieve", "sleep", "meal", "relax", "smoke", "read", "exercise", "rest", "trade", "companion" }
P.stateOfKind = { escort = "escort", follow = "follow", wait = "wait", patrol = "patrol", mission_out = "heading", mission = "mission",
    alert = "alert", body_carry = "body", body_get = "body", fetch = "fetch", cleanup = "cleanup", train = "train", work = "work",
    relieving = "relief", guard = "guard", grieve = "grieve", sleep = "sleep", meal = "meal", relax = "relax", smoke = "smoke",
    read = "read", exercise = "exercise", rest = "rest", trade = "trade",   -- (trade: a resident trader at the stall, TraderShop.lua)
    companion = "companion" }   -- (with a player as A-Life 1.5's companion: CompanionAway.lua)
P.walkingFrom = { guard = true, work = true, train = true, relief = true, cleanup = true, rest = true, trade = true }
-- m: their memory; far: more than 30 tiles from their spot; resident: jimmyResident (or {}); now: their kind on the schedule
-- (Roster.kindNow), nil in a tiredness world: there training and a job are all day.
function P.state(m, far, resident, now)
    local task = type(m.jimmyTask) == "table" and m.jimmyTask or nil
    local state = task and P.stateOfKind[task.kind] or nil
    if state == nil then
        local mission = type(m.jimmyMission) == "table" and m.jimmyMission or nil
        if mission then state = mission.kind == "escort" and "escort" or (mission.kind == "patrolArea" and "patrol" or "heading")
        elseif now ~= nil then
            if now == "train" or now == "work" then state = now
            elseif m.jimmyTargetHold == true then state = "guard"
            elseif now == "sleep" then state = "sleep"
            else state = "rest" end
        elseif type(m.jimmyTraining) == "table" then state = "train"
        elseif type(resident) == "table" and resident.job ~= nil then state = "work"
        elseif m.jimmyTargetHold == true then state = "guard"
        else state = "rest" end
    end
    if far and P.walkingFrom[state] then return "walking" end
    return state
end

-- The weapon in their hands and the rounds on them: { hand = fullType, gun (it takes rounds), loaded, reserve (A-Life's
-- spare rounds for that weapon's slot: they follow the slot, not the gun), inf (A-Life's infinite ammo), cal (the loose
-- round those rounds are: the gun in hand's, else the one we gave them), ours (the weapon in hand is the one we gave them:
-- said here, since the row of someone away has no weapon field to compare with), ageMin, src, own }, or nil with nothing known.
--   src "live"   the report their own machine keeps while they're on screen (memory.jimmyKit, Residents/Kit.lua), while it
--                is under P.kitFreshHours old (it is renewed every half game hour: older means that machine stopped
--                sending, or the game is running fast); ageMin: game minutes since it was written
--   src "saved"  what A-Life saved when they last left the screen (memory.shellState: the equipped weapon's ammo and
--                reserve): exact for someone off screen, old for someone on screen whose machine sends no report
--   src "plan"   nothing saved yet and no report: the weapon we gave them, no counts (with none from us: nil; their
--                profile's weapons are in the row's own list)
-- own (not when light): everything else they carry, { { t, cal, ours } } - the one we gave them when it isn't in their
-- hands (ours), and their own - each with its calibre for the window to look up in the base's ammo; {} when nothing, so
-- the window can tell "nothing" from a light pulse's "not sent" (light = true). With a live report that lists the
-- body's weapons (jimmyKit.wpn) it's those, less the one in hand; else Armory.ownWeapons, and for someone on screen
-- ownSrc = "saved": the window says it's as last saved.
P.kitFreshHours = 6
function P.kit(record, hours, light)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    if m.jimmyDisarmed == true then return nil end
    hours = tonumber(hours) or J.worldHours()
    local W = J.GiftWorth
    local ours = type(m.jimmyWeapon) == "table" and type(m.jimmyWeapon.fullType) == "string" and m.jimmyWeapon.fullType or nil
    local live = type(m.jimmyKit) == "table" and m.jimmyKit or nil
    local state = type(m.shellState) == "table" and m.shellState or nil
    local kit
    if live ~= nil and record.lifecycle == "active" and tonumber(live.h) ~= nil and hours - live.h <= P.kitFreshHours then
        kit = { hand = type(live.hand) == "string" and live.hand or nil, loaded = tonumber(live.loaded), reserve = tonumber(live.reserve),
            inf = live.inf == true or nil, ageMin = math.max(0, math.floor((hours - live.h) * 60 + 0.5)), src = "live",
            dress = tonumber(live.dress) }   -- (dressings on them: Kit.lua counts them, nil from an older writer)
        kit.gun = kit.loaded ~= nil or nil
    elseif state ~= nil and type(state.weapons) == "table" then
        local held   -- the one in their hands: equipped, else the primary slot's, else the first
        for _, w in ipairs(state.weapons) do
            if type(w) == "table" and type(w.type) == "string" and w.type ~= "" and w.type ~= "Base.BareHands" then   -- (A-Life's unarmed fallback)
                if w.equipped == true then held = w break end
                if held == nil or (w.slot == "primary" and held.slot ~= "primary") then held = w end
            end
        end
        local reserve = type(state.reserve) == "table" and state.reserve or nil
        local slot = held ~= nil and held.slot == "secondary" and "secondary" or "primary"
        kit = { hand = held and held.type or nil, reserve = reserve and tonumber(reserve[slot]) or nil,
            inf = reserve ~= nil and reserve.infinite == true or nil, src = "saved" }
        if held ~= nil and W.ammoOf(held.type) ~= nil then kit.gun, kit.loaded = true, tonumber(held.ammo) or 0 end
    else
        if ours == nil then return nil end
        kit = { hand = ours, src = "plan" }
        if W.ammoOf(ours) ~= nil then kit.gun = true end
    end
    local ammo = kit.hand ~= nil and W.ammoOf(kit.hand) or nil
    if ammo == nil and ours ~= nil and ours ~= kit.hand then ammo = W.ammoOf(ours) end
    kit.cal = ammo and ammo.key or nil
    if ours ~= nil and kit.hand == ours then kit.ours = true end
    if light then kit.light = true
    elseif J.ArmoryService then
        local own, skipped = {}, kit.hand == nil
        local function add(t, mine)
            if not skipped and t == kit.hand then skipped = true return end   -- (one of that type is the one in their hands)
            local a = W.ammoOf(t)
            own[#own + 1] = { t = t, cal = a and a.key or nil, ours = mine or nil }
        end
        if kit.src == "live" and type(live.wpn) == "table" then
            local oursLeft = ours ~= nil and kit.hand ~= ours
            for _, w in ipairs(live.wpn) do
                if type(w) == "table" and type(w.t) == "string" then
                    local mine = oursLeft and w.t == ours
                    if not skipped and w.t == kit.hand then skipped = true
                    else
                        add(w.t, mine)
                        if mine then oursLeft = false end
                    end
                end
            end
        else
            if ours ~= nil then add(ours, true) end
            for _, w in ipairs(J.ArmoryService.ownWeapons(record)) do if type(w.type) == "string" then add(w.type) end end
            if record.lifecycle == "active" then kit.ownSrc = "saved" end
        end
        kit.own = own
    end
    return kit
end

-- watches: uid -> the shift each guards first (Shifts.coverage), or nil. light (the pulse): no own weapons and no room, which
-- cost a walk of A-Life's saved weapons or profile and of the quarters; every other field as in the full report. On the
-- schedule (S14b) `now` is their kind this shift (Roster.kindNow: what the TODAY row highlights), training and work show
-- only in their shift, `pin` is the post of their first Guard cell, `shift` that cell's shift when the row is theirs
-- (locked), and `job` the Worker role's job (what Job... sets there).
function P.person(record, base, watches, light)
    local m = record.memory or {}
    local hours = J.worldHours()
    local post = type(m.garrisonPost) == "table" and m.garrisonPost or nil
    -- where / post: the words the faction window's status pills read (kept as they are);
    -- whereText / postText: what the player sees, as keys (J.keyed) their client translates.
    local where, whereText = "at home", "IGUI_ALJ_FactionPage_AtHome"
    -- (where they really are: an awake record's worldPosition is only written back now and then, R.livePosition)
    local x, y
    if type(R.livePosition) == "function" then x, y = R.livePosition(record) else x, y = J.xy(record.worldPosition) end
    local far = post ~= nil and x ~= nil and (x - post.x) ^ 2 + (y - post.y) ^ 2 > 30 * 30
    if far then where, whereText = "on the way", "IGUI_ALJ_FactionPage_OnTheWay" end
    local mission = type(m.jimmyMission) == "table" and m.jimmyMission or nil
    local due
    if J.alifeCompanion(m) then   -- (with a player as A-Life 1.5's companion: CompanionAway.lua)
        where, whereText = "with a player", J.keyed("IGUI_ALJ_FactionPage_WithCompanion", tostring(m.companion.owner))
    end
    if mission then
        local missions = R.missions
        local label = missions and missions.labels[mission.kind] or mission.kind
        local shown = missions and missions.labelKeys and missions.labelKeys[mission.kind] or tostring(mission.kind)
        local walking = mission.kind == "escort" or mission.kind == "patrolArea"
        where = walking and label or ("heading out " .. label)
        whereText = walking and shown or J.keyed("IGUI_ALJ_FactionPage_HeadingOut", shown)
        -- (S17b: the clock they are due home by, Missions.dueBy - a roster trip's from the minute it leaves)
        local dueH = missions and type(missions.dueBy) == "function" and missions.dueBy(missions.data().list[mission.id]) or nil
        due = dueH ~= nil and missions.clockAt(dueH) or nil
    end
    local postLabel, postText = "quarters", "IGUI_ALJ_FactionPage_Quarters"
    local target = type(m.jimmyTarget) == "table" and m.jimmyTarget or post
    if m.jimmyTargetHold == true and target then
        for i, p in ipairs(base.posts or {}) do
            if p.x == math.floor(target.x) and p.y == math.floor(target.y) and (p.z or 0) == math.floor(tonumber(target.z) or 0) then
                postLabel = "guard post " .. i   -- (status pills read "guard...")
                postText = J.BaseAreas.postLabelKeyed(p, i)
            end
        end
    end
    local resident = R.residentOf(record) or {}
    -- The schedule (S14a/b): their row, their role, whether the row is theirs (locked), and their kind this shift (Roster.lua).
    local roster, role, locked, now, cell
    if R.roster then
        roster, role, locked = R.roster.report(m)
        if R.scheduleOn(base) then now, cell = R.roster.kindNow(record, base) end
    end
    local pinPost, shiftPick, jobId = resident.post, resident.shift, resident.job
    if now ~= nil then
        pinPost, shiftPick, jobId = nil, nil, (type(role) == "table" and role.k == "worker") and role.job or nil
        for _, s in ipairs(J.RosterRules.shifts) do
            local c = type(roster) == "table" and roster[s] or nil
            if type(c) == "table" and c.k == "guard" and pinPost == nil and shiftPick == nil then
                pinPost = c.post
                shiftPick = locked and s or nil
            end
        end
    end
    local pin
    if type(pinPost) == "table" then
        for i, p in ipairs(base.posts or {}) do
            if p.x == pinPost.x and p.y == pinPost.y and (p.z or 0) == (pinPost.z or p.z or 0) then pin = i end
        end
    end
    local training = type(m.jimmyTraining) == "table" and m.jimmyTraining or nil
    local own = {}   -- their own weapons, beside the one from you (a recruit keeps theirs)
    if J.ArmoryService and not light then
        for _, w in ipairs(J.ArmoryService.ownWeapons(record)) do own[#own + 1] = w.type end
    end
    local room = not light and R.roomOf and R.roomOf(base, record) or nil
    local workJob = now == nil and resident.job or (now == "work" and type(cell) == "table" and cell.job or nil)
    if training and (now == nil or now == "train") then postLabel, postText = "training", "IGUI_ALJ_FactionPage_Training"
    elseif workJob and R.manage and R.manage.jobs[workJob] then
        postLabel, postText = "working: " .. R.manage.jobs[workJob].name, J.keyed("IGUI_ALJ_FactionPage_Working", R.manage.jobs[workJob].nameKey)
    end
    -- (a specialty's and a job's names go as their keys too)
    local function specialtyKey(id) return R.specialtyKeys[id] or R.specialtyLabel(id) end
    local row = { uid = record.uid, name = J.nameOf(record, "IGUI_ALJ_Missions_SomeoneName"), from = factionName(record.factionId),
        health = healthOf(record), post = postLabel, where = where, postText = postText, whereText = whereText, onScreen = record.lifecycle == "active",
        weapon = type(m.jimmyWeapon) == "table" and m.jimmyWeapon.fullType or nil, own = #own > 0 and own or nil, missionId = mission and mission.id or nil,
        specialty = type(m.conduct) == "string" and m.conduct or nil, specialtyName = type(m.conduct) == "string" and specialtyKey(m.conduct) or nil,
        training = training and { conduct = training.conduct, name = specialtyKey(training.conduct),
            pct = math.floor(100 * math.min(1, (tonumber(training.done) or 0) / math.max(1, tonumber(training.need) or 1))),
            hoursLeft = math.max(0, math.ceil((tonumber(training.need) or 0) - (tonumber(training.done) or 0))), teacher = training.teacher == true } or nil,
        task = type(m.jimmyTask) == "table" and type(m.jimmyTask.text) == "string" and m.jimmyTask.text or nil,
        taskKey = type(m.jimmyTask) == "table" and m.jimmyTask.key or nil, taskArgs = type(m.jimmyTask) == "table" and m.jimmyTask.args or nil,
        loadout = resident.loadout, pin = pin, job = jobId, bitten = P.bitten(m), x = x and math.floor(x) or nil, y = y and math.floor(y) or nil,
        shift = shiftPick or "auto", watch = watches and watches[record.uid] or nil,   -- (their pick; the shift they guard: Shifts.lua)
        room = room and room.id or nil, roomName = room and J.BaseAreas.quartersName(room) or nil,
        jobName = jobId and R.manage and R.manage.jobs[jobId] and R.manage.jobs[jobId].nameKey or nil,
        needs = P.needs(record), mealAgo = P.mealAgo(record, hours), kit = P.kit(record, hours, light),
        state = J.alifeCompanion(m) and "companion" or P.state(m, far, resident, now),
        roster = roster, role = role, locked = locked, now = now, due = due,
        roleNote = (now ~= nil and R.roster and R.roster.roleNote) and R.roster.roleNote(base, m, record.uid) or nil,   -- (why the role is not met, §2A.7)
        toolWhy = P.toolWhy(resident),   -- (why a job with a tool made nothing: Tools.lua)
        trainNoShift = P.trainNoShift(m, now) }   -- (the warning of §2.11, S16)
    if R.dress then pcall(R.dress.personRow, row, record, light) end   -- (the given clothes; what they wear, not when light: Dress.lua)
    J.emit("factionPerson", row, record)   -- (other features add their part: Injuries the wounds and bleeding)
    return row
end

-- "X is training but has no Train shift" (docs/schedule.md §2.11): on the schedule (now set) a training under way and no
-- Train cell in their row (none, or a locked row edited away; an auto row gets one from the assigner within a minute).
function P.trainNoShift(memory, now)
    if now == nil or type(memory) ~= "table" or type(memory.jimmyTraining) ~= "table" then return nil end
    local res = type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    local row = res and type(res.roster) == "table" and res.roster or nil
    for _, s in ipairs(J.RosterRules.shifts) do
        local c = row and row[s] or nil
        if type(c) == "table" and c.k == "train" then return nil end
    end
    return true
end

-- Someone away on a mission (Missions.awayPeople's row, from their snapshot): the state code, and their needs and weapon
-- as they were when they left (whose weapon it is: kit.ours).
function P.awayExtras(person, snap, light)
    person.state = "away"
    person.needs = P.needs(snap)
    person.kit = P.kit(snap, nil, light)
    if R.roster then
        person.roster, person.role, person.locked = R.roster.report(snap.memory)   -- (editable while away, §2.5)
        local res = R.residentOf(snap)
        local base = res and J.BaseAreas.base(res.baseId) or nil
        if base ~= nil and R.scheduleOn(base) and R.roster.roleNote then person.roleNote = R.roster.roleNote(base, snap.memory, snap.uid) end
    end
    J.emit("factionPerson", person, snap)
    return person
end

function P.scope(player)
    local who = J.BaseAreas.who(player)
    if who.faction then return { kind = "faction", name = who.faction, key = who.key }, who end
    return { kind = "player", name = who.key, key = who.key }, who
end

-- A-Life 1.4's personal reputation for the Reputation section: { level (its RepLevels id, named on the client in the
-- player's language), score (only where A-Life shows scores) }, or nil (none yet, or switched off). Read without making
-- a row (levelId / score never create one, unlike its snapshotFor).
function P.personal14(key)
    local personal = ProjectALife and ProjectALife.PersonalRep
    if key == nil or type(personal) ~= "table" or personal.enabled == false or type(personal.levelId) ~= "function" then return nil end
    local ok, level = pcall(personal.levelId, key)
    if not ok or type(level) ~= "string" then return nil end
    local out = { level = level }
    local settings = type(personal.settings) == "table" and personal.settings or {}
    if settings.showScore ~= false and type(personal.score) == "function" then
        local okS, score = pcall(personal.score, key)
        if okS and tonumber(score) ~= nil then out.score = math.floor(tonumber(score)) end
    end
    return out
end

-- ---------------------------------------------------------------- the people you've dealt with (A-Life 1.4)
-- Each faction row of the Reputation section opens to the people of that faction who have an opinion of this player:
-- A-Life 1.4's NpcOpinion keeps one per player on the record (memory.opinion[player key] = { v, at, why }, made when
-- they talk, trade or fight, or when word reaches their group), and its payload gives the value, the label ("Hates
-- you" .. "Would stand by you") and the reason it remembers best. A record A-Life no longer keeps takes its opinion with
-- it, so the list is the people you've dealt with who are still around; the dead are left out. Built only for the
-- factions the window has open (the repPeople command), sent again only when it changed (sig).
P.peopleCap = 30     -- people listed per faction at most; the rest is a count
P.peopleIds = 40     -- factions one repPeople command may ask for
P.whyMax = 90        -- characters of the reason kept (one line)

local function opinion()
    local o = ProjectALife and ProjectALife.NpcOpinion
    if type(o) ~= "table" or type(o.rowOf) ~= "function" or type(o.payload) ~= "function" then return nil end
    return o
end

-- Is A-Life 1.4's per-person opinion there and switched on (its sandbox Reputation_NpcOpinion)?
function P.opinionOn()
    local o = opinion()
    if o == nil then return false end
    if type(o.enabled) == "function" then
        local ok, on = pcall(o.enabled)
        if not ok or on ~= true then return false end
    end
    return true
end

-- A label's place in A-Life's list, worst first (1 = "Hates you"); nil for one it doesn't list.
function P.opinionRank(o, label)
    for i, entry in ipairs(type(o) == "table" and type(o.labels) == "table" and o.labels or {}) do
        if type(entry) == "table" and entry[2] == label then return i end
    end
    return nil
end

-- One person as the client draws them: { u = uid, n = name (nil for a stranger), s = true for a stranger, r = their
-- profile's preset ("Name - Role", for a stranger's role: the client translates it), v = value, t = rank, l = label,
-- w = the reason }.
function P.metPerson(record, player, pay, o)
    local name, stranger = J.shownName(record, player, nil)
    local out = { u = record.uid, v = math.floor(tonumber(pay.value) or 0), l = type(pay.label) == "string" and pay.label or nil }
    out.t = P.opinionRank(o, out.l)
    if stranger == true then out.s = true else out.n = name ~= nil and tostring(name) or nil end
    if out.s or out.n == nil then
        local catalog = ProjectALife and ProjectALife.Catalog
        if catalog and type(catalog.npc) == "function" then
            local ok, profile = pcall(catalog.npc, record.profileId)
            local preset = ok and type(profile) == "table" and type(profile.general) == "table" and profile.general.name or nil
            if type(preset) == "string" and preset ~= "" then out.r = preset end
        end
    end
    local why = type(pay.reason) == "string" and string.gsub(pay.reason, "%s+", " ") or ""
    if why ~= "" then out.w = string.sub(why, 1, P.whyMax) end
    return out
end

-- Best first, then by name (strangers after the named, then by uid: Kahlua's sort keeps no order of equal items).
function P.metBefore(a, b)
    local ta, tb = a.t or 0, b.t or 0
    if ta ~= tb then return ta > tb end
    if (a.v or 0) ~= (b.v or 0) then return (a.v or 0) > (b.v or 0) end
    local na, nb = a.n and string.lower(a.n) or nil, b.n and string.lower(b.n) or nil
    if na ~= nb then
        if na == nil then return false end
        if nb == nil then return true end
        return na < nb
    end
    return tostring(a.u) < tostring(b.u)
end

-- A short number for a list as sent, so an unchanged one isn't sent again.
function P.metSig(list, more)
    local parts = { tostring(more or 0) }
    for _, e in ipairs(list) do
        parts[#parts + 1] = table.concat({ tostring(e.u), tostring(e.n or ""), e.s and "s" or "", tostring(e.r or ""), tostring(e.v),
            tostring(e.l or ""), tostring(e.w or "") }, "|")
    end
    local text, h = table.concat(parts, ";"), 7
    for i = 1, #text do h = J.mod(h * 31 + string.byte(text, i), 2147483629) end
    return h
end

-- The people of each faction asked for that this player has dealt with: { [factionId] = { list, more, sig } } (an empty
-- list for each when A-Life 1.4's opinion is off or missing).
function P.metPeople(player, factionIds)
    local out, lists = {}, {}
    for _, id in ipairs(type(factionIds) == "table" and factionIds or {}) do
        if type(id) == "string" and lists[id] == nil and #out < P.peopleIds then
            lists[id] = {}
            out[#out + 1] = id
        end
    end
    local o = opinion()
    local key = player ~= nil and J.playerKey(player) or nil
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if #out > 0 and key ~= nil and P.opinionOn() and actors and type(actors.each) == "function" then
        pcall(actors.each, function(record)
            local list = type(record) == "table" and record.factionId ~= nil and lists[record.factionId] or nil
            if list == nil or record.lifecycle == "dead" or record.uid == nil then return false end
            local okRow, row = pcall(o.rowOf, record, key)
            if not okRow or row == nil then return false end
            local okPay, pay = pcall(o.payload, record, player)
            if okPay and type(pay) == "table" then
                local okP, person = pcall(P.metPerson, record, player, pay, o)
                if okP and person ~= nil then list[#list + 1] = person end
            end
            return false
        end)
    end
    local result = {}
    for _, id in ipairs(out) do
        local all = lists[id]
        table.sort(all, P.metBefore)
        local list = {}
        for i = 1, math.min(#all, P.peopleCap) do list[i] = all[i] end
        local more = #all - #list
        result[id] = { list = list, more = more, sig = P.metSig(list, more) }
    end
    return result
end

-- { ids = { factionId, ... }, sigs = { [factionId] = sig } }: the lists, or { same = true } for one the window already has.
J.command("repPeople", function(player, args)
    if type(args) ~= "table" then return end
    local sigs = type(args.sigs) == "table" and args.sigs or {}
    local reply = { factions = {} }
    for id, entry in pairs(P.metPeople(player, args.ids)) do
        if sigs[id] ~= nil and tonumber(sigs[id]) == entry.sig then reply.factions[id] = { same = true, sig = entry.sig }
        else reply.factions[id] = entry end
    end
    if J.isMultiplayer() then J.reply(player, "repPeople", reply)
    elseif J.FactionWindow and J.FactionWindow.repPeople then J.FactionWindow.repPeople(reply) end
end)

-- One reputation (A-Life 1.4, Services/Standing S.oneRep): every faction the page's player has a standing with, its
-- people looked at first when that player is online, each with the whole standing (points: what its people think, what
-- it remembers and rumours together) and the parts (people, kept, rumor) for the breakdown under an open faction.
function P.standingParts(report, key, viewer)
    local S = J.StandingService
    local target = viewer ~= nil and J.playerKey(viewer) == key and viewer or nil
    if target == nil and type(getPlayerFromUsername) == "function" and J.isMultiplayer() then
        local ok, p = pcall(getPlayerFromUsername, key)
        if ok then target = p end
    end
    if target ~= nil then pcall(S.scanPeople, { [key] = target }) end
    local function round(v) return math.floor((tonumber(v) or 0) + 0.5) end
    for _, factionId in ipairs(S.knownFactions(key)) do
        local split = S.breakdown(key, factionId)
        local toNext = S.toNext(key, factionId)
        report.standing[#report.standing + 1] = { id = factionId, name = factionName(factionId), label = S.labelFor(key, factionId),
            points = round(split.total), toNext = toNext, progress = P.progress(split.total, toNext),
            last = P.lastDeed(S.events(key, factionId)), people = round(split.people), kept = round(split.kept), rumor = round(split.rumor) }
    end
    -- (by points, then by id: Kahlua's sort keeps no order of equal items)
    table.sort(report.standing, function(a, b) if a.points ~= b.points then return a.points > b.points end return tostring(a.id) < tostring(b.id) end)
end

-- How far between the last step and the next one (0-1), for the standing bars.
P.steps ={ -250, -150, -75, -25, 25, 75, 150, 250 }
function P.progress(points, toNext)
    if toNext == nil then return 1 end
    local upper, lower = points + toNext, -400
    for _, s in ipairs(P.steps) do if s <= points and s > lower then lower = s end end
    if upper <= lower then return 0 end
    return math.max(0, math.min(1, (points - lower) / (upper - lower)))
end

-- What last moved a standing, from the Standing service's events (newest last), for the Reputation table's "Last news":
-- { k = attack / kill / provoked / helped / rumor / other, soft = accident / doubt (a deed judged an accident, or done in
-- doubt mid-fight), p = points, h = hours }; nil with none. The event's kind is the Standing feature's free text ("kill",
-- "attack (accident)", "rumor from ...: kill (...)"), read here so the client gets a key it can say.
P.deedKinds = { attack = true, kill = true, provoked = true, helped = true }
function P.lastDeed(events)
    local e = type(events) == "table" and events[#events] or nil
    if type(e) ~= "table" then return nil end
    local kind = tostring(e.kind or "")
    local out = { p = math.floor(tonumber(e.points) or 0), h = tonumber(e.hours) }
    if string.find(kind, "^rumor") then
        out.k = "rumor"
    else
        local word = string.match(kind, "^(%a+)")
        out.k = P.deedKinds[word] and word or "other"
        local soft = string.match(kind, "%((%a+)%)%s*$")
        if soft == "accident" or soft == "doubt" then out.soft = soft end
    end
    return out
end

-- The armory's loose rounds at a crew's site (any calibre; the next gun handed out uses them first), or nil.
function P.looseRounds(siteId)
    local A = J.ArmoryService
    local row = siteId ~= nil and A and type(A.data) == "function" and A.data().sites[siteId] or nil
    return type(row) == "table" and math.floor(tonumber(row.ammo) or 0) or nil
end

-- A base's food for its card: { supplies, eats (Residents_NeedFood), target (what the Food stores top supplies up to),
-- items / itemsAgeH (the Food stores' count and how old it is; nil with no Food store, or one not counted yet), stores (Food
-- store tiles), and only while they eat: crew (how many the stores tick feeds), perDay (what they use up net of
-- scrounging) and days (supplies / perDay; nil with nobody at home) }. Day-plan meals cost no supplies, so nothing here pretends they do.
function P.food(base, residents, hours)
    local S = R.stores
    if S == nil then return nil end
    local supplies = tonumber(S.data().supplies[base.id]) or 0
    local out = { supplies = math.floor(supplies), eats = J.opt("Residents_NeedFood", false) == true, target = S.pantryTarget(residents) }
    local count = S.foodCount(base, hours)
    out.stores, out.items = count.tiles, count.items
    out.itemsAgeH = count.items ~= nil and count.ageH ~= nil and math.floor(count.ageH * 10 + 0.5) / 10 or nil
    if out.eats then
        out.crew = #residents   -- (who the stores tick feeds: every record of the base, a party walking out included)
        out.perDay = #residents * (S.eatPerDay - S.foragePerDay)
        if out.perDay > 0 then out.days = math.floor(supplies / out.perDay * 10 + 0.5) / 10 end
    end
    return out
end

-- An item type's name for a player, as the server can say it (the window prefers its own game's name for row.t).
function P.itemName(fullType)
    if type(getItemNameFromFullType) == "function" then
        local ok, name = pcall(getItemNameFromFullType, fullType)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return J.GiftWorth.bare(fullType)
end

-- A base's ammo by calibre for its card: one row per round the crew's guns take (Manage.crewCalibres, most guns first),
-- { t (the loose round's type), name, guns, stores (rounds in the Ammo and Weapons stores; nil = not counted yet),
-- held (rounds on the people at home: loaded + spare, by the calibre of P.kit; people with infinite ammo add none),
-- ageH (how old the stores' count is) }; then otherRounds (rounds in those stores no gun of theirs takes; nil while not
-- counted) and ammoStores (how many Ammo and Weapons store tiles there are: 0 means the armory arms them).
-- people: the report's rows for the residents at home.
function P.ammo(base, people, hours)
    local manage, S = R.manage, R.stores
    if manage == nil or S == nil or type(manage.crewCalibres) ~= "function" then return nil end
    local calibres = manage.crewCalibres(base)
    local count = S.calibres(base, calibres, hours)
    local held = {}
    for _, p in ipairs(people) do
        local kit = type(p.kit) == "table" and p.kit or nil
        if kit and kit.cal ~= nil and kit.inf ~= true then
            held[kit.cal] = (held[kit.cal] or 0) + (tonumber(kit.loaded) or 0) + (tonumber(kit.reserve) or 0)
        end
    end
    local age = count.ageH ~= nil and math.floor(count.ageH * 10 + 0.5) / 10 or nil
    local rows = {}
    for _, c in ipairs(calibres) do
        rows[#rows + 1] = { t = c.t, name = P.itemName(c.t), guns = c.guns, stores = count.by and count.by[c.t] or nil,
            held = math.floor(held[c.t] or 0), ageH = age }
    end
    return rows, count.other, count.tiles
end

-- The Posts rows and the summary row of the Schedule tab (docs/schedule.md §3.2, §3.5; S15a), from Roster.coverage:
-- cover = { now (the shift that is on), day = { posts = { [i] = { uid, how } or false }, asleep, free, away }, evening = ..., night = ... }
-- - every post has an entry, false for one nobody stands, so the window's `for i = 1, #posts` never meets a hole; asleep /
-- free count the people at home whose kind for that shift is Sleep / Free (the shift on as they are now, the others as the
-- plan reads their row); and in the shift on, away: how many of the base are out on a mission (S17b: a party walking out
-- is still a record, so the counts leave out anyone with a mission, and the snapshots come from Missions.away) - and gaps
-- = { { post = i, shift } } for every post nobody stands, post 1 first and day, evening, night within it. nil where the
-- schedule doesn't run at the base (a base by tiredness, no crew).
function P.cover(base, residents)
    local Ro = R.roster
    if Ro == nil or type(Ro.coverage) ~= "function" or not R.scheduleOn(base) then return nil end
    local cov = Ro.coverage(base)
    if type(cov) ~= "table" or cov.on ~= true then return nil end
    local out, gaps = { now = cov.now, h = J.worldHours() }, {}
    local home, out0 = {}, 0
    for _, record in ipairs(residents) do
        if type(record.memory) == "table" and record.memory.jimmyMission ~= nil then out0 = out0 + 1 else home[#home + 1] = record end
    end
    local away = out0 + (R.missions and R.missions.away(base.id) or 0)
    for _, s in ipairs(J.RosterRules.shifts) do
        local opts
        if s ~= cov.now then opts = { plan = true, slot = s } end
        local shift = { posts = {}, asleep = 0, free = 0, away = s == cov.now and away or nil }
        for _, record in ipairs(home) do
            local k = Ro.kindNow(record, base, opts)
            if k == "sleep" then shift.asleep = shift.asleep + 1 elseif k == "free" then shift.free = shift.free + 1 end
        end
        for i in ipairs(base.posts or {}) do
            local cell = type(cov.posts[i]) == "table" and cov.posts[i][s] or nil
            shift.posts[i] = type(cell) == "table" and { uid = cell.uid, how = cell.how } or false
        end
        out[s] = shift
    end
    for i in ipairs(base.posts or {}) do
        for _, s in ipairs(J.RosterRules.shifts) do
            if out[s].posts[i] == false then gaps[#gaps + 1] = { post = i, shift = s } end
        end
    end
    return out, gaps
end

-- The base's shift mode for the window: "schedule", "tiredness", or "off" (Residents_Shifts off); and whether the base chose
-- it itself (base.shiftMode set) or follows the world option.
function P.mode(base)
    if R.scheduleOn(base) then return "schedule" end
    return J.opt("Residents_Shifts", true) == true and "tiredness" or "off"
end

-- "by day" / "in the evening" / "at night"
P.byShift = { day = "IGUI_ALJ_Roster_ByDay", evening = "IGUI_ALJ_Roster_ByEvening", night = "IGUI_ALJ_Roster_ByNight" }

-- The base's areas an area-patrol trip can be set on from the cell menu (S17a, §2.12): the grounds and the buildings (not
-- rooms), each { name (a label the player gave it) or nameKey + n (the role's key, "Quarters N"'s number), x1, y1, x2, y2,
-- why }, `why` the missions' refusal (Missions.prepare: area_too_big ...) or nil. Keys, not text: a server has only English.
function P.patrolAreas(base, who)
    local B, out, quarters = J.BaseAreas, {}, 0
    for _, a in ipairs(B.areasOf(base.id)) do
        if a.role == "quarters" then quarters = quarters + 1 end
        if a.roomId == nil then
            local row = { x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2 }
            if type(a.label) == "string" and a.label ~= "" then row.name = a.label
            elseif a.role == "quarters" then row.nameKey, row.n = a.drawn == true and "IGUI_ALJ_Bases_DrawnN" or "IGUI_ALJ_Bases_QuartersN", quarters
            else row.nameKey = B.roleKeys[a.role] or "IGUI_ALJ_Bases_RoleGrounds" end
            if R.missions and type(R.missions.prepare) == "function" then
                local ok, why = R.missions.prepare("patrolArea", base, who or {}, { area = a })
                if type(ok) ~= "table" then row.why = why or "no_area" end
            end
            out[#out + 1] = row
        end
    end
    return out
end

-- The whole report (plain tables: it goes over the network in MP).
function P.report(player)
    local B = J.BaseAreas
    local scope, who = P.scope(player)
    local stores = R.stores and R.stores.data() or { supplies = {}, recent = {} }
    local report = { scope = scope, bases = {}, standing = {}, warnings = {}, missions = {}, people = 0, foodOn = J.opt("Residents_NeedFood", false) == true,
        specialties = {}, training = R.manage and { cost = R.manage.trainCost, days = R.manage.trainDays, teacherDays = R.manage.teacherDays } or nil }
    if R.missions then
        report.grudges = R.missions.grudgeCrews(R.missions.grudgeKeys(who))
        report.tradeCost, report.party = R.missions.trade.cost, R.missions.party
    end
    report.jobs = {}
    for _, id in ipairs(R.manage and R.manage.jobOrder or {}) do
        local job = R.manage.jobs[id]
        report.jobs[#report.jobs + 1] = { id = id, name = job.nameKey, help = job.helpKey }   -- (keys: J.shown)
    end
    for _, id in ipairs(R.specialties) do
        local info = R.specialtyInfo[id] or {}
        report.specialties[#report.specialties + 1] = { id = id, name = R.specialtyKeys[id] or R.specialtyLabel(id), short = info.short,
            summary = info.help or R.specialtySummary(id) }   -- (keys: J.shown)
    end
    report.news = R.news and R.news.recent(B.basesFor(who.key, who.faction, false), 40) or {}
    for _, base in ipairs(B.basesFor(who.key, who.faction, false)) do
        pcall(R.beds, base)   -- fresh when the window opens (new quarters show at once)
        if R.stores and R.stores.readStores then pcall(R.stores.readStores, base, J.worldHours()) end   -- and what's in the stores
        local residents = R.residents(base.id)
        local row = { id = base.id, name = base.name, owner = B.ownerLabel(base), areas = #B.areasOf(base.id),
            posts = #(base.posts or {}), postLabels = {}, beds = base.beds, bedsUncounted = tonumber(base.bedsUncounted), cap = tonumber(J.opt("Base_MaxResidents", 12)) or 12,
            supplies = math.floor(tonumber(stores.supplies[base.id]) or 0), recent = stores.recent[base.id],
            armory = base.siteId and J.ArmoryService and J.ArmoryService.summaryKeyed(base.siteId) or nil,
            armoryRounds = P.looseRounds(base.siteId),
            hungry = R.data().hungrySince[base.id] ~= nil, people = {},
            weaponStores = #B.storesOf(base, "weapons"),
            tradePosts = R.missions and R.missions.tradePosts(base, who.key) or {},
            materialStore = #B.materialStores(base) > 0, jobsOk = R.manage and R.manage.jobsOk(base) or nil,
            jobNeeds = R.manage and R.manage.needsAll(base) or nil, jobPile = type(base.jobPile) == "table" and base.jobPile or nil,
            stock = type(base.stock) == "table" and base.stock or nil,
            clothingStores = #B.storesOf(base, "clothing"),
            -- (every container in Quarters on: a store for weapons, ammo and clothes; quartersTiles: the tiles holding one)
            quartersStores = B.usesQuarters(base) or nil,
            quartersTiles = B.usesQuarters(base) and R.stores and R.stores.quartersTiles and #R.stores.quartersTiles(base) or nil,
            clothesStock = R.stores and R.stores.clothesStock and R.stores.clothesStock(base) or nil,
            stores = R.stores and R.stores.readings and R.stores.readings(base) or nil }
        -- (S15a: the post's own name, "" for an unnamed one, for the Schedule tab's cells; its tile, so the window reads a
        -- Guard cell's post - a tile, §2.2 - with the shared rules)
        row.postShort, row.postTiles = {}, {}
        for i, p in ipairs(base.posts or {}) do
            row.postLabels[i] = B.postLabelKeyed(p, i)   -- (keys: J.shown)
            row.postShort[i] = type(p.name) == "string" and p.name or ""
            row.postTiles[i] = { x = p.x, y = p.y, z = p.z or 0 }
        end
        row.mode = P.mode(base)
        row.modeOwn = type(base) == "table" and (tonumber(base.shiftMode) == 1 or tonumber(base.shiftMode) == 2) or false
        -- (S17a: on the schedule, the base's own areas as an area-patrol trip's choices in the cell menu - grounds and
        -- buildings, not rooms - each with the reason the missions would refuse it, if any: too big for a patrol)
        if row.mode == "schedule" then row.patrolAreas = P.patrolAreas(base, who) end
        -- Who is home known to have no bed (jimmyResident.rough, BedAssign.lua), sleeping rough with beds a comfort
        -- (J.bedRule): names, for the base's card. (Beds needed, nobody past the beds stays; ignored, it doesn't matter.)
        row.bedRule, row.noBed = J.bedRule(), {}
        for _, record in ipairs(row.bedRule == "comfort" and residents or {}) do
            local res = R.residentOf(record)
            if res ~= nil and res.rough == true and type(res.bed) ~= "table" and not (type(record.memory) == "table" and record.memory.jimmyMission ~= nil) then
                row.noBed[#row.noBed + 1] = J.nameOf(record, tostring(record.uid))
            end
        end
        -- Quarters rooms (or whole buildings): who sleeps where, and how many beds each has.
        row.rooms = {}
        local cap, counts = R.areaCapacity(base), R.roomCounts(base, residents)
        for _, a in ipairs(B.quartersOf(base.id)) do
            row.rooms[#row.rooms + 1] = { id = a.id, name = B.quartersName(a), beds = cap[a.id] or 0, people = counts[a.id] or 0, room = a.roomId ~= nil }
            if (counts[a.id] or 0) > (cap[a.id] or 0) then
                report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnRoomFull", B.quartersName(a), base.name, counts[a.id], cap[a.id] or 0)
            end
        end
        -- The schedule: how many guard each shift, and the shift each guards first (the Shift... menu).
        local watches
        if R.shifts then
            local ok, coverage, deal = pcall(R.shifts.coverage, base)
            if ok then row.shifts, watches = coverage, deal end
        end
        for _, record in ipairs(residents) do row.people[#row.people + 1] = P.person(record, base, watches) end
        -- The Schedule tab's Posts rows (S15a, §3.2): what the engine will do per post and shift, and the gaps; the first
        -- gap joins the Overview's "Needs attention" (§2A.7).
        local okCover, cover, gaps = pcall(P.cover, base, residents)
        if okCover and cover ~= nil then
            row.cover, row.gaps = cover, gaps
            if #gaps > 0 then
                local posts = {}
                for _, g in ipairs(gaps) do posts[g.post] = true end
                local n = 0
                for _ in pairs(posts) do n = n + 1 end
                if n == 1 then
                    report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnGap1", base.name, J.shown(row.postLabels[gaps[1].post]) or tostring(gaps[1].post), J.t(P.byShift[gaps[1].shift]))
                else
                    report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnGaps", base.name, n)
                end
            end
        end
        -- The auto-schedule (S14e2, §2A.7, §3.5): the switch and the locked count, who is needed (the last run's count: no
        -- deal here), who stands two watches, which Scavenger is kept home.
        if R.roster and R.roster.baseReport and R.scheduleOn(base) then
            local okAuto, auto = pcall(R.roster.baseReport, base)
            if okAuto then row.auto, row.need, row.doubles, row.kept, row.noSchedule = auto.auto, auto.need, auto.doubles, auto.kept, auto.noSchedule end
            -- (the Overview's prompt, docs/schedule.md §2.7: people with no row where Auto-schedule is off; Fill the gaps deals them in)
            if okAuto and (tonumber(auto.noSchedule) or 0) > 0 then
                if auto.noSchedule == 1 then
                    local name
                    for _, record in ipairs(residents) do
                        local res = R.residentOf(record)
                        if name == nil and res ~= nil and type(res.roster) ~= "table" then name = J.nameOf(record, record.uid) end
                    end
                    report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnNoSchedule1", base.name, tostring(name))
                else
                    report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnNoSchedule", base.name, auto.noSchedule)
                end
            end
        end
        -- (before the people away join the list: food and rounds are the crew's at home)
        local okFood, food = pcall(P.food, base, residents, J.worldHours())
        if okFood then row.food = food end
        local okAmmo, ammo, other, tiles = pcall(P.ammo, base, row.people, J.worldHours())
        if okAmmo then row.ammo, row.otherRounds, row.ammoStores = ammo, other, tiles end
        if R.missions then
            for _, person in ipairs(R.missions.awayPeople(base.id, J.worldHours())) do row.people[#row.people + 1] = person end
            row.lastMission = R.missions.data().recent[base.id]
            for _, m in ipairs(R.missions.ofBase(base.id)) do
                -- (the count runs to Missions.backAt: a roster trip's due hour, as the Schedule tab's due clock says)
                local backH = type(R.missions.backAt) == "function" and R.missions.backAt(m) or nil
                report.missions[#report.missions + 1] = { id = m.id, kind = m.kind, base = base.name, phase = m.phase,
                    target = type(m.target) == "table" and m.target.name or nil,
                    left = m.phase == "patrolling" and math.max(0, math.ceil((tonumber(m.untilHours) or 0) - J.worldHours())) or nil,
                    count = m.phase == "out" and #(m.snapshots or {}) or #(m.members or {}),
                    eta = backH ~= nil and math.max(0, math.ceil(backH - J.worldHours())) or nil,
                    due = backH ~= nil and type(R.missions.clockAt) == "function" and R.missions.clockAt(backH) or nil,
                    total = backH ~= nil and m.departedHours and math.max(1, backH - m.departedHours) or nil,
                    -- (Missions' card: the clock they left at, and who sent them - the schedule, a routine, or a player)
                    leftAt = m.departedHours ~= nil and type(R.missions.clockAt) == "function" and R.missions.clockAt(m.departedHours) or nil,
                    from = (m.roster ~= nil and "schedule") or (m.scheduleId ~= nil and "routine") or nil }
            end
        end
        if type(base.lastRaid) == "table" then
            local r = base.lastRaid
            row.raidH = tonumber(r.hours)   -- (Home lists a raid for 72 h, as the warning below)
            row.lastRaid = J.keyed("IGUI_ALJ_FactionPage_LastRaid", tostring(r.by),
                r.held and "IGUI_ALJ_FactionPage_RaidHeld" or ((tonumber(r.left) or 0) > 0 and "IGUI_ALJ_FactionPage_RaidBroke" or "IGUI_ALJ_FactionPage_RaidAllDead"),
                tonumber(r.lost) or 0, tonumber(r.killed) or 0)
            if J.worldHours() - (tonumber(r.hours) or 0) <= 72 then
                report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnRaided", base.name, J.shown(row.lastRaid))
            end
        end
        report.people = report.people + #row.people
        -- (S17b: here is the crew at home; away everyone on a mission, a party still walking out included, as the
        -- schedule counts them - the beds line counts both)
        row.here = 0
        for _, record in ipairs(residents) do
            if not (type(record.memory) == "table" and record.memory.jimmyMission ~= nil) then row.here = row.here + 1 end
        end
        row.away = #row.people - row.here
        report.away = (report.away or 0) + row.away
        if row.bedRule == "needed" and #row.people > 0 and row.beds ~= nil and row.bedsUncounted == nil and row.beds < #row.people then
            report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnBeds", base.name, #row.people, row.beds)
        elseif row.bedRule == "comfort" and #row.noBed > 0 then
            report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnRough", base.name, #row.noBed)
        end
        for _, p in ipairs(row.people) do
            if p.bitten then report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnBitten", tostring(p.name), base.name) end
        end
        if #row.people > 0 and row.posts > #residents then
            report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnPosts", base.name, row.posts, #row.people)
        end
        if report.foodOn and row.hungry then
            report.warnings[#report.warnings + 1] = J.t("IGUI_ALJ_FactionPage_WarnFood", base.name)
        end
        report.bases[#report.bases + 1] = row
    end
    local S = J.StandingService
    local state = S and S.data().players[who.key]
    if S and S.oneRep() then
        P.standingParts(report, who.key, player)
    elseif type(state) == "table" and type(state.factions) == "table" then
        for factionId, points in pairs(state.factions) do
            local toNext = S.toNext(who.key, factionId)
            report.standing[#report.standing + 1] = { id = factionId, name = factionName(factionId), label = S.labelFor(who.key, factionId),
                points = math.floor(tonumber(points) or 0), toNext = toNext, progress = P.progress(tonumber(points) or 0, toNext),
                last = P.lastDeed(S.events(who.key, factionId)) }
        end
        table.sort(report.standing, function(a, b) return a.points > b.points end)
    end
    if S and J.enabled("standing") and S.mayReset(player, who.key) then report.standingResetKey = who.key end
    report.personal = P.personal14(who.key)
    if P.opinionOn() then report.repPeople = true end   -- (each faction row opens to the people met: repPeople)
    if J.isAdminPlayer(player) then
        report.admin = true
        report.factions = P.allFactions(who.key)
        report.alifeReset = true   -- (the admin bar's Reset A-Life reputation: standingResetAlife)
    end
    J.emit("factionReportBuilt", report, player)   -- (other features add their part: HostileFaction's switch)
    return report
end

-- When the report can't be built (one value an old save left nil is enough), the window still opens: a minimal report,
-- the scope and each base with what could be read of it, its people included, and loadFailed so the window says so.
-- The error goes to the log first, so a player's console.txt shows where it broke.
function P.minimalReport(player)
    local okScope, scope, who = pcall(P.scope, player)
    if not okScope or type(scope) ~= "table" then
        local _, name = J.call(player, "getUsername")
        scope, who = { kind = "player", name = tostring(name or "?"), key = name }, nil
    end
    local report = { scope = scope, bases = {}, standing = {}, warnings = {}, missions = {}, people = 0, away = 0, jobs = {},
        specialties = {}, news = {}, loadFailed = true }
    local B = J.BaseAreas
    local okBases, bases = false, nil
    if type(who) == "table" then okBases, bases = pcall(B.basesFor, who.key, who.faction, false) end
    for _, base in ipairs(okBases and type(bases) == "table" and bases or {}) do
        if type(base) == "table" and base.id ~= nil then
            local row = { id = base.id, name = tostring(base.name or base.id), people = {}, postLabels = {}, postShort = {}, postTiles = {},
                rooms = {}, posts = type(base.posts) == "table" and #base.posts or 0, beds = tonumber(base.beds), bedsUncounted = tonumber(base.bedsUncounted),
                cap = tonumber(J.opt("Base_MaxResidents", 12)) or 12, supplies = 0, weaponStores = 0, clothingStores = 0, here = 0, away = 0 }
            local okOwner, owner = pcall(B.ownerLabel, base)
            if okOwner then row.owner = owner end
            local okAreas, areas = pcall(B.areasOf, base.id)
            row.areas = okAreas and type(areas) == "table" and #areas or 0
            local okMode, mode = pcall(P.mode, base)
            row.mode = okMode and mode or nil
            local okRes, residents = pcall(R.residents, base.id)
            for _, record in ipairs(okRes and type(residents) == "table" and residents or {}) do
                local okP, person = pcall(P.person, record, base, nil, true)
                if okP and type(person) == "table" then row.people[#row.people + 1] = person end
            end
            row.here = #row.people
            report.people = report.people + #row.people
            report.bases[#report.bases + 1] = row
        end
    end
    local okAdmin, admin = pcall(J.isAdminPlayer, player)
    if okAdmin and admin then report.admin = true end
    return report
end

-- A refusal's entry in a note: its key, with the quarters not counted by name for "beds unknown" at the base asked about
-- (R.explainKeyAt); the reason itself when it has no text.
function P.refusalNote(why, base)
    local key, arg = R.explainKeyAt(why, base)
    if key == nil then return tostring(why) end
    return arg ~= nil and J.keyed(key, arg) or key
end

function P.safeReport(player)
    local ok, report = pcall(P.report, player)
    if ok and type(report) == "table" then return report end
    J.log("faction report failed: " .. tostring(report))
    local okMin, minimal = pcall(P.minimalReport, player)
    if okMin and type(minimal) == "table" then return minimal end
    J.log("faction report failed: (minimal) " .. tostring(minimal))
    return { scope = { kind = "player", name = "?" }, bases = {}, standing = {}, warnings = {}, missions = {}, people = 0, loadFailed = true }
end

local function send(player, report)
    if J.isMultiplayer() then J.reply(player, "factionReport", report)
    elseif J.FactionWindow then
        local show = J.FactionWindow.receive or J.FactionWindow.show
        show(report)
    end
end

J.command("factionReport", function(player) send(player, P.safeReport(player)) end)

-- The pulse: one base's people again, built by the same P.person with light = true (and the people away, as the report
-- lists them), for the window to lay over its rows. It counts no beds and no stores and walks nobody's weapons. nil for
-- a base the player doesn't manage.
function P.pulse(player, baseId)
    local B = J.BaseAreas
    local _, who = P.scope(player)
    local base
    for _, b in ipairs(B.basesFor(who.key, who.faction, false)) do if b.id == baseId then base = b end end
    if base == nil then return nil end
    local out = { baseId = base.id, h = J.worldHours(), people = {} }
    local watches
    if R.shifts then
        local ok, _, deal = pcall(R.shifts.coverage, base)
        if ok then watches = deal end
        -- (the shift that is on, for the Schedule tab's header and the TODAY frame between two full reports)
        if R.shifts.on(base) then
            local okSt, st = pcall(R.shifts.current, base)
            out.now = okSt and type(st) == "table" and st.watch or nil
        end
    end
    for _, record in ipairs(R.residents(base.id)) do out.people[#out.people + 1] = P.person(record, base, watches, true) end
    if R.missions then
        for _, person in ipairs(R.missions.awayPeople(base.id, out.h, true)) do out.people[#out.people + 1] = person end
    end
    return out
end

J.command("factionPulse", function(player, args)
    local pulse = type(args) == "table" and P.pulse(player, args.baseId) or nil
    if pulse == nil then return end
    if J.isMultiplayer() then J.reply(player, "factionPulse", pulse)
    elseif J.FactionWindow and J.FactionWindow.pulse then J.FactionWindow.pulse(pulse) end
end)

-- { op = "leave" | "move", uid, baseId }: do it, then send the fresh report (with a note).
J.command("factionAction", function(player, args)
    if type(args) ~= "table" then return end
    local ok, why
    local done = { leave = "IGUI_ALJ_FactionPage_DoneLeave", move = "IGUI_ALJ_FactionPage_DoneMove", pin = "IGUI_ALJ_FactionPage_DonePin", unpin = "IGUI_ALJ_FactionPage_DoneUnpin", arm = "IGUI_ALJ_FactionPage_DoneArm", auto = "IGUI_ALJ_FactionPage_DoneAuto", train = "IGUI_ALJ_FactionPage_DoneTrain", untrain = "IGUI_ALJ_FactionPage_DoneUntrain",
        job = "IGUI_ALJ_FactionPage_DoneJob", nojob = "IGUI_ALJ_FactionPage_DoneNojob", room = "IGUI_ALJ_FactionPage_DoneRoom",
        shift = "IGUI_ALJ_FactionPage_DoneShift", shiftAuto = "IGUI_ALJ_FactionPage_DoneShiftAuto", roster = "IGUI_ALJ_FactionPage_DoneRoster" }
    done.role = "IGUI_ALJ_FactionPage_DoneRole" done.lock = "IGUI_ALJ_FactionPage_DoneLock" done.unlock = "IGUI_ALJ_FactionPage_DoneUnlock"
    done.autoOn = "IGUI_ALJ_Roster_AutoOn" done.autoOff = "IGUI_ALJ_Roster_AutoOff" done.deal = "IGUI_ALJ_FactionPage_DoneDeal" done.fill = "IGUI_ALJ_FactionPage_DoneFill"
    done.trainTeacher = "IGUI_ALJ_FactionPage_DoneTrainTeacher" done.trainShift = "IGUI_ALJ_FactionPage_DoneTrainShift" done.trainAuto = "IGUI_ALJ_FactionPage_DoneTrainAuto"
    done.trainSimple = "IGUI_ALJ_FactionPage_DoneTrainSimple" done.untrainFree = "IGUI_ALJ_FactionPage_DoneUntrainFree"
    done.dress = "IGUI_ALJ_FactionPage_DoneDress" done.bringHome = "IGUI_ALJ_FactionPage_DoneBringHome"
    done.modeSchedule = "IGUI_ALJ_FactionPage_DoneModeSchedule" done.modeTiredness = "IGUI_ALJ_FactionPage_DoneModeTiredness" done.modeSame = "IGUI_ALJ_FactionPage_DoneModeSame"
    local op = args.op
    local rosterErrors, rosterCount, held, tail, rosterReply
    if op == "leave" then ok, why = R.leaveOne(player, args.uid)
    -- { op = "bringHome", uid }: someone the list shows at home who isn't there (Lost.lua)
    elseif op == "bringHome" and R.lost then ok, why = R.lost.ask(player, args.uid)
    elseif op == "move" then ok, why = R.move(player, args.uid, args.baseId)
    elseif op == "pin" and R.manage then ok, why = R.manage.pin(player, args.uid, tonumber(args.post))
        if ok and args.post == nil then op = "unpin" end
    elseif op == "arm" and R.manage then ok, why = R.manage.setLoadout(player, args.uid, args.weapon)
        if ok and args.weapon == nil then op = "auto" end
    -- { op = "dress", uid, location, item = full type | "none" | "default" } or { op = "dress", uid, group, item = "default" }
    elseif op == "dress" and R.dress then ok, why = R.dress.set(player, args)
    elseif op == "job" and R.manage then ok, why = R.manage.setJob(player, args.uid, args.job)
        if ok and args.job == nil then op = "nojob" end
    elseif op == "room" and R.manage then ok, why = R.manage.setRoom(player, args.uid, args.room)
    elseif op == "shift" and R.manage then ok, why = R.manage.setShift(player, args.uid, args.shift)
        if ok and (args.shift == nil or args.shift == "auto") then op = "shiftAuto" end
    -- { op = "train", uid, conduct, shift }: shift only on the schedule, for a locked row (docs/schedule.md §2.11). The reply
    -- says where the Train shift went (how: a shift, "auto", "simple"), and "with a teacher" when one is there.
    elseif op == "train" and R.manage then
        local teacher, how, freed
        ok, teacher, how, freed = R.manage.train(player, args.uid, args.conduct, args.shift)
        why = teacher
        if ok and args.conduct == nil then
            op = (tonumber(freed) or 0) > 0 and "untrainFree" or "untrain"
        elseif ok then
            op = how == "auto" and "trainAuto" or how == "simple" and "trainSimple" or how ~= nil and "trainShift" or "train"
            if op == "train" and teacher == true then op = "trainTeacher" end
            if op == "trainShift" and R.shifts then rosterCount = R.shifts.nameKeys[how] or "IGUI_ALJ_Shifts_Day" end
            if teacher == true and op ~= "trainTeacher" then tail = "IGUI_ALJ_FactionPage_DoneTrainTeacherTail" end
        end
    -- { op = "roster", baseId, rows = { [uid] = row or false } }: one Apply (Manage.setRoster, docs/schedule.md §2.5). The
    -- reply carries rosterErrors: the cells that broke a rule (nothing written), or "moving" per row to send again; and
    -- rosterReply (S15b) with the same, the base and whether it was written, so the window settles its draft from it.
    elseif op == "roster" and R.manage then
        ok, why, rosterErrors, rosterCount, held = R.manage.setRoster(player, args.baseId, args.rows)
        rosterReply = { baseId = args.baseId, ok = ok == true, why = why, errors = rosterErrors or {}, n = rosterCount or 0 }
    -- The auto-schedule's four (docs/schedule.md §3.5, S14e2), each with the assigner's frozen run inside; the count is the
    -- rows that run changed. held: the alarm kept the run, the schedule follows when it is over.
    -- { op = "role", uid, role = nil | "sentry" | "scavenger" | "worker" (or the { k, job } table), job, unlock }
    elseif op == "role" and R.manage then
        local role = args.role
        if type(role) == "string" and role ~= "" and role ~= "all" then role = { k = role, job = args.job }
        elseif type(role) ~= "table" then role = nil end
        ok, why, held, rosterCount = R.manage.setRole(player, args.uid, role, args.unlock == true)
    -- { op = "lock", uid, on }
    elseif op == "lock" and R.manage then ok, why, held, rosterCount = R.manage.setLock(player, args.uid, args.on == true)
        if ok and args.on ~= true then op = "unlock" end
    -- { op = "autoRoster", baseId, on }
    elseif op == "autoRoster" and R.manage then ok, why, held, rosterCount = R.manage.setAutoRoster(player, args.baseId, args.on == true)
        if ok then op = args.on == true and "autoOn" or "autoOff" end
    -- { op = "deal", baseId }: Deal again with the switch on, Fill the gaps with it off
    elseif op == "deal" and R.manage then ok, why, held, rosterCount = R.manage.deal(player, args.baseId)
        if ok and R.roster and not R.roster.autoOn(J.BaseAreas.base(args.baseId)) then op = "fill" end
    -- { op = "shiftMode", baseId, mode = 1 | 2 }: the base's Shifts by (Manage.setShiftMode); the base converts within the minute
    elseif op == "shiftMode" and R.manage then
        local changed
        ok, why, changed = R.manage.setShiftMode(player, args.baseId, args.mode)
        if ok then op = changed == false and "modeSame" or (tonumber(args.mode) == 2 and "modeSchedule" or "modeTiredness") end
    end
    local report = P.safeReport(player)
    -- (the note goes as keys, J.keyed: each player's client words it)
    local note = { ok and J.keyed(done[op] or "IGUI_ALJ_FactionPage_Done", rosterCount or 0) or P.refusalNote(why, J.BaseAreas.base(args.baseId)) }
    if ok and tail ~= nil then note[#note + 1] = " " note[#note + 1] = tail end
    if ok and held == true then note[#note + 1] = " " note[#note + 1] = "IGUI_ALJ_FactionPage_DoneLater" end
    report.note = note
    report.noteBad = not ok
    report.rosterErrors = rosterErrors
    report.rosterReply = rosterReply
    send(player, report)
end)

return P
