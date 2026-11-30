-- Debug (admins): Spawn recruits. Survivors spawned beside the admin by A-Life's own spawner (Services/DebugSpawn.lua: on
-- open ground they can walk from, never in a wall), made ordinary persistent NPCs, allied with the admin (R.befriend, the
-- crew debug entry's "Make allied") and moved into the base picked by the forced invite (R.recruit with force, the debug
-- "Invite to <base>"), so beds, quarters, posts, rosters, the relay and everything after treat them as any recruit. With no
-- base picked they stay beside you as an allied group, to be invited later the normal way.
-- Command "debugRecruits" { count, baseId }: admin-checked here (server, or single player). A spawn takes a moment: DR.tick
-- watches A-Life's group outcome and finishes the job once they're there. Each step is a notice to the admin.
-- Every number is in docs/tuning.md ("Spawn recruits").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/DebugSpawn"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Server"
local J = ProjectALifeJimmy
local R = J.Residents

local DR = R.debugRecruits or {}
R.debugRecruits = DR
DR.pending = DR.pending or {}   -- requestId -> { requestId, key, count, baseId, atMs }
DR.last = DR.last or {}         -- player key -> how their last spawn went (the release check reads it)
DR.waitMs = 60000               -- real ms A-Life gets to bring them before the admin hears they're late (as the release
                                -- check's spawns) ...
DR.lateMs = 600000              -- ... and in all before we stop watching: until then the job (and the admin's one-at-a-time
                                -- lock) stays, so a late group is still settled and a retry can't ask for a second one
