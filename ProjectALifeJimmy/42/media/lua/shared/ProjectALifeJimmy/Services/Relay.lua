-- Relay (multiplayer): our NPC fields reach the client running the NPC.
-- A-Life's mirror only copies its own PROTECTED memory fields onto an NPC a client is running
-- (Executor.applyMirror); anything else we change on the server while a client runs the NPC (surrender,
-- disarmed, orders, weapon, resident data) would never land in that NPC's memory there. The mirror frame
-- itself carries the server's whole record, though (the transport sends a copy of each record it lists,
-- memory and all), so after each mirror the client copies our fields out of the frame's copy of every NPC
-- it runs (R.unpackAll). Nothing is written on the server for it.
-- Up to 0.7.2 the server stamped our fields into memory.admin.jimmy, a protected field. A-Life takes any
-- memory.admin table for an admin spawn (Population exempts it from culls, SpawnFairness and WorldPressure
-- leave it out, Havens skip it, CleanupNpcs and BlackBoxPlus call it "admin"), so residents and ordered
-- NPCs dropped out of its census. Those entries are removed from old saves (R.cleanupAdmin, R.strip); an
-- admin table that held only ours goes with them, real admin flags stay. Single player needs none of this.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local R = { keys = { "jimmySurrender", "jimmyDisarmed", "jimmyOrder", "jimmyWeapon", "jimmyResident", "jimmyTask", "jimmyFlee", "jimmyInfection", "jimmyBody", "jimmyNeeds", "jimmyGrief", "jimmyIntent",
    "jimmyTarget", "jimmyTargetHold", "jimmyJob", "jimmyMission",
    "jimmySite",   -- a resident's base bounds (Residents' retag): ZombieFocus's fence on the NPC's machine
    "jimmyTrader",   -- a visiting trader's visit (Features/Traders): their module walks them by it   -- read by Mover on the NPC's machine (0.4.1: missing, every resident looked off duty there)
    "jimmyGiftPending",   -- weapons waiting for them (Armory.pendGift): their machine puts them in their hands (Armory.liveTick)
    "jimmyAmmoPending",   -- rounds handed over waiting for them (Armory.pendRounds): their machine adds them to the spare rounds (Armory.liveTick)
    "jimmyDay",   -- a resident's block of their day (a clock watch's sleep, Residents/Shifts.lua): the mover holds them by it
    "jimmyAlarmUntil",   -- the base alarm (world hours, Residents/BaseAlarm.lua BA.tick): their machine's day module stops every act until it passes
    "jimmyAlarmLead",   -- the alarm's muster point (Residents/BaseAlarm.lua): their machine shares it with A-Life's search (Residents.lua R.shareLead)
    "jimmyWoundExtra",   -- A-Life 1.4: our flags on its wounds (Injuries/Wounds14.lua): its heal times on the NPC's machine, and Medical Check
    "jimmyCreatorName",   -- the preset's name last written into theirs (Core J.syncName): J.nameOf shows their own name after it
    "jimmyEquipRecall",   -- lent weapons taken back (HandGifts/Equip.lua): their machine takes them off the body (EquipKit.recallTick)
    "jimmyTrip",   -- a member of one of our party squads on the map (Missions, Expeditions): A-Life 1.5 leaves them to us there (J.oursToRun)
    "jimmyEquip" },   -- what a player lent them (HandGifts/Equip.lua): their machine's dressing plan wears lent bags (EquipWear.lua)
    metrics = { unpacked = 0 } }
J.Relay = R

-- A-Life fields it doesn't protect but only the server writes, copied out the same way: introducedTo (A-Life 1.4: who this
-- NPC has told their name, Names.markIntroduced), and their name (memory.name, and A-Life 1.4's personName with its two
-- parts, which J.syncName makes one). An introduction also reaches the player it was made to by its own command, at once
-- (R.noteIntroduction).
R.alifeKeys = { "introducedTo", "name", "personName", "personFirst", "personLast" }

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 8 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

