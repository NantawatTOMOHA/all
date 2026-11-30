-- Residents as A-Life 1.5's companions (shared; the writes run on the server or in single player). On A-Life 1.5 a
-- resident can go out with a player of their base as one of its companions, then come home and pick up their life at the
-- base. On A-Life 1.4.6 (no Companions.recruit) none of this runs and nothing shows.
--   Going out   Features/Ownership asks before A-Life's Companions.recruit takes one of ours (J.companionAllowed):
--               CA.mayGo says yes for a resident of a base the recruiting player belongs to (R.isMember, as their
--               orders), not out on a mission or a trip, not a resident trader at the stall. A-Life's own checks hold,
--               its cap among them. Before A-Life writes (companionTaking) their post and stance are copied; once it
--               took them (companionTaken) they go into memory.jimmyCompanionAway = { player, sinceHours, seenHours,
--               kept } and come off the record (CA.kept), with the moment's duty state (CA.dropped), a tool from the
--               Tools store (back into it) and wood they carried (onto the pile).
--   Away        still a resident: jimmyResident, their bed, their row on the roster. Nothing of ours posts, walks,
--               wakes, feeds, doctors or tasks them (R.companionAway, checked across Residents); My people says whose
--               companion they are (Tasks.lua). A-Life feeds, heals, orders and walks them.
--   Home        A-Life let them go (its dismiss, ALifeCompanions.lua 570-589: the companion sheet, the owner's death at
--               802-816, their wish to leave, or the "Go home." order of ours, which calls the same dismiss): the kept
--               fields go back, A-Life's companionKept with them (no half-companion waiting for that player), and
--               they're sent home as our Head home order sends them (R.reassign: their spot, walked there by the mover).
--               An owner offline for CA.ownerGoneHours sends them home through the same dismiss. A save whose
--               companion state A-Life dropped on load comes home the same way on the next check (CA.tick).
--   Moving in   the other way round: a player's own companion who was never a resident may be invited to live at
--               their base (Server.lua R.recruit): A-Life lets them go first (CA.letGo), then the usual recruit.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local CA = J.ResidentCompanions or {}
J.ResidentCompanions = CA
R.companions = CA

CA.ownerGoneHours = 12   -- (game hours their player may be offline before they go home: docs/tuning.md)
CA.seenEveryHours = 1    -- (how often the last time their player was seen is written down)
CA.metrics = CA.metrics or { taken = 0, home = 0, released = 0, letGo = 0, adopted = 0 }
-- The last few who came home and who moved in from being a companion (this session), for the release check.
CA.history = CA.history or { home = {}, letGo = {} }
CA.historyMax = 5
local function remember(list, entry)
    list[#list + 1] = entry
    while #list > CA.historyMax do table.remove(list, 1) end
end

-- Kept while away and put back at home: their post and A-Life's garrison stance as our retag set them.
CA.kept = { "stance", "garrisonPost", "garrisonBounds", "holdPost", "stanceAnchor", "stanceRole", "stanceFace", "garrisonRest",
    "jimmyTarget", "jimmyTargetHold", "jimmyPost", "jimmyPostHold", "jimmyBounds", "jimmySite" }
-- Cleared and not put back: the moment's duty (a block of their day, an alert, the base alarm, an errand, a task line, a
-- short order of ours); home again, the base gives them fresh ones.
CA.dropped = { "jimmyDay", "jimmyAlert", "jimmyAlarmUntil", "jimmyAlarmLead", "jimmyJob", "jimmyTask", "jimmyOrder", "jimmyMedicJob" }

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function companions()
    local C = ProjectALife and ProjectALife.Companions
    return type(C) == "table" and C or nil
end

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 6 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

-- A-Life 1.5's companions are there (and our residents on): what brings them home runs.
function CA.present()
    return J.enabled("residents") and type(J.resolve("ProjectALife.Companions.recruit")) == "function"
end

-- ... and switched on (its Companions_Enabled): residents may go.
function CA.on()
    return CA.present() and J.alifeCompanionsOn()
end

