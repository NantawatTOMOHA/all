-- Residents clear bodies out of their base: one off-duty resident at a time walks to a
-- zombie corpse inside the base, picks it up (the body becomes its corpse item: outfit
-- and inventory kept), carries it to the base's body dump (set from the Bases menu) and puts
-- it down there. With no dump set, bodies are left where they are (0.4.5: a player found
-- residents carrying bodies off "even when no dump is designated"; it went 4 tiles outside). NPCs can't play the
-- drag animation, so the body isn't visible while carried. Dead A-Life NPCs are left to
-- A-Life (it tracks and removes them itself). If the worker dies, goes off screen or
-- takes too long, the body is put down where they are - never lost.
-- Everything runs on the server (or in single player). Each step is logged (sent, lifted,
-- put down, or why it stopped, with where they were) so a stuck run can be read back.
-- While nobody is near (every player 40+ tiles from the base and its dump), the work goes on
-- unseen: each game hour, about one body per resident at home (up to tidyMax) is moved from
-- inside the base onto the dump, so the base looks tended when you come back. Only where the
-- map is loaded; nothing is ever burned or buried.
-- A resident on a routine's clean-up duty (Schedule.lua) is the first one sent for a body, and each one
-- adds tidyPerCleaner bodies an hour to the unseen tidying.
-- A dump outside the base is a walk past the fence with no fight to call it off: while a live zombie is within
-- dumpZombieTiles of the way there (the line from the body, or from the carrier, to the dump) nobody is sent, and a
-- carrier puts the body down where they are and goes home (D.dumpUnsafe). Nobody is sent under the base alarm either.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local D = { reach = 2.5, phaseMs = 180000, scanEveryMs = 60000, scanCap = 6000, dumpClear = 3,
    awayTiles = 40, dumpZombieTiles = 10, heldBack = {}, tidyPerResident = 1, tidyPerCleaner = 3, tidyMax = 8, lastTidy = {}, unreachableHours = 6, unreachable = {},
    jobs = {}, nextScan = {}, lastStop = {}, metrics = { moved = 0, dropped = 0, tidied = 0 } }
R.bodies = D

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function B() return J.BaseAreas end

-- Where bodies go: the base's dump, or nil when none is set (then nobody moves them).
function D.dumpOf(base)
    if type(base.dump) == "table" then return base.dump end
    return nil
end

local function cell()
    local ok, c = pcall(getCell)
    return ok and c or nil
end

-- A zombie corpse on this square we may move (not an animal, player, fake or A-Life NPC).
function D.bodyOn(square)
    local ok, list = J.call(square, "getDeadBodys")
    local _, size = J.call(ok and list or nil, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local body = list:get(i)
        local _, animal = J.call(body, "isAnimal")
        local _, player = J.call(body, "isPlayer")
        local _, fake = J.call(body, "isFakeDead")
        local _, data = J.call(body, "getModData")
        local npc = type(data) == "table" and data.ProjectALifeUID ~= nil
        if animal ~= true and player ~= true and fake ~= true and not npc then return body end
    end
    return nil
end

-- The floors to search an area on: a building's (or quarters room's) floors, the grounds' ground floor.
local function floorsOf(area)
    if B().isBuilding(area) then return B().floorsOf(area) end
    return { 0 }
end

-- A body a worker couldn't get to (a locked room, a roof, upstairs with no stairs) is skipped for unreachableHours game
-- hours, or the next scan sent someone straight back to it, for good. The unseen tidying still moves it.
function D.markUnreachable(baseId, spot)
    D.unreachable[baseId] = D.unreachable[baseId] or {}
    D.unreachable[baseId][spot.x .. "," .. spot.y .. "," .. (spot.z or 0)] = J.worldHours()
end