-- Does memory.admin hold anything but our old relay entry? A-Life's own flags always have keys (DebugService's
-- normalizeAdminFlags writes persistent / invulnerable / stationary, an encounter's leash / doctrine).
function R.realAdmin(admin)
    if type(admin) ~= "table" then return false end
    for key in pairs(admin) do
        if key ~= "jimmy" then return true end
    end
    return false
end

-- A record that still has the old entry (memory.admin.jimmy, whatever is in it).
function R.leftover(memory)
    local admin = type(memory) == "table" and memory.admin or nil
    return type(admin) == "table" and admin.jimmy ~= nil
end

-- Server: drop the old entry from one memory, and memory.admin with it when it held nothing else (A-Life's own admin
-- flags are never touched). Our fields themselves are in the memory already: the server kept them there all along and
-- only copied them in. Returns true when it changed something.
R.metrics.stripped = 0
function R.strip(memory)
    if not R.leftover(memory) then return false end
    if R.realAdmin(memory.admin) then memory.admin.jimmy = nil
    else memory.admin = nil end
    R.metrics.stripped = R.metrics.stripped + 1
    return true
end

-- Once a session, on the server (and single player, whose saves may come from a server): strip every record that
-- still has the old entry, in one write. Waits for A-Life's registry to be restored. A record written later goes
-- through R.strip too (the registry wraps below), so one this pass misses is fixed on its next update.
R.cleanup = { done = false, removed = 0 }
function R.cleanupAdmin()
    local state = R.cleanup
    if state.done or not J.isAuthority() then return 0 end
    local runtime = ProjectALife and ProjectALife.Runtime
    if type(runtime) == "table" and runtime.started ~= true then return 0 end
    local reg = ProjectALife and ProjectALife.ActorRegistry
    if type(reg) ~= "table" or type(reg.records) ~= "table" then return 0 end
    local uids = {}
    for uid, record in pairs(reg.records) do
        if type(record) == "table" and R.leftover(record.memory) then uids[#uids + 1] = uid end
    end
    state.done = true
    if #uids == 0 then return 0 end
    local function fix(x)
        if type(x) ~= "table" then return false end
        return R.strip(x.memory)
    end
    local removed = 0
    if type(reg.updateMany) == "function" then
        local ok, n = pcall(reg.updateMany, uids, fix)
        removed = ok and tonumber(n) or 0
    elseif type(reg.update) == "function" then
        for _, uid in ipairs(uids) do
            local record = reg.records[uid]
            local ok, done = pcall(reg.update, uid, record and record.revision, fix)
            if ok and done ~= nil and done ~= false then removed = removed + 1 end
        end
    end
    state.removed = state.removed + removed
    J.log(string.format("relay: removed the old relay entry (memory.admin.jimmy) from %d of %d NPCs", removed, #uids))
    return removed
end

-- Server: an introduction (Names.markIntroduced, which A-Life calls inside a registry update with the record's
-- memory) is noted here, matched to its record when that update's mutation returns, and sent to the player it was
-- made to once the update is written: their game knows at once (J.noteIntroduced), whoever runs the NPC.
R.pendingIntros, R.updating = {}, 0
R.metrics.introduced = 0
function R.noteIntroduction(memory, key)
    if R.updating <= 0 or type(memory) ~= "table" or key == nil or #R.pendingIntros >= 32 then return false end
    R.pendingIntros[#R.pendingIntros + 1] = { memory = memory, key = tostring(key) }
    return true
end

function R.takeIntroductions(record)
    local memory = type(record) == "table" and record.memory or nil
    if memory == nil or #R.pendingIntros == 0 then return nil end
    local keys, kept = nil, {}
    for _, entry in ipairs(R.pendingIntros) do
        if entry.memory == memory then
            keys = keys or {}
            keys[#keys + 1] = entry.key
        else
            kept[#kept + 1] = entry
        end
    end
    R.pendingIntros = kept
    return keys
end

function R.tellIntroduced(uid, keys)
    if uid == nil or type(keys) ~= "table" or type(getPlayerFromUsername) ~= "function" then return 0 end
    local n = 0
    for _, key in ipairs(keys) do
        local ok, player = pcall(getPlayerFromUsername, key)
        if ok and player ~= nil then
            J.reply(player, "introduced", { uid = uid, key = key })
            n = n + 1
        end
    end
    R.metrics.introduced = R.metrics.introduced + n
    return n
end

-- Server: a client's report (Executor.applyReport) carries its copy of the NPC's memory, and A-Life keeps
-- every field that isn't one of its own PROTECTED ones. The client's copies of our fields are stale (a
-- target, post, job or mission from when it adopted the NPC), so each report used to undo what the server
-- had since set - a resident told to go to a guard post was sent back a second later. Here the server's
-- values win for every jimmy* field except the few a client writes itself (R.clientKeys).
R.clientKeys = { jimmyPlan = true, jimmyStillSaved = true, jimmyIntent = true,
    jimmyGiftApplied = true,   -- (the last waiting gift their machine put in their hands: Armory.liveTick / settleApplied)
    jimmyGiftReturned = true,   -- (the store weapons their machine took off for a new pick: Armory.liveTick / resolveReturns)
    jimmyAmmoApplied = true,   -- (the last waiting rounds their machine added to the spare rounds: Armory.liveTick / settleRounds)
    jimmySleepAware = true,   -- (the day module's mark that it lowered stanceAwareness for a doze: Residents/DayActs.lua D.senses)
    jimmySleepPose = true,   -- (how a sleeper's body is - asleep, dozing, lying, rising - for their task line: Residents/DayActs.lua D.pose)
    jimmyKit = true,   -- (a resident's weapon in hand and rounds, read off their body for the faction window: Residents/Kit.lua)
    jimmyRide = true,   -- (the vehicle an escort is seated in, for the server's left-behind check: Residents/EscortRide.lua)
    jimmyEquipRecalled = true }   -- (the lent weapons their machine took off for a recall: EquipKit.recallTick / Equip.lua E.settleRecalls)
R.metrics.guarded = 0

function R.guardReport(message)
    if type(message) ~= "table" or type(message.uid) ~= "string" or type(message.memory) ~= "table" then return false end
    local registry = ProjectALife and ProjectALife.ActorRegistry
    local current = registry and registry.read(message.uid)
    local own = current and type(current.memory) == "table" and current.memory or nil
    if own == nil then return false end
    local memory = message.memory
    for key in pairs(memory) do
        if type(key) == "string" and string.sub(key, 1, 5) == "jimmy" and not R.clientKeys[key] then memory[key] = nil end
    end
    for key, value in pairs(own) do
        if type(key) == "string" and string.sub(key, 1, 5) == "jimmy" and not R.clientKeys[key] then memory[key] = copy(value) end
    end
    for _, key in ipairs(R.alifeKeys) do
        if own[key] ~= nil then memory[key] = copy(own[key]) end   -- (the server's copy is the newer one)
    end
    R.metrics.guarded = R.metrics.guarded + 1
    return true
end

-- Client: copy our fields into one record's memory (an NPC this machine runs) from theirs, the server's copy of that
-- memory in the mirror frame. A field the server no longer has is cleared here too. Not the fields this machine writes
-- itself (R.clientKeys): the server's copy of those is older than ours.
function R.unpack(memory, theirs)
    if type(memory) ~= "table" or type(theirs) ~= "table" then return false end
    for _, key in ipairs(R.keys) do
        if not R.clientKeys[key] then memory[key] = copy(theirs[key]) end
    end
    for _, key in ipairs(R.alifeKeys) do
        if theirs[key] ~= nil then memory[key] = copy(theirs[key]) end
    end
    R.metrics.unpacked = R.metrics.unpacked + 1
    return true
end

-- Client, after A-Life applied a mirror (data: what Executor.applyMirror took, records by uid as the server sent them):
-- every NPC this machine runs that the frame has.
function R.unpackAll(data)
    local frame = type(data) == "table" and type(data.records) == "table" and data.records or nil
    local registry = ProjectALife and ProjectALife.ActorRegistry
    local records = registry and type(registry.records) == "table" and registry.records or nil
    if frame == nil or records == nil then return 0 end
    local n = 0
    for _, uid in ipairs(J.aiUids()) do
        local record, sent = records[uid], frame[uid]
        if type(record) == "table" and type(sent) == "table" and record ~= sent
                and R.unpack(record.memory, sent.memory) then
            n = n + 1
        end
    end
    return n
end

local function server() return type(isServer) == "function" and isServer() == true end
local function client() return type(isClient) == "function" and isClient() == true and not server() end

-- A frame from the server applied on a client: our fields come out of it after A-Life's own (both of A-Life's values back).
function R.mirrorWrap(original)
    return function(data, ...)
        local result, applied = original(data, ...)
        if client() then pcall(R.unpackAll, data) end
        return result, applied
    end
end

J.feature{
    id = "mp_relay",
    diag = function(delta) return { relay_unpacked = delta("relay_unpacked", R.metrics.unpacked),
        relay_guarded = delta("relay_guarded", R.metrics.guarded), relay_introduced = delta("relay_introduced", R.metrics.introduced),
        relay_admin_cleaned = delta("relay_admin_cleaned", R.cleanup.removed), relay_stripped = delta("relay_stripped", R.metrics.stripped) } end,
    install = function()
        -- Every write strips the old relay entry (R.strip) from a record the session's pass missed; the update wraps
        -- also match introductions to their record (updateTransient: A-Life applies most client reports with it).
        for _, name in ipairs({ "update", "updateTransient" }) do
            J.wrap("mp_relay", "ProjectALife.ActorRegistry", name, function(original)
                return function(uid, revision, fn, ...)
                    if not server() or type(fn) ~= "function" then return original(uid, revision, fn, ...) end
                    local told
                    R.updating = R.updating + 1
                    local result, why = original(uid, revision, function(record, ...)   -- (A-Life runs fn in a pcall: this doesn't throw)
                        local out = fn(record, ...)
                        if type(record) == "table" then
                            pcall(R.strip, record.memory)
                            told = R.takeIntroductions(record)
                        end
                        return out
                    end, ...)
                    R.updating = R.updating - 1
                    if R.updating <= 0 then R.pendingIntros = {} end
                    if told ~= nil and result ~= nil and result ~= false then pcall(R.tellIntroduced, uid, told) end
                    return result, why
                end
            end)
        end
        J.wrap("mp_relay", "ProjectALife.ActorRegistry", "updateMany", function(original)
            return function(uids, fn, ...)
                if not server() or type(fn) ~= "function" then return original(uids, fn, ...) end
                return original(uids, function(record, ...)
                    local out = fn(record, ...)
                    if out ~= false and type(record) == "table" then pcall(R.strip, record.memory) end
                    return out
                end, ...)
            end
        end)
        local names = ProjectALife.Names
        if type(names) == "table" and type(names.markIntroduced) == "function" then
            J.wrap("mp_relay", "ProjectALife.Names", "markIntroduced", function(original)
                return function(memory, key, ...)
                    local result = original(memory, key, ...)
                    if result == true and server() then pcall(R.noteIntroduction, memory, key) end
                    return result
                end
            end)
        end
        J.wrap("mp_relay", "ProjectALife.ActorRegistry", "create", function(original)
            return function(spec, ...)
                if server() and type(spec) == "table" then pcall(R.strip, spec.memory) end
                return original(spec, ...)
            end
        end)
        J.wrap("mp_relay", "ProjectALife.Executor", "applyReport", function(original)
            return function(player, message, ...)
                if server() then pcall(R.guardReport, message) end
                return original(player, message, ...)
            end
        end)
        J.wrap("mp_relay", "ProjectALife.Executor", "applyMirror", R.mirrorWrap)
    end,
}

if Events ~= nil then
    if Events.EveryOneMinute then
        Events.EveryOneMinute.Add(function()
            if not R.cleanup.done then pcall(R.cleanupAdmin) end
        end)
    end
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module == J.MODULE and command == "introduced" and type(args) == "table" then J.noteIntroduced(args.uid, args.key) end
        end)
    end
end

return R