-- A player's key as A-Life's companions write it (Companions.playerKey), else ours.
function CA.keyOf(player)
    if type(player) == "string" then return player end
    local C = companions()
    if C ~= nil and type(C.playerKey) == "function" then
        local ok, key = pcall(C.playerKey, player)
        if ok and type(key) == "string" and key ~= "" then return key end
    end
    return J.playerKey(player)
end

-- The player key whose companion they are, or nil.
function CA.ownerOf(memory)
    if not J.alifeCompanion(memory) then return nil end
    return memory.companion.owner
end

-- This player's own companion (A-Life's owner: the player who took them on).
function CA.ownedBy(memory, player)
    local owner = CA.ownerOf(memory)
    return owner ~= nil and player ~= nil and owner == CA.keyOf(player)
end

-- May this player take this resident with them as A-Life's companion? (Ownership asks through J.companionAllowed; the
-- talk window asks on the client, with the fields the relay brought.)
function CA.mayGo(record, player)
    if not CA.on() or type(record) ~= "table" or player == nil or record.lifecycle == "dead" then return false end
    local memory = type(record.memory) == "table" and record.memory or nil
    local resident = memory and J.jimmyField(memory, "jimmyResident") or nil
    if type(resident) ~= "table" or resident.baseId == nil or resident.trader ~= nil then return false end
    if J.jimmyField(memory, "jimmyMission") ~= nil or J.jimmyField(memory, "jimmyTrip") ~= nil
            or J.jimmyField(memory, "jimmyTrader") ~= nil then return false end
    if memory.squadId ~= nil and J.onTrip(memory.squadId) then return false end
    local ok, member = pcall(R.isMember, resident.baseId, player)
    return ok and member == true
end

-- What goes into jimmyCompanionAway (pure): the player, when, and the kept fields as they are now. One still holding a
-- snapshot (let go and taken on again before they were brought home) keeps the one they have: the record lost its post
-- when they first went.
function CA.snapshot(memory, key, hours)
    local before = type(memory.jimmyCompanionAway) == "table" and type(memory.jimmyCompanionAway.kept) == "table"
        and memory.jimmyCompanionAway.kept or nil
    local kept = {}
    if before ~= nil then
        for _, k in ipairs(CA.kept) do kept[k] = copy(before[k]) end
    else
        for _, k in ipairs(CA.kept) do kept[k] = copy(memory[k]) end
    end
    return { player = key, sinceHours = hours, seenHours = hours, kept = kept }
end