DR.everyMs = 1000               -- the outcome is looked at this often (real ms)
DR.radius = 4                   -- A-Life's own search round a spot that won't do after all (tiles)
DR.nextMs = DR.nextMs or 0

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- The largest group the command takes (the menu's biggest size).
function DR.maxCount()
    local most = 1
    for _, n in ipairs(R.debugRecruitSizes or {}) do most = math.max(most, n) end
    return most
end

-- Refusals this file words itself; the rest are the invite's (R.explainKeyAt), said as "No one spawned: <why>".
DR.own = { admin = "IGUI_ALJ_AdminOnly", off = "IGUI_ALJ_Residents_SpawnOff", count = "IGUI_ALJ_Residents_SpawnBadCount",
    busy = "IGUI_ALJ_Residents_SpawnBusy", no_room = "IGUI_ALJ_Residents_SpawnNoRoom", refused = "IGUI_ALJ_Residents_SpawnRefused" }

-- The notice for a refusal: key and its argument.
function DR.refusal(why, base, reason)
    if DR.own[why] ~= nil then return DR.own[why], reason end
    local key, arg = R.explainKeyAt(why, base)
    return "IGUI_ALJ_Residents_SpawnNotHere", key ~= nil and J.keyed(key, arg) or tostring(why)
end

-- Ask for count survivors beside player, to move into baseId (nil: an allied group only). Checked first, nothing spawned on
-- a refusal: an admin, the feature on, a size it offers, no spawn of theirs still on its way (or late), open ground beside
-- them, the base theirs and room for them there by its rules (R.inviteRoom: beds when they're Needed, quarters,
-- Base_MaxResidents). Only as many as there are open spots are asked for: A-Life would place the rest by its own search,
-- which doesn't ask whether they can walk to you (a room behind a wall). Returns the number asked for, the base and the
-- number wanted, or nil, why (and the base, or A-Life's reason).
function DR.start(player, args)
    args = type(args) == "table" and args or {}
    if not J.isAdminPlayer(player) then return nil, "admin" end
    if not J.enabled("residents") then return nil, "off" end
    local count = math.floor(tonumber(args.count) or 0)
    if count < 1 or count > DR.maxCount() then return nil, "count" end
    local key = J.playerKey(player)
    for _, job in pairs(DR.pending) do if job.key == key then return nil, "busy" end end
    local base
    if args.baseId ~= nil then
        base = B().base(args.baseId)
        if base == nil then return nil, "no_base" end
        local who = B().who(player)
        if not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours", base end
    end
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    local _, z = J.call(player, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil, "no_room" end
    z = math.floor(tonumber(z) or 0)
    local wanted = count
    local tiles = J.DebugSpawn.tiles(x, y, z, count)
    if #tiles == 0 then return nil, "no_room" end
    count = math.min(count, #tiles)
    if base ~= nil then
        local _, why = R.inviteRoom(base, count)
        if why ~= nil then return nil, why, base end
    end
    DR.seq = (DR.seq or 0) + 1   -- (two asks in one millisecond must not share A-Life's request id)
    local requestId = "aljrecruits:" .. tostring(key) .. ":" .. tostring(J.nowMs()) .. ":" .. DR.seq
    -- (A-Life's own spawn beside a player, as its companion spawn asks: ownerSpawn takes the spot as given, persistent
    -- keeps them past a save; each member on one of our tiles, slots[i])
    local ok, reason = J.DebugSpawn.ask(player, { mode = "guard", count = count, distance = 0, radius = DR.radius, separation = 1,
        x = tiles[1].x, y = tiles[1].y, z = z, slots = tiles, playerStance = "friendly", playerKeepOut = 0, ownerSpawn = true,
        persistent = true, spawnDelayMs = 0, requestId = requestId })
    if not ok then
        J.log("residents debug: spawn recruits refused by A-Life: " .. tostring(reason))
        return nil, "refused", reason
    end
    local job = { requestId = requestId, key = key, count = count, baseId = base and base.id or nil, atMs = J.nowMs() }
    DR.pending[requestId] = job
    DR.last[key] = { requestId = requestId, asked = count, baseId = job.baseId, baseName = base and base.name or nil,
        state = "waiting", atMs = job.atMs, tiles = tiles }
    J.log(string.format("residents debug: %s asked for %d recruits (of %d) at %.0f,%.0f%s (%s)", tostring(key), count, wanted,
        tiles[1].x, tiles[1].y, base and (" for base " .. tostring(base.id)) or ", no base", requestId))
    return count, base, wanted
end

-- A-Life's admin flags as our ask set them (persistent, nothing invulnerable or stationary, no leash or health of its own).
function DR.plainAdmin(admin)
    if type(admin) ~= "table" then return false end
    for k, v in pairs(admin) do
        if k ~= "persistent" and not ((k == "invulnerable" or k == "stationary") and v ~= true) then return false end
    end
    return true
end

-- An ordinary NPC: no admin table (A-Life takes any memory.admin for an admin spawn: out of its census, "admin" to its
-- clean-up), persistent (A-Life's own save rule) and jimmyPersistent (Persist_Mode 2 saves them past A-Life's cap). true
-- when written.
function DR.ordinary(uid)
    local reg = actors()
    local record = reg and type(reg.read) == "function" and reg.read(uid) or nil
    if record == nil or type(reg.update) ~= "function" then return false end
    return reg.update(uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        if DR.plainAdmin(r.memory.admin) then r.memory.admin = nil end
        r.memory.persistent, r.memory.jimmyPersistent = true, true
    end) ~= nil
end

-- They're here: ordinary, allied with the admin, and into the base when one was picked. The outcome goes in DR.last.
-- An admin who has gone meanwhile can't ally or house them: they're left as A-Life's admin spawn (its mark kept, so its own
-- admin clean-up still finds them), not made permanent strangers.
function DR.settle(job, uids)
    local last = DR.last[job.key] or {}
    DR.last[job.key] = last
    last.uids, last.spawned, last.state = uids, #uids, "done"
    local player = J.playerByKey(job.key)
    if player == nil then
        last.state, last.ordinary = "gone", 0
        J.log(string.format("residents debug: %d recruits came for %s, who has gone: left as A-Life's admin spawn", #uids, tostring(job.key)))
        return last
    end
    local made = 0
    for _, uid in ipairs(uids) do if DR.ordinary(uid) then made = made + 1 end end
    last.ordinary = made
    local groupId, whyAlly = R.befriend(player, uids[1])
    last.allied = groupId ~= nil
    local base = job.baseId ~= nil and B().base(job.baseId) or nil
    if job.baseId == nil then
        if groupId ~= nil then J.notice(player, "IGUI_ALJ_Residents_SpawnAllied", #uids)
        else J.notice(player, "IGUI_ALJ_Residents_SpawnNotAllied", #uids, tostring(whyAlly)) end
    else
        local ok, n, why = pcall(R.recruit, player, uids[1], job.baseId, true)
        if not ok then n, why = nil, tostring(n) end
        last.recruited, last.why = n, why
        if n then
            J.notice(player, "IGUI_ALJ_Residents_SpawnJoined", n, base and base.name or J.t("IGUI_ALJ_Residents_YourBase"))
        else
            local key, arg = R.explainKeyAt(why, base)
            local named, reason = base and base.name or tostring(job.baseId), key ~= nil and J.keyed(key, arg) or tostring(why)
            if last.allied then J.notice(player, "IGUI_ALJ_Residents_SpawnNotJoined", #uids, named, reason)
            else J.notice(player, "IGUI_ALJ_Residents_SpawnNotJoinedNorAllied", #uids, named, reason, tostring(whyAlly)) end
        end
    end
    J.log(string.format("residents debug: %d recruits came for %s (%d made ordinary, allied %s)%s", #uids, tostring(job.key), made,
        tostring(last.allied), job.baseId and string.format(", into base %s: %s", tostring(job.baseId), tostring(last.recruited or last.why)) or ""))
    return last
end

-- Gave up: A-Life refused them after taking the request, or they never came in time.
function DR.fail(job, why)
    local last = DR.last[job.key] or {}
    DR.last[job.key] = last
    last.state, last.why = "failed", tostring(why)
    local player = J.playerByKey(job.key)
    if player ~= nil then J.notice(player, "IGUI_ALJ_Residents_SpawnNeverCame", tostring(why)) end
    J.log("residents debug: recruits for " .. tostring(job.key) .. " never came: " .. tostring(why))
    return last
end

-- Past DR.waitMs: the admin hears they're late, and the job stays (A-Life's request may still be live).
function DR.late(job)
    job.late = true
    local last = DR.last[job.key]
    if type(last) == "table" then last.late = true end
    local player = J.playerByKey(job.key)
    if player ~= nil then J.notice(player, "IGUI_ALJ_Residents_SpawnLate", math.floor(DR.lateMs / 60000)) end
    J.log("residents debug: recruits for " .. tostring(job.key) .. " are late; still watching for them")
end

-- Every pending spawn, once A-Life says how it went: settled or failed then, late after DR.waitMs (still watched), given up
-- after DR.lateMs.
function DR.tick(nowMs)
    for id, job in pairs(DR.pending) do
        local status, got = J.DebugSpawn.status(id)
        if status == "done" then
            DR.pending[id] = nil
            DR.settle(job, got)
        elseif status == "failed" then
            DR.pending[id] = nil
            DR.fail(job, got)
        elseif nowMs - job.atMs > DR.lateMs then
            DR.pending[id] = nil
            DR.fail(job, "timeout")
        elseif nowMs - job.atMs > DR.waitMs and not job.late then
            DR.late(job)
        end
    end
end

J.command("debugRecruits", function(player, args)
    local n, why, extra = DR.start(player, args)
    if n and type(extra) == "number" and extra > n then
        J.notice(player, "IGUI_ALJ_Residents_SpawnFewer", n, extra)
    elseif n then
        J.notice(player, "IGUI_ALJ_Residents_SpawnAsked", n)
    else
        R.server.refused = R.server.refused + 1
        local key, arg = DR.refusal(why, type(extra) == "table" and extra or nil, type(extra) ~= "table" and extra or nil)
        J.notice(player, key, arg)
    end
end)

if Events ~= nil and Events.OnTick and not DR.ticking then
    DR.ticking = true
    Events.OnTick.Add(function()
        if J.isEmpty(DR.pending) or not J.isAuthority() then return end
        local now = J.nowMs()
        if now < DR.nextMs then return end
        DR.nextMs = now + DR.everyMs
        local ok, err = pcall(DR.tick, now)
        if not ok then J.log("residents debug: spawn recruits tick failed: " .. tostring(err)) end
    end)
end

return DR