local function unreachable(baseId, x, y, z)
    local marks = D.unreachable[baseId]
    if marks == nil then return false end
    local key = x .. "," .. y .. "," .. z
    local at = marks[key]
    if at == nil then return false end
    local now = J.worldHours()
    if now - at >= D.unreachableHours or now < at then   -- (hours going backwards: a new world)
        marks[key] = nil
        if J.isEmpty(marks) then D.unreachable[baseId] = nil end
        return false
    end
    return true
end

-- The search goes chunk by chunk (R.chunkSize squares a side) over the chunks the base's areas touch on each floor,
-- skipping a chunk that isn't loaded with one look at its first square, and carries on next time where it stopped
-- (D.cursor, per base and floor): a base of 400 x 400 tiles is 2500 chunks a floor, more than one scan's budget, and
-- a scan that always began at the north-west corner only ever saw its first 15 columns. The chunks a base touches are
-- kept until its areas change (D.units).
D.units, D.cursor = {}, {}

-- The base's chunks on floor z, in order (west to east, then north to south): { list = { {cx, cy} }, areas, x1, y1, x2, y2 }.
local function unitsOf(base)
    local areas = B().areasOf(base.id)
    local sig = {}
    for _, a in ipairs(areas) do sig[#sig + 1] = a.id .. ":" .. a.x1 .. "," .. a.y1 .. "," .. a.x2 .. "," .. a.y2 .. ":" .. table.concat(floorsOf(a), ".") end
    local cs = R.chunkSize and R.chunkSize() or 8
    local key = cs .. "|" .. table.concat(sig, ";")
    local kept = D.units[base.id]
    if kept ~= nil and kept.sig == key then return kept end
    kept = { sig = key, cs = cs, floors = {} }
    for _, z in ipairs({ 0, 1, 2 }) do
        local mine, seen, list = {}, {}, {}
        local fx1, fy1, fx2, fy2
        for _, a in ipairs(areas) do
            local here = false
            for _, f in ipairs(floorsOf(a)) do if f == z then here = true end end
            if here then
                mine[#mine + 1] = a
                fx1, fy1 = math.min(fx1 or a.x1, a.x1), math.min(fy1 or a.y1, a.y1)
                fx2, fy2 = math.max(fx2 or a.x2, a.x2), math.max(fy2 or a.y2, a.y2)
                for cx = math.floor(a.x1 / cs), math.floor(a.x2 / cs) do
                    for cy = math.floor(a.y1 / cs), math.floor(a.y2 / cs) do
                        local k = cx * 1000000 + cy
                        if not seen[k] then seen[k] = true list[#list + 1] = { cx, cy } end
                    end
                end
            end
        end
        table.sort(list, function(p, q) return p[1] < q[1] or (p[1] == q[1] and p[2] < q[2]) end)   -- (keys unique: no ties)
        kept.floors[z] = { list = list, areas = mine, x1 = fx1, y1 = fy1, x2 = fx2, y2 = fy2 }
    end
    D.units[base.id] = kept
    D.cursor[base.id] = nil
    return kept
end

local function inAny(areas, x, y)
    for _, a in ipairs(areas) do
        if x >= a.x1 and x <= a.x2 and y >= a.y1 and y <= a.y2 then return true end
    end
    return false
end

-- The first movable body inside the base, away from the dump: the ground floor first, then upstairs in the marked
-- buildings (each floor up to scanCap squares a scan, from where its last scan stopped; a tile two areas share is
-- looked at once). all: bodies marked unreachable too (the unseen tidying). Returns {x, y, z} or nil.
function D.findBody(base, all)
    local c = cell()
    if c == nil then return nil end
    local dump = D.dumpOf(base)
    local units = unitsOf(base)
    local cs = units.cs
    local cursors = D.cursor[base.id] or {}
    D.cursor[base.id] = cursors
    for _, z in ipairs({ 0, 1, 2 }) do
        local fl = units.floors[z]
        local n = #fl.list
        local start = math.min(math.max(1, tonumber(cursors[z]) or 1), math.max(1, n))
        local seen = 0
        for step = 0, n - 1 do
            local i = (start - 1 + step) % n + 1
            local u = fl.list[i]
            local x1, x2 = math.max(u[1] * cs, fl.x1), math.min(u[1] * cs + cs - 1, fl.x2)
            local y1, y2 = math.max(u[2] * cs, fl.y1), math.min(u[2] * cs + cs - 1, fl.y2)
            -- (loaded? a chunk loads whole, so one look at a square of it on the ground floor tells: upstairs has squares
            -- only where something is built)
            local _, probe = J.call(c, "getGridSquare", x1, y1, 0)
            seen = seen + 1
            if probe ~= nil then
                for x = x1, x2 do
                    for y = y1, y2 do
                        if inAny(fl.areas, x, y) then
                            seen = seen + 1
                            if (dump == nil or z ~= (dump.z or 0) or math.abs(x - dump.x) > D.dumpClear or math.abs(y - dump.y) > D.dumpClear)
                                    and (all or not unreachable(base.id, x, y, z)) then
                                local _, square = J.call(c, "getGridSquare", x, y, z)
                                if square ~= nil and D.bodyOn(square) ~= nil then
                                    cursors[z] = i
                                    return { x = x, y = y, z = z }
                                end
                            end
                        end
                    end
                end
            end
            if seen >= D.scanCap then
                cursors[z] = i % n + 1
                break
            end
        end
    end
    return nil
end

-- The floor a resident is on (their shell's, else their record's).
function D.floorOf(record)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[record.uid] or nil
    local _, z = J.call(type(binding) == "table" and binding.shell or nil, "getZ")
    z = tonumber(z) or tonumber(type(record.worldPosition) == "table" and record.worldPosition.z or nil)
    return J.floorOf(z)
end

local function centre(p) return { x = math.floor(p.x) + 0.5, y = math.floor(p.y) + 0.5, z = p.z or 0 } end

-- Point the worker at spot. garrisonPost too (what the mover walks them to), so they set
-- off now rather than on the next walk update, and no bounds hold them inside the base.
local function setTarget(record, spot)
    return actors().update(record.uid, record.revision, function(r)
        local m = r.memory
        if m.jimmyJob == nil then
            m.jimmyPost = type(m.jimmyTarget) == "table" and { x = m.jimmyTarget.x, y = m.jimmyTarget.y, z = m.jimmyTarget.z or 0 } or nil
            m.jimmyPostHold = m.jimmyTargetHold
        end
        m.jimmyJob = true
        m.jimmyTarget = { x = spot.x, y = spot.y, z = spot.z or 0 }
        m.jimmyTargetHold = false
        m.holdPost = false
        m.garrisonPost, m.home, m.garrisonBounds = centre(spot), centre(spot), nil
    end) ~= nil
end

local function release(record)
    if record == nil then return false end
    return actors().update(record.uid, record.revision, function(r)
        local m = r.memory
        if m.jimmyPost then m.jimmyTarget = m.jimmyPost end
        if m.jimmyPostHold ~= nil then m.jimmyTargetHold = m.jimmyPostHold end
        m.jimmyJob, m.jimmyPost, m.jimmyPostHold = nil, nil, nil
    end) ~= nil
end

-- Put a carried body down at (x, y) on floor z (default the ground).
function D.putDown(item, x, y, z)
    local c = cell()
    local _, square = J.call(c, "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    if square == nil or item == nil then return false end
    local rx = type(ZombRandFloat) == "function" and ZombRandFloat(0.2, 0.8) or 0.5
    local ry = type(ZombRandFloat) == "function" and ZombRandFloat(0.2, 0.8) or 0.5
    local ok = J.call(square, "tryAddCorpseToWorld", item, rx, ry)
    return ok
end

-- Close enough to spot, or to the open tile the mover walks them to when spot is blocked
-- (a body in a doorway, a dump on a fence).
local function near(record, spot)
    local x, y = R.livePosition(record)
    if x == nil then return false end
    if D.floorOf(record) ~= math.floor(spot.z or 0) then return false, x, y end   -- (not through the floor)
    local function within(p) return (x - (math.floor(p.x) + 0.5)) ^ 2 + (y - (math.floor(p.y) + 0.5)) ^ 2 <= D.reach * D.reach end
    local mover = R.mover
    local open = mover and type(mover.openSpot) == "function" and mover.openSpot(centre(spot)) or nil
    return within(spot) or (open ~= nil and within(open)), x, y
end

local function where(record, spot)
    local x, y = R.livePosition(record)
    local post = record and record.memory and record.memory.garrisonPost
    return string.format("at %s,%s, headed %d,%d (walking to %s), %s", x and math.floor(x) or "?", y and math.floor(y) or "?",
        spot and spot.x or -1, spot and spot.y or -1, post and string.format("%d,%d", math.floor(post.x), math.floor(post.y)) or "nothing",
        record and record.lifecycle or "gone")
end

-- Give up on a job: a carried body goes down where the worker is (or was).
local function abandon(baseId, job, record, why)
    if job.item ~= nil then
        local x, y, z
        if record then x, y = R.livePosition(record) end
        if x ~= nil then z = D.floorOf(record) else x, y, z = job.body.x, job.body.y, job.body.z end
        if not D.putDown(job.item, x, y, z) then
            -- (no square loaded there, or the game refused it: back where it was lifted, never lost)
            local placed = D.putDown(job.item, job.body.x, job.body.y, job.body.z)
            J.log(string.format("residents: couldn't put a body down at %s,%s; %s", tostring(x and math.floor(x)), tostring(y and math.floor(y)),
                placed and string.format("put back where it was at %d,%d", job.body.x, job.body.y) or "nor where it was: lost"))
        end
        D.metrics.dropped = D.metrics.dropped + 1
    end
    release(record)
    D.jobs[baseId] = nil
    D.lastStop[baseId] = { why = tostring(why), uid = job.uid, atMs = J.nowMs() }   -- (the full test's body step quotes it)
    J.log(string.format("residents: body clearing at %s stopped (%s)", tostring(baseId), tostring(why)))
end

-- A worker: on screen, not on a mission, chasing a zombie, fetching a weapon or felling a tree out past the bounds (both
-- also use jimmyJob);
-- the nearest one on clean-up duty, else the nearest off duty (no guard post).
local function pickWorker(base, spot)
    local best, bestD, cleaner, cleanerD
    local fetching = R.manage and type(R.manage.fetching) == "table" and R.manage.fetching or {}
    for _, r in ipairs(R.residents(base.id)) do
        local m = r.memory
        local felling = R.felling ~= nil and R.felling.errands[r.uid] ~= nil   -- (out felling a tree on their own errand: Felling.lua)
        if r.lifecycle == "active" and m.jimmyMission == nil and m.jimmyAlert == nil and fetching[r.uid] == nil and not felling and not R.alarmed(r)
                and not R.companionAway(r) then
            local x, y = R.livePosition(r)
            if x then
                local d = (x - spot.x) ^ 2 + (y - spot.y) ^ 2
                if R.onDuty and R.onDuty(r) then
                    if cleanerD == nil or d < cleanerD then cleaner, cleanerD = r, d end
                elseif m.jimmyTargetHold ~= true and (bestD == nil or d < bestD) then
                    best, bestD = r, d
                end
            end
        end
    end
    return cleaner or best
end
D.pickWorker = pickWorker

-- Squared distance from (px, py) to the line from a to b.
local function toLine(px, py, a, b)
    local dx, dy = b.x - a.x, b.y - a.y
    local len = dx * dx + dy * dy
    local t = len > 0 and math.max(0, math.min(1, ((px - a.x) * dx + (py - a.y) * dy) / len)) or 0
    local cx, cy = a.x + t * dx, a.y + t * dy
    return (px - cx) ^ 2 + (py - cy) ^ 2
end

-- A walk from `from` to a dump outside the base with a live zombie within dumpZombieTiles of it: how many zombies, else
-- nil (a dump inside the base's bounds never is). zombies: the live list (Sweep's W.liveZombies), read here when not given.
function D.dumpUnsafe(base, from, dump, zombies)
    local b = R.bounds(base.id)
    if type(from) ~= "table" or type(dump) ~= "table" or b == nil then return nil end
    if dump.x >= b.x1 and dump.x <= b.x2 + 1 and dump.y >= b.y1 and dump.y <= b.y2 + 1 then return nil end
    zombies = zombies or (R.sweep ~= nil and R.sweep.liveZombies()) or {}
    local reach, n = D.dumpZombieTiles * D.dumpZombieTiles, 0
    for _, z in ipairs(zombies) do
        if toLine(z.x, z.y, from, dump) <= reach then n = n + 1 end
    end
    return n > 0 and n or nil
end

-- Is every player at least awayTiles from the base's areas and its dump?
function D.nobodyNear(base, dump)
    local b = R.bounds(base.id)
    if b == nil then return false end
    local far = D.awayTiles
    for _, p in ipairs(R.playerPositions and R.playerPositions() or {}) do
        local dx = math.max(b.x1 - p.x, 0, p.x - b.x2)
        local dy = math.max(b.y1 - p.y, 0, p.y - b.y2)
        if dx * dx + dy * dy < far * far then return false end
        if dump and (p.x - dump.x) ^ 2 + (p.y - dump.y) ^ 2 < far * far then return false end
    end
    return true
end

-- Unseen tidying: move up to n bodies from inside the base onto the dump. Returns how many.
function D.tidy(base, hours)
    local dump = D.dumpOf(base)
    if dump == nil or D.jobs[base.id] ~= nil then return 0 end
    local last = D.lastTidy[base.id]
    D.lastTidy[base.id] = hours
    if last == nil or hours - last <= 0 then return 0 end
    local home, cleaners = 0, 0
    for _, r in ipairs(R.residents(base.id)) do
        if type(r.memory) == "table" and r.memory.jimmyMission == nil then
            home = home + 1
            if R.onDuty and R.onDuty(r) then cleaners = cleaners + 1 end
        end
    end
    if home == 0 or not D.nobodyNear(base, dump) then return 0 end
    local c = cell()
    local _, dumpSquare = J.call(c, "getGridSquare", math.floor(dump.x), math.floor(dump.y), dump.z or 0)
    if dumpSquare == nil then return 0 end   -- not loaded: nothing to tidy
    local budget = math.min(D.tidyMax, math.floor((home * D.tidyPerResident + cleaners * D.tidyPerCleaner) * math.min(hours - last, 4)))
    local moved = 0
    for _ = 1, budget do
        local spot = D.findBody(base, true)
        if spot == nil then break end
        local _, square = J.call(c, "getGridSquare", spot.x, spot.y, spot.z or 0)
        local body = D.bodyOn(square)
        local okItem, item = J.call(body, "getItem")
        if not (okItem and item ~= nil and J.call(square, "removeCorpse", body, false)) then break end
        D.putDown(item, dump.x, dump.y, dump.z)
        moved = moved + 1
    end
    if moved > 0 then
        D.metrics.tidied = D.metrics.tidied + moved
        J.log(string.format("residents: while nobody was around, %s moved %d bodies to the dump at %d,%d", base.name or base.id, moved, dump.x, dump.y))
        if R.schedule then R.schedule.noteBodies(base.id, moved) end
    end
    return moved
end

function D.tick(nowMs)
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" then return end
    for _, base in pairs(B().data().bases) do
        if base.siteId ~= nil then
            local job = D.jobs[base.id]
            if job then
                local record = reg.read(job.uid)
                local dump = D.dumpOf(base)
                local cx, cy = nil, nil
                if record ~= nil and job.item ~= nil then cx, cy = R.livePosition(record) end
                local zombies = cx ~= nil and D.dumpUnsafe(base, { x = cx, y = cy }, dump) or nil
                if record == nil or record.lifecycle ~= "active" or record.memory.jimmyAlert or dump == nil then
                    abandon(base.id, job, record, "worker busy or gone")
                elseif zombies ~= nil then
                    abandon(base.id, job, record, string.format("%d zombie(s) on the way to the dump outside the base, %s", zombies, where(record, dump)))
                elseif nowMs - job.since > D.phaseMs then
                    if job.item == nil then D.markUnreachable(base.id, job.body) end
                    abandon(base.id, job, record, "took too long " .. (job.item and "carrying" or "getting there") .. ", "
                        .. where(record, job.item and dump or job.body))
                elseif job.item == nil then
                    local arrived = near(record, job.body)
                    if arrived then
                        local _, square = J.call(cell(), "getGridSquare", job.body.x, job.body.y, job.body.z or 0)
                        local body = D.bodyOn(square)
                        if body == nil then
                            abandon(base.id, job, record, "the body was gone")
                        else
                            local okItem, item = J.call(body, "getItem")
                            if okItem and item ~= nil and J.call(square, "removeCorpse", body, false) then
                                job.item, job.since = item, nowMs
                                local sent = setTarget(record, dump)
                                J.log(string.format("residents: %s lifted a body at %d,%d, off to the dump at %d,%d%s", record.uid,
                                    job.body.x, job.body.y, dump.x, dump.y, sent and "" or " (couldn't update them; retrying)"))
                                job.retarget = not sent
                            else
                                abandon(base.id, job, record, "couldn't lift it")
                            end
                        end
                    end
                else
                    if job.retarget or type(record.memory.jimmyTarget) ~= "table" or record.memory.jimmyTarget.x ~= dump.x
                            or record.memory.jimmyTarget.y ~= dump.y then
                        job.retarget = not setTarget(record, dump)
                    end
                    local arrived, x, y = near(record, dump)
                    if arrived then
                        D.putDown(job.item, dump.x, dump.y, dump.z)
                        job.item = nil
                        release(record)
                        D.jobs[base.id] = nil
                        D.metrics.moved = D.metrics.moved + 1
                        if R.schedule then R.schedule.noteBodies(base.id, 1, record.uid) end
                        J.log(string.format("residents: %s put a body down at the dump (%d,%d)", record.uid, dump.x, dump.y))
                    end
                end
            elseif D.lastTidy[base.id] == nil or J.worldHours() - D.lastTidy[base.id] >= 1 then
                pcall(D.tidy, base, J.worldHours())
            end
            if D.jobs[base.id] == nil and D.dumpOf(base) ~= nil and nowMs >= (D.nextScan[base.id] or 0) then
                D.nextScan[base.id] = nowMs + D.scanEveryMs
                local spot = D.findBody(base)
                local zombies = spot and D.dumpUnsafe(base, spot, D.dumpOf(base)) or nil
                if zombies ~= nil and D.heldBack[base.id] == nil then
                    J.log(string.format("residents: body clearing at %s waits: %d zombie(s) on the way to the dump outside the base (%d,%d)",
                        tostring(base.name or base.id), zombies, D.dumpOf(base).x, D.dumpOf(base).y))
                end
                D.heldBack[base.id] = zombies
                local worker = spot and zombies == nil and pickWorker(base, spot) or nil
                if worker and setTarget(worker, spot) then
                    D.jobs[base.id] = { uid = worker.uid, body = spot, since = nowMs }
                    J.log(string.format("residents: %s sent for a body at %d,%d (%s)", worker.uid, spot.x, spot.y, base.name or base.id))
                end
            end
        end
    end
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() or J.opt("Residents_ClearBodies", true) ~= true then return end
        local ok, err = pcall(D.tick, J.nowMs())
        if not ok then J.log("residents body clearing failed: " .. tostring(err)) end
    end)
end

return D