-- Would "Come with me" be offered for them now (they may go, and A-Life's row is on with room under its cap)? Our Follow
-- me gives way only then (TalkOrders).
function CA.offered(record, player)
    return CA.mayGo(record, player) and J.alifeCompanionRoom(record, player) == true
end

-- Away (pure, on the memory being written): the snapshot in, the kept and dropped fields off.
function CA.applyAway(memory, away)
    memory.jimmyCompanionAway = away
    for _, k in ipairs(CA.kept) do memory[k] = nil end
    for _, k in ipairs(CA.dropped) do memory[k] = nil end
    memory.jimmyLoad = nil
end

-- Home (pure): the kept fields back, the snapshot and A-Life's leftover companionKept off.
function CA.applyHome(memory)
    local away = type(memory.jimmyCompanionAway) == "table" and memory.jimmyCompanionAway or nil
    local kept = away and type(away.kept) == "table" and away.kept or nil
    if kept ~= nil then
        for _, k in ipairs(CA.kept) do memory[k] = copy(kept[k]) end
    end
    memory.jimmyCompanionAway = nil
    memory.companionKept = nil
end

-- Their base (BaseAreas), or nil.
local function baseOf(record)
    local resident = R.residentOf(record)
    local B = J.BaseAreas
    return resident and B and B.base(resident.baseId) or nil
end

-- Server: A-Life took them on (still its companion): the snapshot in (away; made now when nil), their tool and load back
-- at the base. true when written.
function CA.markAway(uid, away)
    local reg = actors()
    local record = reg and type(reg.read) == "function" and reg.read(uid) or nil
    if record == nil or R.residentOf(record) == nil or not J.alifeCompanion(record.memory) then return false end
    away = away or CA.snapshot(record.memory, CA.ownerOf(record.memory), J.worldHours())
    away.player = CA.ownerOf(record.memory) or away.player
    local base = baseOf(record)
    local felling = base ~= nil and R.felling or nil
    local carried
    local done = reg.update(uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        if felling ~= nil and type(felling.loadOf) == "function" then carried = felling.loadOf(r) end
        CA.applyAway(r.memory, away)
    end)
    if done == nil then return false end
    if carried ~= nil then pcall(felling.toPile, base, carried) end
    if base ~= nil and R.tools ~= nil and R.tools.held(done) ~= nil then pcall(R.tools.lost, base, done) end
    CA.metrics.taken = CA.metrics.taken + 1
    J.log(string.format("residents: %s (%s) went out as %s's companion", J.nameOf(done, uid), tostring(uid), tostring(away.player)))
    return true
end

-- Server: A-Life has let them go: what was kept goes back and they head home (R.reassign, as our Head home order).
-- why: for the log. true when written.
function CA.home(uid, why)
    local reg = actors()
    local record = reg and type(reg.read) == "function" and reg.read(uid) or nil
    if record == nil or type(record.memory) ~= "table" or J.alifeCompanion(record.memory) then return false end
    local done = reg.update(uid, record.revision, function(r) CA.applyHome(r.memory) end)
    if done == nil then return false end
    local resident = R.residentOf(done)
    if resident ~= nil and type(R.reassign) == "function" then pcall(R.reassign, resident.baseId) end
    CA.metrics.home = CA.metrics.home + 1
    remember(CA.history.home, { uid = uid, name = J.nameOf(done, uid), why = why, hours = J.worldHours(),
        stance = done.memory.stance ~= nil, post = type(done.memory.garrisonPost) == "table" })
    J.log(string.format("residents: %s (%s) is heading home from being a companion (%s)", J.nameOf(done, uid), tostring(uid), tostring(why)))
    J.emit("residentCompanionHome", { uid = uid, baseId = resident and resident.baseId or nil, why = why })
    return true
end

-- Server: A-Life's own dismiss (player: the owner, or nil for one offline), else, with no dismiss to call, its companion
-- entry taken off. true when they're nobody's companion now.
function CA.release(player, uid, reason)
    local C = companions()
    if C ~= nil and type(C.dismiss) == "function" then
        local ok, done = pcall(C.dismiss, player, uid, reason)
        if ok and done == true then CA.metrics.released = CA.metrics.released + 1 return true end
        local record = actors() and actors().read(uid) or nil
        return record ~= nil and not J.alifeCompanion(record.memory)
    end
    local reg = actors()
    local record = reg and reg.read(uid) or nil
    if record == nil then return false end
    return reg.update(uid, record.revision, function(r) r.memory.companion = nil r.memory.companionKept = nil end) ~= nil
end

-- Server: "Go home." for a resident who is this player's companion: A-Life lets them go, then home. true, or nil and why.
function CA.sendHome(player, uid)
    local record = actors() and actors().read(uid) or nil
    if record == nil or R.residentOf(record) == nil then return nil, "not_resident" end
    if not CA.ownedBy(record.memory, player) then return nil, "not_yours" end
    if not CA.release(player, uid, "jimmy_home") then return nil, "refused" end
    if not CA.home(uid, "order") then return nil, "busy" end
    return true
end

-- Server: a player's own companion moving in (R.recruit): A-Life lets them go and forgets them as its kept companion, as it
-- does for a player who died (ALifeCompanions.lua 802-816). true, or nil and why.
function CA.letGo(player, uid)
    local record = actors() and actors().read(uid) or nil
    if record == nil or not CA.ownedBy(record.memory, player) then return nil, "companion" end
    if not CA.release(player, uid, "jimmy_resident") then return nil, "companion" end
    local reg = actors()
    local fresh = reg.read(uid)
    if fresh ~= nil and (type(fresh.memory.companionKept) == "table" or fresh.memory.jimmyCompanionAway ~= nil) then
        reg.update(uid, fresh.revision, function(r) r.memory.companionKept = nil r.memory.jimmyCompanionAway = nil end)
    end
    CA.metrics.letGo = CA.metrics.letGo + 1
    remember(CA.history.letGo, { uid = uid, name = J.nameOf(record, uid), hours = J.worldHours() })
    return true
end

-- Is the player with this key in the game (and alive)?
function CA.online(key)
    local player = J.playerByKey(key)
    if player == nil then return false end
    local _, dead = J.call(player, "isDead")
    return dead ~= true
end

-- What each resident with a companion side needs now (pure but for CA.online): "adopt" (A-Life's companion with no
-- snapshot of ours: taken before this ran), "home" (a snapshot and no companion: let go, or dropped on load), "seen"
-- (their player is here: note when), "gone" (their player away CA.ownerGoneHours or more), "off" (A-Life's companions
-- switched off since: released and home), or nil.
function CA.verdict(record, hours)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil or record.lifecycle == "dead" or R.residentOf(record) == nil then return nil end
    local away = type(memory.jimmyCompanionAway) == "table" and memory.jimmyCompanionAway or nil
    local held = J.alifeCompanion(memory)
    if not held then return away ~= nil and "home" or nil end
    if not J.alifeCompanionsOn() then return "off" end   -- (A-Life's companions switched off: nobody walks them now)
    if away == nil then return "adopt" end
    local seen = tonumber(away.seenHours) or tonumber(away.sinceHours) or hours
    if CA.online(memory.companion.owner) then
        return hours - seen >= CA.seenEveryHours and "seen" or nil
    end
    return hours - seen >= CA.ownerGoneHours and "gone" or nil
end

-- Server, each game minute: act on every verdict. Returns how many it acted on.
function CA.tick(hours)
    if not J.isAuthority() or not J.enabled("residents") then return 0 end
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    hours = hours or J.worldHours()
    local todo = {}
    pcall(reg.each, function(r)
        local v = CA.verdict(r, hours)
        if v ~= nil then todo[#todo + 1] = { uid = r.uid, v = v } end
    end)
    local n = 0
    for _, t in ipairs(todo) do
        local ok, done = false, false
        if t.v == "home" then ok, done = pcall(CA.home, t.uid, "let go")
        elseif t.v == "adopt" then
            ok, done = pcall(CA.markAway, t.uid, nil)
            if ok and done then CA.metrics.adopted = CA.metrics.adopted + 1 end
        elseif t.v == "seen" then
            local record = reg.read(t.uid)
            done = record ~= nil and reg.update(t.uid, record.revision, function(r)
                if type(r.memory.jimmyCompanionAway) == "table" then r.memory.jimmyCompanionAway.seenHours = hours end
            end) ~= nil
            ok = true
        elseif t.v == "gone" or t.v == "off" then
            ok, done = pcall(CA.release, nil, t.uid, t.v == "gone" and "jimmy_owner_gone" or "jimmy_companions_off")
            if ok and done then ok, done = pcall(CA.home, t.uid, t.v == "gone" and "player gone" or "companions off") end
        end
        if ok and done then n = n + 1 end
    end
    return n
end

-- Ownership's question and its two moments around A-Life's recruit (Core).
J.allowCompanion("residents", function(record, player) return CA.mayGo(record, player) end)
J.on("companionTaking", function(ctx)
    if type(ctx) ~= "table" or not J.isAuthority() or not CA.mayGo(ctx.record, ctx.player) then return end
    ctx.saved.resident = CA.snapshot(ctx.record.memory, CA.keyOf(ctx.player), J.worldHours())
end)
J.on("companionTaken", function(ctx)
    if type(ctx) ~= "table" or not J.isAuthority() or ctx.saved == nil or ctx.saved.resident == nil then return end
    local ok, err = pcall(CA.markAway, ctx.uid, ctx.saved.resident)
    if not ok then J.log("residents: companion away failed: " .. tostring(err)) end
end)

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() or not CA.present() then return end
        local ok, err = pcall(CA.tick, J.worldHours())
        if not ok then J.log("residents: companion check failed: " .. tostring(err)) end
    end)
end

return CA
