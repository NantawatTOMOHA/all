-- Resident management (from the faction window): who stands on which guard post, what
-- they carry, and training towards a specialty. Server side (or single player).
--   Posts     a resident can be pinned to one guard post; everyone else fills the free
--             posts in arrival order, as before (Server.lua, R.layout). On the schedule (the base's shift mode is 2) a
--             pin is the post of their Guard cells, written as a locked row (the bridge of docs/schedule.md §5).
--   Watches   on the schedule (Shifts.lua) "Shift..." writes the Day, Evening or Night guard row, locked (§4.3's
--             table); "Auto" clears the row. In a tiredness world the pick is kept for when the schedule is on.
--   Weapons   a base can have weapon stores: containers marked in the Bases menu. What's
--             in them is read while they're loaded and listed in the faction window. A
--             weapon picked for someone is taken out of the store the next time it's
--             loaded while they're off screen (with rounds from the store for a gun), and
--             it's their main weapon from their next spawn (Armory.giveWeapon swaps it into
--             A-Life's saved weapons in place, as the store had it; with nothing saved, a saved
--             list of it and the profile's secondary and melee). What it replaces goes into the
--             store as it was (condition, parts, loaded rounds): the store weapon they carried,
--             or else their own main weapon; the rest of what they carry stays, and so do their
--             spare rounds. (With nothing saved yet, their profile's primary isn't an item of
--             theirs: it comes back when ours goes, so none is made.)
--             Nobody picked: a resident with no weapon at all gets the best gun in the store,
--             else the best melee weapon. Recruits keep their own weapons (Armory.armed).
--             While a base has weapon stores, weapons left in the quarters stay there.
--             Rounds for a gun (roundsFor): the armory's loose rounds first, then only ammo that
--             fits it, from the Ammo stores first, then the weapon stores; the rest of an opened
--             box goes back as loose rounds. Planks,
--             branches and stones never arm anyone; tools (an axe) arm from a Weapons store, but
--             not from one also marked Tools (that's the carpenter's axe).
--   Training  towards one of A-Life's specialties (R.specialties): off guard duty for
--             trainDays of game time at the base (teacherDays if someone there already
--             has it), and trainCost supplies up front. Time on a mission doesn't count.
--             Then memory.conduct is the new specialty (replacing the old one).
--   Jobs      a resident with a job is off guard duty and works by the base's materials
--             store (a container marked in the Bases menu): woodcutter (a log every 3 game
--             hours), carpenter (saws a log into 3 planks every 2 hours: logs the woodcutters
--             made first, then logs from the store), gatherers (branches, twigs or stones,
--             one every 2 hours). Only while they're home (not on a mission or training).
--             What they make goes into the store when it's loaded; until then it piles up
--             (at most pileMax of each), and they stop when the pile is full.
--   Schedule  (docs/schedule.md, S14a) one Apply from the faction window writes each person's three shifts
--             (M.setRoster: the rules are RosterRules.lua's, the base's facts Roster.lua's; someone away is written
--             into their mission snapshot), then one light retag (S14b). Until S15c the old buttons write through it:
--             Shift... a guard row, Guard post... its post, and Job... the Worker role (M.setRole).
--             The auto-schedule's four (S14e2, §2A.5 "The player's own operations"): M.setRole (with unlock), M.setLock,
--             M.setAutoRoster and M.deal (Deal again, or Fill the gaps with the switch off) each run the assigner's frozen
--             run inside the command (runNow -> Roster.autoNow: no News line, the signature stored, one light retag when
--             rows were written) and return true, nil, held (the alarm kept the run), rows written.
--   Shifts    (S16, §2.11) on the schedule a job is a Work cell's and training a Train cell's: hours count only inside
--             those shifts (RosterRules.hoursIn, split at the shift edges) and a shift hour is worth M.workFactor (1.5)
--             of today's job hours and M.trainFactor (3) of today's training hours, so stored progress keeps today's
--             units (two Work shifts make today's output, one Train shift takes today's days). Progress per job in
--             jimmyResident.jobDone[job], the stamp jimmyResident.jobAt. "Train..." on a locked row takes the shift
--             (M.train's fourth argument: the Train cell goes there); on an auto row the assigner places it (a run inside
--             the command); on someone with no row where Auto-schedule is off it writes the simple row (day Train,
--             evening Free, night Sleep). Stopping or finishing a training frees a locked row's Train cells; an auto row
--             is dealt again.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/ResidentLists"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Services/Gifts"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Features/Residents/Stores"
require "ProjectALifeJimmy/Features/Residents/RosterRules"
require "ProjectALifeJimmy/Features/Residents/Roster"
local J = ProjectALifeJimmy
local R = J.Residents
local A, Gifts, K, W = J.ArmoryService, J.GiftsService, J.StoreKinds, J.GiftWorth
local RR, Ro = J.RosterRules, R.roster
local ResidentLists = J.ResidentLists

local M = { trainDays = 5, teacherDays = 3, trainCost = 3, roundsPerGun = 15, pileMax = 50,
    jobs = {
        -- (tool: an ItemTag name the job's tool has, held from a Tools store while they work: Tools.lua)
        woodcutter = { nameKey = "IGUI_ALJ_Jobs_Woodcutter", hours = 3, output = "Base.Log", count = 1, helpKey = "IGUI_ALJ_Jobs_WoodcutterHelp",
            requires = { "store:materials", "zone:woodlot" }, tool = "CHOP_TREE" },
        carpenter = { nameKey = "IGUI_ALJ_Jobs_Carpenter", hours = 2, output = "Base.Plank", count = 3, input = "Base.Log",
            helpKey = "IGUI_ALJ_Jobs_CarpenterHelp", requires = { "store:materials" }, tool = "SAW" },
        branches = { nameKey = "IGUI_ALJ_Jobs_Branches", hours = 2, output = "Base.TreeBranch2", count = 1, helpKey = "IGUI_ALJ_Jobs_BranchesHelp",
            requires = { "store:materials" } },
        twigs = { nameKey = "IGUI_ALJ_Jobs_Twigs", hours = 2, output = "Base.Twigs", count = 1, helpKey = "IGUI_ALJ_Jobs_TwigsHelp",
            requires = { "store:materials" } },
        stones = { nameKey = "IGUI_ALJ_Jobs_Stones", hours = 2, output = "Base.Stone2", count = 1, helpKey = "IGUI_ALJ_Jobs_StonesHelp",
            requires = { "store:materials" } },
        -- (sorts: moves count things out of the drop box a batch, Quartermaster.lua; at: works beside that store kind's tile)
        quartermaster = { nameKey = "IGUI_ALJ_Jobs_Quartermaster", hours = 0.25, count = 10, sorts = true, at = "dropbox",
            helpKey = "IGUI_ALJ_Jobs_QuartermasterHelp", requires = { "store:dropbox" } },
        -- (tends: plants tended a batch, Farmer.lua; fallback: the job its hours go to while there's nothing to tend)
        -- (toolFor: the work the tool is for; without it only that is skipped, the rest of the job runs)
        farmer = { nameKey = "IGUI_ALJ_Jobs_Farmer", hours = 0.25, count = 5, tends = true, at = "food", fallback = "branches",
            helpKey = "IGUI_ALJ_Jobs_FarmerHelp", requires = { "store:food" }, tool = "WATERING_CAN", toolFor = "water" },
    },
    -- Why a job can't run at a base, by what it lacks (a store kind): the refusals' codes (RosterRules.whyKeys).
    needWhys = { materials = "no_material_store", dropbox = "no_dropbox", food = "no_food_store", woodlot = "no_woodlot" },
    jobOrder = { "woodcutter", "carpenter", "branches", "twigs", "stones", "quartermaster", "farmer" },
    workFactor = 1.5, trainFactor = 3,   -- on the schedule a Work-shift hour / a Train-shift hour is worth this many of today's (§2.11)
    simpleRow = { day = { k = "train" }, evening = { k = "free" }, night = { k = "sleep" } },   -- "Train..." on someone with no row, Auto-schedule off
    metrics = { pinned = 0, trained = 0, armed = 0, returned = 0, made = 0, toppedUp = 0, toppedRounds = 0 } }
R.manage = M
-- A job's name and help in the player's language (translated when read).
for _, job in pairs(M.jobs) do
    setmetatable(job, { __index = function(t, field)
        if field == "name" then return J.t(t.nameKey) end
        if field == "help" then return J.t(t.helpKey) end
        return nil
    end })
end

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- A UID-only snapshot cannot prove that no new Resident joined this base.
-- currentByBase therefore returns nil and callers use the legacy full traversal.
local function currentResidents(base, snapshot)
    return ResidentLists and ResidentLists.currentByBase(base.id, snapshot, actors(), R.residentOf) or nil
end

local function currentAtHome(base, snapshot)
    return ResidentLists and ResidentLists.currentAtHome(base.id, snapshot, actors(), R.residentOf, R.companionAway) or nil
end

-- A store tile of kind that holds things of it: not one also marked a kind held alone on its container (a Food store tile
-- that is the drop box or compost bin takes nothing of its own: Farmer.lua usableStore, the same rule).
local function usableTiles(base, kind)
    local n = 0
    for _, st in ipairs(B().storesOf(base, kind)) do
        local ok = true
        for k, on in pairs(type(st.kinds) == "table" and st.kinds or {}) do
            if on and k ~= kind and K.alone and K.alone[k] then ok = false end
        end
        if ok then n = n + 1 end
    end
    return n
end

-- Can this job run at the base? From what the base has marked only (job.requires: "store:<kind>", a usable store of that
-- kind; "zone:<kind>", an area of that kind marked: the woodcutter's woodlot),
-- never from what's in it or anything else that changes by itself: the auto-schedule's signature holds the answer
-- (M.jobsOk), and one that came and went would deal the base again and again. Returns true, or nil and why.
function M.jobOk(base, id)
    local job = M.jobs[id]
    if job == nil then return nil, "unknown_job" end
    if type(base) ~= "table" then return nil, "no_base" end
    for _, need in ipairs(job.requires or {}) do
        local kind = string.match(tostring(need), "^store:(.+)$")
        local zone = string.match(tostring(need), "^zone:(.+)$")
        if zone ~= nil then
            if #B().zonesOf(base, zone) == 0 then return nil, M.needWhys[zone] or "no_area" end
        elseif kind == "materials" then
            if #B().materialStores(base) == 0 then return nil, M.needWhys.materials end   -- (any of its materials stores)
        elseif kind ~= nil and usableTiles(base, kind) == 0 then
            return nil, M.needWhys[kind] or "no_store"
        end
    end
    return true
end

-- Every job at the base: id -> true, or why it can't run.
function M.jobsOk(base)
    local out = {}
    for _, id in ipairs(M.jobOrder) do
        local ok, why = M.jobOk(base, id)
        out[id] = ok == true or why
    end
    return out
end

-- The resident record uid, if it lives at a base this player manages. Returns record, base or nil, why.
local function managed(player, uid)
    local reg = actors()
    local record = reg and reg.read(uid)
    local resident = R.residentOf(record)
    if resident == nil then return nil, nil, "not_resident" end
    local base = B().base(resident.baseId)
    local who = B().who(player)
    if base == nil or not B().canManage(base, who.key, who.faction, who.admin) then return nil, nil, "not_yours" end
    return record, base
end

M.managed = managed

local function update(record, fn)
    local reg = actors()
    return reg and reg.update(record.uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        fn(r.memory)
    end) ~= nil
end

-- ---------------------------------------------------------------- posts
-- The bridge (docs/schedule.md §5, until S15c): on the schedule the old buttons write rows through M.setRoster. A copy of
-- their row's cells as a client would send them (auto stripped by validate: the row is locked), or nil with no row.
local function rowCopy(memory)
    local row = type(memory) == "table" and type(memory.jimmyResident) == "table" and memory.jimmyResident.roster or nil
    if type(row) ~= "table" then return nil end
    local out = {}
    for _, s in ipairs(RR.shifts) do
        local c = row[s]
        out[s] = type(c) == "table" and { k = c.k, post = c.post, job = c.job, trip = c.trip, every = c.every, area = c.area } or { k = "free" }
    end
    return out
end

-- The Day, Evening or Night guard row (§4.3's table): Guard in that shift (at post, or any), Sleep in the night (the day
-- for a night guard), Free in the third.
local function guardRow(shift, post) return Ro.guardRow(shift, post) end
M.guardRow = guardRow

-- Their record, their base and the memory the row is read from (someone away: their snapshot's), or nil, why.
local function managedRow(player, uid)
    local record, base, why = managed(player, uid)
    if record ~= nil then return record, base, record.memory, false end
    local snap = R.missions and R.missions.snapshotOf(uid) or nil
    local res = snap and R.residentOf(snap) or nil
    local sbase = res and B().base(res.baseId) or nil
    local who = B().who(player)
    if sbase == nil then return nil, nil, nil, nil, why end
    if not B().canManage(sbase, who.key, who.faction, who.admin) then return nil, nil, nil, nil, "not_yours" end
    return nil, sbase, snap.memory, true
end

-- The schedule runs at their base (Ro.on): the record's, or, for someone away (record nil), their snapshot's.
local function onSchedule(player, uid, record, base)
    if record ~= nil then return Ro.on(base) end
    local _, sbase = managedRow(player, uid)
    return Ro.on(sbase)
end

-- postIndex: a guard post number of their base, or nil to unpin. On the schedule: the post of their Guard cells (a row
-- with none, or no row: the day guard row at that post), through M.setRoster (one named guard per post per shift).
function M.pin(player, uid, postIndex)
    local record, base, why = managed(player, uid)
    if onSchedule(player, uid, record, base) then
        local _, sbase, memory, _, swhy = managedRow(player, uid)
        if sbase == nil then return nil, swhy end
        local post = postIndex and (sbase.posts or {})[tonumber(postIndex)] or nil
        if postIndex ~= nil and post == nil then return nil, "no_post" end
        local tilePost = post and { x = post.x, y = post.y, z = post.z or 0 } or nil
        local row, guards = rowCopy(memory), 0
        for _, sh in ipairs(RR.shifts) do
            if row ~= nil and row[sh].k == "guard" then row[sh].post, guards = tilePost, guards + 1 end
        end
        if guards == 0 then
            if post == nil then return true end   -- (nothing pinned, nothing to unpin)
            row = guardRow("day", tilePost)
        end
        local ok, rwhy, errors = M.setRoster(player, sbase.id, { [uid] = row })
        if not ok then return nil, rwhy == "roster_invalid" and (errors and errors[uid] and errors[uid].a or rwhy) or rwhy end
        if errors ~= nil and errors[uid] ~= nil then return nil, errors[uid] end
        M.metrics.pinned = M.metrics.pinned + 1
        return true
    end
    if record == nil then return nil, why end
    local post = postIndex and (base.posts or {})[tonumber(postIndex)] or nil
    if postIndex ~= nil and post == nil then return nil, "no_post" end
    if post and R.offDuty(record, base) then return nil, "training" end
    local reg = actors()
    -- One person per post: whoever had it pinned is unpinned.
    if post then
        for _, other in ipairs(R.residents(base.id)) do
            local pin = R.residentOf(other).post
            if other.uid ~= uid and type(pin) == "table" and pin.x == post.x and pin.y == post.y and (pin.z or 0) == (post.z or 0) then
                update(reg.read(other.uid), function(m) m.jimmyResident.post = nil end)
            end
        end
    end
    if not update(reg.read(uid), function(m) m.jimmyResident.post = post and { x = post.x, y = post.y, z = post.z or 0 } or nil end) then
        return nil, "moving"
    end
    M.metrics.pinned = M.metrics.pinned + 1
    R.reassign(base.id)
    return true
end

-- ---------------------------------------------------------------- training
local function supplies(baseId)
    return R.stores and math.floor(tonumber(R.stores.data().supplies[baseId]) or 0) or 0
end

local runNow   -- (the assigner's run inside a command; defined with the auto-schedule's commands below)

-- The Train cells of a stored row set to Free, in place (a locked row when a training stops or ends, §2.11). Returns
-- how many cells changed.
local function freeTrainCells(row)
    local n = 0
    for _, s in ipairs(RR.shifts) do
        local c = type(row) == "table" and row[s] or nil
        if type(c) == "table" and c.k == "train" then row[s] = { k = "free" } n = n + 1 end
    end
    return n
end
M.freeTrainCells = freeTrainCells

-- Where "Train..." puts the Train shift on the schedule (§2.11): nil, "auto" (an auto row, or no row where Auto-schedule
-- is on: the assigner places it), "simple" (no row, the switch off: M.simpleRow), or the shift of a locked row (`shift`
-- when given and not their Sleep shift; else their first Free shift, else the first that isn't Sleep). Returns how,
-- row (the row to write through M.setRoster, or nil), why (a refusal).
function M.trainPlace(base, memory, shift)
    if not Ro.on(base) then return nil end
    local stored = type(memory) == "table" and type(memory.jimmyResident) == "table" and memory.jimmyResident.roster or nil
    if type(stored) ~= "table" then
        if Ro.autoOn(base) then return "auto" end
        local row = {}
        for _, s in ipairs(RR.shifts) do row[s] = { k = M.simpleRow[s].k } end
        return "simple", row
    end
    if stored.auto == true then return "auto" end
    local row = rowCopy(memory)
    if shift ~= nil then
        if not RR.validShift(shift) then return nil, nil, "unknown_shift" end
        if row[shift].k == "sleep" then return nil, nil, "one_sleep" end
    else
        for _, s in ipairs(RR.shifts) do if shift == nil and row[s].k == "free" then shift = s end end
        for _, s in ipairs(RR.shifts) do if shift == nil and row[s].k ~= "sleep" then shift = s end end
    end
    row[shift] = { k = "train" }
    return shift, row
end

-- conduct: a specialty id, or nil to stop training (supplies aren't given back). shift: on the schedule, the shift a
-- locked row trains in (M.trainPlace). Returns true, teacher, how (M.trainPlace's: the shift, "auto", "simple", or nil off
-- the schedule).
function M.train(player, uid, conduct, shift)
    local record, base, why = managed(player, uid)
    if record == nil then return nil, why end
    local sched = Ro.on(base)
    if conduct == nil then
        local stored = Ro.of(record)
        local freed = 0
        if not update(record, function(m)
            m.jimmyTraining = nil
            -- (a locked row's Train cells are Free now; an auto row is dealt again below)
            if sched and type(m.jimmyResident) == "table" and type(m.jimmyResident.roster) == "table" and m.jimmyResident.roster.auto ~= true then
                freed = freeTrainCells(m.jimmyResident.roster)
            end
        end) then return nil, "moving" end
        if sched then
            if stored ~= nil and stored.auto == true then runNow(base, "untrain") end
            if R.shifts ~= nil then pcall(R.shifts.retagChanged, base) end
        else
            R.reassign(base.id)
        end
        return true, nil, nil, freed
    end
    if not R.isSpecialty(conduct) then return nil, "unknown_specialty" end
    if record.memory.conduct == conduct then return nil, "has_specialty" end
    if record.memory.jimmyMission ~= nil then return nil, "nobody_free" end
    local cost = M.trainCost
    if supplies(base.id) < cost then return nil, "no_supplies" end
    local how, row, pwhy = M.trainPlace(base, record.memory, shift)
    if pwhy ~= nil then return nil, pwhy end
    if row ~= nil then   -- (the row checked before anything is paid: the Train cell needs the training the write below starts)
        local fixed, errs = Ro.validate(row, base, { jimmyTraining = {} }, B().who(player))
        if fixed == nil then return nil, errs and errs[1] and errs[1].a or "roster_invalid" end
    end
    local teacher = false
    for _, other in ipairs(R.residents(base.id)) do
        if other.uid ~= uid and other.memory.conduct == conduct then teacher = true end
    end
    local hours = J.worldHours()
    local need = (teacher and M.teacherDays or M.trainDays) * 24
    if not update(record, function(m)
        m.jimmyTraining = { conduct = conduct, done = 0, need = need, at = hours, teacher = teacher or nil }
    end) then return nil, "moving" end
    if R.stores and cost > 0 then R.stores.addSupplies(base.id, -cost) end
    if row ~= nil then
        local ok, rwhy, errors = M.setRoster(player, base.id, { [uid] = row })   -- (the row, the assigner around it, the light retag)
        if not ok or (errors ~= nil and errors[uid] ~= nil) then
            J.log(string.format("residents: %s's Train shift wasn't written (%s): the training runs when a Train cell is", tostring(uid), tostring(rwhy or (errors and errors[uid]))))
        end
    elseif sched then
        runNow(base, "train")   -- (an auto row: the assigner places the Train shift now)
        if R.shifts ~= nil then pcall(R.shifts.retagChanged, base) end
    else
        R.reassign(base.id)
    end
    J.log(string.format("residents: %s training as %s at %s (%d h%s%s)", tostring(uid), conduct, base.id, need, teacher and ", with a teacher" or "",
        how ~= nil and (", Train shift: " .. tostring(how)) or ""))
    return true, teacher, how
end

-- Hours of training since the last tick: on the schedule the Train shifts' (RosterRules.hoursIn over their row) times
-- M.trainFactor - nothing with no Train cell; else the clock's.
local function trainingHours(base, record, t, hours, sched)
    local at = tonumber(t.at) or hours
    if not sched then return math.max(0, hours - at) end
    local row = Ro.of(record)
    return row ~= nil and RR.hoursIn(row, "train", at, hours, nil, J.clockOffset()) * M.trainFactor or 0
end

-- Training moves on while they're home. Returns the number who finished.
function M.tickTraining(base, hours)
    local finished = 0
    local sched = Ro.on(base)
    for _, record in ipairs(R.residents(base.id)) do
        local t = record.memory.jimmyTraining
        if type(t) == "table" then
            local dt = trainingHours(base, record, t, hours, sched)
            -- (no credit while they're out on a mission or with a player as A-Life's companion, or up for the base alarm: BaseAlarm.lua)
            local home = record.memory.jimmyMission == nil and not R.companionAway(record) and not R.alarmed(record, hours)
            local done = (tonumber(t.done) or 0) + (home and dt or 0)
            if done >= (tonumber(t.need) or 0) then
                local old = record.memory.conduct
                local freed = 0
                if update(record, function(m)
                    m.conduct = t.conduct
                    m.moduleOverrides = type(m.moduleOverrides) == "table" and m.moduleOverrides or {}
                    if old and old ~= t.conduct then m.moduleOverrides[old] = nil end
                    m.moduleOverrides[t.conduct] = "on"
                    m.jimmyTraining = nil
                    -- (§2.11: a locked row's Train cells become Free; an auto row is dealt again by the assigner, whose
                    -- signature carries the training)
                    if sched and type(m.jimmyResident) == "table" and type(m.jimmyResident.roster) == "table" and m.jimmyResident.roster.auto ~= true then
                        freed = freeTrainCells(m.jimmyResident.roster)
                    end
                end) then
                    finished = finished + 1
                    M.metrics.trained = M.metrics.trained + 1
                    J.log(string.format("residents: %s is now a %s (base %s)%s", tostring(record.uid), R.specialtyLabel(t.conduct), base.id,
                        freed > 0 and ", their Train shift is Free now" or ""))
                    J.emit("residentTrained", { baseId = base.id, uid = record.uid, conduct = t.conduct, freed = freed > 0 or nil })
                end
            else
                update(record, function(m) m.jimmyTraining.done, m.jimmyTraining.at = done, hours end)
            end
        end
    end
    if finished > 0 then
        if sched and R.shifts ~= nil then pcall(R.shifts.retagChanged, base) else R.reassign(base.id) end
    end
    return finished
end

-- ---------------------------------------------------------------- weapons
-- An ammo can's or bag's own container while `each` works inside it: [container] = { touched }. Its changes aren't sent (it
-- has no place in the world to name in a packet); `each` sends the can instead, once, through the store container it's in.
local inCan = {}

local function remove(inventory, item)
    J.call(inventory, "Remove", item)
    if inCan[inventory] ~= nil then inCan[inventory].touched = true return end
    if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
        pcall(sendRemoveItemFromContainer, inventory, item)
    end
end

M.removeItem = remove

local function add(inventory, fullType)
    local ok, item = J.call(inventory, "AddItem", fullType)
    if inCan[inventory] ~= nil then inCan[inventory].touched = true return ok and item ~= nil end
    if ok and item ~= nil and type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
        pcall(sendAddItemToContainer, inventory, item)
    end
    return ok and item ~= nil
end

-- A can or bag whose contents changed, sent to the clients: out of its store container and back in, both through that
-- container's own send pair (the only kind that names a place in the world), so the can arrives with what it holds now.
local function resend(inventory, can)
    remove(inventory, can)
    local ok, back = J.call(inventory, "AddItem", can)
    if ok and back ~= nil and type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
        pcall(sendAddItemToContainer, inventory, back)
    end
    if not ok or back == nil then J.log("residents: an ammo can couldn't be put back in its store container after rounds were taken from it") end
end

-- Does the base have a store of kind (a marked one, or quarters containers: Stores.lua S.hasStore)?
local function hasStore(base, kind) return R.stores.hasStore(base, kind) end
M.hasStore = hasStore

-- The containers of a base's stores of one kind: a list, with list.tileOf[i] (the store tile of container i)
-- and list.toolTile[i] (that tile is also a Tools store). nil when the base has no such store, or (any false)
-- when any of them isn't loaded; with any true, unloaded tiles are left out.
-- With every container in Quarters on (weapons, ammo, clothing: BaseAreas.usesQuarters) the quarters' loaded containers
-- follow the marked ones (Stores.lua S.quartersTiles): list.marked is how many come first from marked stores, and
-- list.hasMarked whether the base has a marked store of the kind at all (M.backTo).
function M.kindContainers(base, kind, any)
    local tiles = B().storesOf(base, kind)
    local quarters = B().usesQuarters(base, kind)
    if #tiles == 0 and not quarters then return nil end
    local out = { tileOf = {}, toolTile = {}, hasMarked = #tiles > 0 }
    for _, st in ipairs(tiles) do
        local list = R.stores.tileContainers(st.x, st.y, st.z or 0)
        if list == nil then
            if not any then return nil end
            out.unloaded = true
        else
            for _, inventory in ipairs(list) do
                out[#out + 1] = inventory
                out.tileOf[#out], out.toolTile[#out] = st, type(st.kinds) == "table" and st.kinds.tools == true
            end
        end
    end
    out.marked = #out
    if quarters then
        for _, t in ipairs(R.stores.quartersTiles(base)) do
            for _, inventory in ipairs(R.stores.quartersTileContainers(base, t) or {}) do
                out[#out + 1] = inventory
                out.tileOf[#out], out.toolTile[#out] = t, false
            end
        end
    end
    return out
end

-- Containers that aren't for putting things away: appliances and bins (ItemContainer:getType, as the game's
-- distributions name them), by word in the type.
M.applianceWords = { "fridge", "freezer", "stove", "oven", "microwave", "barbecue", "grill", "fireplace", "washer", "dryer",
    "compost", "toaster", "coffee" }
M.applianceTypes = { bin = true, trash = true, garbage = true }
local function appliance(inventory)
    local _, t = J.call(inventory, "getType")
    t = string.lower(tostring(t or ""))
    if M.applianceTypes[t] then return true end
    for _, word in ipairs(M.applianceWords) do if string.find(t, word, 1, true) then return true end end
    return false
end
M.isAppliance = appliance
local function freeRoom(inventory)
    local _, capacity = J.call(inventory, "getCapacity")
    local _, used = J.call(inventory, "getCapacityWeight")
    return (tonumber(capacity) or 0) - (tonumber(used) or 0)
end

-- Where something going back into the stores goes (an old weapon, store clothes, a haul): the first marked store
-- container; with none there, a quarters container only when the base has no marked store of the kind, or every marked
-- tile is loaded and holds no container any more (the crate was taken). Of the quarters' containers, not an appliance or
-- a bin (a fridge, an oven, a washer: AddItem doesn't ask about room) when there's anything else, and of those the one
-- with the most free room. nil: wait for the store.
function M.backTo(list)
    if type(list) ~= "table" then return nil end
    local marked = tonumber(list.marked) or #list
    if marked > 0 then return list[1] end
    if list.hasMarked and list.unloaded then return nil end
    local best, bestRoom, bestAppliance
    for i = marked + 1, #list do
        local inventory = list[i]
        local isAppliance, room = appliance(inventory), freeRoom(inventory)
        if best == nil or (bestAppliance and not isAppliance) or (isAppliance == bestAppliance and room > bestRoom) then
            best, bestRoom, bestAppliance = inventory, room, isAppliance
        end
    end
    return best
end
local backTo = M.backTo

-- The containers of a base's weapon stores that are loaded (list.unloaded: some aren't), or nil with none. Until 0.8.2
-- nil when any store wasn't loaded: four stores side by side load together, but with no limit per kind a base's weapons
-- stores can lie far apart and some are always out of reach, which left nobody armed from any of them.
-- With every marked weapons store out of reach the list would hold only quarters containers (Use every container in
-- Quarters), where backTo has nowhere to put a weapon back ("wait for the store"): nil then, so nothing is armed from or
-- delivered into them until a store is loaded (what came off someone or a delivery would have been lost).
function M.containers(base)
    local list = M.kindContainers(base, "weapons", true)
    if type(list) == "table" and (tonumber(list.marked) or #list) == 0 and list.hasMarked and list.unloaded then return nil end
    return list
end

-- Each item in the containers: fn(inventory, item, kind, rounds, fullType, toolTile, index). fn returns true to stop.
-- deep: also the rounds (ammo, never anything else) inside an ammo can or bag lying in a container marked as a store (the
-- first containers.marked of the list: never one that is only a quarters container, where a player's own backpack may lie),
-- one level in. fn then gets the can's own container as its inventory; what it takes out or puts back is sent to the
-- clients as the can going out of its store container and back in (resend), never as a change of the can's own container.
local function each(containers, fn, deep)
    local deepTo = tonumber(containers.marked) or #containers
    for ci, inventory in ipairs(containers) do
        local toolTile = containers.toolTile ~= nil and containers.toolTile[ci] == true
        local okItems, items = J.call(inventory, "getItems")
        local _, size = J.call(okItems and items or nil, "size")
        for i = (tonumber(size) or 0) - 1, 0, -1 do
            local item = items:get(i)
            local kind, _, _, rounds = Gifts.worth(item)
            local _, fullType = J.call(item, "getFullType")
            if fn(inventory, item, kind, rounds, fullType, toolTile, ci) then return end
            if deep == true and ci <= deepTo and J.isa(item, "InventoryContainer") then
                local _, bag = J.call(item, "getInventory")
                local okInner, inner = J.call(bag, "getItems")
                local _, innerSize = J.call(okInner and inner or nil, "size")
                local mark, stop = { touched = false }, false
                if bag ~= nil then inCan[bag] = mark end
                for j = (tonumber(innerSize) or 0) - 1, 0, -1 do
                    local thing = inner:get(j)
                    local innerKind, _, _, innerRounds = Gifts.worth(thing)
                    if innerKind == "ammo" then
                        local _, innerType = J.call(thing, "getFullType")
                        if fn(bag, thing, innerKind, innerRounds, innerType, toolTile, ci) then stop = true break end
                    end
                end
                if bag ~= nil then inCan[bag] = nil end
                if mark.touched then resend(inventory, item) end
                if stop then return end
            end
        end
    end
end

-- Can the crew be armed with this? Guns and melee weapons, never materials (a plank), and not a tool kept in a
-- store that's also marked Tools.
local function armable(item, kind, toolTile)
    return (kind == "gun" or kind == "melee") and K.of(item) ~= "materials" and not (toolTile and K.of(item) == "tools")
end
M.armable = armable

-- The store tile holding one of fullType (to walk to), or nil.
local function tileHolding(containers, fullType)
    local tile
    each(containers, function(_, item, kind, _, t, toolTile, ci)
        if t == fullType and armable(item, kind, toolTile) then tile = containers.tileOf and containers.tileOf[ci] return true end
    end)
    return tile
end

-- What the stores hold: { weapons = { { t, name, kind, n, score } best first }, rounds }.
function M.stock(containers)
    local byType, rounds = {}, 0
    each(containers, function(_, item, kind, n, fullType, toolTile)
        if armable(item, kind, toolTile) then
            local row = byType[fullType]
            if row == nil then
                local _, name = J.call(item, "getDisplayName")
                row = { t = fullType, name = tostring(name or fullType), kind = kind, n = 0, score = A.score(fullType) }
                byType[fullType] = row
            end
            row.n = row.n + 1
        elseif kind == "ammo" then
            rounds = rounds + (tonumber(n) or 0)
        end
    end, true)
    local list = {}
    for _, row in pairs(byType) do list[#list + 1] = row end
    table.sort(list, function(a, b)
        if (a.kind == "gun") ~= (b.kind == "gun") then return a.kind == "gun" end
        if a.score ~= b.score then return a.score > b.score end
        return a.t < b.t
    end)
    return { weapons = list, rounds = rounds }
end

local function signature(stock)
    local parts = { tostring(stock.rounds) }
    for _, w in ipairs(stock.weapons) do parts[#parts + 1] = w.t .. "x" .. w.n end
    return table.concat(parts, ",")
end

-- An item as A-Life saves it (ShellState.captureItem: condition, parts, loaded rounds), or nil.
local function capture(item)
    local state = ProjectALife and ProjectALife.ShellState
    if item == nil or state == nil or type(state.captureItem) ~= "function" then return nil end
    local ok, saved = pcall(state.captureItem, item)
    return ok and type(saved) == "table" and saved or nil
end

-- A-Life's weapon slot for an item on a shell (Weapons.slot), or nil.
local function slotOf(item)
    local weapons = ProjectALife and ProjectALife.Weapons
    if item == nil or weapons == nil or type(weapons.slot) ~= "function" then return nil end
    local ok, slot = pcall(weapons.slot, item)
    return ok and slot or nil
end

-- Take one fullType out of the stores. Returns kind or nil, and the item as it was (capture). containers.prefer (a
-- tile): its containers first (the store a resident walked to: M.tickFetch).
local function takeOutOf(containers, fullType)
    local found, saved
    each(containers, function(inventory, item, kind, _, t, toolTile)
        if t == fullType and armable(item, kind, toolTile) then
            saved = capture(item)
            remove(inventory, item)
            found = kind
            return true
        end
    end)
    return found, saved
end

local function takeOut(containers, fullType)
    local prefer = containers.prefer
    if type(prefer) == "table" and type(containers.tileOf) == "table" then
        local here = { toolTile = {} }
        for ci, inventory in ipairs(containers) do
            local t = containers.tileOf[ci]
            if type(t) == "table" and t.x == prefer.x and t.y == prefer.y and (t.z or 0) == (prefer.z or 0) then
                here[#here + 1] = inventory
                here.toolTile[#here] = containers.toolTile ~= nil and containers.toolTile[ci] == true
            end
        end
        local kind, saved = takeOutOf(here, fullType)
        if kind ~= nil then return kind, saved end
    end
    return takeOutOf(containers, fullType)
end

-- Does a store item fit the gun at this step ("loose", "box", "carton")? GiftWorth.fits: one rule for arming here and
-- for the stores' count by calibre (Stores.lua S.calibres).
local fits = W.fits

-- What's left of an opened box or carton back into the container it came from, the way deliveries add items: loose
-- rounds of what it held (a carton's unopened boxes as boxes): a box of the gun's calibre family gives back its own
-- rounds, not the gun's (GiftWorth.contents).
local function giveBack(inventory, left, ammo, step, fullType)
    local round, box, perBox = W.contents(fullType, ammo, step)
    local put = 0
    if step == "carton" and box and perBox and perBox > 0 then
        for _ = 1, math.floor(left / perBox) do if add(inventory, box) then put = put + perBox end end
    end
    for _ = 1, left - put do add(inventory, round) end
end

-- Rounds for a gun (gunType): the armory's loose rounds first (they fit any gun), then from the stores only what fits it
-- (GiftWorth.ammoOf, with its calibre family under Guns of Marz's framework): the Ammo stores (containers.ammo) before the
-- weapon stores, and in each its loose rounds, then its boxes, then its cartons, only as many as it needs; the rest of an opened box or carton goes back into its container as
-- loose rounds. A gun whose ammo can't be read takes nothing from the stores. Magazines and ammo cans are never taken
-- (they aren't "ammo": GiftWorth.kind). It used to take any ammo, and every modded box counted as 1 round: one gun took
-- 15 whole Guns of Marz boxes of any calibre, and an opened box's rest vanished into the armory. (Store before form: a
-- box in the Ammo store is opened before loose rounds in a Weapons store are touched, as the guide says.)
local function roundsFor(site, containers, want, gunType)
    local row = A.of(site.id)
    local given = math.min(row.ammo, want)
    row.ammo = row.ammo - given
    local ammo = given < want and W.ammoOf(gunType) or nil
    if ammo == nil then return given end
    for _, list in ipairs({ containers.ammo or {}, containers }) do
        for _, step in ipairs({ "loose", "box", "carton" }) do
            if given >= want then return given end
            if W.hasStep(ammo, step) then
                each(list, function(inventory, item, kind, n, fullType)
                    if given >= want then return true end
                    if kind == "ammo" and fits(item, fullType, ammo, step) then
                        remove(inventory, item)
                        local got = step == "carton" and (tonumber(n) or 0) or W.stepRounds(fullType, ammo, step)
                        local need = want - given
                        given = given + math.min(got, need)
                        if got > need then giveBack(inventory, got - need, ammo, step, fullType) end
                    end
                end, true)
            end
        end
    end
    return given
end
M.roundsFor = roundsFor

-- A weapon as A-Life saved it (ShellState.createItem), or nil (nothing saved, or a part that won't go on).
local function create(saved)
    local state = ProjectALife and ProjectALife.ShellState
    if type(saved) ~= "table" or state == nil or type(state.createItem) ~= "function" then return nil end
    local ok, item = pcall(state.createItem, saved)
    return ok and item or nil
end

-- A weapon that came off someone into a store: the item itself when the server's copy of their body gave it up
-- (weapon.item: Armory.cleanTaken, every mark a mod keeps on it, Guns of Marz's too), else as A-Life saved it
-- (condition, parts, loaded rounds), else a plain one of the type. Returns true when it's in.
local function putAway(inventory, weapon)
    if weapon.item ~= nil then
        local real = A.cleanTaken(weapon.item, weapon.saved, weapon.fromClient)
        weapon.item = nil   -- (once: a second try goes by its saved state)
        if J.call(inventory, "AddItem", real) then
            if type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
                pcall(sendAddItemToContainer, inventory, real)
            end
            return true
        end
    end
    local item = create(weapon.saved)
    if item ~= nil then
        local ok = J.call(inventory, "AddItem", item)
        if ok then
            if type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
                pcall(sendAddItemToContainer, inventory, item)
            end
            return true
        end
    end
    if add(inventory, weapon.type) then return true end
    J.log(string.format("residents: couldn't put a %s back in the weapon store", tostring(weapon.type)))
    return false
end
M.putAway = putAway

-- Out of the store and into their hands (Armory.giveWeapon, in place, as the store had it): what came off them goes
-- into the store (with nothing saved, the one we gave them and the rounds it came with back to the armory). Their
-- spare rounds stay on them. Returns true when done.
local function arm(site, containers, record, fullType)
    local kind, saved = takeOut(containers, fullType)
    if kind == nil then return false end
    local rounds = kind == "gun" and roundsFor(site, containers, M.roundsPerGun, fullType) or 0
    local row = A.of(site.id)
    local state = record.memory.shellState
    local planned = not (type(state) == "table" and type(state.weapons) == "table") and A.planned(record) or nil
    local off
    if not update(record, function(m) off = A.giveWeapon(m, fullType, rounds, kind, { saved = saved, planned = planned, src = "store" }) end) then
        putAway(backTo(containers), { type = fullType, saved = saved })   -- (moving: next time)
        row.ammo = row.ammo + rounds
        return false
    end
    for i, g in ipairs(row.guns) do   -- the one we gave them before is the store's again
        if g.uid == record.uid then table.remove(row.guns, i) break end
    end
    row.guns[#row.guns + 1] = { t = fullType, uid = record.uid, m = kind == "melee" or nil }
    for _, weapon in ipairs(off or {}) do
        row.ammo = row.ammo + (tonumber(weapon.rounds) or 0)
        putAway(backTo(containers), weapon)
        M.metrics.returned = M.metrics.returned + 1
    end
    M.metrics.armed = M.metrics.armed + 1
    J.log(string.format("residents: %s armed off screen with a %s from the weapon store", tostring(record.uid), tostring(fullType)))
    return true
end

-- A multiplayer server can't reach the NPC (the client running them has their body): the weapon comes out of the store
-- here and waits for them as a gift with its state and rounds (Armory.pendGift), which that client puts in their hands
-- within a game minute (Armory.applyLive). When the weapon we count as theirs came from the stores (Armory.storeRep: the
-- armory's list has it issued to them), the gift replaces it: their client takes it off as the new one goes in, the
-- server's copy of their body too, and it goes back into the store once (Armory.resolveReturns, "weaponsReturned"). Their
-- own weapons and a player's gifts stay with them (single player's swap, M.swapLive, takes their own primary when none of
-- ours is on them; here the server can't see what their client's body holds, so it never does). Returns true when
-- handed over.
function M.handOver(site, containers, record, fullType)
    local kind, saved = takeOut(containers, fullType)
    if kind == nil then return false end
    local rounds = kind == "gun" and roundsFor(site, containers, M.roundsPerGun, fullType) or 0
    local row = A.of(site.id)
    local rep = A.storeRep(record.memory, row, record.uid)
    if not update(record, function(m) A.pendGift(m, fullType, kind, { saved = saved, rounds = rounds, src = "store", rep = rep }) end) then
        putAway(backTo(containers), { type = fullType, saved = saved })   -- (moving: next time)
        row.ammo = row.ammo + rounds
        return false
    end
    for i, g in ipairs(row.guns) do if g.uid == record.uid then table.remove(row.guns, i) break end end
    row.guns[#row.guns + 1] = { t = fullType, uid = record.uid, m = kind == "melee" or nil }
    M.metrics.armed = M.metrics.armed + 1
    J.log(string.format("residents: %s took a %s from the weapon store (their client puts it in their hands%s)", tostring(record.uid), tostring(fullType),
        rep and ("; their " .. tostring(rep.t) .. " goes back") or ""))
    return true
end

-- A weapon a player lent them for a trip (Equip, HandGifts/Equip.lua: memory.jimmyEquip) is what they carry until it's
-- given back: no pick from the stores swaps it out (the swap would put the player's weapon into the store).
function M.lentWeapon(memory)
    local kit = type(memory) == "table" and type(memory.jimmyEquip) == "table" and memory.jimmyEquip or nil
    for _, e in ipairs(kit and type(kit.items) == "table" and kit.items or {}) do
        if type(e) == "table" and e.k == "weapon" then return true end
    end
    return false
end

-- Carry out loadouts for residents off screen while the stores are loaded (on-screen ones
-- walk over and swap: tickFetch). Returns the stock (or nil).
-- Weapons waiting to go into the store (base.deliveries) when the base has none any more (the store unmarked, every
-- container in Quarters switched off, or no container left there): into the base's armory, as with no store at all.
-- Returns how many.
function M.drainDeliveries(base, site)
    if type(base.deliveries) ~= "table" or #base.deliveries == 0 or hasStore(base, "weapons") then return 0 end
    local list = {}
    for _, d in ipairs(base.deliveries) do
        if type(d) == "table" then list[#list + 1] = { type = d.type, saved = d.saved, overflow = true }
        else list[#list + 1] = { type = d, overflow = true } end
    end
    local n = A.takeBack(site.id, list)
    base.deliveries = nil
    B().transmit()
    pcall(A.assign, site.id)
    J.log(string.format("residents: %d weapons waiting for a store at %s went to its armory (no store any more)", n, tostring(base.id)))
    return n
end

function M.tickWeapons(base, site)
    M.drainDeliveries(base, site)
    local containers = M.containers(base)
    if containers == nil or #containers == 0 then return nil end
    containers.ammo = M.kindContainers(base, "ammo", true)
    -- Weapons brought home (missions), or past a resident's 8 (a gift: M.overflowed), go into the store first.
    if type(base.deliveries) == "table" and #base.deliveries > 0 then
        local into = backTo(containers)
        local left = {}
        for _, d in ipairs(base.deliveries) do
            local done = into ~= nil and ((type(d) == "table" and putAway(into, d)) or (type(d) ~= "table" and add(into, d)))
            if not done then left[#left + 1] = d end   -- (kept for the next tick: never dropped)
        end
        if #left ~= #base.deliveries then
            base.deliveries = #left > 0 and left or nil
            B().transmit()
        end
    end
    local reg = actors()
    -- Keep the ordered resident identities for the immediately following top-up pass.
    -- Records themselves are deliberately re-read there: Registry.update replaces record tables.
    local residentSnapshot = R.residents(base.id)
    for _, r in ipairs(residentSnapshot) do
        local record = reg.read(r.uid)
        -- Off screen only (dormant): A-Life saves an on-screen NPC's weapons as it despawns, and puts back what it saved
        -- while one spawns (Armory.giveWeapon).
        if record and record.memory.jimmyMission == nil and record.lifecycle == "dormant" and record.memory.jimmyGiftPending ~= nil then
            -- (a weapon from the store still waiting when they went off screen: into their saved weapons, HandGifts or not)
            local planned = A.planned(record)
            local off
            if A.settleable(record.memory, planned) and update(record, function(m) off = A.settleGift(m, planned) end) then
                A.overflow(record, off)
            end
            record = reg.read(r.uid)
        end
        if record and record.memory.jimmyMission == nil and record.lifecycle == "dormant" and not M.lentWeapon(record.memory) then
            local want = R.residentOf(record).loadout
            local have = type(record.memory.jimmyWeapon) == "table" and record.memory.jimmyWeapon.fullType or nil
            if want ~= nil and want ~= have then
                local present = false
                each(containers, function(_, item, kind, _, t, toolTile) if t == want and armable(item, kind, toolTile) then present = true return true end end)
                if present then arm(site, containers, record, want) end
            elseif want == nil and not A.armed(record) then   -- (a recruit keeps their own)
                local best = M.stock(containers).weapons[1]
                if best then arm(site, containers, record, best.t) end
            end
        end
    end
    local stock = M.stock(containers)
    local sig = signature(stock)
    if base.stockSig ~= sig and not containers.unloaded then   -- (the summary only from every store: a part would flap)
        base.stock, base.stockSig = stock, sig
        B().transmit()
    end
    return stock, residentSnapshot
end

-- ---------------------------------------------------------------- fetching weapons
-- On screen, where this machine runs them (single player): a resident whose weapon should
-- change walks to the weapon store, swaps there (the new one in their hands, the old one
-- in the store), and goes back to their spot. On a multiplayer server (which can't reach a
-- client's NPC) the walk is the same, judged by where their client reports them, and at the
-- store the weapon is handed over as a gift their client puts in their hands (M.handOver); it
-- used to wait until they were off screen, which at a base its players never left was never.
-- The spot they walk to is a free tile beside the store on its side of any wall (it used to be the
-- tile east of it, often a wall or furniture: they got stuck walking at it). Close enough after a
-- while (`near`, `nearAfterMs`) they swap anyway. A fetch that runs out of time isn't retried for
-- `retryMs` (it used to be retried the next second, so a resident could stand stuck for good).
-- During the base alarm (BaseAlarm.lua) a fetch starts only for the store within alarmTiles of them: arming up on the way,
-- not a walk across the grounds away from the fight.
M.fetch = { reach = 2.5, timeoutMs = 120000, near = 6, nearAfterMs = 30000, retryMs = 600000, alarmTiles = 15 }
M.fetching = M.fetching or {}   -- uid -> { baseId, since }
M.fetchFailed = M.fetchFailed or {}   -- uid -> nowMs they may try again

-- A free tile next to the store that isn't walled off from it, or the tile east of it when the
-- area isn't loaded here.
function M.standSpot(store)
    local z = store.z or 0
    local okCell, cell = pcall(getCell)
    local _, storeSq = J.call(okCell and cell or nil, "getGridSquare", store.x, store.y, z)
    if storeSq ~= nil then
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
            local _, sq = J.call(cell, "getGridSquare", store.x + d[1], store.y + d[2], z)
            local _, blocked = J.call(sq, "isBlockedTo", storeSq)
            local _, free = J.call(sq, "isFree", false)
            if sq ~= nil and blocked ~= true and free == true and R.mover.standable(store.x + d[1], store.y + d[2], z) then
                return { x = store.x + d[1], y = store.y + d[2], z = z }
            end
        end
    end
    return { x = store.x + 1, y = store.y, z = z }
end

-- May they start a fetch from this store now? Always, except during the base alarm: then only within M.fetch.alarmTiles.
function M.fetchNear(record, store)
    if not R.alarmed(record) then return true end
    local x, y = R.livePosition(record)
    return x ~= nil and (x - (store.x + 0.5)) ^ 2 + (y - (store.y + 0.5)) ^ 2 <= M.fetch.alarmTiles * M.fetch.alarmTiles
end

function M.mpServer() return type(isServer) == "function" and isServer() == true end

local function runsHere(uid)
    for _, u in ipairs(J.aiUids()) do if u == uid then return true end end
    return false
end

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- ---------------------------------------------------------------- topping up rounds
-- A resident at home whose gun is low (loaded + A-Life's spare rounds for its slot under `below`, or under half of what a
-- top-up fills to) draws rounds that fit it from the base's stores, up to M.fillTo (a full magazine plus A-Life's cap on
-- spare rounds), through roundsFor (the armory's loose rounds first, then the Ammo stores before the Weapons stores,
-- loose before boxes before cartons, the rest of an opened box back in its container, magazines never). The gun is the
-- first of everything they carry (savedGun / liveGun), not the weapon in hand: a gun run dry is put away for a melee
-- weapon, and they used to never draw again. Once per resident per `everyHours`. Only at their own base (no mission,
-- standing in it), not during an alarm, and not with A-Life's infinite ammo; not during a fight either, unless the gun is
-- dry (a defender who ran dry mid-raid stayed on melee for the whole raid). Off screen the rounds go into A-Life's saved
-- spare rounds (memory.shellState.reserve; with nothing saved onto the gun we count as theirs); on screen where this
-- machine runs them (single player) onto the body (Weapons.addReserve), and a body holding a melee weapon takes the gun
-- out again (reselect). A body a multiplayer client runs is judged on the server's copy of it (else its saved state), and
-- the rounds go over the relayed list (Armory.pendRounds: the client adds them, Armory.liveTick, and takes the gun out
-- again on its "roundsApplied"; a server edit to the body or its saved state would be written over by that client).
-- Without this the stores were only read when a weapon changed hands, so a crew that kept its own guns never drew a
-- round from them.
M.topUp = { everyHours = 0.5, below = 15, margin = 2, most = 60 }
M.toppedAt = M.toppedAt or {}   -- uid -> world hours of their last draw

-- How many rounds a top-up fills a gun to: a full magazine plus A-Life's own cap on spare rounds (MagazineState.reserveCap:
-- Ammo_ReserveLoads magazines), at most topUp.most; M.roundsPerGun where A-Life sets no cap or the gun can't be read.
-- A flat 15 used to be all a draw brought, so a crew with 12 boxes in the store opened one and left the rest.
-- item: the gun itself, or nil for one known by type only (off screen: a fresh one of the type is read, once per type).
M.capacityOf = M.capacityOf or {}   -- fullType -> { mag, cap } read off a fresh item (cap false: no cap)
function M.fillTo(fullType, item)
    local magazines = ProjectALife and ProjectALife.MagazineState
    if magazines == nil or type(magazines.reserveCap) ~= "function" then return M.roundsPerGun end
    local known = item == nil and M.capacityOf[fullType] or nil
    local mag, cap
    if known ~= nil then
        mag, cap = known.mag, known.cap
    else
        local probe = item
        if probe == nil and type(instanceItem) == "function" and type(fullType) == "string" then
            local ok, made = pcall(instanceItem, fullType)
            probe = ok and made or nil
        end
        if probe == nil then return M.roundsPerGun end
        mag = 0
        if type(magazines.maximum) == "function" then
            local ok, n = pcall(magazines.maximum, probe)
            mag = ok and tonumber(n) or 0
        end
        local okCap, c = pcall(magazines.reserveCap, probe)
        cap = okCap and tonumber(c) or false
        if item == nil then M.capacityOf[fullType] = { mag = mag, cap = cap } end
    end
    if not cap or cap <= 0 then return M.roundsPerGun end
    return math.min(M.topUp.most, math.max(0, math.floor(mag)) + math.floor(cap))
end

-- The gun to top up as A-Life saved them: the first of everything they carry (Armory.gunsOf: the gun we count as theirs,
-- gifts, then the saved weapons, the equipped one first; only guns whose ammo can be read) that is in their saved
-- weapons: { type, slot, loaded, reserve, inf }, or nil. With no saved list, the gun we count as theirs and the rounds
-- it comes with (ours = true: a draw goes onto memory.jimmyWeapon.rounds, which ArmedGuards plans with). It used to take
-- the saved weapon marked equipped, and a gun run dry is put away for a melee weapon (Weapons.ensureReady), so the
-- saved "equipped" one was the bat: someone dry never drew a round again.
local function savedGun(record)
    local memory = record.memory
    local state = type(memory.shellState) == "table" and memory.shellState or nil
    local list = state and type(state.weapons) == "table" and state.weapons or nil
    local guns = A.gunsOf(record, nil)
    if list == nil then
        local ours = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon or nil
        if ours == nil or memory.jimmyWeapon.pending == true then return nil end
        for _, g in ipairs(guns) do
            if g.type == ours.fullType then
                return { type = g.type, slot = "primary", loaded = math.max(0, math.floor(tonumber(ours.loaded) or 0)),
                    reserve = math.max(0, math.floor(tonumber(ours.rounds) or 0)), ours = true }
            end
        end
        return nil
    end
    local reserve = type(state.reserve) == "table" and state.reserve or {}
    for _, g in ipairs(guns) do
        for _, w in ipairs(list) do
            if type(w) == "table" and w.type == g.type then
                local slot = w.slot == "secondary" and "secondary" or "primary"
                return { type = w.type, slot = slot, loaded = math.max(0, math.floor(tonumber(w.ammo) or 0)),
                    reserve = math.max(0, math.floor(tonumber(reserve[slot]) or 0)), inf = reserve.infinite == true }
            end
        end
    end
    return nil
end
M.savedGun = savedGun

-- The gun to top up on a live body: the first of Armory.gunsOf that's in their inventory (the active one first, then any
-- other gun they carry): { type, slot, loaded, reserve, inf, item, held }, or nil. Its spare rounds are A-Life's for its
-- slot (Kit.reserveKey). It used to read the weapon in their hands only, and with the gun dry that was a bat.
local function liveGun(record, shell)
    local _, inventory = J.call(shell, "getInventory")
    local okI, items = J.call(inventory, "getItems")
    local _, size = J.call(okI and items or nil, "size")
    if size == nil then return nil end
    local weapons = ProjectALife and ProjectALife.Weapons
    local current
    if weapons and type(weapons.current) == "function" then
        local ok, it = pcall(weapons.current, shell)
        current = ok and it or nil
    end
    local _, data = J.call(shell, "getModData")
    data = type(data) == "table" and data or {}
    local magazines = ProjectALife and ProjectALife.MagazineState
    for _, g in ipairs(A.gunsOf(record, shell)) do
        local item
        local _, ct = J.call(current, "getFullType")
        if ct == g.type then item = current end
        for i = 0, (tonumber(size) or 0) - 1 do
            if item ~= nil then break end
            local it = items:get(i)
            local _, t = J.call(it, "getFullType")
            if t == g.type then item = it end
        end
        if item ~= nil then
            local loaded
            if magazines and type(magazines.current) == "function" then
                local ok, n = pcall(magazines.current, item)
                loaded = ok and tonumber(n) or nil
            end
            if loaded == nil then
                local _, n = J.call(item, "getCurrentAmmoCount")
                loaded = tonumber(n) or 0
            end
            -- (the active gun's slot as A-Life marks the body; another one's its own)
            local key = item == current and J.reserveKey(data, item)
                or (g.slot == "secondary" and "ProjectALifeSecondaryAmmoUnits" or "ProjectALifePrimaryAmmoUnits")
            local inf = false
            if magazines and type(magazines.isInfinite) == "function" then
                local ok, yes = pcall(magazines.isInfinite, shell)
                inf = ok and yes == true
            else
                inf = data.ProjectALifeInfiniteAmmo == true or tostring(data.ProjectALifeInfiniteAmmo) == "true"
            end
            return { type = g.type, slot = key == "ProjectALifeSecondaryAmmoUnits" and "secondary" or "primary",
                loaded = math.max(0, math.floor(loaded)), reserve = math.max(0, math.floor(tonumber(data[key]) or 0)),
                inf = inf, item = item, held = item == current }
        end
    end
    return nil
end
M.liveGun = liveGun

-- After a live top-up, a body holding a melee weapon (A-Life put the dry gun away) takes the gun out again
-- (Weapons.select, A-Life's own switch: the gun becomes its active weapon), so the next fight starts with it.
local function reselect(shell, gun)
    if gun.held or gun.item == nil then return false end
    local weapons, animations = ProjectALife and ProjectALife.Weapons, ProjectALife and ProjectALife.Animations
    if weapons == nil or type(weapons.select) ~= "function" then return false end
    local slot = gun.slot
    if type(weapons.slot) == "function" then
        local ok, s = pcall(weapons.slot, gun.item)
        if ok and (s == "primary" or s == "secondary") then slot = s end
    end
    local ok, done = pcall(weapons.select, shell, gun.item, slot)
    if animations and type(animations.refreshWeapon) == "function" then pcall(animations.refreshWeapon, shell, false) end
    return ok and done ~= false
end

local function fighting(record)
    local talk = ProjectALife and ProjectALife.Talk
    if talk == nil or type(talk.inCombat) ~= "function" then return false end
    local ok, yes = pcall(talk.inCombat, record)
    return ok and yes == true
end

-- Is this resident standing in their own base (its areas, grown by margin)?
local function inBase(record, base)
    local x, y = R.livePosition(record)
    if x == nil then return false end
    local at = B().baseAt(x, y, M.topUp.margin)
    return at ~= nil and at.id == base.id
end

-- Every resident at home who's low. Returns how many were topped up.
function M.tickTopUp(base, site, hours, residentSnapshot)
    hours = tonumber(hours) or J.worldHours()
    if not hasStore(base, "ammo") and not hasStore(base, "weapons") then return 0 end
    local reg = actors()
    if reg == nil then return 0 end
    local done = 0
    local containers
    -- The UID snapshot cannot detect newly adopted Residents. Until ActorRegistry has a
    -- global membership revision, currentAtHome deliberately returns nil and R.atHome
    -- performs the authoritative full traversal.
    local residents = type(residentSnapshot) == "table" and currentAtHome(base, residentSnapshot) or nil
    if residents == nil then residents = R.atHome(base.id) end
    for _, residentRef in ipairs(residents) do
        -- Preserve the legacy Registry.read(uid): R.atHome returns traversal records,
        -- while Registry.update may replace their tables before this management pass.
        local record = reg.read(residentRef.uid)
        if record ~= nil then
            local r = record
            local m = type(record.memory) == "table" and record.memory or nil
            local last = M.toppedAt[r.uid]
            if m and m.jimmyMission == nil and not R.companionAway(record)
                    and m.jimmyAlert == nil and m.jimmyDisarmed ~= true
                    and (last == nil or hours - last >= M.topUp.everyHours or hours < last) and inBase(record, base) then
                local shell, gun, relayed
                if record.lifecycle == "dormant" then gun = savedGun(record)
                elseif record.lifecycle == "active" and runsHere(r.uid) then
                    shell = shellOf(r.uid)
                    gun = shell and liveGun(record, shell) or nil
                elseif record.lifecycle == "active" and M.mpServer() then
                    local copy = shellOf(r.uid)
                    gun = copy and liveGun(record, copy) or savedGun(record)
                    relayed = true
                end
                local have = gun and gun.loaded + gun.reserve or nil
                local fill = gun and M.fillTo(gun.type, gun.item) or 0
                local low = gun ~= nil and have < fill and have < math.max(M.topUp.below, math.ceil(fill / 2))
                if low and not gun.inf and W.ammoOf(gun.type) ~= nil and (have == 0 or not fighting(record)) then
                    if containers == nil then
                        containers = M.kindContainers(base, "weapons", true) or {}
                        containers.ammo = M.kindContainers(base, "ammo", true)
                    end
                    M.toppedAt[r.uid] = hours
                    local want = fill - have
                    local got = roundsFor(site, containers, want, gun.type)
                    if got > 0 then
                        local ok = false
                        if relayed then
                            ok = update(record, function(mem) A.pendRounds(mem, gun.slot, got) end)
                        elseif shell ~= nil then
                            local weapons = ProjectALife and ProjectALife.Weapons
                            ok = weapons ~= nil and type(weapons.addReserve) == "function" and pcall(weapons.addReserve, shell, gun.slot, got)
                            if ok then reselect(shell, gun) end
                        else
                            local credited = false
                            ok = update(record, function(mem)
                                local state = type(mem.shellState) == "table" and mem.shellState or nil
                                if gun.ours then
                                    if type(mem.jimmyWeapon) == "table" and mem.jimmyWeapon.fullType == gun.type then
                                        mem.jimmyWeapon.rounds = (tonumber(mem.jimmyWeapon.rounds) or 0) + got
                                        credited = true
                                    end
                                elseif state ~= nil then
                                    state.reserve = type(state.reserve) == "table" and state.reserve or {}
                                    state.reserve[gun.slot] = (tonumber(state.reserve[gun.slot]) or 0) + got
                                    credited = true
                                end
                            end) and credited
                        end
                        if ok then
                            done = done + 1
                            M.metrics.toppedUp, M.metrics.toppedRounds = M.metrics.toppedUp + 1, M.metrics.toppedRounds + got
                            J.log(string.format("residents: %s topped up %d rounds for their %s (had %d) from the stores at %s",
                                tostring(r.uid), got, tostring(gun.type), have, tostring(base.id)))
                        else
                            A.of(site.id).ammo = A.of(site.id).ammo + got   -- (the record moved on: the rounds wait in the armory)
                        end
                    end
                end
            end
        end
    end
    return done
end

-- What they should end up carrying (nil: nothing to do; nothing while they carry a weapon lent for a trip).
local function wanted(record, containers)
    if M.lentWeapon(record.memory) then return nil end
    local want = R.residentOf(record).loadout
    local have = type(record.memory.jimmyWeapon) == "table" and record.memory.jimmyWeapon.fullType or nil
    if want ~= nil then
        if want == have then return nil end
        local present = false
        each(containers, function(_, item, kind, _, t, toolTile) if t == want and armable(item, kind, toolTile) then present = true return true end end)
        return present and want or nil
    end
    if A.armed(record) then return nil end
    local best = M.stock(containers).weapons[1]
    return best and best.t or nil
end

local function goTo(record, spot)
    return update(record, function(m)
        if m.jimmyJob == nil then
            m.jimmyPost = type(m.jimmyTarget) == "table" and { x = m.jimmyTarget.x, y = m.jimmyTarget.y, z = m.jimmyTarget.z or 0 } or nil
            m.jimmyPostHold = m.jimmyTargetHold
        end
        m.jimmyJob = true
        m.jimmyTarget, m.jimmyTargetHold = { x = spot.x, y = spot.y, z = spot.z or 0 }, false
    end)
end

local function backToPost(record)
    return update(record, function(m)
        if m.jimmyPost then m.jimmyTarget = m.jimmyPost end
        if m.jimmyPostHold ~= nil then m.jimmyTargetHold = m.jimmyPostHold end
        m.jimmyJob, m.jimmyPost, m.jimmyPostHold = nil, nil, nil
    end)
end

-- Swap on the live shell: the new weapon in hand, as the store had it (with rounds for a gun). What it replaces goes into
-- the store as it was (A-Life's captureItem / createItem: a copy, not the same item): the store weapon they had, or with
-- none of ours on them their own primary (as off screen: Armory.giveWeapon); of several, the one in their hands. The
-- rest of what they carry stays. The spare rounds stay on them (A-Life keeps them for the slot, not the gun): the new
-- gun uses them, as off screen.
function M.swapLive(site, containers, record, shell, fullType)
    local kind, saved = takeOut(containers, fullType)
    if kind == nil then return false end
    local have = type(record.memory.jimmyWeapon) == "table" and record.memory.jimmyWeapon.fullType or nil
    local _, inventory = J.call(shell, "getInventory")
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local _, held = J.call(shell, "getPrimaryHandItem")
    local out, outType
    for i = (tonumber(size) or 0) - 1, 0, -1 do
        local item = items:get(i)
        local _, t = J.call(item, "getFullType")
        local match
        if have ~= nil then match = t == have
        else match = t ~= nil and t ~= "Base.BareHands" and slotOf(item) == "primary" end
        if match and (out == nil or (held ~= nil and item == held)) then out, outType = item, t end
    end
    if out ~= nil then
        local was = capture(out)
        J.removeItem(inventory, out)
        J.call(shell, "setPrimaryHandItem", nil)
        putAway(backTo(containers), { type = outType, saved = was })
        M.metrics.returned = M.metrics.returned + 1
    end
    if have ~= nil then
        local row = A.of(site.id)
        for i, g in ipairs(row.guns) do if g.uid == record.uid then table.remove(row.guns, i) break end end
    end
    local made = create(saved)
    local ok, item
    if made ~= nil then ok, item = J.call(inventory, "AddItem", made), made end
    if not ok then ok, item = J.call(inventory, "AddItem", fullType) end
    if not ok or item == nil then return false end
    local slot = kind == "gun" and "primary" or "melee"
    local _, data = J.call(item, "getModData")
    if type(data) == "table" then data.ProjectALifeWeaponSlot = slot end
    if kind == "gun" then J.allowFirearms(shell) end   -- (A-Life 1.3.14: else barred when their profile lists no gun)
    local gael = ProjectALife.GaelGunStoreAdapter   -- (A-Life's mark: Gael Gun Store's scan leaves marked NPC guns alone)
    if gael and type(gael.stamp) == "function" then pcall(gael.stamp, item) end
    local weapons = ProjectALife.Weapons
    if weapons and type(weapons.select) == "function" then pcall(weapons.select, shell, item, slot) end
    local rounds = kind == "gun" and roundsFor(site, containers, M.roundsPerGun, fullType) or 0
    if rounds > 0 and weapons and type(weapons.addReserve) == "function" then pcall(weapons.addReserve, shell, slot, rounds) end
    local animations = ProjectALife.Animations
    if animations and type(animations.refreshWeapon) == "function" then pcall(animations.refreshWeapon, shell, false) end
    local row = A.of(site.id)
    row.guns[#row.guns + 1] = { t = fullType, uid = record.uid, m = kind == "melee" or nil }
    M.metrics.armed = M.metrics.armed + 1
    return update(record, function(m) m.jimmyWeapon = A.ours(fullType, rounds, saved, { src = "store" }) m.jimmyDisarmed = nil end)
end

function M.tickFetch(base, site, nowMs)
    if not hasStore(base, "weapons") then return end
    local store = B().storesOf(base, "weapons")[1]   -- (nil with only the quarters: the tile holding the weapon)
    local reg = actors()
    local list, listed = nil, false
    -- (once a tick, not once a resident: with every container in Quarters on, the list can be long)
    local function weaponContainers()
        if not listed then list, listed = M.containers(base), true end
        return list
    end
    for _, r in ipairs(R.residents(base.id)) do
        local record = reg.read(r.uid)
        local busy = record and (record.memory.jimmyMission ~= nil or record.memory.jimmyAlert ~= nil or R.companionAway(record)
            or (record.memory.jimmyJob ~= nil and M.fetching[r.uid] == nil))
        local live = record ~= nil and runsHere(r.uid)
        local remote = record ~= nil and not live and type(isServer) == "function" and isServer() == true
        if record and record.lifecycle == "active" and not busy and (live or remote) then
            local job = M.fetching[r.uid]
            local shell = live and shellOf(r.uid) or nil
            local containers = weaponContainers()
            local want = containers and #containers > 0 and wanted(record, containers) or nil
            if want == nil or (live and shell == nil) then
                if job then backToPost(record) M.fetching[r.uid] = nil end
            elseif job == nil then
                local st = tileHolding(containers, want) or store   -- the store the weapon is in
                if st ~= nil and not M.fetchNear(record, st) then st = nil end
                if st ~= nil and nowMs >= (M.fetchFailed[r.uid] or 0) and goTo(record, M.standSpot(st)) then
                    M.fetching[r.uid] = { baseId = base.id, since = nowMs, store = { x = st.x, y = st.y, z = st.z or 0 } }
                    J.log(string.format("residents: %s going to the weapon store at %d,%d for a %s", tostring(r.uid), st.x, st.y, tostring(want)))
                end
            else
                local st = job.store or store or { x = 0, y = 0 }
                local x, y = R.livePosition(record)
                local d2 = x and (x - (st.x + 0.5)) ^ 2 + (y - (st.y + 0.5)) ^ 2 or math.huge
                local waited = nowMs - job.since
                if d2 <= (M.fetch.reach + 1) ^ 2 or (waited >= M.fetch.nearAfterMs and d2 <= M.fetch.near ^ 2) then
                    containers.ammo = M.kindContainers(base, "ammo", true)
                    containers.prefer = job.store   -- (the weapon out of the container they walked to, when it's there)
                    if live then M.swapLive(site, containers, reg.read(r.uid), shell, want)
                    else M.handOver(site, containers, reg.read(r.uid), want) end
                    containers.prefer = nil
                    backToPost(reg.read(r.uid))
                    M.fetching[r.uid], M.fetchFailed[r.uid] = nil, nil
                elseif waited > M.fetch.timeoutMs then
                    backToPost(record)
                    M.fetching[r.uid] = nil
                    M.fetchFailed[r.uid] = nowMs + M.fetch.retryMs
                    J.log(string.format("residents: %s couldn't reach the weapon store at %d,%d (%s); trying again in %d min",
                        r.uid, st.x, st.y, base.id, M.fetch.retryMs / 60000))
                end
            end
        elseif record and M.fetching[r.uid] and record.lifecycle ~= "active" then
            backToPost(record)
            M.fetching[r.uid] = nil
        end
    end
end

-- A resident's weapons past A-Life's 8 (Armory.overflow: a gift, a waiting gift settled), and a store weapon going back
-- ("weaponsReturned": replaced by a new pick in multiplayer): into their base's Weapons store as they were, now if a
-- store is loaded, else when it is (base.deliveries). A base without one: the armory's.
function M.overflowed(ctx)
    local resident = type(ctx) == "table" and R.residentOf(ctx.record) or nil
    local base = resident and B().base(resident.baseId) or nil
    if base == nil or not hasStore(base, "weapons") then return 0 end
    local containers = M.kindContainers(base, "weapons", true)
    local into = backTo(containers)
    local n, queued = 0, false
    for _, w in ipairs(ctx.weapons or {}) do
        if not w.stored then
            if into ~= nil and putAway(into, w) then
                M.metrics.returned = M.metrics.returned + 1
            else
                base.deliveries = type(base.deliveries) == "table" and base.deliveries or {}
                base.deliveries[#base.deliveries + 1] = { type = w.type, saved = type(w.saved) == "table" and w.saved or nil }
                queued = true
            end
            w.stored, n = true, n + 1
        end
    end
    if queued then B().transmit() end
    return n
end
J.on("weaponsOverflow", M.overflowed)
J.on("weaponsReturned", M.overflowed)

-- Rounds handed over are on a body this machine runs (Armory.liveTick, a multiplayer client): one holding a melee weapon
-- takes the gun out again (reselect), as a top-up on this machine does.
function M.onRoundsApplied(e)
    local reg = actors()
    local record = type(e) == "table" and e.shell ~= nil and reg and reg.read(e.uid) or nil
    if record == nil or R.residentOf(record) == nil then return false end
    local gun = liveGun(record, e.shell)
    return gun ~= nil and reselect(e.shell, gun)
end
J.on("roundsApplied", function(e) M.onRoundsApplied(e) end)

-- fullType: a weapon for them to carry, or nil for "best available".
function M.setLoadout(player, uid, fullType)
    local record, base, why = managed(player, uid)
    if record == nil then return nil, why end
    if fullType ~= nil and type(fullType) ~= "string" then return nil, "unknown_weapon" end
    if not hasStore(base, "weapons") then return nil, "no_weapon_store" end
    if not update(record, function(m) m.jimmyResident.loadout = fullType end) then return nil, "moving" end
    local site = R.site(base)
    if site then pcall(M.tickWeapons, base, site) end
    return true
end

-- Debug (admins): everyone training at a base finishes now. Returns how many.
function M.finishNow(player, baseId)
    local who = B().who(player)
    local base = B().base(baseId)
    if not who.admin or base == nil then return 0 end
    for _, record in ipairs(R.residents(base.id)) do
        if type(record.memory.jimmyTraining) == "table" then
            update(record, function(m) m.jimmyTraining.done = m.jimmyTraining.need end)
        end
    end
    return M.tickTraining(base, J.worldHours())
end

-- The assigner's run inside a player's own command (docs/schedule.md §2A.5 "The player's own operations"): a frozen run
-- at once through Roster.autoNow (no News line, the signature stored so the next tick runs nothing), then one light retag
-- when rows were written. Returns held (true while the alarm kept it: the tick deals when it is over), rows written.
runNow = function(base, why, o)
    o = type(o) == "table" and o or {}
    o.why = why
    local okRun, ran = pcall(Ro.autoNow, base, o)
    if not okRun then J.log("residents: the deal inside " .. tostring(why) .. " failed: " .. tostring(ran)) return nil, 0 end
    local written = type(ran) == "table" and tonumber(ran.written) or 0
    if written > 0 and R.shifts ~= nil then
        pcall(R.shifts.reconcile, base, J.worldHours())   -- (the hand-overs open read against the new rows: Sh.reconcile)
        pcall(R.shifts.retagChanged, base)
    end
    return ran == "held" or nil, written
end

-- A base's Auto-schedule switch (§2A.2; the window's button from S15c, the admin Debug entry of the bridge until then).
-- Switched on: one frozen run inside the command (people with no row get one, auto rows are evened out, locked rows are
-- not touched). Off: nothing is written from then on; every row stays as it is. Returns true, nil, held, rows written.
function M.setAutoRoster(player, baseId, on)
    local who = B().who(player)
    local base = B().base(baseId)
    if base == nil then return nil, "no_base" end
    if not (who.admin or B().canManage(base, who.key, who.faction, who.admin)) then return nil, "not_yours" end
    Ro.setAuto(base, on)
    J.log(string.format("residents: auto-schedule at %s is now %s", tostring(base.id), Ro.autoOn(base) and "on" or "off"))
    local held, written
    if Ro.autoOn(base) then held, written = runNow(base, "switch") end
    return true, nil, held, written or 0
end

J.command("rosterAuto", function(player, args)
    local ok, why = M.setAutoRoster(player, type(args) == "table" and args.baseId or nil, type(args) == "table" and args.on == true)
    if ok then J.notice(player, (type(args) == "table" and args.on == true) and "IGUI_ALJ_Roster_AutoOn" or "IGUI_ALJ_Roster_AutoOff")
    else J.notice(player, R.explainKey(why) or "IGUI_ALJ_FactionPage_Done") end
end)

J.command("finishTraining", function(player, args)
    local n = M.finishNow(player, type(args) == "table" and args.baseId or nil)
    J.notice(player, "IGUI_ALJ_Jobs_TrainingFinished", n)
end)

-- ---------------------------------------------------------------- rooms
-- Move a resident to another quarters area (a room or a whole building); nil lets them be placed.
function M.setRoom(player, uid, areaId)
    local record, base, why = managed(player, uid)
    if record == nil then return nil, why end
    return R.moveToRoom(record, base, areaId)
end

-- ---------------------------------------------------------------- jobs
-- job: an id from M.jobs, or nil for guard duty. On the schedule: the Worker role with that job (M.setRole; the assigner
-- gives a Worker their Work shifts from S14e), nil the All-rounder; jimmyResident.job is nil on the schedule (one store per
-- mode, docs/schedule.md §4.2: the mode flip clears it, S16 reads the Work cell's job).
function M.setJob(player, uid, job)
    local record, base, why = managed(player, uid)
    if record == nil then return nil, why end
    if job ~= nil and M.jobs[job] == nil then return nil, "unknown_job" end
    if job ~= nil then
        local ok, cant = M.jobOk(base, job)
        if not ok then return nil, cant end
    end
    if Ro.on(base) then return M.setRole(player, uid, job ~= nil and { k = "worker", job = job } or nil) end
    if not update(record, function(m) m.jimmyResident.job, m.jimmyResident.jobAt, m.jimmyResident.jobDone = job, J.worldHours(), 0 end) then
        return nil, "moving"
    end
    R.reassign(base.id)
    return true
end

-- ---------------------------------------------------------------- roles (docs/schedule.md §2A.3; S14b stores, S14e2 deals)
-- role: nil (All-rounder), { k = "sentry" }, { k = "scavenger" } or { k = "worker", job }. Checked by RosterRules.validRole; a
-- Worker needs a materials store at the base, a Scavenger Residents_Routines on. Someone away is written through
-- Missions.patchSnapshot. unlock: the row's auto flag is set in the same write (the menu's "Unlock as..." is one command
-- and one run). Then the assigner's frozen run (runNow; a locked row keeps its cells: the role waits for an unlock).
-- Returns true, nil, held, rows written.
function M.setRole(player, uid, role, unlock)
    local record, base, memory, away, why = managedRow(player, uid)
    if base == nil then return nil, why end
    local stored, ok = RR.validRole(role, M.jobs)
    if role ~= nil and (stored == nil or ok == false) then return nil, (type(role) == "table" and role.k == "worker") and "unknown_job" or "unknown_role" end
    if stored ~= nil and stored.k == "worker" then
        local ok, cant = M.jobOk(base, stored.job)
        if not ok then return nil, cant end
    end
    if stored ~= nil and stored.k == "scavenger" and J.opt("Residents_Routines", true) ~= true then return nil, "routines_off" end
    local function put(m)
        m.jimmyResident = type(m.jimmyResident) == "table" and m.jimmyResident or {}
        m.jimmyResident.role = stored
        if unlock == true and type(m.jimmyResident.roster) == "table" then m.jimmyResident.roster.auto = true end
    end
    local done
    if away then done = R.missions.patchSnapshot(uid, put) == true else done = update(record, put) end
    if not done then return nil, "moving" end
    J.log(string.format("residents: %s's role at %s is now %s%s%s", tostring(uid), tostring(base.id), stored and stored.k or "all-rounder",
        stored and stored.job and (" (" .. tostring(stored.job) .. ")") or "", unlock == true and ", row unlocked" or ""))
    local held, written = runNow(base, "role")
    return true, nil, held, written
end

-- Lock a row as it is (on: the auto flag cleared, so the assigner never touches it) or hand it back (off: auto set; the
-- deal may change it at once). §2A.2. Someone away is written through Missions.patchSnapshot. No row: nothing to lock
-- ("no_row"); unlocking it is nothing to do. Then the assigner's frozen run. Returns true, nil, held, rows written.
function M.setLock(player, uid, on)
    local record, base, memory, away, why = managedRow(player, uid)
    if base == nil then return nil, why end
    local row = type(memory) == "table" and type(memory.jimmyResident) == "table" and memory.jimmyResident.roster or nil
    if type(row) ~= "table" then
        if on then return nil, "no_row" end
        return true, nil, nil, 0
    end
    local function put(m)
        local r = type(m.jimmyResident) == "table" and m.jimmyResident.roster or nil
        if type(r) == "table" then
            if on then r.auto = nil else r.auto = true end
        end
    end
    local done
    if away then done = R.missions.patchSnapshot(uid, put) == true else done = update(record, put) end
    if not done then return nil, "moving" end
    J.log(string.format("residents: %s's row at %s is now %s", tostring(uid), tostring(base.id), on and "locked" or "the assigner's"))
    local held, written = runNow(base, on and "lock" or "unlock")
    return true, nil, held, written
end

-- ---------------------------------------------------------------- watches
-- shift: "day", "evening" or "night", or nil / "auto". On the schedule (the bridge, until S15b): the Day, Evening or Night
-- guard row, locked, keeping the post of their first Guard cell; "auto" clears the row (off duty until the assigner deals
-- them in). In a tiredness world the pick is stored (jimmyResident.shift): nothing reads it there, and a flip to the schedule
-- turns it into the locked guard row (Roster.fromLegacy, §4.3).
function M.setShift(player, uid, shift)
    if shift == "auto" then shift = nil end
    if shift ~= nil and not (R.shifts and R.shifts.validShift(shift)) then return nil, "unknown_shift" end
    local record, base, why = managed(player, uid)
    if onSchedule(player, uid, record, base) then
        local _, sbase, memory, _, swhy = managedRow(player, uid)
        if sbase == nil then return nil, swhy end
        local row = false
        if shift ~= nil then
            local old, post = rowCopy(memory), nil
            for _, sh in ipairs(RR.shifts) do
                if post == nil and old ~= nil and old[sh].k == "guard" then post = old[sh].post end
            end
            row = guardRow(shift, post)
        end
        local ok, rwhy, errors = M.setRoster(player, sbase.id, { [uid] = row })
        if not ok then return nil, rwhy == "roster_invalid" and (errors and errors[uid] and errors[uid].a or rwhy) or rwhy end
        if errors ~= nil and errors[uid] ~= nil then return nil, errors[uid] end
        M.metrics.shifted = (M.metrics.shifted or 0) + 1
        return true
    end
    if record == nil then return nil, why end
    if not update(record, function(m) m.jimmyResident.shift = shift end) then return nil, "moving" end
    M.metrics.shifted = (M.metrics.shifted or 0) + 1
    J.log(string.format("residents: %s's watch at %s is now %s", tostring(uid), tostring(base.id), tostring(shift or "auto")))
    R.reassign(base.id)
    return true
end

-- ---------------------------------------------------------------- the schedule (docs/schedule.md §2.2, §2.5; S14a)
-- A base this player manages: base, who, or nil, why.
local function managedBase(player, baseId)
    local base = baseId ~= nil and B().base(baseId) or nil
    if base == nil then return nil, nil, "no_base" end
    local who = B().who(player)
    if not B().canManage(base, who.key, who.faction, who.admin) then return nil, nil, "not_yours" end
    return base, who
end

-- The base's shift mode (docs/schedule.md §4.1, revision 4): 1 tiredness or 2 the schedule, chosen by the faction from
-- the Schedule tab (anyone who manages the base: the same permission as setRoster). The choice goes on the base record
-- (base.shiftMode) and the base is converted at once (Roster.modeTickBase: rows parked or restored, §4.2, the marker
-- moved and the base's News line written), so the reply's report shows the new state; a record refused mid-move leaves
-- the marker where it was and Roster.modeTick tries the base again next minute, as a flip of the option does. With the
-- master switch (Residents_Shifts) off there are no shifts to go by anything: refused ("shifts_off", the key the tab's
-- hint names), so a stored choice never claims a change that the mode in force (Ro.mode, tiredness either way) would not
-- make. Returns true, nil, changed (false when the base was on that mode already).
function M.setShiftMode(player, baseId, mode)
    mode = tonumber(mode)
    if mode ~= 1 and mode ~= 2 then return nil, "unknown_mode" end
    if not R.scheduleAnywhere() then return nil, "shifts_off" end
    local base, _, why = managedBase(player, baseId)
    if base == nil then return nil, why end
    local before = Ro.mode(base)
    Ro.setMode(base, mode)
    J.log(string.format("residents: shifts at %s go by %s (chosen on the Schedule tab%s)", tostring(base.id), mode == 2 and "the schedule" or "tiredness",
        before == mode and "; it was already" or ""))
    if before ~= mode and type(Ro.modeTickBase) == "function" then
        local ok, err = pcall(Ro.modeTickBase, base, J.worldHours(), R.data())
        if not ok then J.log("residents: the mode flip failed: " .. tostring(err)) end
    end
    return true, nil, Ro.mode(base) ~= before
end

-- One Apply of the Schedule tab (or the person panel's Today cells): rows = { [uid] = row or false } for people of
-- baseId, a row being { day, evening, night } of cells (RosterRules.lua), false clearing the row. Returns:
--   nil, why                      refused whole: the base isn't theirs, the world isn't on the schedule, or a uid isn't
--                                 of this base ("not_resident"); why "roster_invalid" comes with errors below
--   nil, "roster_invalid", errors one row breaks a rule: nothing is written; errors = { [uid] = { slot, k, a } } names the
--                                 first offending cell of each bad row (a in RosterRules.whys)
--   true, nil, errors, n          written row by row (n rows); errors = { [uid] = "moving" } for a record A-Life refused to
--                                 update mid-move - those stay in the window's draft and a second Apply sends only them
-- A row from a client never carries auto: validate strips it, so any edit locks the row (§2A.2). One named guard per
-- post per shift, counting people away: within one Apply the first uid (sorted as text) keeps it and the rest of that
-- shift read any post; a row already stored that names it - at home or away - becomes any post for that shift (the
-- newcomer gets it). Someone away is written through Missions.patchSnapshot (never "moving"). Then the assigner's frozen
-- run around the new rows (Roster.autoNow, where Auto-schedule is on: a cleared row is dealt again at once) and one light
-- retag (Sh.retagChanged: only whoever moves, never a base-wide reassign that would end a player's order). A fifth
-- result, held = true, says the alarm kept the assigner from running: it runs when the alarm is over.
function M.setRoster(player, baseId, rows)
    local base, who, why = managedBase(player, baseId)
    if base == nil then return nil, why end
    if not Ro.on(base) then return nil, "schedule_off" end
    if type(rows) ~= "table" then return true, nil, nil, 0 end
    local reg = actors()
    local uids = {}
    for uid in pairs(rows) do uids[#uids + 1] = tostring(uid) end
    table.sort(uids)
    -- 1. Every row checked, nothing written.
    local plan, errors, bad = {}, {}, false
    for _, uid in ipairs(uids) do
        local record = reg and reg.read(uid) or nil
        local resident = R.residentOf(record)
        local memory, away = record and record.memory or nil, false
        if resident == nil or resident.baseId ~= base.id then
            local snap = R.missions and R.missions.snapshotOf(uid) or nil
            local res = snap and R.residentOf(snap) or nil
            if res ~= nil and res.baseId == base.id then record, memory, away = nil, snap.memory, true
            else return nil, "not_resident" end
        end
        local row = rows[uid]
        local fixed
        if row ~= false and row ~= nil then
            local errs
            fixed, errs = Ro.validate(row, base, memory, who)
            if fixed == nil then errors[uid], bad = errs[1], true end
        end
        plan[#plan + 1] = { uid = uid, record = record, away = away, row = fixed }
    end
    if bad then
        Ro.metrics.refused = Ro.metrics.refused + 1
        return nil, "roster_invalid", errors
    end
    -- 2. One named guard per post per shift inside this Apply: the first keeps it.
    local named = {}
    for _, p in ipairs(plan) do
        for _, s in ipairs(RR.shifts) do
            local cell = p.row and p.row[s] or nil
            local key = type(cell) == "table" and cell.k == "guard" and RR.postKey(cell.post) or nil
            if key ~= nil then
                named[s] = named[s] or {}
                if named[s][key] == nil then named[s][key] = p.uid else cell.post = nil end
            end
        end
    end
    -- 3. Written row by row.
    local written, moving, inBatch = 0, nil, {}
    for _, p in ipairs(plan) do inBatch[p.uid] = true end
    for _, p in ipairs(plan) do
        local row = p.row
        local function put(m)
            m.jimmyResident = type(m.jimmyResident) == "table" and m.jimmyResident or {}
            m.jimmyResident.roster = row
        end
        local ok
        if p.away then ok = R.missions.patchSnapshot(p.uid, put) == true
        else ok = update(p.record, put) end
        if ok then
            written = written + 1
            if row ~= nil then Ro.metrics.written = Ro.metrics.written + 1 else Ro.metrics.cleared = Ro.metrics.cleared + 1 end
        else
            moving = moving or {}
            moving[p.uid] = "moving"
        end
    end
    -- 4. Whoever else named one of these posts in that shift reads any post there now.
    for s, posts in pairs(named) do
        for key in pairs(posts) do
            local x, y, z = string.match(key, "^(-?%d+),(-?%d+),(-?%d+)$")
            local post = { x = tonumber(x), y = tonumber(y), z = tonumber(z) }
            for _, other in ipairs(Ro.namedFor(base, s, post, nil)) do
                if not inBatch[other] then
                    local function demote(m)
                        local cell = type(m.jimmyResident) == "table" and type(m.jimmyResident.roster) == "table" and m.jimmyResident.roster[s] or nil
                        if type(cell) == "table" then cell.post = nil end
                    end
                    local record = reg and reg.read(other) or nil
                    local done
                    if record ~= nil then done = update(record, demote)
                    else done = R.missions and R.missions.patchSnapshot(other, demote) == true end
                    if done then Ro.metrics.demoted = Ro.metrics.demoted + 1
                    else J.log(string.format("residents: %s still names a post %s took (%s): the layout treats theirs as any post", tostring(other), tostring(posts[key]), s)) end
                end
            end
        end
    end
    J.log(string.format("residents: schedule at %s: %d rows written%s", tostring(base.id), written,
        moving and " (some mid-move, to send again)" or ""))
    -- 5. The assigner deals around the new rows now (a frozen run, no News line, the signature stored: §2A.5), the open
    -- hand-overs are read against the rows (Sh.reconcile), then one light retag for both. "held": the alarm is live, the
    -- tick deals when it is over.
    local held
    if written > 0 then
        local okRun, ran = pcall(Ro.autoNow, base, { why = "apply" })
        held = okRun and ran == "held" or nil
    end
    if written > 0 and R.shifts ~= nil then
        pcall(R.shifts.reconcile, base, J.worldHours())   -- (the hand-overs open read against the new rows: Sh.reconcile)
        pcall(R.shifts.retagChanged, base)
    end
    return true, nil, moving, written, held
end

-- Deal again (the switch on: a fresh deal of every auto row, for when the kept arrangement has grown untidy; Roster.autoNow
-- with fresh, whose mark makes the next call a fresh deal too) or Fill the gaps (the switch off: the same deal once, with
-- every row locked, so only the people with no row get one). §2A.7. Returns true, nil, held, rows written.
function M.deal(player, baseId)
    local base, _, why = managedBase(player, baseId)
    if base == nil then return nil, why end
    if not Ro.on(base) then return nil, "schedule_off" end
    local held, written
    if Ro.autoOn(base) then held, written = runNow(base, "deal", { fresh = true })
    else held, written = runNow(base, "fill", { fill = true }) end
    return true, nil, held, written
end

-- ---------------------------------------------------------------- scavenged loot
-- What a scavenging party brings home (Missions: base.lootDeliveries, a list of fullTypes, and rounds as
-- { t = loose round, n = count, kind = "ammo" }) goes into a real container: the store of its kind (Missions.lootKind:
-- food, medical, materials; rounds the Ammo store) when the base has one, else the materials store, else the first
-- weapon store, else a quarters container that isn't a store (it stays there, unless Residents_QuartersIntake is on and
-- the crew takes the food in as supplies). Rounds whose Ammo store (or its crate, or the base's Weapons store: see
-- storeRounds) has gone since go to the armory's loose rounds. Each item is delivered once its container is loaded;
-- until then it waits.
function M.lootContainers(base)
    local list = M.materialContainers(base)
    if list and #list > 0 then return list, "materials" end
    list = M.containers(base)
    if list and (tonumber(list.marked) or #list) > 0 then return list, "weapons" end   -- (a marked one: not the quarters' pool)
    local stores = R.stores
    local skip = stores and stores.storeTiles and stores.storeTiles(base) or nil
    for _, area in ipairs(J.BaseAreas.quartersOf(base.id)) do
        local found = stores and stores.containers(area, skip) or {}
        if #found > 0 then return found, "quarters" end
    end
    return nil
end

-- Things lent for a trip (Equip, HandGifts/Equip.lua) coming back while their lender isn't near when the escort ends:
-- with the loot the crew brings home (base.lootDeliveries: into the store of their kind once it's loaded). ctx.done.
function M.equipToBase(ctx)
    local resident = type(ctx) == "table" and R.residentOf(ctx.record) or nil
    local base = resident and B().base(resident.baseId) or nil
    if base == nil or type(ctx.items) ~= "table" then return false end
    base.lootDeliveries = type(base.lootDeliveries) == "table" and base.lootDeliveries or {}
    for _, it in ipairs(ctx.items) do
        if type(it) == "table" and type(it.t) == "string" then base.lootDeliveries[#base.lootDeliveries + 1] = { t = it.t, n = 1 } end
    end
    B().transmit()
    ctx.done = true
    return true
end
J.on("equipToBase", M.equipToBase)

function M.deliverLoot(base)
    local pending = type(base.lootDeliveries) == "table" and base.lootDeliveries or nil
    if pending == nil or #pending == 0 then return 0 end
    local lootKind = R.missions and R.missions.lootKind or {}
    local byKind, chain = {}, nil
    local left, n, where, places, pooled = {}, 0, nil, {}, 0
    for _, entry in ipairs(pending) do
        local fullType, count, kind = entry, 1, lootKind[entry]
        if type(entry) == "table" then fullType, count, kind = entry.t, math.max(1, math.floor(tonumber(entry.n) or 1)), entry.kind end
        if kind ~= nil and not K.routed(kind) then kind = nil end   -- (never into the drop box, the compost bin or the stall)
        local list, place
        if kind ~= nil and hasStore(base, kind) and byKind[kind] == nil then
            byKind[kind] = M.kindContainers(base, kind, true) or {}
            -- every tile of the kind loaded, and not one container left there (the crate was taken): the old way
            if byKind[kind][1] == nil and not byKind[kind].unloaded then byKind[kind] = false end
            -- rounds with no Weapons store left: nothing would read the Ammo store (storeRounds), the armory's rounds
            if kind == "ammo" and not hasStore(base, "weapons") then byKind[kind] = false end
        end
        if kind ~= nil and byKind[kind] then
            list, place = byKind[kind], kind
        elseif kind == "ammo" then
            list, place = nil, "armory"   -- (no Ammo store any more: the armory's loose rounds, as before)
        else
            if chain == nil then
                local found, w = M.lootContainers(base)
                chain = { list = found or {}, where = w }
            end
            list, place = chain.list, chain.where
        end
        local put = 0
        local into = list ~= nil and backTo(list) or nil
        if list == nil and base.siteId then
            A.addAmmo(base.siteId, count)
            put, pooled = count, pooled + count
        elseif into ~= nil then
            for _ = 1, count do if add(into, fullType) then put = put + 1 end end
        else
            left[#left + 1] = entry   -- its container isn't loaded: it waits
        end
        if put > 0 then
            n = n + put
            where = where or place
            places[tostring(place)] = (places[tostring(place)] or 0) + put
        end
    end
    if pooled > 0 then pcall(A.assign, base.siteId) end
    if #left == #pending then return 0 end
    base.lootDeliveries = #left > 0 and left or nil
    J.BaseAreas.transmit()
    local parts = {}
    for place, count in pairs(places) do parts[#parts + 1] = count .. " in the " .. place end
    table.sort(parts)
    J.log(string.format("residents: scavenged items put away at %s '%s': %s (%d waiting)", base.id, tostring(base.name),
        table.concat(parts, ", "), #left))
    return n, where
end

-- The rounds the crew's guns take: { { t = loose round type, guns = n, ammos = { what each gun type takes } } }, most guns
-- first (then by type). Counts the gun we gave each resident (jimmyWeapon) and their own (Armory.ownWeapons: what A-Life
-- saved, or their profile's). ammos: GiftWorth.ammoOf of each gun type with that round, one per box type (two mods' 9 mm
-- guns share the round and not the box): what the stores' count by calibre matches items against (Stores.lua S.calibres).
function M.crewCalibres(base)
    local count, list, ammos, seen = {}, {}, {}, {}
    for _, record in ipairs(R.residents(base.id)) do
        local memory = type(record.memory) == "table" and record.memory or {}
        local types = {}
        if type(memory.jimmyWeapon) == "table" then types[#types + 1] = memory.jimmyWeapon.fullType end
        local okOwn, own = pcall(A.ownWeapons, record)
        for _, w in ipairs(okOwn and type(own) == "table" and own or {}) do types[#types + 1] = w.type end
        for _, t in ipairs(types) do
            local ammo = W.ammoOf(t)
            if ammo then
                if count[ammo.key] == nil then count[ammo.key], ammos[ammo.key] = 0, {} list[#list + 1] = ammo.key end
                count[ammo.key] = count[ammo.key] + 1
                local mark = ammo.key .. "|" .. tostring(ammo.box)
                if not seen[mark] then seen[mark] = true ammos[ammo.key][#ammos[ammo.key] + 1] = ammo end
            end
        end
    end
    local out = {}
    for _, key in ipairs(list) do out[#out + 1] = { t = key, guns = count[key], ammos = ammos[key] } end
    table.sort(out, function(a, b) if a.guns ~= b.guns then return a.guns > b.guns end return a.t < b.t end)
    return out
end

-- rounds split between calibres ({ { t, guns } }, most guns first) by how many guns take each: each its share rounded
-- down, what's left one at a time from the most used. { { t, n } } with n > 0.
function M.splitRounds(calibres, rounds)
    local total, out, given = 0, {}, 0
    for _, c in ipairs(calibres) do total = total + (tonumber(c.guns) or 0) end
    if total <= 0 or rounds <= 0 then return out end
    for i, c in ipairs(calibres) do
        out[i] = { t = c.t, n = math.floor(rounds * (tonumber(c.guns) or 0) / total) }
        given = given + out[i].n
    end
    local i = 1
    while given < rounds do
        out[i].n = out[i].n + 1
        given = given + 1
        i = i % #out + 1
    end
    local kept = {}
    for _, s in ipairs(out) do if s.n > 0 then kept[#kept + 1] = s end end
    return kept
end

-- Rounds brought home (Missions: scavenged, traded) as real loose rounds for the Ammo store, split between the calibres
-- the crew's guns take, and queued like the rest of a haul (base.lootDeliveries, kind "ammo"). Returns the split
-- ({ { t, n } }), or nil (Missions then puts them in the armory's loose rounds, as before) when:
--   - the base has no Ammo store, or no Weapons store: an Ammo store is only read for a gun handed out from a Weapons
--     store (tickWeapons, tickFetch); without one the armory arms the crew from its own rounds (A.assign, sieges), so
--     rounds put in the Ammo store there were cut off from every gun (review, 0.4.5 hotfix);
--   - every Ammo store tile is loaded and not one container is left there (the crate was taken): deliverLoot would put
--     them in the armory anyway, and the news line has to say so;
--   - no gun of theirs takes a round we can read.
function M.storeRounds(base, rounds)
    rounds = math.floor(tonumber(rounds) or 0)
    if type(base) ~= "table" or rounds <= 0 or not hasStore(base, "ammo") or not hasStore(base, "weapons") then return nil end
    local here = M.kindContainers(base, "ammo", true)
    if here ~= nil and here[1] == nil and not here.unloaded then return nil end
    local split = M.splitRounds(M.crewCalibres(base), rounds)
    if #split == 0 then return nil end
    base.lootDeliveries = type(base.lootDeliveries) == "table" and base.lootDeliveries or {}
    for _, s in ipairs(split) do base.lootDeliveries[#base.lootDeliveries + 1] = { t = s.t, n = s.n, kind = "ammo" } end
    local parts = {}
    for _, s in ipairs(split) do parts[#parts + 1] = s.n .. " " .. s.t end
    J.log(string.format("residents: %d rounds for the Ammo store at %s: %s", rounds, tostring(base.id), table.concat(parts, ", ")))
    pcall(M.deliverLoot, base)
    return split
end

-- The containers of every materials store of the base that's loaded, nearest (x, y, z) first when given, else in the
-- order the stores were marked (BaseAreas.materialStores); list.tileOf[i] is container i's store tile, list.unloaded
-- says some store wasn't loaded. nil when the base has none, or none is loaded. (Until 0.8.2 a base had one materials
-- store and every reader used its one tile.)
function M.materialContainers(base, x, y, z)
    local tiles = B().materialStores(base, x, y, z)
    if #tiles == 0 then return nil end
    local out = { tileOf = {}, toolTile = {}, hasMarked = true }
    for _, st in ipairs(tiles) do
        local list = R.stores.tileContainers(st.x, st.y, st.z or 0)
        if list == nil then out.unloaded = true
        else
            for _, inventory in ipairs(list) do
                out[#out + 1] = inventory
                out.tileOf[#out], out.toolTile[#out] = st, type(st.kinds) == "table" and st.kinds.tools == true
            end
        end
    end
    out.marked = #out
    if #out == 0 then return nil end
    return out
end

local function pileOf(base)
    base.jobPile = type(base.jobPile) == "table" and base.jobPile or {}
    return base.jobPile
end

-- The job pile into the materials stores that are loaded (containers: their list, nearest first, read if not given):
-- each thing into the first container with room left, the first when none has (AddItem doesn't ask). Returns how many.
function M.flushPile(base, containers)
    containers = containers or M.materialContainers(base)
    if containers == nil or #containers == 0 then return 0 end
    local pile, n, at = pileOf(base), 0, 1
    for fullType, k in pairs(pile) do
        for _ = 1, k do
            while at < #containers and freeRoom(containers[at]) <= 0 do at = at + 1 end
            local into = freeRoom(containers[at]) > 0 and containers[at] or containers[1]
            add(into, fullType)
        end
        n = n + k
        pile[fullType] = nil
    end
    return n
end

-- Is this worker's job done for real now (a woodcutter felling a tree: Felling.lua)? Then their hours make nothing.
local function realWork(base, record, id, hours)
    local F = R.felling
    return id == "woodcutter" and F ~= nil and F.live(base.id, record.uid, hours)
end

-- Is there a fullType for a job to work on (the carpenter's log): in the pile, or in the materials store while it's loaded?
-- true, false, or nil when the store isn't loaded and the pile has none (can't tell). Read at most once a game minute a
-- base and type (M.inputAt), since the work blocks ask every minute.
M.inputAt = M.inputAt or {}   -- baseId -> { atH, has = { [fullType] = true | false | "unknown" } }
function M.hasInput(base, fullType, nowH)
    if (pileOf(base)[fullType] or 0) > 0 then return true end
    nowH = tonumber(nowH) or J.worldHours()
    local c = M.inputAt[base.id]
    if c == nil or c.atH ~= nowH then c = { atH = nowH, has = {} } M.inputAt[base.id] = c end
    local v = c.has[fullType]
    if v == nil then
        local containers = M.materialContainers(base)
        v = "unknown"
        -- (not `and false or`: that's always "unknown"; a store not loaded could hold it: still "unknown" unless found)
        if containers ~= nil and #containers > 0 and not containers.unloaded then v = false end
        for _, inventory in ipairs(containers or {}) do
            local _, items = J.call(inventory, "getItems")
            local _, n = J.call(items, "size")
            for i = 0, (tonumber((n)) or 0) - 1 do
                local _, item = J.call(items, "get", i)
                local _, t = J.call(item, "getFullType")
                if t == fullType then v = true break end
            end
            if v == true then break end
        end
        c.has[fullType] = v
    end
    if v == "unknown" then return nil end
    return v
end

-- May this worker play their job's work now (the work block, WorkActs.lua / DayPlan.lua)? Only with what the work needs,
-- so nobody mimes it: the base can run the job (M.jobOk), they hold its tool (one only some of the job needs, the
-- farmer's can, doesn't stop it), the carpenter has a log to saw, and the woodcutter a tree they're felling (the
-- layout's task, Felling.lua; with none they stand by). p: their layout entry. Returns true, or nil and why.
function M.workReady(base, r, id, p, nowH)
    local job = M.jobs[id]
    if job == nil then return true end
    local ok, why = M.jobOk(base, id)
    if not ok then return nil, why end
    local T = R.tools
    if job.toolFor == nil and T ~= nil and T.tagOf(id) ~= nil then
        local WA = R.workActs
        if WA == nil or WA.toolFor(r, id) == nil then return nil, "no_tool" end
    end
    if job.input ~= nil and M.hasInput(base, job.input, nowH) == false then return nil, "no_input" end
    if id == "woodcutter" and (type(p) ~= "table" or p.task == nil) then return nil, "no_tree" end
    return true
end

-- What a job needs at the base, for the job list (FactionPage's report, the picker's tip): a list of { key (a text key),
-- arg (a keyed argument or nil), ok = true | false | nil (can't tell: its store isn't loaded) }, in the order they're shown.
function M.needsOf(base, id)
    local job = M.jobs[id]
    if job == nil or type(base) ~= "table" then return {} end
    local out = {}
    for _, need in ipairs(job.requires or {}) do
        local kind = string.match(tostring(need), "^store:(.+)$")
        local zone = string.match(tostring(need), "^zone:(.+)$")
        if zone ~= nil then
            out[#out + 1] = { key = "IGUI_ALJ_Jobs_Need_zone_" .. zone, ok = #B().zonesOf(base, zone) > 0 }
        elseif kind ~= nil then
            local has = kind == "materials" and #B().materialStores(base) > 0 or (kind ~= "materials" and usableTiles(base, kind) > 0)
            out[#out + 1] = { key = "IGUI_ALJ_Jobs_Need_store_" .. kind, ok = has }
        end
    end
    local T = R.tools
    if T ~= nil and T.tagOf(id) ~= nil then
        out[#out + 1] = { key = job.toolFor ~= nil and "IGUI_ALJ_Jobs_Need_ToolFor" or "IGUI_ALJ_Jobs_Need_Tool",
            arg = J.keyed("IGUI_ALJ_Jobs_Tool_" .. job.tool), ok = T.inStore(base, id) }
    end
    if job.input ~= nil then
        out[#out + 1] = { key = "IGUI_ALJ_Jobs_Need_Input_" .. string.gsub(job.input, "^Base%.", ""), ok = M.hasInput(base, job.input) }
    end
    return out
end

-- Every job's needs at the base: id -> M.needsOf.
function M.needsAll(base)
    local out = {}
    for _, id in ipairs(M.jobOrder) do out[id] = M.needsOf(base, id) end
    return out
end

-- Take one fullType from the store (loaded) or the pile. Returns true if found.
local function takeInput(base, containers, fullType)
    local pile = pileOf(base)
    if (pile[fullType] or 0) > 0 then pile[fullType] = pile[fullType] - 1 return true end
    if containers == nil then return false end
    local found = false
    each(containers, function(inventory, item, _, _, t)
        if t == fullType then remove(inventory, item) found = true return true end
    end)
    return found
end

-- Batches of `job` out of `done` hours into the pile (its input taken from the pile or the store; the pile's cap stops
-- it). Returns the hours left, the batches made.
local function makeBatches(base, containers, pile, job, done)
    local batches = 0
    while done >= job.hours and (pile[job.output] or 0) + job.count <= M.pileMax do
        if job.input and not takeInput(base, containers, job.input) then done = math.min(done, job.hours) break end
        done = done - job.hours
        pile[job.output] = (pile[job.output] or 0) + job.count
        batches = batches + 1
    end
    if (pile[job.output] or 0) + job.count > M.pileMax then done = math.min(done, job.hours) end   -- full: stop
    return done, batches
end
M.makeBatches = makeBatches

-- A job's work on done hours: a maker's batches into the pile (makeBatches), the quartermaster's sorting
-- (Quartermaster.lua: real moves between loaded containers, so nothing is banked while it can't), or the farmer's tending
-- (Farmer.lua: real plants; its fallback's batches into the pile). record: the worker's. Returns the hours left, the things
-- made, and why the job did nothing this tick when there's something to say (the farmer's "nothing to tend"). real: the
-- work is done in the world (a woodcutter felling a tree, Felling.lua), so the batches' hours are used up and nothing is
-- made: the logs are the tree's, carried in.
local function doWork(base, containers, pile, job, done, record, noTool, real)
    if real and not job.sorts and not job.tends then return done - math.floor(done / job.hours) * job.hours, 0 end
    if job.sorts then
        local Q = R.quartermaster
        if Q == nil then return math.min(done, job.hours), 0 end
        return Q.work(base, job, done), 0
    end
    if job.tends then
        local Fa = R.farmer
        if Fa == nil then return math.min(done, job.hours), 0 end
        local uid = type(record) == "table" and record.uid or nil
        return Fa.work(base, job, done, { uid = uid, name = J.nameOf(record, tostring(uid)), newsName = J.nameOf(record, "IGUI_ALJ_Missions_SomeoneName"),
            containers = containers, pile = pile, noWater = noTool == true, record = record })
    end
    -- (a woodcutter whose woodlot has no tree left to fell makes nothing: the logs come from the hours only while the
    -- woodlot can't be looked at, off screen; Felling.lua F.noTrees)
    local F = R.felling
    if job.output == "Base.Log" and F ~= nil and type(F.noTrees) == "function" and F.noTrees(base) then
        return math.min(done, job.hours), 0, "no_tree"
    end
    local batches
    done, batches = makeBatches(base, containers, pile, job, done)
    -- (the carpenter with hours for a batch and room in the pile, but no log to saw)
    -- (only when the store could be read: one that isn't loaded may hold logs)
    if job.input ~= nil and containers ~= nil and batches == 0 and done >= job.hours and (pile[job.output] or 0) + job.count <= M.pileMax then
        return done, 0, "no_input"
    end
    return done, batches * job.count
end
M.doWork = doWork

-- The jobs of a row's Work cells, in shift order, each once (two Work cells of one job are one job with two shifts).
function M.jobsOf(row)
    local seen, out = {}, {}
    for _, s in ipairs(RR.shifts) do
        local c = type(row) == "table" and row[s] or nil
        if type(c) == "table" and c.k == "work" and M.jobs[c.job] ~= nil and not seen[c.job] then seen[c.job], out[#out + 1] = true, c.job end
    end
    return out
end

-- May record work job now as far as its tool goes (Tools.lua): true for a job with none, or when they hold one (taken from
-- a Tools store now if not), worn for the hours gained; else false and why ("no_tool_store", "no_tool"). Nothing is
-- checked while no hours are gained (off shift, away), so a tool is only taken for work.
function M.equipped(base, record, id, gained)
    local T = R.tools
    if T == nil or T.tagOf(id) == nil then return true end
    if (tonumber(gained) or 0) <= 0 then return true end
    record = actors() and actors().read(record.uid) or record   -- (a job before this one in the row may have moved it on)
    local ready, why = T.ready(base, record, id)
    if not ready then return false, why end
    local fresh = actors() and actors().read(record.uid) or record
    local left = T.wear(fresh, gained)
    if left ~= nil and left <= 0 then
        T.giveBack(base, actors() and actors().read(record.uid) or fresh)   -- (broken: back to the store, as vanilla keeps a broken axe)
    end
    return true
end

-- A held tool goes back once they aren't working its job now: no Work cell of it this shift (the schedule), another job
-- or none (tiredness), or away on a mission.
function M.toolsHome(base, record)
    local T = R.tools
    local held = T and T.held(record) or nil
    if held == nil then return false end
    local m, keep = record.memory, false
    if m.jimmyMission == nil then
        if Ro.on(base) then
            -- (the shift the hours are paid by, RR.hoursIn's edges, not the call lead's: going back 20 minutes early would
            -- have the next ticks take it out again to pay the end of the shift)
            local k, c = RR.kindAt(Ro.of(record), RR.shiftAt(J.timeOfDay()))
            keep = k == "work" and type(c) == "table" and c.job == held.job
        else
            local res = R.residentOf(record)
            keep = res ~= nil and res.job == held.job and type(m.jimmyTraining) ~= "table"
        end
    end
    if keep then return false end
    if m.jimmyMission == nil then
        -- (with no Tools store container loaded it stays in their hands, so off screen the next shift can work with it)
        local list = M.kindContainers(base, "tools", true)
        if list ~= nil and #list == 0 then return false end
    end
    return T.giveBack(base, record) ~= nil
end

-- On the schedule (§2.11): one resident's Work cells. The hours are the Work shifts' since the last tick
-- (RosterRules.hoursIn, split at the shift edges: a server down a day credits only the shifts in it) times M.workFactor,
-- per job (jimmyResident.jobDone[job]: a row may hold two jobs); away on a mission nothing counts, and the stamp moves
-- on. A row with no Work cell is left alone, its stamp cleared, so a cell added later counts from the tick after.
-- Returns items made.
local function workShifts(base, record, resident, containers, pile, hours, ok)
    local row = Ro.of(record)
    local jobs = M.jobsOf(row)
    if #jobs == 0 then
        -- (a reason from a Work cell they no longer have goes with it)
        if resident.jobAt ~= nil or resident.jobWhy ~= nil then update(record, function(m) m.jimmyResident.jobAt, m.jimmyResident.jobWhy = nil, nil end) end
        return 0
    end
    local at = tonumber(resident.jobAt) or hours
    local home = record.memory.jimmyMission == nil and not R.alarmed(record, hours)   -- (nothing made during the base alarm)
    local had = type(resident.jobDone) == "table" and resident.jobDone or {}
    local out, made = {}, 0
    local whys = {}
    for _, id in ipairs(jobs) do
        local job = M.jobs[id]
        local gained = home and ok[id] == true and RR.hoursIn(row, "work", at, hours, id, J.clockOffset()) * M.workFactor or 0
        local equipped, why = M.equipped(base, record, id, gained)
        local partial = not equipped and why ~= "busy" and job.toolFor ~= nil   -- (no can: the farmer works on without watering)
        if not equipped then
            if not partial then gained = 0 end
            if why ~= "busy" then whys[id] = why end   -- (a write that lost a race: tried again next tick, nothing to tell)
        end
        if ok[id] ~= true and type(ok[id]) == "string" then whys[id] = ok[id] end   -- (the base can't run it: no woodlot, ...)
        local done = (tonumber(had[id]) or 0) + gained
        local n, wwhy = 0, nil
        if ok[id] == true and (equipped or partial) then
            done, n, wwhy = doWork(base, containers, pile, job, done, record, partial, realWork(base, record, id, hours))
        end
        if wwhy ~= nil and whys[id] == nil then whys[id] = wwhy end   -- (the missing tool says more than nothing to tend)
        made = made + n
        out[id] = done
    end
    for id, h in pairs(had) do if out[id] == nil and tonumber(h) ~= nil then out[id] = h end end   -- (a job edited away keeps its hours)
    if R.tools ~= nil then record = actors() and actors().read(record.uid) or record end   -- (a tool taken or worn moved its revision on)
    update(record, function(m) m.jimmyResident.jobDone, m.jimmyResident.jobAt, m.jimmyResident.jobWhy = out, hours, not J.isEmpty(whys) and whys or nil end)
    return made
end

-- Work done while at home. Returns how many items were made.
-- Tools (Tools.lua): queued returns go in, and a tool goes back from whoever isn't working its job now. After the work:
-- the hours a tick pays are those since the last one, so the shift that just ended is paid with the tool still in hand.
local function settleTools(base, residentSnapshot)
    local T = R.tools
    if T == nil then return end
    T.drain(base)
    -- No global membership revision is available, so currentResidents returns nil and
    -- R.residents remains the authoritative membership/order source.
    local residents = type(residentSnapshot) == "table" and currentResidents(base, residentSnapshot) or nil
    if residents == nil then residents = R.residents(base.id) end
    for _, record in ipairs(residents) do M.toolsHome(base, record) end
end

function M.tickJobs(base, hours)
    local made, residentSnapshot = M.workJobs(base, hours)
    settleTools(base, residentSnapshot)
    if R.farmer ~= nil then R.farmer.flush(base, nil, hours) end   -- (kept crops into the Food store once it can take them)
    return made
end

function M.workJobs(base, hours)
    local ok = M.jobsOk(base)
    local any = false
    for _, v in pairs(ok) do if v == true then any = true end end
    if not any then
        -- (no job can run here: nothing made, but a woodcutter's panel still says it's the woodlot; written once)
        local residentSnapshot = R.residents(base.id)
        for _, record in ipairs(residentSnapshot) do
            local resident = R.residentOf(record)
            local why = resident ~= nil and resident.job ~= nil and ok[resident.job] or nil
            if why ~= nil and why ~= true and not Ro.on(base) and (type(resident.jobWhy) ~= "table" or resident.jobWhy[resident.job] ~= why) then
                update(record, function(m) m.jimmyResident.jobWhy = { [resident.job] = why } end)
            end
        end
        return 0, residentSnapshot
    end
    local containers = M.materialContainers(base)
    local pile, made = pileOf(base), 0
    local sched = Ro.on(base)
    local residentSnapshot = R.residents(base.id)
    for _, record in ipairs(residentSnapshot) do
        local resident = not R.companionAway(record) and R.residentOf(record) or nil   -- (with a player as A-Life's companion: no work)
        local job = resident and not sched and M.jobs[resident.job] or nil
        if sched and resident ~= nil then
            made = made + workShifts(base, record, resident, containers, pile, hours, ok)
        elseif job and ok[resident.job] == true and record.memory.jimmyMission == nil and type(record.memory.jimmyTraining) ~= "table" then
            local paused = R.alarmed(record, hours)   -- (nothing made during the base alarm: BaseAlarm.lua)
            local gained = paused and 0 or math.max(0, hours - (tonumber(resident.jobAt) or hours))
            local equipped, why = M.equipped(base, record, resident.job, gained)
            local partial = not equipped and why ~= "busy" and job.toolFor ~= nil
            if not equipped and not partial then gained = 0 end
            local done = (tonumber(resident.jobDone) or 0) + gained
            local n, wwhy = 0, nil
            if equipped or partial then
                done, n, wwhy = doWork(base, containers, pile, job, done, record, partial, realWork(base, record, resident.job, hours))
            end
            made = made + n
            local whys = (not equipped and why ~= nil and why ~= "busy") and { [resident.job] = why } or nil
            if wwhy ~= nil and whys == nil then whys = { [resident.job] = wwhy } end
            if R.tools ~= nil then record = actors() and actors().read(record.uid) or record end
            update(record, function(m) m.jimmyResident.jobDone, m.jimmyResident.jobAt, m.jimmyResident.jobWhy = done, hours, whys end)
        elseif job and type(ok[resident.job]) == "string" then
            -- (the base can't run their job, no woodlot for a woodcutter: their panel says why; written once, not every tick)
            local had = type(resident.jobWhy) == "table" and resident.jobWhy[resident.job] or nil
            if had ~= ok[resident.job] then
                local why = ok[resident.job]
                update(record, function(m) m.jimmyResident.jobWhy = { [resident.job] = why } end)
            end
        end
    end
    -- Into the store while it's loaded.
    M.flushPile(base, containers)
    if made > 0 then
        M.metrics.made = M.metrics.made + made
        base.jobNews = J.t("IGUI_ALJ_Jobs_WorkersMade", made)
    end
    return made, residentSnapshot
end

-- ---------------------------------------------------------------- tick
function M.tick(hours, onlyBase)
    local bases = onlyBase ~= nil and { onlyBase } or B().data().bases
    for _, base in pairs(bases) do
        local site = base.siteId and R.site(base) or nil
        if site then
            M.tickTraining(base, hours)
            local okJobs, errJobs = pcall(M.tickJobs, base, hours)
            if not okJobs then J.log("residents jobs failed at " .. tostring(base.id) .. ": " .. tostring(errJobs)) end
            local ok, stock, residentSnapshot = pcall(M.tickWeapons, base, site)
            if not ok then J.log("residents weapons failed at " .. tostring(base.id) .. ": " .. tostring(stock)) end
            local okTop, errTop = pcall(M.tickTopUp, base, site, hours, ok and residentSnapshot or nil)
            if not okTop then J.log("residents top-up failed at " .. tostring(base.id) .. ": " .. tostring(errTop)) end
        end
    end
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() then return end
        local now = J.nowMs()
        for _, base in pairs(B().data().bases) do
            local site = base.siteId and R.site(base) or nil
            if site then
                local ok, err = pcall(M.tickFetch, base, site, now)
                if not ok then J.log("residents weapon fetch failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
            end
        end
    end)
end

-- Process due bases over successive game minutes instead of running every base's full management
-- pass in one EveryTenMinutes callback. Each base still receives one pass per ten game minutes.
M.tickSchedule = M.tickSchedule or { last = {}, cursor = 0 }
M.tickSchedule.last = M.tickSchedule.last or {}
if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() then return end
        local bases = {}
        for _, base in pairs(B().data().bases) do
            if base.siteId ~= nil then bases[#bases + 1] = base end
        end
        table.sort(bases, function(a, b) return tostring(a.id) < tostring(b.id) end)
        local count = #bases
        if count == 0 then M.tickSchedule.cursor = 0; return end
        local hours = J.worldHours()
        local minute = math.floor((tonumber(hours) or 0) * 60 + 0.0001)
        local budget = math.max(1, math.ceil(count / 10))
        local start = (M.tickSchedule.cursor % count) + 1
        local done = 0
        for offset = 0, count - 1 do
            local index = (start + offset - 1) % count + 1
            local base = bases[index]
            local last = M.tickSchedule.last[base.id]
            if last == nil or minute - last >= 10 then
                local ok, err = pcall(M.tick, hours, base)
                if ok then M.tickSchedule.last[base.id] = minute
                else J.log("residents management failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
                M.tickSchedule.cursor = index
                done = done + 1
                if done >= budget then break end
            end
        end
    end)
end

return M
