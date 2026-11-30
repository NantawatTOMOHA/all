-- The base edge (shared: on the machine running the NPC, where A-Life's combat runs). Residents at home fight from inside
-- their base. A-Life's combat walks (every approach, flank, kite, back-step and return: Combat.pathToward) ask
-- Combat.adminBound for the place, and for an NPC with a record and no admin table that answers the place as it is: the
-- garrison bounds that keep their other walks home are never asked in a fight. Their only limit there is the stance leash
-- round their spot (6 tiles, dropped in self-defence reach), and with a zombie held to 30 tiles they followed it out of
-- the gate and died in the crowd outside.
-- Here, in a zombie fight (or none), a combat walk that would take them further outside their base's bounds
-- (memory.jimmySite, relayed) than they stand is kept in when they belong at home (SafeBase's C.belongs: no player's
-- order, mission or job, inside or up to C.belongTiles outside the base): from inside, to the nearest edge tile's centre
-- (not the one-tile margin SafeBase counts as inside: a place past the fence line is reached through the gate); from
-- outside, refused (they stay put). A retreat or a walk in is never touched (B.bound). Not:
--   * in a fight with a person (A-Life's cover and peek points), or upstairs;
--   * with a muster point from the base alarm (R.alarmLead: people at the base, a shot, a noise): they go to it;
--   * when what they hold is on one of the base's people (R.memberNear within R.leash.onMemberTiles, their floor): they
--     go to help, as the combat leash lets them (R.zombieLeash).
-- Counted, and logged once a minute when it changed (B.report). Relies on Combat.pathToward calling Combat.adminBound
-- through the table (scripts/check_alife.py watches both).
-- Numbers and why in docs/tuning.md ("The base edge").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local B = R.baseEdge or {}
R.baseEdge = B
B.logMs = 60000
B.metrics = B.metrics or { kept = 0, held = 0, inside = 0, upstairs = 0, people = 0, muster = 0, onMember = 0 }

local function recordOf(shell)
    local _, data = J.call(shell, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if type(uid) ~= "string" or actors == nil then return nil end
    local get = type(actors.peek) == "function" and actors.peek or actors.read
    if type(get) ~= "function" then return nil end
    local ok, record = pcall(get, uid)
    return ok and type(record) == "table" and record or nil
end

-- What they hold (A-Life's engagement) is on one of the base's people: a zombie, or a raider.
function B.targetOnMember(record, resident)
    local perception = ProjectALife and ProjectALife.Perception
    local held = perception and type(perception.engagements) == "table" and perception.engagements[record.uid] or nil
    local target = type(held) == "table" and held.target or nil
    if target == nil then return false end
    local _, zx = J.call(target, "getX")
    local _, zy = J.call(target, "getY")
    local _, zz = J.call(target, "getZ")
    if not (tonumber(zx) and tonumber(zy)) then return false end
    return R.memberNear(resident.baseId, tonumber(zx), tonumber(zy), zz, R.leash.onMemberTiles) ~= nil
end

-- A fight with a person (a player, an NPC) is A-Life's: its cover and peek points are picked for that fight.
local function peopleFight(record)
    local perception = ProjectALife and ProjectALife.Perception
    local held = perception and type(perception.engagements) == "table" and perception.engagements[record.uid] or nil
    return type(held) == "table" and held.kind ~= nil and held.kind ~= "zombie"
end

-- Where a combat walk to destination goes for the NPC in shell: a place inside their base, B.HOLD (stay where they are:
-- outside and the walk goes further out), or nil (A-Life's walk stands). Combat walks are retreats too (a kite, a
-- back-step, cover): only a walk further out than where they stand is touched, so a step back is never turned toward the
-- zombie, and walking in is left alone. Inside the bounds, a walk out is kept to the edge; already outside, one further
-- out is refused (A-Life holds them, as it does a walk past its own leash; the leash return and the post walk bring them
-- in). Upstairs is left to A-Life (an edge tile there may have no floor).
B.HOLD = {}
function B.bound(shell, destination)
    local tx, ty = J.xy(destination)
    if tx == nil then return nil end
    local record = recordOf(shell)
    local resident = R.residentOf(record)
    local C = R.calm
    if resident == nil or C == nil or type(C.belongs) ~= "function" then return nil end
    local m = record.memory
    local b = type(m.jimmySite) == "table" and m.jimmySite or nil
    if b == nil or tonumber(b.x1) == nil or tonumber(b.y1) == nil or tonumber(b.x2) == nil or tonumber(b.y2) == nil then return nil end
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, sz = J.call(shell, "getZ")
    sx, sy = tonumber(sx), tonumber(sy)
    if sx == nil or sy == nil or not C.belongs(m, sx, sy) then return nil end
    if J.floorOf(sz) > 0 or J.floorOf(destination.z) > 0 then
        B.metrics.upstairs = (B.metrics.upstairs or 0) + 1
        return nil
    end
    local here, there = C.outsideBy(m, sx, sy), C.outsideBy(m, tx, ty)
    if there == nil or there <= 0 or there <= here then
        B.metrics.inside = B.metrics.inside + 1
        return nil
    end
    if peopleFight(record) then
        B.metrics.people = (B.metrics.people or 0) + 1
        return nil
    end
    if R.alarmLead(record) ~= nil then
        B.metrics.muster = B.metrics.muster + 1
        return nil
    end
    if B.targetOnMember(record, resident) then
        B.metrics.onMember = B.metrics.onMember + 1
        return nil
    end
    if here > 0 then
        B.metrics.held = (B.metrics.held or 0) + 1
        return B.HOLD
    end
    B.metrics.kept = B.metrics.kept + 1
    return { x = math.max(b.x1 + 0.5, math.min(b.x2 + 0.5, tx)), y = math.max(b.y1 + 0.5, math.min(b.y2 + 0.5, ty)), z = destination.z }
end

-- Combat.adminBound: A-Life's answer first (nil: they stand still), then ours.
function B.adminBound(original, shell, destination, ...)
    local place = original(shell, destination, ...)
    if place == nil or not J.enabled("residents") then return place end
    local ok, kept = pcall(B.bound, shell, place)
    if ok and kept == B.HOLD then return nil end
    if ok and kept ~= nil then return kept end
    return place
end

-- Once a minute (real): the walks kept inside, and those let out, since the last line. Only when one changed.
function B.report(now)
    now = tonumber(now) or J.nowMs()
    if now < (B.nextLogMs or 0) then return false end
    B.nextLogMs = now + B.logMs
    local last = B.lastLogged or {}
    local m = B.metrics
    local function d(k) return (m[k] or 0) - (last[k] or 0) end
    local kept, held, muster, onMember = d("kept"), d("held"), d("muster"), d("onMember")
    B.lastLogged = { kept = m.kept, held = m.held or 0, muster = m.muster, onMember = m.onMember }
    if kept == 0 and held == 0 and muster == 0 and onMember == 0 then return false end
    J.log(string.format("residents: base edge - kept %d combat walk(s) inside the base this minute (%d in all), held %d outside from going further; let %d out to a muster point and %d to a zombie or raider on one of the base's people",
        kept, m.kept, held, muster, onMember))
    return true
end

-- The wrap, once A-Life's combat is loaded (server Lua: single player, the server, and an MP client once a world starts):
-- from the residents install and again each game minute.
function B.install()
    local combat = J.resolve("ProjectALife.Combat")
    if type(combat) ~= "table" or type(combat.adminBound) ~= "function" then return end
    J.wrap("residents", "ProjectALife.Combat", "adminBound", function(original)
        return function(shell, destination, ...)
            return B.adminBound(original, shell, destination, ...)
        end
    end)
end

return B
