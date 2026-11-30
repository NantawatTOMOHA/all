-- Friendly aim (shared, A-Life 1.4 only: on the machine running the NPC). A resident never raises a gun at one of their
-- base's people for being there, and a sleeper at home doesn't jump up for a far noise.
-- A-Life 1.4 breaks an idle pose (sitting, warming hands, a resident sat down for the night) for any danger its
-- Caution.idleDanger reports: DecisionLoop's idleBreak (and GroupLife's rest stop) stands them up, raises their weapon
-- (Combat.setPosture: aim-walk on for 6 s) and faces it at the danger's point. One of those dangers is "noise": any
-- Investigation mark (OnWorldSound, a weapon swing, a shout) within its radius in the last 5 s, whoever made it - so your
-- own footsteps, a door or a swing at a zombie beside them was a noise to answer, and its point is where you stand: they
-- stood up and pointed their gun at you. ThreatWatch.relax then lowered it for a player they aren't hostile to, but only
-- after its 1.5 s delay (lowerDelayMs) - the "point it at me for a second".
-- Here, for a resident, Caution.scanIdleDanger (the one scan every idleDanger asks, cached by A-Life's own idleMemo)
-- passes over what is no danger to them and asks again without it:
--   * the noise of a friendly player (F.friendly), anywhere: a mark they made (its source), or one with no maker named (a
--     door, a window) within noiseTiles of one of them (plus noiseDrift tiles a second of its age, at most noiseDriftMax
--     more: they moved since);
--   * at a safe base (SafeBase's C.quiet), a noise of their own side (C.ownNoise: one of their own crew too);
--   * anywhere, a running generator's noise (SafeBase's C.machineNoise);
--   * asleep at home (QuietSleep's Q.asleep), a noise or a zombie farther than Q.wakeTiles or on another floor, as a far
--     threat isn't for their sight (the findThreat wrap).
--   A squad's contact call (a crewmate calling for help) is never passed over, and a mark from anyone else - a zombie, a
--   raider, another NPC - stands, as do a hit, fire, a close zombie, lights and hostiles: those still stand them up. The
--   marks (Investigation.marks) and, for a sleeper, the zombies (Caution.bodies) are swapped for the scan and put back
--   straight after, so whatever it would have found after them still answers.
--   A-Life's first-days panic (FirstDays.idleHold) is left alone: it keeps its own copy of loud marks (a gunshot) and
--   its own alarm, so a jumpy civilian still jumps at your gunshot early in the outbreak.
-- And ThreatWatch.relax lowers a raised weapon at once (not after the delay) when what it points at is a friendly player
-- and A-Life's own ThreatWatch.mayAim gives no reason to keep it up (hostile, an aggressor aiming at them or attacking, a
-- careful stance) - whatever raised it. relax only runs with no threat held, outside a fight.
-- A friendly player: not hostile to them (Relations.hostileToPlayer: a grudge, a raid) and one of their base's people
-- (R.isMember), on their side (Core J.isOwnSide: their own faction's, or following or waiting for that player), or friendly
-- or allied by A-Life's stance (Relations.playerStance). Numbers in docs/tuning.md ("Friendly aim").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local F = R.friendlyAim or {}
R.friendlyAim = F
F.noiseTiles = 4                       -- a noise with no maker named this close to a friendly player is theirs ...
F.noiseDrift, F.noiseDriftMax = 2, 6   -- ... plus this many tiles a second of the mark's age, at most this many more
F.metrics = F.metrics or { quiet = 0, lowered = 0 }

-- The players this machine knows of (single player and split screen: the local ones; MP: the online list too), once each.
function F.players()
    local out, seen = {}, {}
    local function add(p)
        if p ~= nil and not seen[p] then
            seen[p] = true
            out[#out + 1] = p
        end
    end
    if type(getSpecificPlayer) == "function" then
        for index = 0, 3 do
            local ok, p = pcall(getSpecificPlayer, index)
            if ok then add(p) end
        end
    end
    if J.isMultiplayer() and type(getOnlinePlayers) == "function" then
        local ok, list = pcall(getOnlinePlayers)
        local _, size = J.call(ok and list or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local _, p = J.call(list, "get", i)
            add(p)
        end
    end
    return out
end

-- Is this player one the resident (record) must not aim at? See the header.
function F.friendly(record, player)
    local resident = R.residentOf(record)
    if resident == nil or player == nil then return false end
    local _, dead = J.call(player, "isDead")
    if dead == true then return false end
    local rel = ProjectALife and ProjectALife.Relations
    if rel ~= nil and type(rel.hostileToPlayer) == "function" then
        local ok, hostile = pcall(rel.hostileToPlayer, record, player)
        if ok and hostile == true then return false end
    end
    if R.isMember(resident.baseId, player) or J.isOwnSide(record, player) then return true end
    if rel ~= nil and type(rel.playerStance) == "function" then
        local ok, stance = pcall(rel.playerStance, record, player)
        return ok and (stance == "friendly" or stance == "allied")
    end
    return false
end

-- The friendly players for this resident, each with where they stand ({ player, x, y, z }).
function F.friends(record)
    local out = {}
    for _, p in ipairs(F.players()) do
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        local _, z = J.call(p, "getZ")
        if tonumber(x) ~= nil and tonumber(y) ~= nil and F.friendly(record, p) then
            out[#out + 1] = { player = p, x = x, y = y, z = J.floorOf(z) }
        end
    end
    return out
end

-- Is this Investigation mark a friendly player's noise (friends: F.friends)? Its source, when it names one, decides; with
-- none, a friend within reach of its point on its floor.
function F.friendlyMark(mark, friends, now)
    if type(mark) ~= "table" or mark.kind == "contact" or #friends == 0 then return false end
    if mark.source ~= nil then
        for _, f in ipairs(friends) do
            if f.player == mark.source then return true end
        end
        return false
    end
    local mx, my = tonumber(mark.x), tonumber(mark.y)
    if mx == nil or my == nil then return false end
    local age = math.max(0, ((tonumber(now) or J.nowMs()) - (tonumber(mark.atMs) or tonumber(now) or 0)) / 1000)
    local reach = F.noiseTiles + math.min(F.noiseDriftMax, age * F.noiseDrift)
    local mz = J.floorOf(mark.z)
    for _, f in ipairs(friends) do
        if f.z == mz and (f.x - mx) ^ 2 + (f.y - my) ^ 2 <= reach * reach then return true end
    end
    return false
end

-- Caution.scanIdleDanger for a resident: A-Life's answer, unless it is "noise" or "zombie" and some of what it read is
-- no danger to them (see the header) - then asked again without it, so another noise, or a danger it checks after them,
-- still answers.
function F.scan(original, actor, shell, now, ...)
    local reason, x, y = original(actor, shell, now, ...)
    if (reason ~= "noise" and reason ~= "zombie") or type(actor) ~= "table" or not J.enabled("residents")
            or R.residentOf(actor) == nil then
        return reason, x, y
    end
    local alife = ProjectALife
    local inv, caution = alife and alife.Investigation, alife and alife.Caution
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, sz = J.call(shell, "getZ")
    if type(caution) ~= "table" or tonumber(sx) == nil or tonumber(sy) == nil then return reason, x, y end
    now = tonumber(now) or J.nowMs()
    local Q = R.quietSleep
    local okA, asleep = false, false
    if Q ~= nil and type(Q.asleep) == "function" then okA, asleep = pcall(Q.asleep, actor, shell, now) end
    asleep = okA and asleep == true
    if reason == "zombie" and not asleep then return reason, x, y end
    local okF, friends = pcall(F.friends, actor)
    if not okF then friends = {} end
    local C = R.calm
    local safe = C ~= nil and type(C.quiet) == "function" and C.quiet(actor, shell, now) == true
    local wake = Q ~= nil and tonumber(Q.wakeTiles) or 4
    local function far(px, py, pz)
        return J.floorOf(pz) ~= J.floorOf(sz) or (px - sx) ^ 2 + (py - sy) ^ 2 > wake * wake
    end
    local marks = inv and type(inv.marks) == "table" and inv.marks or nil
    local kept = nil
    if marks ~= nil then
        kept = {}
        for i = 1, #marks do
            local mark = marks[i]
            local drop = false
            if type(mark) == "table" and tonumber(mark.x) ~= nil and tonumber(mark.y) ~= nil and mark.kind ~= "contact" then
                local okM, theirs = pcall(F.friendlyMark, mark, friends, now)
                drop = (okM and theirs) or (safe and C.ownNoise(actor, mark, now) == true)
                    or (C ~= nil and type(C.machineNoise) == "function" and C.machineNoise(mark) == true)
                    or (asleep and far(mark.x, mark.y, tonumber(mark.z) or sz))
            end
            if not drop then kept[#kept + 1] = mark end
        end
        if #kept == #marks then kept = nil end
    end
    local bodies = caution.bodies
    local sleeper = asleep and type(bodies) == "function"
    if kept == nil and not sleeper then return reason, x, y end
    if kept ~= nil then inv.marks = kept end
    if sleeper then
        caution.bodies = function(at)
            local out = {}
            for _, row in ipairs(bodies(at) or {}) do
                if tonumber(row.x) == nil or not far(row.x, row.y, tonumber(row.z) or sz) then out[#out + 1] = row end
            end
            return out
        end
    end
    local ok, again, ax, ay = pcall(original, actor, shell, now, ...)
    if kept ~= nil then inv.marks = marks end
    caution.bodies = bodies
    if not ok then return reason, x, y end
    if again ~= reason or ax ~= x or ay ~= y then F.metrics.quiet = F.metrics.quiet + 1 end
    return again, ax, ay
end

-- ThreatWatch.relax for a resident whose raised weapon points at a friendly player A-Life gives no reason to aim at:
-- lowered now (ThreatWatch.lower, A-Life's own). Returns true when it answered for A-Life.
function F.relax(record, shell, state, now)
    if R.residentOf(record) == nil or shell == nil then return false end
    if type(state) == "table" and (state.kind == "combat" or state.threatKind == "zombie") then return false end
    local watch = ProjectALife and ProjectALife.ThreatWatch
    if watch == nil or type(watch.aimTarget) ~= "function" or type(watch.lower) ~= "function" or type(watch.mayAim) ~= "function" then
        return false
    end
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" or not (data.ProjectALifeAimWalk == true or data.ProjectALifeAimAtX ~= nil) then return false end
    now = tonumber(now) or J.nowMs()
    local player = watch.aimTarget(shell, data, now)
    if player == nil or not F.friendly(record, player) then return false end
    local allowed = watch.mayAim(record, shell, player, state, now)
    if allowed then return false end
    watch.lower(record, shell, data, now)
    F.metrics.lowered = F.metrics.lowered + 1
    return true
end

-- The wraps, once A-Life's tables are loaded (its server/ Lua loads at world start on MP clients): from the residents
-- install and again each game minute, quietly until then (no "missing" status).
function F.install()
    local alife = ProjectALife
    local caution = alife and alife.Caution
    if type(caution) == "table" and type(caution.scanIdleDanger) == "function" then
        J.wrap("residents", "ProjectALife.Caution", "scanIdleDanger", function(original)
            return function(actor, shell, now, ...)
                local ok, reason, x, y = pcall(F.scan, original, actor, shell, now, ...)
                if ok then return reason, x, y end
                return original(actor, shell, now, ...)
            end
        end)
    end
    local watch = alife and alife.ThreatWatch
    if type(watch) == "table" and type(watch.relax) == "function" then
        J.wrap("residents", "ProjectALife.ThreatWatch", "relax", function(original)
            return function(record, shell, state, now, ...)
                if J.enabled("residents") then
                    local ok, lowered = pcall(F.relax, record, shell, state, now)
                    if ok and lowered then return true end
                end
                return original(record, shell, state, now, ...)
            end
        end)
    end
end

return F
