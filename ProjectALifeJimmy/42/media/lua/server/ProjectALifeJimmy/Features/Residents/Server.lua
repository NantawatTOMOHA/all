-- Residents (server): invite an allied crew to live at your base.
--   Recruit  right-click near someone > invite their crew to one of your bases. The
--            crew must be allied with you (the faction, or their crew: 50+ points),
--            not fighting, and fit (Base_MaxResidents). Their squad leaves A-Life's
--            ledger and their own records - same people, gear and uid - are retagged
--            as the garrison of a hidden outpost site at the base (preset
--            jimmy_player_base: A-Life never builds or spawns there).
--   Posts    each resident gets a guard post (base.posts, in order); the rest stay in
--            the quarters. Changing posts reassigns them. They walk there on screen;
--            off screen (dormant, no player within 60 of them or the post) they arrive.
--   Dismiss  "send the crew away": they become an ordinary persistent group again and
--            the site is expired (it holds nothing, so nothing in the world changes).
--   Death    when the last resident dies A-Life expires the site; the base forgets it.
-- Everything runs on the server (or in single player).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/NpcHits"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Beds"
require "ProjectALifeJimmy/Features/Residents/CompanionAway"
local J = ProjectALifeJimmy
local R = J.Residents

R.allyGroupPoints = 50
R.arriveClear = 60          -- off-screen arrival: no player this close to the resident or the post
R.arriveFrom = 30           -- only residents this far from their post are moved
R.pendingMs = 5 * 60 * 1000 -- retry a conversion A-Life was busy with for this long
R.pending = R.pending or {}
R.postsDirty = R.postsDirty or {}
R.server = { recruited = 0, converted = 0, arrived = 0, dismissed = 0, refused = 0, blockedSpawns = 0 }

local function registry() return ProjectALife and ProjectALife.OutpostRegistry end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function B() return J.BaseAreas end

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 6 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

-- A notice to the player: a text key (translated in their language) with its arguments, or
-- plain text for raw debug reasons.
local function say(player, text, ...)
    if type(text) == "string" and string.sub(text, 1, 9) == "IGUI_ALJ_" then
        R.lastSay = J.t(text, ...)
        return J.notice(player, text, ...)
    end
    R.lastSay = text
    if J.isMultiplayer() then J.reply(player, "notice", { text = text })
    else J.call(player, "setHaloNote", text, 200, 220, 120, 300) end
end

-- Base geometry --------------------------------------------------------------

function R.bounds(baseId)
    local b
    for _, a in ipairs(B().areasOf(baseId)) do
        if b == nil then b = { x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2, z = 0 }
        else b.x1, b.y1, b.x2, b.y2 = math.min(b.x1, a.x1), math.min(b.y1, a.y1), math.max(b.x2, a.x2), math.max(b.y2, a.y2) end
    end
    return b
end

-- Where the crew lives: the first quarters area, else the base's middle.
function R.home(baseId)
    for _, a in ipairs(B().areasOf(baseId)) do
        if a.role == "quarters" then return math.floor((a.x1 + a.x2) / 2), math.floor((a.y1 + a.y2) / 2), a end
    end
    local b = R.bounds(baseId)
    if b == nil then return nil end
    return math.floor((b.x1 + b.x2) / 2), math.floor((b.y1 + b.y2) / 2), nil
end

-- The k-th resting spot (from 0): a tile around the middle of their room (a quarters area), else the quarters'.
function R.restSpot(base, k, room)
    local hx, hy, area
    if type(room) == "table" and tonumber(room.x1) and tonumber(room.x2) and tonumber(room.y1) and tonumber(room.y2) then
        hx, hy, area = math.floor((room.x1 + room.x2) / 2), math.floor((room.y1 + room.y2) / 2), room
    else
        hx, hy, area = R.home(base.id)
    end
    if hx == nil then return nil end
    local x, y = hx + (k % 3) - 1, hy + math.floor(k / 3) % 3 - 1
    if area then x, y = math.max(area.x1, math.min(area.x2, x)), math.max(area.y1, math.min(area.y2, y)) end
    return { x = x, y = y, z = area and area.roomId ~= nil and math.floor(tonumber(area.z) or 0) or 0 }   -- a quarters room is on its floor
end

-- ---------------------------------------------------------------- resting spots and shifts
-- Off duty, residents spread out over the quarters' rooms (one room each before doubling up),
-- on free floor, away from bodies and guard posts; at night beside the beds. Each keeps the same
-- tile (from their uid) until something changes. Candidates are rebuilt every half game hour, and
-- only where the quarters are loaded (else the old spot around the middle). Sandbox Residents_RestSpots.
R.rest = { bodyClear = 2, cache = {}, rebuildHours = 0.5 }

function R.night(hour)
    if hour == nil then
        local okTime, gameTime = pcall(getGameTime)
        local _, h = J.call(okTime and gameTime or nil, "getHour")
        hour = tonumber(h)
    end
    return hour ~= nil and (hour >= 22 or hour < 6)
end

local function freeFloor(sq)
    if sq == nil then return false end
    local _, floor = J.call(sq, "TreatAsSolidFloor")
    local _, free = J.call(sq, "isFree", false)
    return floor == true and free == true
end
R.freeFloor = freeFloor
-- A tile to rest on: free floor that isn't a farm plot (a plant or plowed ground, J.hasPlant: their body would trample it).
-- (Not for a snap or a leg's end: a resident stuck in a field must still be got out of it.)
local function restFloor(sq) return freeFloor(sq) and not J.hasPlant(sq) end
R.restFloor = restFloor   -- (the day plan's outdoor tiles: DayPlan.lua)

-- { rooms = { {tiles}, ... }, beds = { tiles } } for a base (only_area: just that quarters area - a
-- resident's own room), or nil when not loaded.
-- Only tiles inside a room: a whole-building quarters area is the building's outline on three floors, which takes in
-- the yard in an L-shaped house's corner, the porch, and one row past the east and south walls (the game's outline ends
-- one past its last tile). Those used to be a "room" of their own (called "none", sorted last), so the resident whose
-- turn fell on it rested outdoors; and a bed's four side tiles counted whatever lay between, so a bed against a wall
-- gave the tile on its far side - outdoors, or the next room. A bed-side tile is now one in the bed's own room.
-- A quarters area dragged out (area.drawn: a tent camp, a building you built) takes its tiles outdoors too: they're one
-- "room" of their own per area ("out:<area id>"), and a bed outdoors (a tent, a sleeping bag) has its sides there.
function R.restCandidates(base, hours, onlyArea)
    hours = hours or J.worldHours()
    local cacheKey = base.id .. (onlyArea and (":" .. onlyArea.id) or "")
    local cached = R.rest.cache[cacheKey]
    if cached and hours - cached.at < R.rest.rebuildHours then return cached.value end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local posts = {}
    for _, p in ipairs(base.posts or {}) do posts[math.floor(p.x) .. "," .. math.floor(p.y) .. "," .. math.floor(p.z or 0)] = true end
    local byRoom, roomOrder, beds, bodies, loaded = {}, {}, {}, {}, false
    local quarters = onlyArea and { onlyArea } or B().quartersOf(base.id)
    local inside, open = {}, {}   -- tiles of these areas (a room: only its own); open: those of a dragged-out area (its id)
    for _, a in ipairs(quarters) do
        for _, z in ipairs(B().floorsOf(a)) do
            for x = a.x1, a.x2 do
                for y = a.y1, a.y2 do
                    local sq = B().tileIn(a, cell, x, y, z)
                    if sq ~= nil then
                        inside[x .. "," .. y .. "," .. z] = true
                        if a.drawn == true and open[x .. "," .. y .. "," .. z] == nil then open[x .. "," .. y .. "," .. z] = "out:" .. tostring(a.id) end
                        loaded = true
                        local _, list = J.call(sq, "getDeadBodys")
                        local _, n = J.call(list, "size")
                        if (tonumber(n) or 0) > 0 then bodies[#bodies + 1] = { x = x, y = y, z = z } end
                    end
                end
            end
        end
    end
    if not loaded then return nil end
    local function nearBody(x, y, z)
        for _, b in ipairs(bodies) do
            if b.z == z and math.abs(b.x - x) <= R.rest.bodyClear and math.abs(b.y - y) <= R.rest.bodyClear then return true end
        end
        return false
    end
    local seen = {}
    -- bedRoom: for a bed-side tile, the room the bed is in
    local function consider(x, y, z, bedRoom)
        local key = x .. "," .. y .. "," .. z
        if not inside[key] or posts[key] or nearBody(x, y, z) then return end
        local _, sq = J.call(cell, "getGridSquare", x, y, z)
        if not restFloor(sq) then return end
        local room = J.roomKey(sq) or open[key]
        if room == nil then return end
        local tile = { x = x, y = y, z = z }
        if bedRoom ~= nil then
            if room == bedRoom and not seen["b" .. key] then seen["b" .. key] = true beds[#beds + 1] = tile end
            return
        end
        if seen[key] then return end
        seen[key] = true
        if byRoom[room] == nil then byRoom[room] = {} roomOrder[#roomOrder + 1] = room end
        table.insert(byRoom[room], tile)
    end
    for _, a in ipairs(quarters) do
        for _, z in ipairs(B().floorsOf(a)) do
            for x = a.x1, a.x2 do
                for y = a.y1, a.y2 do
                    consider(x, y, z, nil)
                    local sq = B().tileIn(a, cell, x, y, z)
                    local bedRoom = sq ~= nil and (J.roomKey(sq) or open[x .. "," .. y .. "," .. z]) or nil
                    local _, objects = J.call(sq, "getObjects")
                    local _, size = J.call(objects, "size")
                    for i = 0, (tonumber(size) or 0) - 1 do
                        if bedRoom ~= nil and R.bedPlaces(objects:get(i)) > 0 then
                            for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do consider(x + d[1], y + d[2], z, bedRoom) end
                        end
                    end
                end
            end
        end
    end
    table.sort(roomOrder)
    local rooms = {}
    for _, r in ipairs(roomOrder) do rooms[#rooms + 1] = byRoom[r] end
    local value = (#rooms > 0 or #beds > 0) and { rooms = rooms, beds = beds } or nil
    R.rest.cache[cacheKey] = { at = hours, value = value }
    return value
end

-- The k-th resting resident's spot (k from 0, in index order; with a room, their order in that room).
-- A resident with a room rests and sleeps only there (at night: beside a bed in it, if it has any).
-- In a block of their day (memory.jimmyDay: a clock watch's sleep window, Shifts.lua, or with the day plan on any block,
-- DayPlan.lua), its spot: before the Residents_RestSpots check, so a half-hourly re-layout never moves a sleeper.
function R.restSpotFor(base, record, k, night, room)
    local day = R.liveDay(record)
    if day ~= nil and type(day.spot) == "table" and tonumber(day.spot.x) and tonumber(day.spot.y) then
        return { x = day.spot.x, y = day.spot.y, z = tonumber(day.spot.z) or 0 }
    end
    if J.opt("Residents_RestSpots", true) ~= true then return R.restSpot(base, k, room) end
    local c = R.restCandidates(base, nil, room)
    if c == nil then return R.restSpot(base, k, room) end
    local seed = math.floor(J.hash01(tostring(record and record.uid or k)) * 997)
    if night and R.bedSideTiles ~= nil then   -- (beside their own bed first: BedAssign.lua)
        local own = R.bedSideTiles(record, c.beds)
        if #own > 0 then return own[1] end
    end
    if night and #c.beds > 0 and (room ~= nil or #c.beds > k) then return c.beds[(k + seed) % #c.beds + 1] end
    if #c.rooms == 0 then return R.restSpot(base, k, room) end
    local room = c.rooms[k % #c.rooms + 1]
    return room[(math.floor(k / #c.rooms) + seed) % #room + 1]
end

-- How tired a resident is (Needs' fatigue; 0 when that's switched off).
function R.fatigueOf(record)
    if not J.enabled("needs") or J.opt("Needs_Fatigue", true) ~= true then return 0 end
    local needs = type(record.memory) == "table" and record.memory.jimmyNeeds or nil
    return type(needs) == "table" and tonumber(needs.fatigue) or 0
end

-- One of a resident's needs (Needs' memory.jimmyNeeds, read as fatigue is: hunger, thirst, stress), 0 when Needs or that
-- need is switched off (the sandbox options: reading them isn't calling that feature).
R.needOptions = { hunger = "Needs_Hunger", thirst = "Needs_Thirst", fatigue = "Needs_Fatigue", stress = "Needs_Stress" }
function R.needOf(record, kind)
    local option = R.needOptions[kind]
    if option == nil or not J.enabled("needs") or J.opt(option, true) ~= true then return 0 end
    local needs = type(record) == "table" and type(record.memory) == "table" and record.memory.jimmyNeeds or nil
    return type(needs) == "table" and tonumber(needs[kind]) or 0
end

-- Shift order for the unpinned posts: fresh guards keep their post, a rested (40 or less) off-duty
-- resident relieves a tired (70+) guard, then everyone else in arrival order. Sandbox Residents_Shifts.
R.shift = { tired = 70, rested = 40 }
function R.shiftOrder(list)
    if J.opt("Residents_Shifts", true) ~= true then return list end
    local function group(r)
        local guarding = type(r.memory) == "table" and r.memory.jimmyTargetHold == true
        local f = R.fatigueOf(r)
        if guarding and f < R.shift.tired then return 1 end
        if not guarding and f <= R.shift.rested then return 2 end
        if guarding then return 3 end
        return 4
    end
    local out = {}
    for i, r in ipairs(list) do out[i] = { r = r, g = group(r), i = i, f = R.fatigueOf(r) } end
    table.sort(out, function(a, b)
        if a.g ~= b.g then return a.g < b.g end
        if a.g == 2 and a.f ~= b.f then return a.f < b.f end
        return a.i < b.i
    end)
    local sorted = {}
    for i, e in ipairs(out) do sorted[i] = e.r end
    return sorted
end

-- The spot for the index-th resident: a guard post, else a tile around the quarters' middle.
function R.spotFor(base, index)
    local post = base.posts and base.posts[index]
    if post then return { x = post.x, y = post.y, z = post.z or 0 }, true end
    local spot = R.restSpot(base, index - #(base.posts or {}) - 1)
    return spot, false
end

-- Off guard duty: training, or a job (see Manage.lua). On the schedule (docs/schedule.md §2.4) it is "in this shift": their
-- kind now is Work or Train (Roster.kindNow; the base from their record). base: theirs, when the caller has it.
function R.offDuty(record, base)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if m == nil then return false end
    local Ro = R.roster
    if Ro ~= nil then
        local res = m.jimmyResident
        base = base or (type(res) == "table" and B().base(res.baseId)) or nil
        if base ~= nil and R.scheduleOn(base) then
            local k = Ro.kindNow(record, base)
            return k == "work" or k == "train"
        end
    end
    return type(m.jimmyTraining) == "table" or (type(m.jimmyResident) == "table" and m.jimmyResident.job ~= nil)
end

-- On a routine's clean-up duty (Schedule.lua): at their own base, until it's over. The duty names its base,
-- so it doesn't follow someone moved to another base (a move keeps the rest of jimmyResident).
function R.onDuty(record)
    local r = R.residentOf(record)
    local d = r and r.duty
    return type(d) == "table" and d.baseId == r.baseId and J.worldHours() < (tonumber(d.untilH) or 0)
end

-- On an errand something still runs: carrying a body (Bodies) or fetching a weapon (Manage). A jimmyJob left
-- over from before a restart doesn't count.
function R.onErrand(record, baseId)
    local job = R.bodies and R.bodies.jobs and R.bodies.jobs[baseId]
    return (job ~= nil and job.uid == record.uid) or (R.manage ~= nil and type(R.manage.fetching) == "table" and R.manage.fetching[record.uid] ~= nil)
end

-- A job flag (jimmyJob: fetching a weapon, carrying a body) with no job behind it. Jobs live in memory, so a restart
-- dropped them and left the flag, which kept a resident from wandering, fetching a weapon and staying inside the base's
-- bounds for good. Once orphaned for R.staleJobMs they're sent back to their spot (a job and its flag are set together, so
-- the wait is only a margin). Server or single player: the server's flags are only set by its own jobs.
R.staleJobMs, R.staleJobs = 120000, {}
function R.sweepJob(record, baseId, nowMs)
    -- (a woodcutter felling a tree out past the bounds holds one too: Felling.lua's own, not an R.onErrand errand)
    local felling = R.felling ~= nil and R.felling.errands[record.uid] ~= nil
    if type(record.memory) ~= "table" or record.memory.jimmyJob == nil or not J.isAuthority() or R.onErrand(record, baseId) or felling then
        R.staleJobs[record.uid] = nil
        return false
    end
    local since = R.staleJobs[record.uid]
    if since == nil then R.staleJobs[record.uid] = nowMs return false end
    if nowMs - since < R.staleJobMs then return false end
    local done = actors().update(record.uid, record.revision, function(r)
        local m = r.memory
        if m.jimmyPost then m.jimmyTarget = m.jimmyPost end
        if m.jimmyPostHold ~= nil then m.jimmyTargetHold = m.jimmyPostHold end
        m.jimmyJob, m.jimmyPost, m.jimmyPostHold = nil, nil, nil
    end) ~= nil
    if done then
        R.staleJobs[record.uid] = nil
        J.log(string.format("residents: %s (%s) had a job flag with no job behind it (from before a restart?): back to their spot",
            J.nameOf(record, record.uid), tostring(record.uid)))
    end
    return done
end

-- A mission on a resident's record that no mission runs: its entry is gone (their old base emptied after a move, a write
-- lost to A-Life's), it no longer lists them, or it is another base's. Everything reads them as away (not at home, no
-- schedule, no layout, no orders, no calm) and Call back found nothing to end, so they stood at the last spot it gave them
-- for good. Once stale for R.staleJobMs (a mission and its entry are written together, so the wait is only a margin) it
-- comes off, and their base is laid out again. Server or single player.
R.staleMissions = {}
function R.sweepMission(record, baseId, nowMs)
    local mission = type(record.memory) == "table" and record.memory.jimmyMission or nil
    local Ms = R.missions
    if type(mission) ~= "table" or not J.isAuthority() or Ms == nil or type(Ms.data) ~= "function" then
        R.staleMissions[record.uid] = nil
        return false
    end
    local m = Ms.data().list[mission.id]
    local listed = false
    for _, uid in ipairs(type(m) == "table" and m.members or {}) do if uid == record.uid then listed = true end end
    if listed and m.baseId == baseId then
        R.staleMissions[record.uid] = nil
        return false
    end
    local since = R.staleMissions[record.uid]
    if since == nil or since.id ~= mission.id then R.staleMissions[record.uid] = { id = mission.id, atMs = nowMs } return false end
    if nowMs - since.atMs < R.staleJobMs then return false end
    if type(m) == "table" and listed then   -- (another base's mission: they live here now)
        local kept = {}
        for _, uid in ipairs(m.members) do if uid ~= record.uid then kept[#kept + 1] = uid end end
        m.members = kept
        if #kept == 0 and #(m.snapshots or {}) == 0 then
            Ms.data().list[m.id] = nil
            J.log(string.format("residents: %s ended: its last one, %s, lives at %s now", tostring(m.id), tostring(record.uid), tostring(baseId)))
        end
    end
    if Ms.clearMember(record.uid, mission.id) == false then return false end
    R.staleMissions[record.uid] = nil
    R.postsDirty[baseId] = true
    J.log(string.format("residents: %s (%s) was still on %s, which %s: back to their spot", J.nameOf(record, record.uid),
        tostring(record.uid), tostring(mission.id), m == nil and "is over" or (listed and "is another base's" or "no longer has them")))
    return true
end

-- Works by the materials store: a job and no training (tiredness mode); on the schedule, a Work shift now (kinds: Roster.kinds).
local function worker(record, kinds)
    if kinds ~= nil then return kinds[record.uid] ~= nil and kinds[record.uid].k == "work" end
    local m = type(record.memory) == "table" and record.memory or nil
    return m ~= nil and type(m.jimmyResident) == "table" and m.jimmyResident.job ~= nil and type(m.jimmyTraining) ~= "table"
end

-- The job a worker works now: their Work cell's on the schedule (kinds: Roster.kinds), else their job (tiredness mode).
function R.workJob(record, kinds)
    if kinds ~= nil then
        local e = kinds[record.uid]
        return e ~= nil and type(e.cell) == "table" and e.cell.job or nil
    end
    local m = type(record.memory) == "table" and record.memory or nil
    return m ~= nil and type(m.jimmyResident) == "table" and m.jimmyResident.job or nil
end

-- The store tile a job is worked by ({ x, y, z }): its own kind's first tile (job.at: the quartermaster's drop box), else
-- a materials store, as every job before; nil when the base has none. With several materials stores, the one with the
-- fewest workers placed so far (workingAt: "x,y,z" -> workers, the layout's count), so a crew spreads over them.
function R.workStore(base, job, workingAt)
    local M = R.manage
    local def = M and job ~= nil and M.jobs[job] or nil
    if def ~= nil and def.at ~= nil then
        local st = B().storesOf(base, def.at)[1]
        return st and { x = st.x, y = st.y, z = st.z or 0 } or nil
    end
    local best, fewest
    for _, st in ipairs(B().materialStores(base)) do
        local n = type(workingAt) == "table" and workingAt[st.x .. "," .. st.y .. "," .. (st.z or 0)] or 0
        if fewest == nil or n < fewest then best, fewest = st, n end
    end
    return best and { x = best.x, y = best.y, z = best.z or 0 } or nil
end

-- The index of the post at tile p (x, y, z; floored), or nil.
function R.postIndexAt(base, p)
    if type(p) ~= "table" or tonumber(p.x) == nil or tonumber(p.y) == nil then return nil end
    local x, y, z = math.floor(p.x), math.floor(p.y), math.floor(tonumber(p.z) or 0)
    for i, post in ipairs(type(base) == "table" and base.posts or {}) do
        if post.x == x and post.y == y and (post.z or 0) == z then return i end
    end
    return nil
end

-- The post a resident holds now (their target is that post, held; on an errand, the spot the errand gives back), or nil.
function R.heldPost(base, record)
    local m = type(record.memory) == "table" and record.memory or {}
    local spot, hold = m.jimmyTarget, m.jimmyTargetHold
    if m.jimmyPost ~= nil then spot, hold = m.jimmyPost, m.jimmyPostHold end
    if hold ~= true then return nil end
    return R.postIndexAt(base, spot)
end

-- Guards (in order) take the first #guards free posts in list order (post 1 first: a short crew leaves the last ones
-- empty); a guard already on one of those posts keeps it, so nobody swaps posts when the crew changes (the index fill
-- shuffled them). Guards past the free posts get none. Returns uid -> post index.
function R.fillPosts(base, taken, guards)
    local posts = base.posts or {}
    local free = {}
    for i = 1, #posts do if not taken[i] then free[#free + 1] = i end end
    local n = math.min(#guards, #free)
    local wanted, used, got = {}, {}, {}
    for k = 1, n do wanted[free[k]] = true end
    for k = 1, n do
        local i = R.heldPost(base, guards[k])
        if i and wanted[i] and not used[i] then got[guards[k].uid], used[i] = i, true end
    end
    local nextK = 1
    for k = 1, n do
        local r = guards[k]
        if got[r.uid] == nil then
            while used[free[nextK]] do nextK = nextK + 1 end
            got[r.uid], used[free[nextK]] = free[nextK], true
        end
    end
    return got
end

-- Clock watches' order for R.fillPosts: whoever holds one of the free posts first, then the rest, each in arrival order
-- (two passes: Kahlua's table.sort doesn't keep equal items in order). fillPosts lets only the first #free keep a post,
-- so in plain arrival order someone back from a mission or a duty took the post from the guard standing it, mid-watch
-- and with no hand-over. (Tiredness shifts use R.shiftOrder, which puts fresh guards first.)
function R.holdersFirst(base, taken, list)
    local out, rest = {}, {}
    for _, r in ipairs(list) do
        local i = R.heldPost(base, r)
        if i and not taken[i] then out[#out + 1] = r else rest[#rest + 1] = r end
    end
    for _, r in ipairs(rest) do out[#out + 1] = r end
    return out
end

-- Resident traders (Residents/TraderShop.lua): on duty they stand at the stall. On the schedule that's their Guard and Free
-- shifts (the assigner leaves them out, so with no row of their own it is the day and evening, Sleep at night); by
-- tiredness it's the daytime (06-22). Never under the base alarm (then they're residents like any other), on clean-up duty,
-- an errand, a mission or in training, and a trader with a job (by tiredness) works it.
function R.tradesNow(base, record, kind, scheduled)
    if R.traderOf(record) == nil then return false end
    local m = record.memory
    if R.alarmed(record) or R.onDuty(record) or R.onErrand(record, base.id) then return false end
    if m.jimmyMission ~= nil or type(m.jimmyTraining) == "table" then return false end
    if scheduled then return kind == "guard" or kind == "free" end
    if R.residentOf(record).job ~= nil then return false end
    return not R.night()
end

-- The k-th trader's place at the stall (from 0): beside the base's Trade goods store, else around the middle of the Main
-- building, else of the quarters.
R.stallOffsets = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 }, { 1, 1 }, { -1, 1 } }
function R.stallSpot(base, k)
    k = math.max(0, math.floor(tonumber(k) or 0))
    local st = B().storesOf(base, "trade")[1]
    if st ~= nil then
        local o = R.stallOffsets[(k % #R.stallOffsets) + 1]
        return { x = st.x + o[1], y = st.y + o[2], z = st.z or 0 }
    end
    for _, a in ipairs(B().areasOf(base.id)) do
        if a.role == "main" then return R.restSpot(base, k, a) end
    end
    return R.restSpot(base, k)
end

-- Where everyone stands. Residents pinned to a post that still exists get it; the rest fill the free posts (R.fillPosts),
-- then rest about the quarters. Anyone off duty (or on clean-up duty) rests.
-- Tiredness shifts (R.shiftOrder) pick who guards. On the schedule (Shifts.lua, the base's shift mode; docs/schedule.md
-- §2.4, §2.6, §2.8) each resident's kind for the slot is Roster.kinds': a hand-over's outgoing guard stays on the post
-- and the relief beside it, a Guard cell naming a post takes it (level 1) - unless, live, a stand-in holds it (an any-post
-- guard or a cover's holder; never someone named for a post, and not one who gave the post up at a swap this shift):
-- then the stand-in keeps it until Sh.namedTick has written them a hand-over, and the named guard rests meanwhile - a
-- guard staying on (overtime) or relieving early keeps the post (a cover), the shift's any-post guards fill the rest
-- (level 3; whoever stands one of those posts first: R.holdersFirst), Work shifts stand by the materials store, and
-- everyone else rests, a Sleep shift beside a bed. opts.plan: the roster alone (no hand-overs, no covers, no stand-ins);
-- opts.slot: that shift's plan instead of the one on. A sleeper rests where their sleep block says (R.restSpotFor); live,
-- a guard whose way off a post had no waiting tile rests where the hand-over moved them for the slot (Sh.restAtFor).
-- residents: records (in arrival order). Returns uid -> { spot, hasPost, now (their kind on the schedule; nil otherwise) }.
function R.layout(base, residents, opts)
    local posts = base.posts or {}
    local taken, out = {}, {}
    local Sh, Ro = R.shifts, R.roster
    local st = Sh ~= nil and Sh.on(base) and Sh.current(base) or nil
    local plan = type(opts) == "table" and opts.plan == true
    local live = st ~= nil and not plan
    local kinds, named, any
    if st ~= nil and Ro ~= nil then named, any, kinds = Ro.guards(base, residents, { plan = plan, slot = type(opts) == "table" and opts.slot or nil }) end
    if live then Sh.placeHandovers(base, residents, st, taken, out) end
    -- A resident trader on duty stands at the stall instead of a post (R.tradesNow; their post is left to the others).
    local stalls = 0
    for _, r in ipairs(residents) do
        if out[r.uid] == nil and R.tradesNow(base, r, kinds and kinds[r.uid] and kinds[r.uid].k or nil, kinds ~= nil) then
            local spot = R.stallSpot(base, stalls)
            if spot ~= nil then
                out[r.uid] = { spot = spot, hasPost = false, trade = true }
                stalls = stalls + 1
            end
        end
    end
    if kinds ~= nil then
        -- level 1: named posts. Live, a stand-in on the post keeps it for now (Sh.namedTick writes the hand-over).
        local holders = {}
        if live then
            for _, r in ipairs(residents) do
                local i = R.heldPost(base, r)
                local e = kinds[r.uid]
                -- (a stand-in: an any-post guard or a cover's holder - never someone named for a post, who takes their own at once)
                if i and holders[i] == nil and e ~= nil and e.k == "guard" and e.post == nil and not Sh.yielded(st, r.uid) then holders[i] = r end
            end
        end
        for i, r in pairs(named) do
            -- (live, someone under an order neither takes nor holds their post: whoever else stands it this minute - a cover,
            -- a second guard named for it, an any-post guard - fills it, and it is theirs again the minute the order ends)
            if out[r.uid] == nil and not taken[i] and not (live and Sh.underOrders(r)) then
                local holder = holders[i]
                if holder ~= nil and holder.uid ~= r.uid then
                    out[r.uid] = false   -- (rests this minute: the stand-in has the post until their hand-over)
                else
                    taken[i] = true
                    out[r.uid] = { spot = { x = posts[i].x, y = posts[i].y, z = posts[i].z or 0 }, hasPost = true }
                end
            end
        end
    else
        for _, r in ipairs(residents) do
            local pin = R.residentOf(r) and R.residentOf(r).post
            local i = out[r.uid] == nil and type(pin) == "table" and not R.offDuty(r, base) and not R.onDuty(r) and R.postIndexAt(base, pin) or nil
            if i and not taken[i] then
                taken[i] = true
                out[r.uid] = { spot = { x = posts[i].x, y = posts[i].y, z = posts[i].z or 0 }, hasPost = true }
            end
        end
    end
    if live then Sh.placeCovers(base, residents, st, taken, out) end
    local rest, workingAt = 0, {}
    for _, r in ipairs(residents) do
        local job, store
        if out[r.uid] == nil and worker(r, kinds) and not R.onDuty(r) then
            job = R.workJob(r, kinds)
            store = R.workStore(base, job, workingAt)
        end
        if store then   -- workers work by their job's store (the materials store; the drop box)
            local at = store.x .. "," .. store.y .. "," .. (store.z or 0)
            local working = workingAt[at] or 0
            out[r.uid] = { spot = { x = store.x + 1 + working % 2, y = store.y + math.floor(working / 2) % 3, z = store.z or 0 }, hasPost = false }
            if R.workActsOn() then   -- (their job, and the work they face: the work block's, WorkActs.lua)
                out[r.uid].work, out[r.uid].face = job, { x = store.x, y = store.y, z = store.z or 0 }
                local st = R.stations and R.stations.get(base, r.uid, job) or nil   -- (their own station: Stations.lua)
                if st ~= nil then
                    out[r.uid].spot, out[r.uid].face = { x = st.stand.x, y = st.stand.y, z = st.stand.z or 0 }, st.face
                    out[r.uid].task = st.task   -- (a felling's phase: the act the work block plays, Felling.lua)
                    working = working - 1   -- (no tile by the store taken)
                end
            end
            workingAt[at] = working + 1
        end
    end
    local night = R.night()
    local guards, resting = {}, {}
    if kinds ~= nil then
        -- level 3: the shift's any-post guards (a second person naming a taken post among them); the rest rest
        local pool = {}
        for _, r in ipairs(any) do if out[r.uid] == nil then pool[#pool + 1] = r end end
        guards = R.holdersFirst(base, taken, pool)
        local isGuard = {}
        for _, r in ipairs(guards) do isGuard[r.uid] = true end
        for _, r in ipairs(residents) do
            if out[r.uid] == false then out[r.uid] = nil end
            if out[r.uid] == nil and not isGuard[r.uid] then resting[#resting + 1] = r end
        end
    else
        local unplaced = {}
        for _, r in ipairs(residents) do if out[r.uid] == nil then unplaced[#unplaced + 1] = r end end
        for _, r in ipairs(R.shiftOrder(unplaced)) do
            -- (clean-up duty: they rest, and carry bodies)
            if not R.offDuty(r, base) and not R.onDuty(r) then guards[#guards + 1] = r else resting[#resting + 1] = r end
        end
    end
    local got = R.fillPosts(base, taken, guards)
    for _, r in ipairs(guards) do
        local i = got[r.uid]
        if i then
            taken[i] = true
            out[r.uid] = { spot = { x = posts[i].x, y = posts[i].y, z = posts[i].z or 0 }, hasPost = true }
        else
            resting[#resting + 1] = r
        end
    end
    table.sort(resting, function(a, b) return (tonumber(R.residentOf(a).index) or 0) < (tonumber(R.residentOf(b).index) or 0) end)
    local byRoom = {}
    for _, r in ipairs(resting) do
        local room = R.roomOf(base, r)
        local key = room and room.id or "_"
        local k = byRoom[key] or 0
        byRoom[key] = k + 1
        -- (asleep: a Sleep shift on the schedule, beside a bed; in tiredness mode the night)
        local asleep = kinds ~= nil and kinds[r.uid].k == "sleep" or (kinds == nil and night)
        -- (live, a rest spot the hand-over moved off a post's way for the slot, Sh.restAside - after a block's own spot)
        local held = live and Sh.restAtFor ~= nil and Sh.restAtFor(st, r.uid) or nil
        local day = held ~= nil and R.liveDay(r) or nil
        if day ~= nil and type(day.spot) == "table" and tonumber(day.spot.x) then held = nil end
        out[r.uid] = { spot = held or R.restSpotFor(base, r, room and k or rest, asleep, room) or R.restSpot(base, rest), hasPost = false }
        rest = rest + 1
    end
    if kinds ~= nil then
        for _, r in ipairs(residents) do if out[r.uid] ~= nil then out[r.uid].now = kinds[r.uid].k end end
    end
    if live and type(Sh.markClearing) == "function" then Sh.markClearing(base, st, out) end   -- (a relief waiting aside for the guard to pass)
    R.markAside(base, residents, out)
    return out
end

-- A rest spot right beside a post in its room (a pocket behind it: Sh.restAside's second pass, or a bed side the room's
-- candidates gave) gets aside = the post's tile ("x,y,z"): the mover has them there only on their own tile, by an exact
-- walk, and never standing on the post (a resting resident is otherwise there within M.arrive, 1.0, of the spot: on the
-- post's own tile, where the relief could never step on). The post's holder gets relieves = every such resident, in
-- residents' order, separated by spaces (M.named): after their walk they stop up to M.legTolerance short, 0.7 from the
-- post's centre, inside M.tileTaken's margin, so they count against the post only standing on it. Only one of them named,
-- whoever else stood in the pocket (rest spots aren't exclusive: two residents' bed sides, or the outgoing guard's own spot
-- with someone listed before them on the strip beside it) kept the relief a tile short.
function R.markAside(base, residents, out)
    local M, posts = R.mover, base.posts or {}
    if #posts == 0 then return end
    local holder = {}
    for _, r in ipairs(residents) do
        local p = out[r.uid]
        local i = type(p) == "table" and p.hasPost and R.postIndexAt(base, p.spot) or nil
        if i and holder[i] == nil then holder[i] = r.uid end
    end
    for _, r in ipairs(residents) do
        local p = out[r.uid]
        if type(p) == "table" and not p.hasPost and type(p.spot) == "table" and tonumber(p.spot.x) ~= nil then
            local sx, sy, sz = math.floor(p.spot.x), math.floor(p.spot.y), math.floor(tonumber(p.spot.z) or 0)
            for i, post in ipairs(posts) do
                local px, py, pz = math.floor(post.x), math.floor(post.y), math.floor(tonumber(post.z) or 0)
                if p.aside == nil and pz == sz and math.abs(sx - px) <= 1 and math.abs(sy - py) <= 1 and not (sx == px and sy == py)
                        and (M == nil or M.sameRoom({ x = px, y = py, z = pz }, { x = sx, y = sy, z = sz })) then
                    p.aside = px .. "," .. py .. "," .. pz
                    local hp = holder[i] and out[holder[i]] or nil
                    if hp ~= nil and holder[i] ~= r.uid then hp.relieves = hp.relieves and (hp.relieves .. " " .. r.uid) or r.uid end
                end
            end
        end
    end
end

-- Sites ----------------------------------------------------------------------

-- A base site with a faction on it (made before 0.7.5 with the first recruit's, or given one by A-Life since) loses it:
-- see R.ensureSite. Returns true when it wrote.
-- The faction its residents join (Adopt.lua), noted on the site as jimmyFactionId (A-Life never reads it): Sieges asks
-- who'd raid them by it. nil with Residents_JoinFaction off.
function R.residentsFaction(base)
    if J.opt("Residents_JoinFaction", true) ~= true or R.adoption == nil or type(R.adoption.factionOf) ~= "function" then return nil end
    local ok, id = pcall(R.adoption.factionOf, base)
    return ok and id or nil
end

R.siteFactionsCleared = 0
function R.clearSiteFaction(base)
    local sites = registry()
    local site = R.site(base)
    local ours = R.residentsFaction(base)
    if site == nil or not R.isBaseSite(site) or (site.factionId == nil and site.jimmyFactionId == ours) or type(sites.update) ~= "function" then return false end
    local was = site.factionId
    if sites.update(site.id, site.revision, function(s) s.factionId = nil s.jimmyFactionId = ours end) == nil then return false end
    if was == nil then return true end
    R.siteFactionsCleared = R.siteFactionsCleared + 1
    J.log(string.format("residents: base %s's site %s no longer counts as %s's outpost", tostring(base.id), tostring(site.id), tostring(was)))
    return true
end

function R.site(base)
    local sites = registry()
    if base == nil or base.siteId == nil or sites == nil then return nil end
    local site = sites.read(base.siteId)
    if site == nil or site.state == "expired" then return nil end
    return site
end

-- A-Life's reason for refusing a site (OutpostRegistry.create, 1.4): its cleanup lock (an admin ran Cleanup A-Life to
-- the end, and it spawns nothing more unless Cleanup_RespawnAfter is on) or another mod's veto keep their own reason;
-- anything else is create_failed.
local siteRefusals = { cleanup_locked = "cleanup_locked", interop_siting = "interop_siting" }
function R.siteRefusal(refused) return siteRefusals[tostring(refused)] or "create_failed" end

-- The base's site, made now if needed (state garrisoned, hands off). Returns site or nil, why. It has no faction: A-Life
-- reads a site's faction as the outpost of that faction (Havens.nearestSite answers "where's your outpost?" with it,
-- the radio and rumours name it, our Donations credit it), and a faction missing from its catalog is moved to
-- Riverside (Runtime.rehomeSites). The first recruit's old faction made the player's base "their outpost" to everyone
-- of that faction. Residents belong to the base through memory.outpostId, not the site's faction. (factionId: unused,
-- kept for the callers.)
function R.ensureSite(base, factionId, hours, count)
    local existing = R.site(base)
    if existing then return existing end
    local sites = registry()
    if sites == nil or type(sites.create) ~= "function" or type(sites.update) ~= "function" then return nil, "unavailable" end
    R.registerPreset()
    local bounds = R.bounds(base.id)
    local hx, hy = R.home(base.id)
    if bounds == nil then return nil, "no_areas" end
    local site, refused = sites.create({ presetId = R.PRESET, x = hx, y = hy, bounds = bounds, factionId = nil,
        createdHours = hours, minLifeHours = 1e9, maxLifeHours = 1e9, hostileToPlayers = false })
    if site == nil then
        J.log(string.format("residents: A-Life refused base %s's outpost site: %s", tostring(base.id), tostring(refused)))
        return nil, R.siteRefusal(refused)
    end
    local posts = {}
    for _, p in ipairs(base.posts or {}) do posts[#posts + 1] = { x = p.x, y = p.y, z = p.z or 0, role = "guard" } end
    local updated = sites.update(site.id, site.revision, function(s)
        s.state = "garrisoned"
        s.posts = posts
        s.garrisonCount = count
        s.garrisonSpawned, s.garrisonArrived = count, count
        s.openingsFixed = 1e12
        s.maxLifeHours, s.minLifeHours = 1e9, 1e9
        s.disabled = true
        s.hostileToPlayers = false
        s.spawnOverrides = { playerKeepOut = 0, moduleOverrides = { fortify = "off" } }
        s.jimmyBaseId = base.id
        s.factionId = nil
        s.jimmyFactionId = R.residentsFaction(base)
    end)
    if updated == nil then return nil, "update_failed" end
    base.siteId = updated.id
    B().transmit()
    J.log(string.format("residents: base %s '%s' now has outpost site %s", base.id, base.name, updated.id))
    return updated
end

-- Residents ------------------------------------------------------------------

function R.residents(baseId)
    local out = {}
    local reg = actors()
    if reg == nil then return out end

    -- During R.tick, use the one-pass UID index and re-read each current record. This
    -- avoids a full ActorRegistry.each for every caller while preserving fresh revisions
    -- after another Residents subsystem updates a record earlier in the same tick.
    local tickIds = R.tickResidentIds and R.tickResidentIds[baseId] or nil
    if tickIds ~= nil and type(reg.read) == "function" then
        for _, uid in ipairs(tickIds) do
            local record = reg.read(uid)
            local resident = R.residentOf(record)
            if record ~= nil and record.lifecycle ~= "dead"
                    and resident ~= nil and resident.baseId == baseId then
                out[#out + 1] = record
            end
        end
    else
        if type(reg.each) ~= "function" then return out end
        pcall(reg.each, function(record)
            local resident = R.residentOf(record)
            if resident and resident.baseId == baseId and record.lifecycle ~= "dead" then out[#out + 1] = record end
        end)
    end

    table.sort(out, function(a, b)
        return (tonumber(R.residentOf(a).index) or 0) < (tonumber(R.residentOf(b).index) or 0)
    end)
    return out
end

-- The base's crew by uid, kept on the base data every client holds (base.crew), so a talk window can tell one of your
-- people when its record is missing or stale (Residents/Talk.lua RT.homeOf). Sent only when the crew changes: the caller
-- sends once after its loop (the first tick of an upgraded world changes every base).
function R.syncCrew(base, residents)
    local crew, keys = {}, {}
    for _, record in ipairs(residents or {}) do
        crew[tostring(record.uid)] = true
        keys[#keys + 1] = tostring(record.uid)
    end
    table.sort(keys)
    local key = table.concat(keys, ",")
    if (base.crewKey or "") == key then return false end
    base.crew, base.crewKey = crew, key
    return true
end

-- How many live at the base, those away on missions included (R.headcount), kept on the base data every client holds
-- (base.headcount): BaseAreas grows a base's largest side and its areas with it (BaseAreas.sideLimit / areaLimit), and
-- the drag tool shows that limit on the client. Sent with the crews, only when it changes. True when it changed.
function R.syncHeadcount(base, n)
    n = math.max(0, math.floor(tonumber(n) or 0))
    if tonumber(base.headcount) == n then return false end
    base.headcount = n
    return true
end

-- A-Life 1.4, once a session (a save from before the fix may hold residents whose tag and A-Life's windows disagree):
-- everyone of ours whose two names differ gets one (J.syncName: the name our tag showed when there was one of ours,
-- else A-Life's), at home and away. It waits for A-Life's registry to be restored (Runtime.started, and records in
-- it), then writes them all at once with Registry.updateMany (one save of the registry, not one per person); without
-- it, R.nameSync.perTick a call, the rest next minute. A write that fails is tried again next minute, up to
-- R.nameSync.maxTries times. Returns how many it changed.
R.nameSync = { done = false, tries = 0, maxTries = 5, perTick = 20 }
local function syncOne(x)
    if type(x) ~= "table" or not J.nameDiverged(x) then return false end
    x.memory = type(x.memory) == "table" and x.memory or {}
    if J.syncName(x.memory, x.profileId) == "creator" then R.nameSync.creator = (R.nameSync.creator or 0) + 1 end
    return true
end
function R.syncNames()
    local state = R.nameSync
    if state.done then return 0 end
    local runtime = ProjectALife and ProjectALife.Runtime
    if type(runtime) == "table" and runtime.started ~= true then return 0 end
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" or type(reg.update) ~= "function" then return 0 end
    local due, seen = {}, 0
    pcall(reg.each, function(record)
        seen = seen + 1
        if record.lifecycle ~= "dead" and J.nameDiverged(record) then due[#due + 1] = { uid = record.uid, revision = record.revision } end
    end)
    if seen == 0 then return 0 end   -- (not restored yet, or nobody yet: look again next minute)
    local changed, refused, left = 0, 0, 0
    local creatorBefore = state.creator or 0
    if #due > 0 and type(reg.updateMany) == "function" then
        local uids = {}
        for _, d in ipairs(due) do uids[#uids + 1] = d.uid end
        local ok, n = pcall(reg.updateMany, uids, syncOne)
        if ok and tonumber(n) ~= nil then changed = tonumber(n) else refused = #uids end
    else
        for index, d in ipairs(due) do
            if index > (state.perTick or 20) then
                left = left + 1
            else
                local ok, done = pcall(reg.update, d.uid, d.revision, syncOne)
                if ok and done ~= nil then changed = changed + 1 else refused = refused + 1 end
            end
        end
    end
    local Ms = R.missions
    for _, base in pairs(B().data().bases) do
        for _, a in ipairs(Ms and type(Ms.awayRecords) == "function" and Ms.awayRecords(base.id) or {}) do
            if J.nameDiverged(a) and Ms.patchSnapshot(a.uid, function(memory) syncOne({ memory = memory }) end) == true then changed = changed + 1 end
        end
    end
    if refused > 0 then state.tries = state.tries + 1 end
    state.done = left == 0 and (refused == 0 or state.tries >= state.maxTries)
    R.server.namesSynced = (R.server.namesSynced or 0) + changed
    R.server.namesCreator = (R.server.namesCreator or 0) + (state.creator or 0) - creatorBefore
    if changed > 0 or refused > 0 then
        J.log(string.format("residents: gave %d of ours one name, theirs and A-Life's (%d from their NPC Creation preset; %d busy, %d next minute%s)",
            changed, (state.creator or 0) - creatorBefore, refused, left, refused > 0 and (state.done and ", gave up" or ", trying again") or ""))
    end
    return changed
end

-- A post as A-Life wants it: the tile's centre.
local function centre(p) return { x = math.floor(p.x) + 0.5, y = math.floor(p.y) + 0.5, z = p.z or 0 } end
R.boundsPad = 3   -- A-Life clamps movement inside garrisonBounds (x1+1.5 .. x2-0.5): posts at the edge need room

-- Rewrite a record's memory as a resident at spot. Pure (for tests and reuse).
-- Post holders stand on their tile facing out (stance "garrison", role "guard"); the rest
-- sit about the quarters. No holdPost: A-Life's holdPost keeps a guard within about a tile
-- of the post even in a fight, so melee guards stood there and died; without it they step
-- off to fight and the garrison stance walks them back afterwards. Profile
-- "patrol" is what real garrison members have (an unknown one means seek-and-destroy).
-- errand: they're on one (R.onErrand: carrying a body, fetching a weapon): the spot becomes where they go afterwards
-- (jimmyPost, which the errand's end puts back) and where they're headed now is left alone. A reshuffle of posts (clean-up
-- duty sets one off) sent a body carrier back to his spot, where he sat until the job timed out.
function R.retag(memory, base, site, index, spot, hasPost, info, errand)
    local tag = "outpost:" .. tostring(site.id)
    memory.encounter, memory.encounterKind, memory.outpostId = tag, tag, site.id
    memory.persistent, memory.jimmyPersistent = true, true
    memory.stance = "garrison"
    local b = site.bounds or {}
    local pad = R.boundsPad
    memory.jimmyBounds = { x1 = (b.x1 or spot.x) - pad, y1 = (b.y1 or spot.y) - pad, x2 = (b.x2 or spot.x) + pad, y2 = (b.y2 or spot.y) + pad, z = 0 }
    -- the base's own bounds, relayed (J.Relay.keys) for the NPC's machine: ZombieFocus's fence there (A-Life's outpost
    -- registry is server ModData an MP client doesn't have)
    memory.jimmySite = site.bounds and { x1 = b.x1, y1 = b.y1, x2 = b.x2, y2 = b.y2 } or nil
    memory.stanceAnchor = { x = site.x, y = site.y, z = 0 }
    if errand then
        memory.jimmyPost, memory.jimmyPostHold = { x = spot.x, y = spot.y, z = spot.z or 0 }, hasPost == true
    else
        memory.garrisonPost = centre(spot)
        memory.garrisonBounds = copy(memory.jimmyBounds)
        memory.home = centre(spot)
        memory.holdPost = false
        memory.jimmyTarget, memory.jimmyTargetHold = { x = spot.x, y = spot.y, z = spot.z or 0 }, hasPost == true
    end
    memory.stanceRole = hasPost and "guard" or nil
    memory.garrisonRest = (not hasPost) or nil
    local dx, dy = spot.x - (tonumber(site.x) or spot.x), spot.y - (tonumber(site.y) or spot.y)
    local len = math.sqrt(dx * dx + dy * dy)
    memory.stanceFace = hasPost and len > 0.5 and { x = spot.x + dx / len * 6, y = spot.y + dy / len * 6 } or nil
    memory.adminMode, memory.behavior, memory.behaviorProfile = "guard", "guard", "patrol"
    memory.groupId = "jimmybase:" .. tostring(base.id)
    memory.moduleOverrides = type(memory.moduleOverrides) == "table" and copy(memory.moduleOverrides) or {}
    for key, value in pairs(R.baseOverrides()) do memory.moduleOverrides[key] = value end
    -- (A-Life 1.4: the work step its squad planner gave them - activityId, its sequence and event - would keep its
    -- Activity module and its plan, havens and spread passes treating them as busy on that job)
    memory.activityId, memory.activitySeq, memory.activityEvent = nil, nil, nil
    for _, key in ipairs({ "squadId", "offlineTask", "stageOperationId", "stanceRoute", "stanceRouteIndex",
            "stanceRouteOneWay", "stancePost", "outpostSquadId", "sessionOnly", "jimmyOrder", "lootPhase",   -- (a stale lootPhase read as looting)
            "stanceAwareness", "jimmySleepAware" }) do   -- (a doze's lowered awareness: a client's report keeps it on the server)
        memory[key] = nil
    end
    -- (Not jimmyAlarmUntil, the base alarm: a retag mid-alarm - the half-hourly reassign, a block's move - mustn't end it,
    -- and it lapses by itself; leaving and moving to another base clear it.)
    -- A block of their day (a clock watch's sleep) lasts only while it's where they're sent: a post, a job or anywhere
    -- else ends it (R.restSpotFor gives a sleeper their block's own spot, so a re-layout keeps it).
    local day = memory.jimmyDay
    if type(day) == "table" and (hasPost or errand or type(day.spot) ~= "table" or math.floor(tonumber(day.spot.x) or -1) ~= math.floor(spot.x)
            or math.floor(tonumber(day.spot.y) or -1) ~= math.floor(spot.y)
            or math.floor(tonumber(day.spot.z) or 0) ~= math.floor(tonumber(spot.z) or 0)) then
        memory.jimmyDay = nil
    end
    local resident = type(memory.jimmyResident) == "table" and memory.jimmyResident or {}
    resident.baseId, resident.index = base.id, index
    for k, v in pairs(info or {}) do resident[k] = v end
    -- (set by hand: `pairs` can't carry a nil, and `now` must go back to nil when the schedule is off, docs/schedule.md §2.2;
    -- `relieves` once they're off the waiting tile, `aside` once their rest spot isn't beside a post)
    resident.now = type(info) == "table" and info.now or nil
    resident.relieves = type(info) == "table" and info.relieves or nil
    resident.aside = type(info) == "table" and info.aside or nil
    resident.clear = type(info) == "table" and info.clear or nil
    resident.trading = type(info) == "table" and info.trading or nil   -- (a resident trader at their stall: R.layout)
    memory.jimmyResident = resident
    J.syncName(memory)   -- (A-Life 1.4: one name, theirs and ours, J.syncName)
    return memory
end

-- A layout place's part of the retag's info (R.retag): their kind on the schedule; for a hand-over's relief the guard
-- they wait beside (Sh.placeHandovers), and for a post's holder everyone resting right beside it (R.markAside), whom the
-- mover counts against the tile only standing on it (relieves); for someone resting beside a post, its tile (aside); for a
-- relief who waited on the outgoing guard's way, the tile she waits aside on until they're past (clear, Sh.markClearing).
function R.placeInfo(place)
    return { now = place and place.now or nil, relieves = place and place.relieves or nil, aside = place and place.aside or nil,
        clear = place and place.clear or nil, trading = place and place.trade or nil }
end

-- Try to apply one pending conversion. Returns true when done (or hopeless).
local function convert(uid, entry)
    local reg = actors()
    local base = B().base(entry.baseId)
    local site = base and R.site(base)
    local record = reg and reg.read(uid)
    if base == nil or site == nil or record == nil or record.lifecycle == "dead" then return true end
    if R.companionAway(record) then return true end   -- (queued before A-Life took them on: their post waits for them home)
    local spot, hasPost = entry.spot, entry.hasPost
    if spot == nil then spot, hasPost = R.spotFor(base, entry.index) end
    if spot == nil then return true end
    -- Chasing a zombie counts as an errand too: a re-pin mid-alert rewrote only where they were headed (the zombie's
    -- tile), and the stand-down then put back the spot from before the alert (an old or deleted one, for good).
    local errand = R.onErrand(record, entry.baseId) or (type(record.memory) == "table" and record.memory.jimmyAlert ~= nil)
    local done = reg.update(uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        R.retag(r.memory, base, site, entry.index, spot, hasPost, entry.info, errand)
        if entry.reset then   -- moved to another base: its bed, their watch and their day there start afresh (the old base's alarm isn't theirs)
            r.memory.jimmyResident.bed, r.memory.jimmyResident.shift, r.memory.jimmyDay = nil, nil, nil
            r.memory.jimmyAlarmUntil, r.memory.jimmyAlarmLead = nil, nil
            -- (and their schedule, pin and job: the other base has other posts and maybe no materials store; the role stays, it
            -- describes the person - docs/schedule.md §2.2; the parked copy of a mode flip named the old base's posts too)
            local res = r.memory.jimmyResident
            res.roster, res.rosterOff, res.post, res.job, res.jobAt = nil, nil, nil, nil, nil
        end
    end)
    if done ~= nil then R.server.converted = R.server.converted + 1 end
    return done ~= nil
end

function R.applyPending(nowMs)
    for uid, entry in pairs(R.pending) do
        local converted = convert(uid, entry)
        if converted then
            -- A conversion may create a resident after the tick index was built.
            -- Add it only after verifying the live record's current base membership.
            local index, seenByBase = R.tickResidentIds, R.tickResidentSeen
            local reg = index ~= nil and actors() or nil
            local record = reg ~= nil and type(reg.read) == "function" and reg.read(uid) or nil
            local resident = R.residentOf(record)
            if resident ~= nil and entry.baseId ~= nil and record.lifecycle ~= "dead"
                    and resident.baseId == entry.baseId and seenByBase ~= nil then
                local seen = seenByBase[entry.baseId]
                if seen == nil then seen = {}; seenByBase[entry.baseId] = seen end
                if not seen[uid] then
                    local list = index[entry.baseId]
                    if list == nil then list = {}; index[entry.baseId] = list end
                    list[#list + 1] = uid
                    seen[uid] = true
                end
            end
        end
        if converted or nowMs > entry.untilMs then R.pending[uid] = nil end
    end
end

-- Is the crew allied with this player? (faction label, or their crew's points)
function R.isAlly(key, record)
    local standing = J.StandingService
    if standing == nil or key == nil or type(record) ~= "table" then return false end
    if record.factionId ~= nil and standing.labelFor(key, record.factionId) == "allied" then return true end
    local groupId = type(record.memory) == "table" and record.memory.groupId or nil
    return groupId ~= nil and standing.groupPoints(key, groupId) >= R.allyGroupPoints
end

local function crewOf(record)
    local memory = type(record.memory) == "table" and record.memory or {}
    local crew = { record }
    local reg = actors()
    if memory.groupId == nil or reg == nil then return crew end
    pcall(reg.each, function(r)
        local m = type(r.memory) == "table" and r.memory or {}
        -- (an A-Life 1.5 companion stays with the player who has them, J.alifeCompanion)
        if r.uid ~= record.uid and r.lifecycle ~= "dead" and m.groupId == memory.groupId and not J.alifeCompanion(m) then
            crew[#crew + 1] = r
        end
    end)
    -- The one you asked first, then the rest in a stable order (who gets which post).
    local rest = {}
    for i = 2, #crew do rest[#rest + 1] = crew[i] end
    table.sort(rest, function(a, b) return tostring(a.uid) < tostring(b.uid) end)
    for i, r in ipairs(rest) do crew[i + 1] = r end
    return crew
end

local refusals = {
    not_yours = "IGUI_ALJ_Residents_NotYours",
    no_base = "IGUI_ALJ_Residents_NoBase",
    not_allied = "IGUI_ALJ_Residents_NotAllied",
    busy = "IGUI_ALJ_Residents_Busy",
    garrison = "IGUI_ALJ_Residents_Garrison",
    resident = "IGUI_ALJ_Residents_Resident",
    not_resident = "IGUI_ALJ_Residents_NotResident",
    unknown_mission = "IGUI_ALJ_Residents_UnknownMission",
    nobody = "IGUI_ALJ_Residents_Nobody",
    nobody_free = "IGUI_ALJ_Residents_NobodyFree",
    no_mission = "IGUI_ALJ_Residents_NoMission",
    already_there = "IGUI_ALJ_Residents_AlreadyThere",
    away = "IGUI_ALJ_Residents_Away",
    full = "IGUI_ALJ_Residents_Full",
    full_cap = "IGUI_ALJ_Residents_FullCap",
    no_beds = "IGUI_ALJ_Residents_NoBeds",
    room_full = "IGUI_ALJ_Residents_RoomFull",
    no_room = "IGUI_ALJ_Residents_NoRoom",
    beds_unknown = "IGUI_ALJ_Residents_BedsUnknown",
    no_quarters = "IGUI_ALJ_Residents_NoQuarters",
    unavailable = "IGUI_ALJ_Residents_Unavailable",
    no_areas = "IGUI_ALJ_Residents_NoAreas",
    create_failed = "IGUI_ALJ_Residents_SiteFailed",   -- (R.ensureSite: A-Life wouldn't make the base's site)
    update_failed = "IGUI_ALJ_Residents_SiteBusy",
    cleanup_locked = "IGUI_ALJ_Residents_SiteCleanupLocked",
    interop_siting = "IGUI_ALJ_Residents_SiteVetoed",
    moving = "IGUI_ALJ_Residents_Moving",
    on_trip = "IGUI_ALJ_Residents_OnTrip",
    off = "IGUI_ALJ_Residents_Off",
    no_post = "IGUI_ALJ_Residents_NoPost",
    training = "IGUI_ALJ_Residents_Training",
    unknown_specialty = "IGUI_ALJ_Residents_UnknownSpecialty",
    has_specialty = "IGUI_ALJ_Residents_HasSpecialty",
    no_supplies = "IGUI_ALJ_Residents_NoSupplies",
    no_grudge = "IGUI_ALJ_Residents_NoGrudge",
    unknown_goods = "IGUI_ALJ_Residents_UnknownGoods",
    trade_supplies = "IGUI_ALJ_Residents_TradeSupplies",
    no_trade_post = "IGUI_ALJ_Residents_NoTradePost",
    no_area = "IGUI_ALJ_Residents_NoArea",
    area_too_big = "IGUI_ALJ_Residents_AreaTooBig",
    area_too_small = "IGUI_ALJ_Residents_AreaTooSmall",
    area_too_far = "IGUI_ALJ_Residents_AreaTooFar",
    no_material_store = "IGUI_ALJ_Residents_NoMaterialStore",
    unknown_job = "IGUI_ALJ_Residents_UnknownJob",
    unknown_shift = "IGUI_ALJ_Residents_UnknownShift",
    schedule_off = "IGUI_ALJ_Residents_ScheduleOff",   -- (the roster, Manage.setRoster: the base isn't on the schedule)
    unknown_mode = "IGUI_ALJ_Residents_UnknownMode",   -- (Shifts by: Manage.setShiftMode wants 1 or 2)
    shifts_off = "IGUI_ALJ_Residents_ShiftsOff",   -- (Shifts by with the master switch Residents_Shifts off: nothing to go by anything)
    roster_invalid = "IGUI_ALJ_Residents_RosterInvalid",   -- (a row broke a rule: the reply's rosterErrors names the cells)
    unknown_role = "IGUI_ALJ_Residents_UnknownRole",
    routines_off = "IGUI_ALJ_Residents_RoutinesOff",   -- (the Scavenger role needs Residents_Routines)
    no_row = "IGUI_ALJ_Residents_NoRow",   -- (Lock this row: they have no schedule yet)
    one_sleep = "IGUI_ALJ_Roster_WhyOneSleep",   -- ("Train..." in their Sleep shift, Manage.trainPlace)
    unknown_weapon = "IGUI_ALJ_Residents_UnknownWeapon",
    no_weapon_store = "IGUI_ALJ_Residents_NoWeaponStore",
    no_clothing_store = "IGUI_ALJ_Residents_NoClothingStore",   -- (Clothes..., Dress.lua)
    clothes_store_unloaded = "IGUI_ALJ_Residents_ClothesStoreUnloaded",
    clothes_not_in_store = "IGUI_ALJ_Residents_ClothesNotInStore",
    clothes_bad_slot = "IGUI_ALJ_Residents_ClothesBadSlot",
    trader = "IGUI_ALJ_Residents_Trader",
    companion = "IGUI_ALJ_Residents_Companion",   -- (A-Life 1.5: someone's companion, J.alifeCompanion)
    companion_away = "IGUI_ALJ_Residents_CompanionAway",   -- (Move: one of yours out as a player's companion, R.companionAway)
    not_lost = "IGUI_ALJ_Residents_NotLost",   -- (Bring them home, Lost.lua: they're here)
    no_home_spot = "IGUI_ALJ_Residents_NoHomeSpot",
    stand_back = "IGUI_ALJ_Residents_StandBack",
}
-- The key for a refusal (translated where it's shown), or nil for a raw reason.
function R.explainKey(why) return refusals[why] end
function R.explain(why) return refusals[why] and J.t(refusals[why]) or tostring(why) end

R.recruitCostEach, R.recruitCostMax = 3, 12   -- standing with their old faction, per person / at most

-- A refugee party's residents-to-be: the visit's members (uids), not their crew. Returns the records, or nil, why when one
-- of them can't join (nothing is changed here).
local function refugeeCrew(uids, record)
    local reg = actors()
    local crew = {}
    for _, uid in ipairs(type(uids) == "table" and uids or {}) do
        local r = uid == record.uid and record or (reg and reg.read(uid)) or nil
        if r == nil or r.lifecycle == "dead" then return nil, "busy" end
        local m = type(r.memory) == "table" and r.memory or {}
        if R.residentOf(r) then return nil, "resident" end
        if m.outpostId ~= nil then return nil, "garrison" end
        if J.tripOf(m.squadId) ~= nil then return nil, "on_trip" end
        if J.alifeCompanion(m) then return nil, "companion" end
        crew[#crew + 1] = r
    end
    if #crew == 0 then return nil, "busy" end
    return crew
end

-- Invite the crew of record uid to live at baseId. Returns count or nil, why.
-- force (admins, for testing): skip the allied and fighting checks.
-- opts.trader (a visiting trader who agreed to stay, Residents/TraderShop.lua, which has checked its own conditions): they
-- come alone, past the trader and allied checks, with no standing cost (the base pays in supplies), and opts.trader goes
-- into their jimmyResident.trader.
-- opts.refugee (a refugee party taken in, Residents/RefugeeJoin.lua, which has checked the beds and supplies): exactly the
-- visit's members (opts.refugee.uids, not their crew) join, past the allied and trader checks, with no standing cost and no
-- supplies brought; residentsJoined says refugee.
function R.recruit(player, uid, baseId, force, opts)
    local trader = type(opts) == "table" and type(opts.trader) == "table" and opts.trader or nil
    local refugee = type(opts) == "table" and type(opts.refugee) == "table" and opts.refugee or nil
    local checkOnly = type(opts) == "table" and opts.check == true
    if not J.enabled("residents") then return nil, "off" end
    local who = B().who(player)
    local base = B().base(baseId)
    if base == nil then return nil, "no_base" end
    if not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    local reg, ledger = actors(), ProjectALife and ProjectALife.SquadLedger
    if reg == nil or type(reg.read) ~= "function" or type(reg.update) ~= "function" then return nil, "unavailable" end
    local record = reg.read(uid)
    if record == nil or record.lifecycle == "dead" then return nil, "busy" end
    local memory = type(record.memory) == "table" and record.memory or {}
    if R.residentOf(record) then return nil, "resident" end
    if memory.outpostId ~= nil then return nil, "garrison" end
    -- (someone out on a base's or an outpost's trip is a stand-in on the map: their real record is the saved one, made
    -- again when the party comes home. Recruited, the trip lost its squad and both of them lived on.)
    if J.tripOf(memory.squadId) ~= nil then return nil, "on_trip" end
    -- (A-Life 1.5's companions are kept, fed and healed by A-Life for the player who has them: one owner per NPC. That
    -- player may ask their own companion to move in: they come alone, past the allied check, and A-Life lets them go just
    -- before they join, CompanionAway.lua CA.letGo. Anyone else's companion stays theirs.)
    local ownCompanion = false
    if J.alifeCompanion(memory) then
        local CA = R.companions
        if trader ~= nil or refugee ~= nil or CA == nil or not CA.ownedBy(memory, player) then return nil, "companion" end
        ownCompanion = true
    end
    if memory.jimmyTrader ~= nil and trader == nil and refugee == nil then return nil, "trader" end   -- visiting traders (Features/Traders) go home again
    force = force == true and who.admin == true
    if not force and trader == nil and refugee == nil and not ownCompanion and not R.isAlly(who.key, record) then return nil, "not_allied" end
    local talk = ProjectALife.Talk
    if not force and talk and type(talk.inCombat) == "function" and talk.inCombat(record) then return nil, "busy" end
    local crew, crewWhy
    if refugee ~= nil then crew, crewWhy = refugeeCrew(refugee.uids, record)
    else crew = (trader ~= nil or ownCompanion) and { record } or crewOf(record) end
    if crew == nil then return nil, crewWhy end
    local squad = memory.squadId and ledger and type(ledger.read) == "function" and ledger.read(memory.squadId) or nil
    local moving = squad ~= nil and (squad.releasePending ~= nil or squad.stagePending ~= nil)
    if checkOnly then
        if moving then return nil, "moving" end
        return #crew
    end
    local have = R.headcount(base.id)
    local _, roomWhy = R.inviteRoom(base, #crew)
    if roomWhy ~= nil then return nil, roomWhy end
    if moving then return nil, "moving" end
    local hours = J.worldHours()
    local site, why = R.ensureSite(base, record.factionId, hours, have + #crew)
    if site == nil then return nil, why end
    if ownCompanion then
        local let, letWhy = R.companions.letGo(player, record.uid)
        if not let then return nil, letWhy or "companion" end
    end
    -- (a companion moving in comes alone: their old squad loses just them unless they were all of it, R.detachFromSquad)
    if squad and ownCompanion and R.squadSize(squad) > 1 then pcall(R.detachFromSquad, ledger, squad, record.uid)
    elseif squad and type(ledger.remove) == "function" then ledger.remove(squad.id, squad.revision, "jimmy_recruited") end
    local nowMs = J.nowMs()
    for i, r in ipairs(crew) do
        local entry = { baseId = base.id, index = have + i, untilMs = nowMs + R.pendingMs,
            info = { since = hours, recruitedBy = who.key, fromFaction = r.factionId, fromGroup = memory.groupId, trader = trader } }
        R.pending[r.uid] = entry
    end
    R.applyPending(nowMs)
    R.reassign(base.id)   -- pinned posts stay with their people
    -- (on the schedule with the base's Auto-schedule off a recruit has no row and stays off duty until someone gives them one:
    -- a News line per person, and the Overview counts them - docs/schedule.md §2.7; with it on the assigner deals them in)
    local Ro = R.roster
    if Ro ~= nil and R.news ~= nil and Ro.on(base) and not Ro.autoOn(base) then
        for _, r in ipairs(crew) do R.news.add(base.id, "IGUI_ALJ_Roster_NoScheduleYet", { J.nameOf(r, r.uid) }) end
    end
    local sites = registry()
    local fresh = sites.read(site.id)
    if fresh then
        sites.update(fresh.id, fresh.revision, function(s)
            s.garrisonCount = have + #crew
            s.garrisonDeadHours = nil
            s.state = "garrisoned"
        end)
    end
    if R.stores then R.stores.addSupplies(base.id, refugee and 0 or #crew * R.stores.bringPerMember) end
    -- Their old faction notices you took its people (not for the debug invite, nor a trader who chose to stay).
    local cost = trader == nil and refugee == nil and math.min(R.recruitCostMax, #crew * R.recruitCostEach) or 0
    if not force and cost > 0 and record.factionId ~= nil then
        local p = type(record.worldPosition) == "table" and record.worldPosition or {}
        J.emit("standingDeed", { key = who.key, factionId = record.factionId, points = -cost, kind = "recruit", x = p.x, y = p.y })
    end
    if R.adoption then pcall(R.adoption.tick) end   -- they join your faction now
    R.server.recruited = R.server.recruited + #crew
    J.log(string.format("residents: %s invited %d (%s, group %s) to base %s '%s'", tostring(who.key), #crew,
        tostring(record.factionId), tostring(memory.groupId), base.id, base.name))
    J.emit("residentsJoined", { baseId = base.id, siteId = site.id, count = #crew, key = who.key, trader = trader ~= nil or nil,
        refugee = refugee ~= nil or nil })
    return #crew
end

-- How many a ledger squad holds: its people on the map (renderedUids), else its members.
function R.squadSize(squad)
    if type(squad) ~= "table" then return 0 end
    local on = type(squad.renderedUids) == "table" and #squad.renderedUids or 0
    return math.max(on, type(squad.members) == "table" and #squad.members or 0)
end

-- One person out of a ledger squad that goes on without them: their uid and the member at the same place (A-Life's adopt
-- lines the two lists up). true when written.
function R.detachFromSquad(ledger, squad, uid)
    if type(ledger) ~= "table" or type(ledger.update) ~= "function" or type(squad) ~= "table" then return false end
    return ledger.update(squad.id, squad.revision, function(q)
        local uids = type(q.renderedUids) == "table" and q.renderedUids or {}
        for i = #uids, 1, -1 do
            if tostring(uids[i]) == tostring(uid) then
                table.remove(uids, i)
                if type(q.members) == "table" and q.members[i] ~= nil then table.remove(q.members, i) end
            end
        end
    end) ~= nil
end

-- Posts changed: everyone gets their spot again (by index order).
function R.reassign(baseId)
    local base = B().base(baseId)
    local site = base and R.site(base)
    if site == nil then return end
    local nowMs = J.nowMs()
    local home = {}
    for _, record in ipairs(R.residents(baseId)) do
        -- (people on a mission keep their mission's post; a companion away with a player has none until home)
        if record.memory.jimmyMission == nil and not R.companionAway(record) then home[#home + 1] = record end
    end
    local layout = R.layout(base, home)
    for i, record in ipairs(home) do
        local place = layout[record.uid]
        R.pending[record.uid] = { baseId = baseId, index = i, untilMs = nowMs + R.pendingMs, info = R.placeInfo(place),
            spot = place and place.spot, hasPost = place and place.hasPost }
    end
    local sites = registry()
    local posts = {}
    for _, p in ipairs(base.posts or {}) do posts[#posts + 1] = { x = p.x, y = p.y, z = p.z or 0, role = "guard" } end
    sites.update(site.id, site.revision, function(s) s.posts = posts s.bounds = R.bounds(baseId) or s.bounds end)
    R.applyPending(nowMs)
end

-- One resident becomes an ordinary (persistent) NPC again, in group groupId. Stored (dormant) inside the base, they're
-- also moved outside it: A-Life never spawns an ordinary NPC there, so they'd never come back (see R.leavingSpot).
local function free(record, groupId, grudgeKey)
    -- (a tool they hold for their job goes back to the base's Tools store first: Tools.lua)
    if R.tools ~= nil and R.tools.held(record) ~= nil then
        local res = R.residentOf(record)
        local home = res and B().base(res.baseId)
        if home ~= nil then
            R.tools.lost(home, record)
            record = actors().read(record.uid) or record
        end
    end
    -- (and wood they carry goes into the base's pile, Felling.lua: taken off them in this very write, below, so it goes in
    -- only if the write does and the strip can't lose it)
    local carried
    local res = R.felling ~= nil and R.residentOf(record) or nil
    local loadHome = res and B().base(res.baseId) or nil
    local out = R.leavingSpot(record)
    local done = actors().update(record.uid, record.revision, function(r)
        local m = r.memory
        carried = loadHome ~= nil and R.felling.loadOf(r) or nil
        if out ~= nil and r.lifecycle == "dormant" then
            r.worldPosition = { x = out.x + 0.5, y = out.y + 0.5, z = out.z or 0 }
            m.home = { x = out.x + 0.5, y = out.y + 0.5, z = out.z or 0 }   -- (a patrol round the old post walked them back)
        end
        if R.adoption then R.adoption.restore(r) end   -- back to their old faction and look
        -- (A gift still waiting to go into their saved weapons, jimmyGiftPending, stays: it's theirs, and goes in as one
        -- of their own once they're off screen: Armory.settleGift with none of ours.)
        for _, key in ipairs({ "encounter", "encounterKind", "outpostId", "stance", "garrisonPost", "garrisonBounds",
                "stanceAnchor", "holdPost", "stanceRole", "jimmyResident", "jimmyWeapon", "jimmyMission", "jimmyTarget",
                "jimmyTargetHold", "jimmyBounds", "jimmySite", "stanceFace", "garrisonRest", "jimmyAlert", "jimmyPost", "jimmyPostHold", "jimmyJob", "jimmyTraining",
                "jimmyDay", "jimmyTool", "jimmyLoad", "stanceAwareness", "jimmySleepAware", "jimmySleepPose", "jimmyAlarmUntil", "jimmyAlarmLead" }) do m[key] = nil end   -- (their day at the base, a doze's awareness, the base alarm)
        if type(m.jimmyOrder) == "table" and m.jimmyOrder.source == "mission" then m.jimmyOrder = nil end
        -- (1.4's own modules we switched off come back: an ordinary NPC there keeps its plans, trips, haven and fears)
        if type(m.moduleOverrides) == "table" then
            for key, value in pairs(R.overrides14) do
                if m.moduleOverrides[key] == value then m.moduleOverrides[key] = nil end
            end
        end
        -- (robbery too: their profile decides again whether they hold people up)
        if type(m.moduleOverrides) == "table" and m.moduleOverrides.robbery == "off" then m.moduleOverrides.robbery = nil end
        m.adminMode, m.behavior, m.behaviorProfile = "patrol", "patrol", "patrol"
        m.groupId = groupId
        m.persistent, m.jimmyPersistent = true, true
        if grudgeKey ~= nil then
            m.hostileToPlayerKeys = type(m.hostileToPlayerKeys) == "table" and m.hostileToPlayerKeys or {}
            m.hostileToPlayerKeys[grudgeKey] = true
        end
    end)
    if done ~= nil and carried ~= nil then R.felling.toPile(loadHome, carried) end
    if done ~= nil and out ~= nil and done.lifecycle == "dormant" then R.noteMovedOut(done, out, "sent away while stored") end
    if done ~= nil and R.dress then pcall(R.dress.release, record) end   -- (store clothes back to the base: Dress.lua)
    return done ~= nil
end

R.free = free   -- (Missions: someone brought home after their base was deleted)

-- A base nobody lives at any more: its site goes (it holds nothing, so the world is untouched).
-- Everyone who lives at a base: here, and away on missions (they keep their beds).
function R.headcount(baseId)
    return #R.residents(baseId) + (R.missions and R.missions.away(baseId) or 0)
end

function R.cleanupEmpty(base, reason)
    if base == nil or base.siteId == nil or R.headcount(base.id) > 0 then return false end
    local site = R.site(base)
    local sites = registry()
    if site and sites and type(sites.expire) == "function" then
        pcall(sites.expire, site.id, site.revision, J.worldHours(), "jimmy_" .. tostring(reason or "empty"))
    end
    base.siteId, base.headcount = nil, nil
    R.data().grievances[base.id], R.data().hungrySince[base.id] = nil, nil
    B().transmit()
    J.emit("residentsGone", { baseId = base.id })   -- (the last one sent away, moved or evicted: their routines go too)
    return true
end

-- The crew leaves: an ordinary (persistent) group again; the site goes. grudgeKey:
-- a player they now hold a grudge against (they were hurt). Returns how many left.
function R.leave(base, reason, grudgeKey)
    local hours = J.worldHours()
    local groupId = "group:jimmy:" .. tostring(base.id) .. ":" .. tostring(math.floor(hours))
    local n = 0
    for _, record in ipairs(R.residents(base.id)) do
        if free(record, groupId, grudgeKey) then n = n + 1 end
    end
    if R.missions then R.missions.orphan(base.id) end
    R.cleanupEmpty(base, reason)
    R.server.dismissed = R.server.dismissed + n
    J.log(string.format("residents: %d left base %s '%s' (%s%s)", n, base.id, base.name, tostring(reason),
        grudgeKey and (", angry with " .. tostring(grudgeKey)) or ""))
    J.emit("residentsLeft", { baseId = base.id, count = n, reason = reason, key = grudgeKey })
    return n
end

-- One resident leaves (sent away from the faction page). Returns true or nil, why.
function R.leaveOne(player, uid)
    local who = B().who(player)
    local record = actors() and actors().read(uid)
    local resident = R.residentOf(record)
    local base = resident and B().base(resident.baseId)
    if base == nil then return nil, "not_resident" end
    if not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    if not free(record, "solo:jimmy:" .. tostring(uid), nil) then return nil, "busy" end
    if not R.cleanupEmpty(base, "dismissed") then R.reassign(base.id) end
    J.log(string.format("residents: %s sent %s away from base %s", tostring(who.key), tostring(uid), base.id))
    return true
end

-- One resident leaves of their own accord (Hated.lua: they've come to hate you), the way one sent away leaves: no grudge.
-- Returns true or nil, why.
function R.leaveOnTheirOwn(record, reason)
    local resident = R.residentOf(record)
    local base = resident and B().base(resident.baseId)
    if base == nil then return nil, "not_resident" end
    if not free(record, "solo:jimmy:" .. tostring(record.uid), nil) then return nil, "busy" end
    if not R.cleanupEmpty(base, reason or "left") then R.reassign(base.id) end
    R.server.dismissed = R.server.dismissed + 1
    J.log(string.format("residents: %s left base %s (%s)", tostring(record.uid), base.id, tostring(reason or "left")))
    return true
end

-- Over capacity (the daily bed check): the last to arrive who are home leave, no grudge.
function R.evict(base, n)
    local here = {}
    for _, record in ipairs(R.residents(base.id)) do
        if record.memory.jimmyMission == nil then here[#here + 1] = record end
    end
    local gone = 0
    for i = #here, 1, -1 do
        if gone >= n then break end
        if free(here[i], "solo:jimmy:" .. tostring(here[i].uid), nil) then gone = gone + 1 end
    end
    if gone > 0 then
        if not R.cleanupEmpty(base, "no_beds") then R.reassign(base.id) end
        J.log(string.format("residents: %d left base %s '%s': not enough beds", gone, base.id, base.name))
        J.emit("residentsEvicted", { baseId = base.id, count = gone })
    end
    return gone
end

-- Move one resident to another base (it needs a bed there). Returns true or nil, why.
function R.move(player, uid, toBaseId)
    local who = B().who(player)
    local record = actors() and actors().read(uid)
    local resident = R.residentOf(record)
    local from = resident and B().base(resident.baseId)
    local to = B().base(toBaseId)
    if from == nil then return nil, "not_resident" end
    if to == nil then return nil, "no_base" end
    if from.id == to.id then return nil, "already_there" end
    -- (on a mission: it belongs to the old base, which would run it on without them and call them back to its own posts)
    if type(record.memory) == "table" and record.memory.jimmyMission ~= nil then return nil, "away" end
    -- (with a player as A-Life 1.5's companion: their post waits for them home, and the move would be dropped unseen)
    if R.companionAway(record) then return nil, "companion_away" end
    if not (B().canManage(from, who.key, who.faction, who.admin) and B().canManage(to, who.key, who.faction, who.admin)) then
        return nil, "not_yours"
    end
    local have = R.headcount(to.id)
    local capacity = R.capacity(to)
    if capacity == nil then return nil, R.unknownBedsWhy(to) end
    if have + 1 > capacity then return nil, R.shortWhy(to, capacity == 0 and "no_beds" or "full") end
    local site, why = R.ensureSite(to, record.factionId, J.worldHours(), have + 1)
    if site == nil then return nil, why end
    R.pending[uid] = { baseId = to.id, index = have + 1, untilMs = J.nowMs() + R.pendingMs,
        info = { movedFrom = from.id }, reset = true }
    R.applyPending(J.nowMs())
    local fresh = registry().read(site.id)
    if fresh then registry().update(fresh.id, fresh.revision, function(s) s.garrisonDeadHours = nil s.state = "garrisoned" end) end
    if not R.cleanupEmpty(from, "moved") then R.reassign(from.id) end
    J.log(string.format("residents: %s moved %s from base %s to %s", tostring(who.key), tostring(uid), from.id, to.id))
    return true
end

-- Send the crew away (the base's people).
function R.dismiss(player, baseId)
    local who = B().who(player)
    local base = B().base(baseId)
    if base == nil then return nil, "no_base" end
    if not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    return R.leave(base, "dismissed", nil)
end

-- Hurting residents (verdicts from Standing's npcHarmed event): a deliberate killing,
-- or R.grievance.limit strikes within a day, and the crew leaves with a grudge
-- against whoever did it. Strikes: deliberate/reckless hit 1, accidental kill 2,
-- accidental hit 0 (benefit of the doubt). Friendly fire mercy: a forgiven hit never gets here; the hit that turns
-- the resident comes as one deliberate hit (FriendlyFire's npcHarmed).
-- An accidental kill replaces that player's strikes for hitting the same resident: a death in a name A-Life kept from an
-- old hit is that hit coming back, and hit + death would otherwise be the 3 that empties the base.
R.grievance = { limit = 3, windowHours = 24, strikes = { attack = 1, accidentKill = 2 } }

function R.data()
    local data = ModData.getOrCreate("ProjectALifeJimmy.Residents")
    data.grievances = type(data.grievances) == "table" and data.grievances or {}   -- baseId -> { {key, hours} }
    data.hungrySince = type(data.hungrySince) == "table" and data.hungrySince or {} -- baseId -> hours
    return data
end

-- A new attack by someone already hostile changes no status, so its row keeps its old date: renew it, or the base's
-- people would read a fight going on now as an old feud (R.oldFeud).
function R.renewFeud(key, record)
    local row = R.reputationRow(key, record.factionId)
    if row == nil or row.status ~= "hostile" then return false end
    row.atHours = J.worldHours()
    local reputation = ProjectALife.Reputation
    reputation.dirty = true
    if type(reputation.flush) == "function" then pcall(reputation.flush) end
    return true
end

function R.onHarmed(key, record, deed, verdict)
    local resident = R.residentOf(record)
    local base = resident and B().base(resident.baseId)
    if base == nil or key == nil or base.siteId == nil then return nil end
    local on_purpose = verdict == nil or verdict == "deliberate" or verdict == "reckless"
    if on_purpose then R.renewFeud(key, record) end
    if deed == "kill" and on_purpose then return R.leave(base, "killed", key) end
    local strikes = deed == "kill" and R.grievance.strikes.accidentKill or (on_purpose and R.grievance.strikes.attack or 0)
    if strikes <= 0 then return 0 end
    local hours = J.worldHours()
    local list, kept = R.data().grievances[base.id] or {}, {}
    for _, g in ipairs(list) do
        local same = deed == "kill" and g.key == key and g.uid == record.uid
        if not same and hours - (tonumber(g.hours) or 0) <= R.grievance.windowHours then kept[#kept + 1] = g end
    end
    kept[#kept + 1] = { key = key, hours = hours, strikes = strikes, uid = record.uid }
    R.data().grievances[base.id] = kept
    local total = 0
    for _, g in ipairs(kept) do if g.key == key then total = total + (tonumber(g.strikes) or 1) end end
    if total >= R.grievance.limit then return R.leave(base, "attacked", key) end
    J.log(string.format("residents: %s hurt a resident of %s (%d of %d strikes before they leave)", tostring(key), base.id, total, R.grievance.limit))
    return 0
end

function R.lightsTickWrap(original)
    return function(site, ...)
        if R.isBaseSite(site) and J.opt("Residents_BaseLights", true) ~= true then return false end
        return original(site, ...)
    end
end

J.on("npcHarmed", function(event)
    if type(event) ~= "table" or not J.enabled("residents") then return end
    local reg = actors()
    local record = reg and type(reg.read) == "function" and reg.read(event.uid) or nil
    if record ~= nil then
        local ok, err = pcall(R.onHarmed, event.key, record, event.deed, event.verdict)
        if not ok then J.log("residents harm failed: " .. tostring(err)) end
    end
end)

-- Beds in the quarters (R.countBeds: counted where loaded, else each area's saved count).
-- A bed holds as many people as it is wide (single bed or sleeping bag 1, double 2), bunk beds
-- twice that. Each of its tiles counts its share (a double bed: 4 tiles of half a place), so we
-- never need to find its "first" tile: on the dedicated server the sprite grid couldn't place a
-- bed's tiles, every tile looked like "not the first" and quarters full of beds counted 0.
-- Once a game hour per base, it logs why a count came up empty: a quarters area never counted and not loaded on this
-- machine, or loaded with no beds (and the bed-like sprite names it did see).
R.maxBeds = 30   -- a police station or hospital shouldn't house an army
R.bedLogAt, R.bedDetailAt, R.bedSig = {}, {}, {}
R.bedLogMax = 24   -- bed tiles listed per count (each tile of a bed: its share of the places)
R.staleRoomAt = {}   -- areaId -> world hour of the last "room key matches nothing" log
R.lastBedsByArea = {}   -- baseId -> { areaId -> share }: each quarters area's share in the last count (counted now, or saved)

-- An area's share is kept to 0.01 (a bed with a tile in each of two areas is half a place in each: floored, both read 0
-- and the bed was lost). Only totals and a room's own capacity are whole numbers; shares rounded to 0.01 can add up to a
-- few hundredths under the true total, hence the 0.05.
function R.bedShare(n) return math.floor((tonumber(n) or 0) * 100 + 0.5) / 100 end
function R.wholeBeds(n) return math.floor((tonumber(n) or 0) + 0.05) end

-- Is all of an area loaded here? Its ground square exists at every tile of its outline (upper floors can have no
-- square at all). While you walk away the chunks unload one by one: a count over the part still loaded read low (0 once
-- only a corner was left), stuck as the base's beds ("0 beds" when recruiting away from the base), and could send
-- residents away at the daily capacity check. Only a count over a whole area is final (R.countBeds).
function R.areaLoaded(area, cell)
    for x = area.x1, area.x2 do
        for y = area.y1, area.y2 do
            local _, sq = J.call(cell, "getGridSquare", x, y, 0)
            if sq == nil then return false end
        end
    end
    return true
end

-- Do two quarters areas share a tile? A room is on its own floor, a building on every floor.
function R.areasMeet(a, b)
    if a.x1 > b.x2 or a.x2 < b.x1 or a.y1 > b.y2 or a.y2 < b.y1 then return false end
    return a.roomId == nil or b.roomId == nil or math.floor(tonumber(a.z) or 0) == math.floor(tonumber(b.z) or 0)
end

-- The game loads the map in chunks (8 x 8 tiles in B42, from getChunkSizeInSquares): where one tile's ground square is
-- missing, so is the rest of its chunk. A count over a partly loaded area asks one tile per chunk before its others, so
-- an unloaded 80 x 80 building costs about 100 lookups, not 19,200 (every tile on every floor). 1 (ask every tile) if the
-- game doesn't say.
function R.chunkSize()
    local n = type(getChunkSizeInSquares) == "function" and tonumber(getChunkSizeInSquares()) or nil
    return n ~= nil and n >= 1 and math.floor(n) or 1
end

-- Each quarters area's share is saved on the base: base.areaBeds[id] (to 0.01), with base.areaFinal[id] = true when it
-- came from a count over the whole area. Where an area is only partly loaded here a final count stands; one never counted
-- whole is provisional: the most seen over any loaded part, only ever going up until a whole count replaces it. So an
-- area bigger than what the game keeps loaded around you rises to its real beds as you walk round it, and a count saved
-- over part of a house before 0.4.1 (no final flag: the "0 beds" report) comes back the same way.
-- Returns the total of the areas that have a count (nil if the base has no quarters, or no area has a count at all and
-- none is loaded here: an area never counted and not loaded here adds nothing and doesn't void the others), whether every
-- area's count is final, whether any area was counted now (whole or in part), whether every area was counted whole now (the
-- only total the daily capacity check trusts: a kept final count can be stale by now), and the names of the areas with no
-- count (so a total with any is a floor, never the whole).
function R.countBeds(baseId)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil or IsoFlagType == nil then return nil end
    B().upgradeRooms(baseId, cell)   -- rooms marked before 0.4.1 (their neighbours shared the id)
    local base = B().base(baseId)
    if base ~= nil then
        base.areaBeds = type(base.areaBeds) == "table" and base.areaBeds or {}
        base.areaFinal = type(base.areaFinal) == "table" and base.areaFinal or {}
    end
    local stored, final = base and base.areaBeds or {}, base and base.areaFinal or {}
    local unknown, allFinal, anyFresh, allWhole, changed = {}, true, false, true, false
    local total, loaded, squares, objectsSeen, bedNamed, quarters, asked, known = 0, false, 0, 0, {}, 0, 0, 0
    -- Rooms first, then whole buildings, each tile once: a bed in a marked room belongs to that room. Built in two passes,
    -- not sorted: Kahlua's table.sort is a quicksort that shuffles equal items, so two overlapping buildings could swap
    -- which one claims the shared tiles from one count to the next (a kept count from one order plus a fresh one from the
    -- other read a bed twice or not at all).
    local list, byArea, counted, detail, beds = {}, {}, {}, {}, {}
    for _, a in ipairs(B().quartersOf(baseId)) do if a.roomId ~= nil then list[#list + 1] = a end end
    for _, a in ipairs(B().quartersOf(baseId)) do if a.roomId == nil then list[#list + 1] = a end end
    -- One square's beds: its share of the places of the best bed on it (a tile counts once: a mattress laid on a bed
    -- frame is two bed objects on one square) and what the bed log wants from it. A bed with no sprite grid on a dedicated
    -- server (R.bedPlaces) isn't added here but kept in `loose`, one map for the whole count with each tile's area
    -- (`current`): once every area is walked its groups are formed (Bd.looseGroups) and each goes to the area holding its
    -- corner tile, so a bed split by two areas' edge counts once, in one of them.
    local loose, current = {}, nil
    local function placesOn(square, x, y, z)
        local best, bestInfo = 0, nil
        local okObjects, objects = J.call(square, "getObjects")
        local _, size = J.call(okObjects and objects or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local object = objects:get(i)
            objectsSeen = objectsSeen + 1
            local places, info = R.bedPlaces(object)
            if places > best then best, bestInfo = places, info end
            if places == 0 and #bedNamed < 6 then
                local _, sprite = J.call(object, "getSpriteName")
                if type(sprite) == "string" and string.find(string.lower(sprite), "bed", 1, true) then bedNamed[#bedNamed + 1] = sprite end
            end
        end
        if best <= 0 then return 0 end
        if #beds < R.bedLogMax then
            beds[#beds + 1] = string.format("%d,%d,%d %s '%s' group '%s' grid %s%s: %.2f", x, y, z, tostring(bestInfo and bestInfo.sprite),
                tostring(bestInfo and bestInfo.name), tostring(bestInfo and bestInfo.group), tostring(bestInfo and bestInfo.grid),
                bestInfo and bestInfo.bunk and " bunk" or "", best)
        end
        if bestInfo ~= nil and bestInfo.loose then
            loose[z] = loose[z] or {}
            loose[z][x .. "," .. y] = { x = x, y = y, label = bestInfo.label, share = best, owner = current }
            return 0
        end
        return best
    end
    -- One rectangle's squares over the floors (a is an area, or a plain rectangle): every tile not counted before adds its
    -- beds to `here`. scanAll false looks only at the first chunk column (an area whose count stands, except tiles a later
    -- area shares).
    local here, tiles, seen
    local chunk = R.chunkSize()
    local function walk(a, floors, scanAll)
        for cx = math.floor(a.x1 / chunk), scanAll and math.floor(a.x2 / chunk) or math.floor(a.x1 / chunk) - 1 do
            for cy = math.floor(a.y1 / chunk), math.floor(a.y2 / chunk) do
                local bx1, by1 = math.max(a.x1, cx * chunk), math.max(a.y1, cy * chunk)
                local bx2, by2 = math.min(a.x2, cx * chunk + chunk - 1), math.min(a.y2, cy * chunk + chunk - 1)
                asked = asked + 1
                local _, probe = J.call(cell, "getGridSquare", bx1, by1, 0)
                for x = bx1, probe ~= nil and bx2 or bx1 - 1 do   -- (that chunk not loaded: none of it asked)
                    for y = by1, by2 do
                        local ground = probe
                        if x ~= bx1 or y ~= by1 then
                            asked = asked + 1
                            local _, sq = J.call(cell, "getGridSquare", x, y, 0)
                            ground = sq
                        end
                        for _, z in ipairs(ground ~= nil and floors or {}) do   -- (no ground square: none above it either)
                            local square = ground
                            if z ~= 0 then
                                asked = asked + 1
                                square = B().tileIn(a, cell, x, y, z)
                            elseif a.roomId ~= nil and not B().inRoom(a, ground) then
                                square = nil
                            end
                            local key = x .. "," .. y .. "," .. z
                            seen = seen or square ~= nil
                            if square ~= nil and not counted[key] then
                                counted[key] = true
                                loaded, squares, tiles = true, squares + 1, tiles + 1
                                here = here + placesOn(square, x, y, z)
                            end
                        end
                    end
                end
            end
        end
    end
    -- First every area is walked (the loose beds of all of them are gathered), then each area's share is settled.
    local rows = {}
    for index, area in ipairs(list) do
        quarters = quarters + 1
        current = index
        here, tiles, seen = 0, 0, false   -- seen: any of its squares loaded here (some may be a room's, counted first)
        local id, name = area.id or ("area" .. quarters), tostring(area.roomName or area.id)
        local before = tonumber(stored[id])
        local whole = R.areaLoaded(area, cell)
        -- A final count that isn't all loaded here stands as it is: its tiles are only looked at when an area after it
        -- shares some (they're its, not the later one's).
        local scan = whole or before == nil or final[id] ~= true
        for later = index + 1, #list do
            if scan then break end
            scan = R.areasMeet(area, list[later])
        end
        local floors = B().floorsOf(area)
        walk(area, floors, scan)
        local stale = false
        if area.roomId ~= nil and whole and not seen then
            -- Every tile of the outline is loaded and none is in the room: the room's saved key no longer matches the one
            -- the game gives it (a map update, a save from another version), so it never would. Read the key off the
            -- outline (most of its tiles are one room) and keep it, so the count and everything else that reads the area
            -- (bed assignment, rest spots) agree on its room; where no room is most of it, the room stays uncounted.
            local fixed = B().rekeyRoom(baseId, area, cell)
            stale = fixed == nil   -- (no beds seen in it: not a whole count of 0, the room's beds are unknown)
            if fixed ~= nil then
                walk(area, floors, true)
            elseif J.worldHours() - (R.staleRoomAt[id] or -math.huge) >= 1 then
                R.staleRoomAt[id] = J.worldHours()
                J.log(string.format("residents: quarters room '%s' at %s: its saved room key matches no tile of its outline and no other room is most of it: its beds aren't counted (mark the room again)",
                    name, tostring(baseId)))
            end
        end
        rows[index] = { area = area, id = id, name = name, before = before, whole = whole and not stale, here = here, tiles = tiles, seen = seen }
    end
    for _, group in ipairs(R.bedGroups.looseGroups(loose)) do
        local row = rows[group.owner]
        if row ~= nil then row.here = row.here + group.places end
    end
    for _, row in ipairs(rows) do
        local area, id, name, before, whole, here, tiles, seen = row.area, row.id, row.name, row.before, row.whole, row.here, row.tiles, row.seen
        local isFinal = false
        here = R.bedShare(here)
        local share = nil
        if whole then
            share, isFinal, anyFresh = here, true, true
            detail[#detail + 1] = string.format("%s: %.2f on %d tiles", name, here, tiles)
        elseif before ~= nil and final[id] == true then   -- partly loaded here: its whole count stands
            share, isFinal = before, true
            detail[#detail + 1] = string.format("%s: %.2f (last whole count; not all loaded here)", name, before)
        elseif seen then   -- partly loaded and never counted whole: at least what's loaded here holds
            share, anyFresh = math.max(before or 0, here), true
            detail[#detail + 1] = string.format("%s: at least %.2f (%.2f on the %d tiles loaded here; never all loaded at once)",
                name, share, here, tiles)
        elseif before ~= nil then
            share = before
            detail[#detail + 1] = string.format("%s: at least %.2f (not loaded here; never all loaded at once)", name, before)
        else
            unknown[#unknown + 1] = B().quartersName(area)   -- never counted and nothing of it loaded: no number to stand on
        end
        if not isFinal then allFinal = false end
        if not whole then allWhole = false end
        if share ~= nil then
            known = known + 1
            byArea[id] = share
            total = total + share
            -- saved even when another area is unknown: rooms' own capacity (R.areaCapacity) reads them
            if base ~= nil and (stored[id] ~= share or (final[id] == true) ~= isFinal) then
                stored[id], final[id], changed = share, isFinal or nil, true
            end
        end
    end
    R.lastBedsByArea[baseId] = byArea
    if changed then B().transmit() end
    local hours = J.worldHours()
    if known == 0 then
        if quarters > 0 and hours - (R.bedLogAt[baseId] or -math.huge) >= 1 then
            R.bedLogAt[baseId] = hours
            J.log(string.format("residents: can't count beds at %s: no quarters area has ever been counted and none of it is loaded here (%d area(s), %d squares asked)",
                tostring(baseId), quarters, asked))
        end
        return nil
    end
    if #unknown > 0 and hours - (R.bedLogAt[baseId] or -math.huge) >= 1 then
        R.bedLogAt[baseId] = hours
        J.log(string.format("residents: beds at %s are only partly counted: %s never counted and not loaded here (%d of %d area(s) known, %d squares asked)",
            tostring(baseId), table.concat(unknown, ", "), known, quarters, asked))
    end
    total = math.min(R.wholeBeds(total), R.maxBeds)
    if hours - (R.bedDetailAt[baseId] or -math.huge) >= 1 then
        R.bedDetailAt[baseId] = hours
        J.log(string.format("residents: beds at %s: %d (%s)", tostring(baseId), total, table.concat(detail, ", ")))
    end
    -- Each bed tile it counted, whenever what it found changes (a bunk that counted as one bed shows why: its grid and
    -- group). Every tile of a bed carries its share, so a 2-tile bed shows two lines.
    local sig = table.concat(beds, ";")
    if loaded and R.bedSig[baseId] ~= sig then
        R.bedSig[baseId] = sig
        for _, line in ipairs(beds) do J.log("residents: bed tile at " .. tostring(baseId) .. ": " .. line) end
        if #beds >= R.bedLogMax then J.log("residents: (more bed tiles at " .. tostring(baseId) .. " not listed)") end
    end
    if total == 0 and loaded and hours - (R.bedLogAt[baseId] or -math.huge) >= 1 then
        R.bedLogAt[baseId] = hours
        J.log(string.format("residents: no beds found in %s's quarters (%d squares loaded, %d objects; bed-like sprites not counted: %s)",
            tostring(baseId), squares, objectsSeen, #bedNamed > 0 and table.concat(bedNamed, ", ") or "none"))
    end
    return total, allFinal, anyFresh, allWhole, unknown
end

-- How many tiles of a sprite grid are beds (IsoSpriteGrid getSpriteCount / getSpriteFromIndex, each sprite's bed flag),
-- else all (whole: its width x height). A bed's places are shared over its bed tiles only: a big tent (camping_04) is a
-- 2 x 4 grid with one bed tile, which got an eighth of the tent. Kept per grid (a grid is the sprites' own, it never changes).
R.gridBeds = setmetatable({}, { __mode = "k" })
function R.gridBedTiles(grid, whole)
    local kept = R.gridBeds[grid]
    if kept ~= nil then return kept end
    local _, count = J.call(grid, "getSpriteCount")
    local n = 0
    for i = 0, (tonumber(count) or 0) - 1 do
        local _, sprite = J.call(grid, "getSpriteFromIndex", i)
        local _, props = J.call(sprite, "getProperties")
        local _, isBed = J.call(props, "has", IsoFlagType.bed)
        if isBed == true then n = n + 1 end
    end
    local out = n > 0 and math.min(n, whole) or whole
    R.gridBeds[grid] = out
    return out
end

-- This tile's share of a bed's places (0 for anything else).
function R.bedPlaces(object)
    local _, props = J.call(object, "getProperties")
    local _, isBed = J.call(props, "has", IsoFlagType.bed)
    if isBed ~= true then return 0 end
    -- The game flags everything you can sleep on as a bed - chairs, couches, benches, pews, toilets, tables - and
    -- gives most of them a BedType of badBed / averageBed like real beds (an office chair is a badBed). Only the
    -- tile's name tells them apart: Bed, Beds (bunks, twins), Mattress, Sleeping Bag.
    local _, name = J.call(props, "get", "CustomName")
    local _, group = J.call(props, "get", "GroupName")
    if type(name) == "string" and name ~= "" then
        local lower, found = string.lower(name), false
        for _, word in ipairs(R.bedWords) do if string.find(lower, word, 1, true) then found = true break end end
        if not found then return 0 end
    else
        -- no name (a modded tile): trust the BedType unless it says chair (CustomTileProps' badChair / averageChair)
        local _, bedType = J.call(props, "get", "BedType")
        if type(bedType) == "string" and string.find(string.lower(bedType), "chair", 1, true) then return 0 end
    end
    local _, sprite = J.call(object, "getSprite")
    local _, grid = J.call(sprite, "getSpriteGrid")
    local places, tiles, loose = 1, 1, false
    local lowerName = type(name) == "string" and string.lower(name) or ""
    local camp = false
    for _, word in ipairs(R.campWords) do if string.find(lowerName, word, 1, true) then camp = true end end
    if grid ~= nil then
        local _, w = J.call(grid, "getWidth")
        local _, h = J.call(grid, "getHeight")
        w, h = math.max(1, tonumber(w) or 1), math.max(1, tonumber(h) or 1)
        places, tiles = math.min(w, h), R.gridBedTiles(grid, w * h)
        if camp then places = 1 end
    elseif R.dedicatedServer() then
        -- No sprite grid on a dedicated server: the tile can't say how big its bed is. Each tile is half a bed's places, as
        -- a bed is Bd.bedLength tiles long; the tiles of one bed add up where they are grouped (R.bedGroups.looseGroups,
        -- and the bed groups the beds are assigned in), so a two-tile bed is one place, not two. Everywhere else a tile
        -- with no grid is a single-tile bed (cot, mattress, sleeping bag): one place.
        tiles = R.bedGroups ~= nil and R.bedGroups.bedLength or 2
        loose = true
    end
    -- vanilla bunks: "Beds" in group "Bunk" (Bunk Beds) or group "Twin" (shown as Comfortable Bunk Beds). "Twin" alone
    -- also names twin-size single beds, so it counts only on a tile called "Beds", as the vanilla one is.
    local lowerGroup = type(group) == "string" and string.lower(group) or ""
    local bunk = string.find(lowerName, "bunk", 1, true) or string.find(lowerGroup, "bunk", 1, true)
        or (lowerGroup == "twin" and lowerName == "beds")
    if bunk then places = places * 2 end
    -- what this tile said (the bed log: a count that looks wrong can be read from the server log)
    local _, spriteName = J.call(object, "getSpriteName")
    local _, gw = J.call(grid, "getWidth")
    local _, gh = J.call(grid, "getHeight")
    local label = tostring(name or "") .. "|" .. tostring(group or "")   -- (as R.bedGroups.labelOn names a tile)
    if label == "|" then label = tostring(spriteName or "bed") end
    return places / tiles, { sprite = spriteName, name = name, group = group, bunk = bunk and true or false, label = label,
        loose = loose, grid = grid ~= nil and (tostring(gw) .. "x" .. tostring(gh)) or "none" }
end

-- What the base's saved counts add up to: the areas that have one (an area never counted adds nothing, R.uncountedAreas
-- names it), nil when none has (or there is no quarters).
function R.keptBeds(base)
    local stored, list, total, known = type(base.areaBeds) == "table" and base.areaBeds or {}, B().quartersOf(base.id), 0, 0
    for _, a in ipairs(list) do
        local n = tonumber(stored[a.id])
        if n ~= nil then total, known = total + n, known + 1 end
    end
    if known == 0 then return nil end
    return math.min(R.wholeBeds(total), R.maxBeds)
end

-- The names of the base's quarters areas with no saved count (never counted: not loaded on this machine since they were
-- marked). Empty with the beds set by hand. A count of the others stands, but short of what the base may really have.
function R.uncountedAreas(base)
    local out = {}
    if tonumber(base.bedsOverride) ~= nil then return out end
    local stored = type(base.areaBeds) == "table" and base.areaBeds or {}
    for _, a in ipairs(B().quartersOf(base.id)) do
        if tonumber(stored[a.id]) == nil then out[#out + 1] = B().quartersName(a) end
    end
    return out
end

-- The same as of the last R.beds for this base (it runs with every R.capacity, so it's current where a refusal is made).
R.uncountedNow = {}
function R.uncountedList(base)
    if tonumber(base.bedsOverride) ~= nil then return {} end
    return R.uncountedNow[base.id] or R.uncountedAreas(base)
end

-- The names for a message: the first three, then "...".
function R.namesList(names)
    local first = {}
    for i = 1, math.min(3, #names) do first[i] = tostring(names[i]) end
    return table.concat(first, ", ") .. (#names > 3 and ", ..." or "")
end

-- The base's beds, kept on the base for the menus (base.beds): counted where the quarters are loaded, and what the saved
-- counts add up to where they aren't (R.countBeds; R.keptBeds when there's no cell to count in). An area never counted
-- adds nothing: the total of the others stands, base.bedsUncounted says how many are missing (the menus show "at least"
-- and no warning about too few beds), and the whole count isn't "whole" (the daily check ignores it). nil only while no
-- quarters area has ever been counted (or there are none): nobody can move in then (base.beds nil too, so the menus say
-- "not counted yet" rather than an old number). Also returns whether every quarters area was counted whole just now (the
-- stores tick hands that to the daily capacity check instead of it counting again).
-- An admin's override (base.bedsOverride, Debug > Beds at <base>) replaces the count while set.
function R.beds(base)
    local override = tonumber(base.bedsOverride)
    if override ~= nil then
        R.uncountedNow[base.id] = {}
        if base.beds ~= override or base.bedsUncounted ~= nil then base.beds, base.bedsUncounted = override, nil B().transmit() end
        return override, false
    end
    local n, _, _, whole, unknown = R.countBeds(base.id)
    local names
    if n == nil then n, names = R.keptBeds(base), R.uncountedAreas(base)
    else names = type(unknown) == "table" and unknown or {} end
    R.uncountedNow[base.id] = names
    local missing = n ~= nil and #names > 0 and #names or nil
    if n ~= base.beds or missing ~= base.bedsUncounted then base.beds, base.bedsUncounted = n, missing B().transmit() end
    return n, n ~= nil and whole == true and missing == nil
end

-- A quarters area added, removed, re-roled or re-keyed changes what the areas around it count (rooms are counted before
-- whole buildings, each tile once): marking a room inside a quarters building, a kept count of the building still held
-- the room's beds (counted twice once the room was loaded); unmarking it, the building's count lacked them (and the
-- daily check could send people away). So the saved counts of that area and of every quarters area overlapping it are
-- forgotten, and they're counted again. Returns how many were forgotten.
function R.forgetBeds(base, event)
    local rect, ids, n = type(event.rect) == "table" and event.rect or nil, {}, 0
    if event.areaId ~= nil then ids[event.areaId] = true end
    local z = tonumber(event.z)   -- (a room's floor; nil for a building: every floor)
    local changed = rect and { x1 = rect.x1, y1 = rect.y1, x2 = rect.x2, y2 = rect.y2, roomId = z ~= nil and "room" or nil, z = z }
    for _, a in ipairs(changed and B().quartersOf(base.id) or {}) do
        if R.areasMeet(a, changed) then ids[a.id] = true end
    end
    local stored = type(base.areaBeds) == "table" and base.areaBeds or {}
    local final = type(base.areaFinal) == "table" and base.areaFinal or {}
    local last = R.lastBedsByArea[base.id] or {}
    for id in pairs(ids) do
        if stored[id] ~= nil or final[id] ~= nil then n = n + 1 end
        stored[id], final[id], last[id] = nil, nil, nil
    end
    return n
end

J.on("baseAreasChanged", function(event)
    if type(event) ~= "table" or (event.role ~= "quarters" and event.oldRole ~= "quarters") then return end
    local base = B().base(event.baseId)
    if base == nil then return end
    local n = R.forgetBeds(base, event)
    if n > 0 then J.log(string.format("residents: quarters changed at %s (%s): %d saved bed count(s) forgotten, counted again",
        tostring(base.id), tostring(event.why), n)) end
end)

-- ---------------------------------------------------------------- rooms
-- Each resident belongs to one quarters area (a room, or a whole building) and sleeps only there. An area
-- takes as many as it has beds (with beds set by hand, the number is shared out over the areas).
function R.areaCapacity(base)
    local out, quarters = {}, B().quartersOf(base.id)
    local override = tonumber(base.bedsOverride)
    if override ~= nil then
        for i, a in ipairs(quarters) do out[a.id] = math.floor(override / #quarters) + (i <= override % #quarters and 1 or 0) end
        return out
    end
    local known = type(base.areaBeds) == "table" and base.areaBeds or {}
    for _, a in ipairs(quarters) do out[a.id] = R.wholeBeds(known[a.id]) end   -- (shares are kept to 0.01)
    return out
end

-- A resident's quarters area, if they have one that still exists.
function R.roomOf(base, record)
    local resident = R.residentOf(record)
    local id = resident and resident.room
    if id == nil then return nil end
    for _, a in ipairs(B().quartersOf(base.id)) do if a.id == id then return a end end
    return nil
end

-- Residents per quarters area: { areaId -> count }: the records (residents, else the base's), and the people away on a
-- mission, whose records are gone while they are out but whose snapshots keep their room (docs/schedule.md S17b). A bed
-- stays theirs: nobody is placed in it (R.assignRooms) or moved into it (R.moveToRoom) while they are out, and the room
-- counts in the faction window say so, so a party coming home has its beds.
function R.roomCounts(base, residents)
    local out = {}
    local function count(r)
        local room = R.roomOf(base, r)
        if room then out[room.id] = (out[room.id] or 0) + 1 end
    end
    for _, r in ipairs(residents or R.residents(base.id)) do count(r) end
    local Ms = R.missions
    for _, a in ipairs(Ms and type(Ms.awayRecords) == "function" and Ms.awayRecords(base.id) or {}) do count(a) end
    return out
end

local function setRoom(record, areaId)
    local reg = actors()
    return reg and reg.update(record.uid, record.revision, function(x)
        if type(x.memory.jimmyResident) == "table" then x.memory.jimmyResident.room = areaId end
    end) ~= nil
end

-- Give everyone without a (valid) room one with a free bed, emptiest first. Returns how many placed.
function R.assignRooms(base)
    local residents = R.residents(base.id)
    local cap, counts, placed = R.areaCapacity(base), R.roomCounts(base, residents), 0
    for _, r in ipairs(residents) do
        if R.roomOf(base, r) == nil then
            local best, bestFree
            for _, a in ipairs(B().quartersOf(base.id)) do
                local free = (cap[a.id] or 0) - (counts[a.id] or 0)
                if free > 0 and (bestFree == nil or free > bestFree) then best, bestFree = a, free end
            end
            if best and setRoom(r, best.id) then
                counts[best.id] = (counts[best.id] or 0) + 1
                placed = placed + 1
            end
        end
    end
    if placed > 0 then R.rest.cache = {} if R.reassign then pcall(R.reassign, base.id) end end
    return placed
end

-- A player moves a resident to another quarters area (nil: let them be placed). Returns true or nil, why.
function R.moveToRoom(record, base, areaId)
    if areaId ~= nil then
        local area
        for _, a in ipairs(B().quartersOf(base.id)) do if a.id == areaId then area = a end end
        if area == nil then return nil, "no_room" end
        local current = R.roomOf(base, record)
        if current == nil or current.id ~= areaId then
            if (R.roomCounts(base)[areaId] or 0) >= (R.areaCapacity(base)[areaId] or 0) then return nil, "room_full" end
        end
    end
    if not setRoom(record, areaId) then return nil, "moving" end
    R.rest.cache = {}
    if areaId == nil then R.assignRooms(base) end
    if R.reassign then pcall(R.reassign, base.id) end
    return true
end

-- Admin: set (or with nil, clear) a base's beds by hand, for when counting them fails. Returns the
-- base or nil, why.
R.bedsOverrideMax = 30
function R.setBedsOverride(player, baseId, beds)
    if not J.isAdminPlayer(player) then return nil, "admin" end
    local base = B().base(baseId)
    if base == nil then return nil, "no_base" end
    beds = tonumber(beds)
    if beds ~= nil then beds = math.max(0, math.min(R.bedsOverrideMax, math.floor(beds))) end
    base.bedsOverride = beds
    if beds == nil then base.beds = nil pcall(R.beds, base) else base.beds = beds end
    B().transmit()
    J.log(string.format("residents: beds at %s '%s' %s by %s", base.id, tostring(base.name),
        beds and ("set to " .. beds) or "counted again", tostring(J.playerKey(player))))
    return base
end

J.command("baseBeds", function(player, args)
    if type(args) ~= "table" then return end
    local base, why = R.setBedsOverride(player, args.baseId, args.beds)
    if base == nil then return J.notice(player, why == "admin" and "IGUI_ALJ_AdminOnly" or "IGUI_ALJ_Residents_NoSuchBase") end
    if base.bedsOverride then J.notice(player, "IGUI_ALJ_Residents_BedsSet", tostring(base.name), base.bedsOverride)
    else J.notice(player, "IGUI_ALJ_Residents_BedsCounted", tostring(base.name), tostring(base.beds or "?")) end
end)

-- How many may live here: beds (when beds are needed, J.bedRule), capped by Base_MaxResidents.
function R.capacity(base)
    local cap = tonumber(J.opt("Base_MaxResidents", 12)) or 12
    if J.bedRule() ~= "needed" then return cap end
    local beds = R.beds(base)
    if beds == nil then return nil end
    return math.min(cap, beds)
end

-- Why a base has no bed count: no quarters at all (going there won't help), else quarters never counted.
function R.unknownBedsWhy(base)
    return #B().quartersOf(base.id) == 0 and "no_quarters" or "beds_unknown"
end

-- A refusal for too little room ("full", "no_beds") where some quarters were never counted: they may hold the room, so
-- the reason is the uncounted beds, which a visit fixes. Any other reason stays.
function R.shortWhy(base, why)
    if (why == "full" or why == "no_beds") and #R.uncountedList(base) > 0 then return "beds_unknown" end
    return why
end

-- A refusal's text key and its argument for a base: "beds_unknown" names the quarters not counted when it can.
function R.explainKeyAt(why, base)
    if why == "beds_unknown" and base ~= nil then
        local names = R.uncountedList(base)
        if #names > 0 then return "IGUI_ALJ_Residents_BedsUnknownAt", R.namesList(names) end
    end
    return refusals[why]
end
function R.explainAt(why, base)
    local key, arg = R.explainKeyAt(why, base)
    return key and J.t(key, arg) or tostring(why)
end

-- Room at base for a crew of n: the free places (nil while the beds aren't known), and why the crew can't move in, or
-- nil when they can.
function R.inviteRoom(base, n)
    local capacity = R.capacity(base)
    if capacity == nil then return nil, R.unknownBedsWhy(base) end
    local have = R.headcount(base.id)
    local free = math.max(0, capacity - have)
    if n <= free then return free, nil end
    local cap = tonumber(J.opt("Base_MaxResidents", 12)) or 12
    if have == 0 and capacity == 0 and cap > 0 then return free, R.shortWhy(base, "no_beds") end
    return free, R.shortWhy(base, (n > cap - have) and "full_cap" or "full")
end

local function playerPositions()
    local out = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = players:get(i)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) then out[#out + 1] = { x = x, y = y } end
    end
    if #out == 0 and type(getSpecificPlayer) == "function" then
        local p = getSpecificPlayer(0)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) then out[1] = { x = x, y = y } end
    end
    return out
end
R.playerPositions = playerPositions

local function clear(x, y, players, radius)
    for _, p in ipairs(players) do
        if (p.x - x) ^ 2 + (p.y - y) ^ 2 < radius * radius then return false end
    end
    return true
end

-- Where an NPC really is: its shell (on screen), else the record (A-Life only writes
-- positions back at saves, so an on-screen record's worldPosition can be stale).
function R.livePosition(record)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[record.uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    if shell ~= nil then
        local okX, x = J.call(shell, "getX")
        local okY, y = J.call(shell, "getY")
        local _, z = J.call(shell, "getZ")
        if okX and okY and tonumber(x) and tonumber(y) then return x, y, J.floorOf(z) end
    end
    local x, y = J.xy(record.worldPosition)
    if x == nil then return nil end
    return x, y, J.floorOf(record.worldPosition.z)   -- (and their floor)
end

-- Long walks fail (the game's pathfinding gives up past a few dozen tiles), so an
-- on-screen resident far from their target (post, or a mission's exit) walks it in
-- legs: their post is a point R.leg.length tiles along the way, moved on as they go.
-- No progress for a few ticks: the leg is angled off to find a way round.
R.leg = { length = 20, far = 30, slack = 6, stuckTicks = 4, snapTicks = 5, snapReach = 60, snapClear = 12, followSlack = 3, followReach = 30 }

-- Where the player a follow order (an escort's too) is after stands, when they're online within followReach of the NPC at
-- x, y: x, y, z. Nil otherwise (a hold, a player gone or far off).
function R.followAnchor(order, x, y)
    if type(order) ~= "table" or order.kind ~= "follow" or order.player == nil then return nil end
    local player = J.playerByKey(order.player)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    px, py = tonumber(px), tonumber(py)
    if px == nil or py == nil or (px - x) ^ 2 + (py - y) ^ 2 > R.leg.followReach ^ 2 then return nil end
    return px, py, math.floor(tonumber(pz) or 0)
end

-- Nobody can see this spot: no player within snapClear tiles, and none looking at it.
function R.unseen(x, y)
    for _, p in ipairs(playerPositions()) do
        if (p.x - x) ^ 2 + (p.y - y) ^ 2 <= R.leg.snapClear ^ 2 then return false end
    end
    return true
end

-- How far a snap may move a shell: A-Life's Watchdog reads a jump of more than Watchdog.maximumStep tiles between two
-- checks as "shell_displaced" and stores the NPC (dormant). The hosted game's resident #51 was snapped 32.6 tiles and
-- vanished that way (then stuck at home: waking at home would make that a loop). So at most maximumStep - 2.
function R.snapStep()
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local step = type(watchdog) == "table" and tonumber(watchdog.maximumStep) or nil
    return math.max(2, (step or 20) - 2)
end

local function liveShell(record)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[record.uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

local function tileCentreDistance(x, y, spot)
    return math.sqrt((math.floor(spot.x) + 0.5 - x) ^ 2 + (math.floor(spot.y) + 0.5 - y) ^ 2)
end

-- Where a stuck resident at (x, y) is snapped towards target: the target itself when it's within R.snapStep(), else the
-- tile that far along the way (backing off a tile at a time, to half way) that's free floor. Stuck above ground outside
-- any building (a roof, or a tower or balcony players built), their target's floor is tried first at each tile: the ground
-- for a spot on the ground, their own floor for a post up a tower. nil: nowhere to put them.
function R.snapPoint(record, x, y, target)
    local step = R.snapStep()
    local _, z = J.call(liveShell(record), "getZ")
    z = J.floorOf(tonumber(z) or tonumber(type(record.worldPosition) == "table" and record.worldPosition.z))
    local okCell, cell = pcall(getCell)
    if not okCell then cell = nil end
    if tileCentreDistance(x, y, target) <= step then
        local tz = math.floor(target.z or 0)
        if tz ~= z and cell ~= nil then   -- up or down a floor: only onto real floor
            local _, sq = J.call(cell, "getGridSquare", math.floor(target.x), math.floor(target.y), tz)
            if not freeFloor(sq) then return nil end
        end
        return { x = target.x, y = target.y, z = tz }
    end
    local dx, dy = target.x - x, target.y - y
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= 0 then return nil end
    local floors = { z }
    local targetFloor = J.floorOf(target.z)
    if z > 0 and targetFloor ~= z and cell ~= nil then
        local _, here = J.call(cell, "getGridSquare", math.floor(x), math.floor(y), z)
        local _, building = J.call(here, "getBuilding")
        if here ~= nil and building == nil then floors = { targetFloor, z } end
    end
    for k = step, math.ceil(step / 2), -1 do
        for _, fz in ipairs(floors) do
            local spot = { x = math.floor(x + dx / d * k), y = math.floor(y + dy / d * k), z = fz }
            if tileCentreDistance(x, y, spot) <= step then
                if cell == nil then return spot end   -- (nothing to check against)
                local _, sq = J.call(cell, "getGridSquare", spot.x, spot.y, fz)
                if freeFloor(sq) then return spot end
            end
        end
    end
    return nil
end

-- Move an on-screen resident straight to spot (their shell, and their record). Not on a multiplayer
-- server for a resident a client runs: moving the server's copy doesn't move them there (the client carries
-- on from where it was and reports that back), so it only made them jump about for others. Never further than
-- R.snapStep() (A-Life would store them).
function R.snap(record, spot)
    local shell = liveShell(record)
    local executor = ProjectALife and ProjectALife.Executor
    if shell ~= nil and executor and type(executor.serverDelegates) == "function" and executor.serverDelegates() then
        local _, owner = J.call(shell, "getOwnerPlayer")
        if owner ~= nil then return false end
    end
    local fromX, fromY = R.livePosition(record)
    if fromX ~= nil and tileCentreDistance(fromX, fromY, spot) > R.snapStep() then return false end
    local x, y, z = math.floor(spot.x) + 0.5, math.floor(spot.y) + 0.5, spot.z or 0
    if shell ~= nil then
        local ledger = ProjectALife.ActionLedger
        if ledger and type(ledger.cancelActor) == "function" then pcall(ledger.cancelActor, record.uid, record.generation, "jimmy_snap") end   -- (by uid and generation, as A-Life keys them)
        J.call(shell, "setX", x) J.call(shell, "setY", y) J.call(shell, "setZ", z)
        J.call(shell, "setLastX", x) J.call(shell, "setLastY", y) J.call(shell, "setLastZ", z)   -- (B42 has no setLx; setX sets next)
    end
    R.server.snapped = (R.server.snapped or 0) + 1
    J.log(string.format("residents: %s was stuck; moved to %d,%d,%d", tostring(record.uid), math.floor(x), math.floor(y), J.floorOf(z)))
    return actors().update(record.uid, record.revision, function(r)
        r.worldPosition = { x = x, y = y, z = z }
        r.memory.garrisonPost = centre(spot)
        r.memory.home = centre(spot)
    end) ~= nil
end
R.walking = R.walking or {}

-- Fighting: A-Life's decision state where their AI runs here (single player, a client's own), else the activity the
-- record carries (reported by whoever runs them).
function R.fighting(record)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[record.uid] or nil
    return (type(state) == "table" and state.kind == "combat") or record.activity == "combat"
end

-- Someone the stuck snap must leave alone: following or holding for a player (jimmyOrder), on an escort, or in a fight.
-- Standing still is what those do (a follower whose player stopped, a gunner holding a line), and the snap pulled an
-- escort back to his post mid-escort (the 2026-09-28 full test).
function R.snapExempt(record)
    local m = record.memory
    return type(m.jimmyOrder) == "table" or (type(m.jimmyMission) == "table" and m.jimmyMission.kind == "escort")
        or m.jimmyAlert ~= nil or R.fighting(record)
end

function R.walk(record)
    local m = record.memory
    if type(m.jimmyTarget) ~= "table" then
        if type(m.garrisonPost) ~= "table" then return false end
        m = nil   -- older residents: adopt their post as the target
        actors().update(record.uid, record.revision, function(r)
            r.memory.jimmyTarget = { x = r.memory.garrisonPost.x, y = r.memory.garrisonPost.y, z = r.memory.garrisonPost.z or 0 }
            r.memory.jimmyTargetHold = r.memory.holdPost == true
        end)
        return false
    end
    local x, y, wz = R.livePosition(record)
    if x == nil then return false end
    local target, post = m.jimmyTarget, m.garrisonPost
    local function same(a, b) return type(a) == "table" and math.floor(a.x) == math.floor(b.x) and math.floor(a.y) == math.floor(b.y)
        and math.floor(a.z or 0) == math.floor(b.z or 0) end
    local dx, dy = target.x - x, target.y - y
    local d = math.sqrt(dx * dx + dy * dy)
    local state = R.walking[record.uid] or {}
    -- Not counted while the snap leaves them alone: standing still is what those do, and a count run up over a 30-minute
    -- hold snapped them the minute it ended, or turned the first leg home 180 degrees (verify, 2026-09-28).
    local exempt = R.snapExempt(record)
    if state.x ~= nil and math.abs(state.x - x) + math.abs(state.y - y) < 1 and not exempt then state.stuck = (state.stuck or 0) + 1 else state.stuck = 0 end
    state.x, state.y = x, y
    R.walking[record.uid] = state
    -- Stuck (no progress for a few minutes) and nobody watching: put them there, or R.snapStep() tiles along the way.
    -- (never while chasing a zombie: its tile can be somewhere they can't get to - upstairs with the stairs gone; nor
    -- following someone, escorting or fighting: R.snapExempt)
    if state.stuck >= R.leg.snapTicks and d > 2 and d <= R.leg.snapReach and not exempt and R.unseen(x, y) then
        local spot = R.snapPoint(record, x, y, target)
        if spot ~= nil and R.unseen(spot.x, spot.y) and R.snap(record, spot) then R.walking[record.uid] = nil return true end
    end
    -- Following a player (their order) or on an escort: no legs home. A-Life's combat leash (6 tiles) is round garrisonPost,
    -- and a leg put it up to 20 tiles back towards home, where A-Life held an escort still short of a fight by the player:
    -- it stays within followSlack of the player they follow (online, within followReach), else of where they are, so the
    -- leash moves with the player through a fight. The order walks them; home again when it ends.
    if type(m.jimmyOrder) == "table" or (type(m.jimmyMission) == "table" and m.jimmyMission.kind == "escort") then
        local ax, ay, az = R.followAnchor(m.jimmyOrder, x, y)
        if ax == nil then ax, ay, az = x, y, wz end
        if type(post) == "table" and (post.x - ax) ^ 2 + (post.y - ay) ^ 2 <= R.leg.followSlack ^ 2 and m.garrisonBounds == nil then return false end
        return actors().update(record.uid, record.revision, function(r)
            r.memory.garrisonPost = centre({ x = ax, y = ay, z = az or 0 })
            r.memory.home = centre({ x = ax, y = ay, z = az or 0 })
            r.memory.holdPost = false
            r.memory.garrisonBounds = nil
        end) ~= nil
    end
    local want
    if d > R.leg.far then
        local angle = math.atan2(dy, dx)
        if state.stuck >= R.leg.stuckTicks then
            local k = math.floor(state.stuck / R.leg.stuckTicks)
            angle = angle + (k % 2 == 1 and 1 or -1) * math.ceil(k / 2) * math.pi / 4
        end
        -- On their own floor where there's floor there in the same building (along a big building's upper floor), else
        -- the ground: the target's floor (an upstairs post) put legs across open country in mid-air, and a neighbouring
        -- building's upper floor or a flat roof is floor too, but not one they can walk to.
        want = { x = math.floor(x + math.cos(angle) * R.leg.length), y = math.floor(y + math.sin(angle) * R.leg.length), z = 0 }
        if (wz or 0) ~= 0 then
            local okCell, cell = pcall(getCell)
            local _, sq = J.call(okCell and cell or nil, "getGridSquare", want.x, want.y, wz)
            local _, here = J.call(liveShell(record), "getCurrentSquare")
            local _, inside = J.call(here, "getBuilding")
            local _, there = J.call(sq, "getBuilding")
            if freeFloor(sq) and inside ~= nil and there == inside then want.z = wz end
        end
        if type(post) == "table" and math.abs(post.x - want.x) + math.abs(post.y - want.y) <= R.leg.slack and state.stuck < R.leg.stuckTicks
                and math.floor(post.z or 0) == want.z
                and m.garrisonBounds == nil then
            return false
        end
    else
        local settled = m.jimmyMission ~= nil or m.jimmyJob ~= nil or m.jimmyAlert ~= nil or m.garrisonBounds ~= nil or type(m.jimmyBounds) ~= "table"
        if same(post, target) and settled then return false end
        want = { x = target.x, y = target.y, z = target.z or 0 }
    end
    local arrived = d <= R.leg.far
    return actors().update(record.uid, record.revision, function(r)
        r.memory.garrisonPost = centre(want)
        r.memory.home = centre(want)
        r.memory.holdPost = false
        -- A-Life clamps movement inside garrisonBounds: lift them while travelling (and on a
        -- mission, whose exit is outside the base, or chasing a zombie); back in place once home.
        if arrived and r.memory.jimmyMission == nil and r.memory.jimmyJob == nil and r.memory.jimmyAlert == nil
                and type(r.memory.jimmyBounds) == "table" then
            r.memory.garrisonBounds = copy(r.memory.jimmyBounds)
        else
            r.memory.garrisonBounds = nil
        end
    end) ~= nil
end

-- Coming home while someone is at the base: a dormant resident far from home, with
-- nobody near them, can't be moved onto their post (a player would see them appear)
-- and won't spawn where they are (too far). Put them on the way home, on the line to the
-- nearest player: R.approachDistance tiles from them, or nearer (not under R.approachMin)
-- until A-Life can bring them on there - out of sight, and in single player R.edgePad more than
-- Population.edgeRespawn inside the loaded window (48 tiles out was at its edge, so they never
-- came: the 2026-09-28 full test). They walk in from there.
R.approachDistance, R.spawnReach, R.approachMin, R.edgePad = 48, 55, 32, 2
function R.approach(record, x, y, post, players, now)
    if (x - post.x) ^ 2 + (y - post.y) ^ 2 <= R.arriveFrom ^ 2 then return false end
    local near, best = nil, math.huge
    for _, p in ipairs(players) do
        local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
        if d < best then near, best = p, d end
    end
    if near == nil then return false end                                   -- nobody about
    if (near.x - post.x) ^ 2 + (near.y - post.y) ^ 2 > R.arriveClear ^ 2 then return false end  -- the off-screen arrival handles it
    if best <= R.spawnReach and J.clearOfWindowEdge(x, y, now, R.edgePad) then return false end   -- they'll spawn where they are
    local population = ProjectALife and ProjectALife.Population
    local dx, dy = (x - near.x) / best, (y - near.y) / best
    for k = math.min(best, R.approachDistance), R.approachMin, -1 do
        local ax, ay = near.x + dx * k, near.y + dy * k
        local seen = type(population) == "table" and type(population.inPlayerView) == "function"
            and population.inPlayerView({ x = ax, y = ay, z = 0 }) == true
        if not seen and J.clearOfWindowEdge(ax, ay, now, R.edgePad) then
            return actors().update(record.uid, record.revision, function(r)
                r.worldPosition = { x = ax, y = ay, z = 0 }
            end) ~= nil
        end
    end
    return false
end

-- ---------------------------------------------------------------- waking at home
-- A-Life brings a stored (dormant) NPC back with SpawnPolicy.find. Up to 1.3 that refused every square inside a player
-- base (+8), so residents stored at home never came back; since 1.4 residents (exempt: they have a garrison post) skip
-- that refusal, but the search widens to 30 tiles and then samples 14-52 tiles away on the stored floor, so a resident
-- stored at home comes on wherever that finds a square: another building's roof, outside the base. A-Life's one path that
-- stays on their own tile is "restore in place" (Population.restoresInPlace: a 2-tile search, protection off, no
-- keep-out), which only runs for shells saved at OnSave, and OnSave never fires on a server. We answer yes there for our
-- residents at a base, when nobody could see them appear (and hold them stored while someone could, R.keptHold):
--   * a dormant resident of an existing base (with its site), stored inside a base's box grown by R.wake.margin
--     (outside it A-Life's own spawn works). Missions and generation don't matter: a returning party is recreated at
--     generation 0, and escorts or area patrols near the base get stored there too;
--   * no player within SpawnPolicy.postKeepOut + R.wake.pad (A-Life's keep-out for posts, plus the in-place search's
--     reach: any free tile within 2, 2.83 on the diagonal) and none moving fast enough for its vehicle keep-out; no
--     tile of the 5x5 in a player's view cone (A-Life's keepOutCone / keepOutHalfCos; none when keepOutSight is off);
--     no player in the same building (the cone ignores walls); in single player also A-Life's exact line of sight
--     (Population.inPlayerView) and its hold at the edge of the loaded area (nearWindowEdge);
--   * warm-up (the first minute after a player loads into an empty world, Population.warmUntilMs): yes without the
--     keep-out, cone and building checks - players log in where they left, often in the house, and are still loading -
--     but never within R.wake.warmClose tiles of a player. A deliberate choice (docs/tuning.md).
-- Everyone else (strangers, raiders, traders, garrisons, ex-residents) gets A-Life's own answer. Ex-residents stored
-- inside a base are moved outside it instead (free(), R.moveOutStored), so A-Life brings them back as ordinary NPCs.
-- That answer (R.wakeSpot) is only where they'd come on. Whether they will (R.wakeCheck: the nudge, the hold text, the
-- tests' waits) also asks A-Life 1.3.14's own reasons not to (R.alifeWontTry, R.alifeHolds).
-- A no because a player could see the spot, or because there's no free square within 2 tiles, holds them stored at home
-- (R.keptHold, through A-Life's Population.keptOut): since A-Life 1.4 a no there runs its own search for residents with
-- base protection off (they have a garrison post, so they're exempt), widened to 30 tiles and then sampled 14-52 tiles
-- away on their stored floor, which put them on other buildings' roofs or outside the base. A resident is never handed to
-- that search from here: a long hold ends in our own placement inside the base (Lost.lua L.bringHome).
R.wake = { margin = 40, search = 2, pad = 3, warmClose = 3, outBeyond = 4, outSteps = { 0, 8, 16, 32 }, approvalMs = 120000,
    heldFreshMs = 90000, explainMs = 5 * 60 * 1000, sweepHours = 1, approved = {}, held = {}, explainedAt = {},
    nudgeMs = 3000, nudgeEveryMs = 20000, nudged = {},   -- (R.nudgeWake)
    -- (R.keptHold) a no for being seen or for no room, marked for A-Life's keep-out question that follows it; how long each
    -- hold lasts (A-Life's own view retry), how long a run of holds lasts before we place them ourselves, how often that
    -- placement is tried again while they're still held (Lost.lua's forced wake lasts as long), and the gap that ends a run
    deferred = {}, holding = {}, holdMs = 2000, holdMaxMs = 15 * 60 * 1000, placeEveryMs = 3 * 60 * 1000, holdGapMs = 30000,
    holdFor = { no_room = true },   -- (held too, besides R.wake.seen: Lost.lua's bring-home finds them a square in the base)
    -- refusals that are about being seen (explained in the log, at most every explainMs per resident)
    seen = { too_close = true, in_view = true, same_building = true, seen = true, window_edge = true, warm_close = true },
    -- A-Life's reasons that keep someone stored for good (explained the same way, found by R.noteWake itself: A-Life
    -- retires a deleted one before it asks our answer, and asks it for a remembered spawn before its spawn service
    -- refuses the name, so our yes there never notes a hold)
    stuck = { spawn_remembered = true, deleted = true } }
R.wakeWords = { too_close = "a player is too close", in_view = "a player is looking that way", same_building = "a player is in the same building",
    seen = "a player can see the spot", window_edge = "the spot is at the edge of the loaded area", warm_close = "a player is right there",
    unseen = "nobody can see the spot", forced = "brought home after they were lost (wake forced)", warm_up = "a player is still loading in", outside = "stored outside the base (A-Life's own spawn brings them)",
    not_dormant = "not stored", not_resident = "not a resident", no_base = "their base or its site is gone", no_position = "no position",
    unavailable = "A-Life's spawn checks are missing (see the hooks step)", off = "Residents is switched off",
    no_room = "no free spot within 2 tiles of where they're stored (held until they're brought home inside the base)",
    -- A-Life's own reasons (R.alifeWontTry, R.alifeHolds)
    deleted = "their profile or faction was deleted in the Creator (A-Life retires them)",
    handoff = "their squad is being handed over (A-Life waits for it)",
    spawn_remembered = "A-Life made that spawn of them already this session (made again at an old generation): not until a restart",
    too_far = "nobody within A-Life's spawn distance",
    held_near = "A-Life holds them for a nearer player (multiplayer hand-over)",
    ghost_wait = "A-Life is clearing a body it saved there first",
    capacity = "A-Life's limit of NPCs about is reached" }
function R.wakeText(why) return R.wakeWords[why] or tostring(why) end

-- A base's box for waking at home: its areas' bounds grown by R.wake.margin (x2 / y2 exclusive).
function R.wakeBox(base)
    local b = base and R.bounds(base.id)
    if b == nil then return nil end
    local m = R.wake.margin
    return { x1 = b.x1 - m, y1 = b.y1 - m, x2 = b.x2 + 1 + m, y2 = b.y2 + 1 + m }
end

function R.inWakeBox(base, x, y)
    local box = R.wakeBox(base)
    return box ~= nil and x >= box.x1 and x < box.x2 and y >= box.y1 and y < box.y2
end

-- The base whose box (x, y) is in: their own first, else any (a resident just moved from another base), or nil.
function R.wakeBaseAt(x, y, own)
    if own ~= nil and R.inWakeBox(own, x, y) then return own end
    for _, base in pairs(B().data().bases) do
        if R.inWakeBox(base, x, y) then return base end
    end
    return nil
end

-- The people who could be in view: online players (MP), else the local ones.
function R.playerObjects()
    local out = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = players:get(i)
        if p ~= nil then out[#out + 1] = p end
    end
    if #out == 0 and type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            if p ~= nil then out[#out + 1] = p end
        end
    end
    return out
end

local function overlaps(a, b)
    return a.x1 <= b.x2 and b.x1 <= a.x2 and a.y1 <= b.y2 and b.y1 <= a.y2
end

-- Is a player in the building at (x, y, z)? The game's building where the square is loaded (a player inside it always
-- has it loaded), else our own marked buildings (main / quarters, or a room in one). A quarters area dragged out isn't a
-- building of its own (a camp outdoors): only the game's building inside it counts.
function R.playerInBuildingAt(x, y, z)
    local players = R.playerObjects()
    if #players == 0 then return false end
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(z or 0))
    local _, building = J.call(sq, "getBuilding")
    local area = B().areaAt(x, y, 0)
    if area ~= nil and (not B().isBuilding(area) or area.drawn == true) then area = nil end
    if building == nil and area == nil then return false end
    for _, p in ipairs(players) do
        local _, here = J.call(p, "getCurrentSquare")
        local _, theirs = J.call(here, "getBuilding")
        if building ~= nil and theirs ~= nil and theirs == building then return true end
        if area ~= nil then
            local _, px = J.call(p, "getX")
            local _, py = J.call(p, "getY")
            local at = tonumber(px) and tonumber(py) and B().areaAt(px, py, 0) or nil
            if at ~= nil and B().isBuilding(at) and at.drawn ~= true and at.baseId == area.baseId and overlaps(at, area) then return true end
        end
    end
    return false
end

-- Who the answer is for: a stored resident of an existing base (with its site), stored in its box. nil, or why not.
function R.wakeWho(actor)
    if not J.enabled("residents") then return "off" end
    if type(actor) ~= "table" or actor.lifecycle ~= "dormant" then return "not_dormant" end
    local resident = R.residentOf(actor)
    if resident == nil then return "not_resident" end
    if R.companionAway(actor) then return "companion" end   -- (A-Life brings its companions on with their player)
    local base = B().base(resident.baseId)
    if base == nil or base.siteId == nil then return "no_base" end
    local x, y = J.xy(actor.worldPosition)
    if x == nil then return "no_position" end
    if R.wakeBaseAt(x, y, base) == nil then return "outside" end
    return nil
end

-- A-Life 1.3.14's reasons not to bring a stored record on at all, whatever we answer (Population.tick): a Creator deletion
-- retires them; a squad mid hand-over waits; no player within Population.spawnDistance, or not within what a multiplayer
-- hand-over holds them for (holdNearTiles), isn't tried; and its spawn service refuses a spawn name it already used
-- (J.spawnRemembered). why, or nil. (Distances as A-Life's, flat: players are on the ground floor or near it.)
function R.alifeWontTry(actor)
    local alife = ProjectALife
    local catalog = alife and alife.Catalog
    if catalog and type(catalog.deletedReason) == "function" then
        local ok, gone = pcall(catalog.deletedReason, actor.factionId, actor.profileId)
        if ok and gone then return "deleted" end
    end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local ledger = alife and alife.SquadLedger
    local okS, squad = false, nil
    if memory.squadId ~= nil and ledger and type(ledger.read) == "function" then okS, squad = pcall(ledger.read, memory.squadId) end
    if okS and type(squad) == "table" and (squad.releasePending ~= nil or squad.stagePending ~= nil) then return "handoff" end
    if J.spawnRemembered(actor) then return "spawn_remembered" end
    local P, SP = alife and alife.Population, alife and alife.SpawnPolicy
    local x, y = J.xy(actor.worldPosition)
    -- (no player list to measure with: R.wakeSpot says "unavailable", which the self-test fails on - not "too far")
    if x == nil or type(SP) ~= "table" or type(SP.playerPoints) ~= "function" then return nil end
    local points = SP.playerPoints()
    local nearest
    for _, p in ipairs(type(points) == "table" and points or {}) do
        if type(p) == "table" and tonumber(p.x) and tonumber(p.y) then
            local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
            if nearest == nil or d < nearest then nearest = d end
        end
    end
    local reach = type(P) == "table" and tonumber(P.spawnDistance) or 60
    if nearest == nil or nearest > reach * reach then return "too_far" end
    local tiles = type(P) == "table" and type(P.holdNearTiles) == "table" and tonumber(P.holdNearTiles[actor.uid]) or nil
    if tiles ~= nil and nearest > tiles * tiles then return "held_near" end
    return nil
end

-- A-Life 1.3.14's short holds after a yes to the in-place spot (Population.tick): a body it saved in place is cleared first
-- (ghostCleared, the first 10 s of a session: tried again every second), and its limit of NPCs about
-- (Settings.current.maximumHostileActors, 32, counting everyone on screen or spawning: every 2 s). why, or nil.
function R.alifeHolds(actor, now)
    local P = ProjectALife and ProjectALife.Population
    if type(P) ~= "table" then return nil end
    if type(P.ghostCleared) == "function" and type(now) == "number" then
        local ok, clear = pcall(P.ghostCleared, actor, now)
        if ok and clear == false then return "ghost_wait" end
    end
    if type(P.capacityUsed) == "function" then
        local settings = ProjectALife.Settings
        local limit = settings and type(settings.current) == "table" and tonumber(settings.current.maximumHostileActors) or 32
        local ok, used = pcall(P.capacityUsed, false)
        if ok and tonumber(used) ~= nil and used >= limit then return "capacity" end
    end
    return nil
end

-- Would this record wake at home now? Returns yes, why (a R.wakeWords key). A dry run: changes nothing. Who it's for
-- (R.wakeWho), then what stops A-Life trying at all (R.alifeWontTry), where they'd come on (R.wakeSpot) and A-Life's holds
-- after that (R.alifeHolds): yes only when A-Life would bring them on now.
function R.wakeCheck(actor, now)
    local who = R.wakeWho(actor)
    if who ~= nil then return false, who end
    local wont = R.alifeWontTry(actor)
    if wont ~= nil then return false, wont end
    local yes, why = R.wakeSpot(actor, now)
    if not yes then return false, why end
    local held = R.alifeHolds(actor, now)
    if held ~= nil then return false, held end
    return true, why
end

-- Where they'd come on: the restore-in-place answer (the wrap's). Returns yes, why (a R.wakeWords key). A dry run.
function R.wakeSpot(actor, now)
    local who = R.wakeWho(actor)
    if who ~= nil then return false, who end
    local x, y = J.xy(actor.worldPosition)
    local alife = ProjectALife
    local P, SP, KO = alife and alife.Population, alife and alife.SpawnPolicy, alife and alife.KeepOut
    if type(P) ~= "table" or type(SP) ~= "table" or type(KO) ~= "table" or type(SP.playerPoints) ~= "function"
            or type(KO.spotAllowed) ~= "function" then
        return false, "unavailable"
    end
    local points = SP.playerPoints()
    if type(points) ~= "table" then points = {} end
    local z = J.floorOf(actor.worldPosition.z)
    local cx, cy = math.floor(x) + 0.5, math.floor(y) + 0.5
    local reach, pad = R.wake.search, R.wake.pad
    local halfCos = tonumber(SP.keepOutHalfCos) or 0.5
    local warm = type(now) == "number" and type(P.warmUntilMs) == "number" and now < P.warmUntilMs
    -- (brought home after they were lost, Lost.lua: only never on top of a player)
    local forced = R.lost ~= nil and R.lost.forcing(actor.uid, J.nowMs()) ~= nil
    if forced then
        local close = R.lost.forceClose + reach
        for _, p in ipairs(points) do
            if type(p) == "table" and tonumber(p.x) and tonumber(p.y) and (p.x - cx) ^ 2 + (p.y - cy) ^ 2 < close * close then
                return false, "too_close"
            end
        end
    elseif warm then
        if KO.spotAllowed(cx, cy, points, R.wake.warmClose + pad, 0, halfCos) ~= true then return false, "warm_close" end
    else
        if KO.spotAllowed(cx, cy, points, (tonumber(SP.postKeepOut) or 12) + pad, 0, halfCos) ~= true then return false, "too_close" end
        for _, p in ipairs(points) do   -- A-Life's keep-out ahead of a moving vehicle
            local driving = type(p) == "table" and tonumber(p.drivingKeepOut) or nil
            if driving ~= nil and tonumber(p.x) and tonumber(p.y) and (p.x - cx) ^ 2 + (p.y - cy) ^ 2 < (driving + pad) ^ 2 then
                return false, "too_close"
            end
        end
        local cone = SP.keepOutSight ~= false and (tonumber(SP.keepOutCone) or 60) or 0
        if cone > 0 then
            for dx = -reach, reach do
                for dy = -reach, reach do
                    if KO.spotAllowed(cx + dx, cy + dy, points, 0, cone, halfCos) ~= true then return false, "in_view" end
                end
            end
        end
        if R.playerInBuildingAt(x, y, z) then return false, "same_building" end
    end
    if not forced and not (type(isServer) == "function" and isServer()) and type(P.inPlayerView) == "function" then
        for dx = -reach, reach do
            for dy = -reach, reach do
                if P.inPlayerView({ x = cx + dx, y = cy + dy, z = z }) == true then return false, "seen" end
            end
        end
    end
    -- (on a server too: A-Life keeps a window round each player there, and a resident woken at its edge would be put away
    -- again at once, over and over)
    if type(P.nearWindowEdge) == "function" and type(now) == "number"
            and P.nearWindowEdge({ x = cx, y = cy, z = z }, now, tonumber(P.edgeRespawn) or 20) == true then
        return false, "window_edge"
    end
    -- A yes makes A-Life try only the in-place search (2 tiles, protection off) - never its normal 12-tile one. So say
    -- yes only when that search finds a square (loaded, free, not water); else A-Life's own search gets its turn (a
    -- resident stored over water or a wall beside the base used to spawn on the shore).
    if type(SP.find) ~= "function" then return false, "unavailable" end
    local okFind, spot = pcall(SP.find, actor.worldPosition, { allowProtected = true, adminPlaced = true, searchRadius = reach, playerKeepOut = 0 })
    if not okFind or type(spot) ~= "table" then return false, "no_room" end
    return true, forced and "forced" or (warm and "warm_up" or "unseen")
end

-- The wrap's answer (Population.restoresInPlace, asked on every spawn attempt: no logging here). Remembers who it let
-- wake (logged when R.tick sees them awake) and why a resident was held back (explained there, now and then). Only
-- where they'd come on (R.wakeSpot): a no for one of A-Life's own holds after it (its NPC limit) would send it to its
-- own search instead. A no because a player could see the spot (R.wake.seen) or because there's no free square within 2
-- tiles (R.wake.holdFor) is marked for R.keptHold, which A-Life asks next on the same try: they stay stored at home until
-- the in-place wake is allowed (or our own placement moves them). Every no for who they are (R.wakeWho: not a resident,
-- stored outside the base's box) leaves A-Life its own answer.
function R.wakesAtHome(actor, now)
    local yes, why = R.wakeSpot(actor, now)
    local uid = type(actor) == "table" and actor.uid or nil
    if type(uid) == "string" then
        R.wake.deferred[uid] = nil
        if yes then
            R.wake.approved[uid], R.wake.held[uid] = { atMs = J.nowMs(), why = why }, nil
        else
            R.wake.approved[uid] = nil   -- (a later spawn through A-Life's own search isn't a wake at home)
            if R.wake.seen[why] then R.wake.held[uid] = { atMs = J.nowMs(), why = why } end
            if R.wake.seen[why] or R.wake.holdFor[why] then R.wake.deferred[uid] = why end
        end
    end
    return yes == true
end

-- Population.keptOut: A-Life's own hold first, with its reason (1.5 returns ms, why: the why names the hold in its log),
-- then ours (R.keptHold), which A-Life logs as its plain "kept_out".
function R.keptOutWrap(original)
    return function(actor, now, exempt, ...)
        local own, why = original(actor, now, exempt, ...)
        if own ~= nil or not J.enabled("residents") then return own, why end
        local ok, hold = pcall(R.keptHold, actor, now)
        if ok then return hold end
        return nil
    end
end

-- A resident hurt by a player (deed "attack" or "kill") counts against the crew's patience (R.onHarmed). Only when
-- Standing is off: otherwise its npcHarmed verdicts arrive instead.
function R.noteHarm(player, actorOrFaction, deed)
    if not (J.enabled("residents") and not J.enabled("standing") and J.isAuthority()) then return false end
    local record = type(actorOrFaction) ~= "string" and J.recordOf(actorOrFaction) or nil
    if record == nil or not R.residentOf(record) then return false end
    local key = J.playerKey(player)
    local blame = deed == "kill" and J.NpcHits.blame(record.uid, key, nil, J.Deaths and J.Deaths.settledCause(record.uid) or nil) or nil
    if blame == "none" then return false end
    local ok, err = pcall(R.onHarmed, key, record, deed, blame == "accident" and "accident" or nil)
    if not ok then J.log("residents harm failed: " .. tostring(err)) end
    return ok
end

-- The kill is noted once, here, whatever A-Life does next (1.4.6 goes on to escalate "kill" for the same victim, which
-- R.escalateWrap then leaves alone; 1.5 stops first for a robber's or an aggressor's kill). R.killing holds the victim
-- while the call runs, set afresh by each kill (one where A-Life failed leaves it only until the next kill, and only
-- that same victim's escalate is skipped meanwhile: they're dead).
function R.killedWrap(original)
    return function(player, actorOrFaction, ...)
        R.killing = nil
        pcall(R.noteHarm, player, actorOrFaction, "kill")
        R.killing = actorOrFaction
        local a, b, c = original(player, actorOrFaction, ...)
        R.killing = nil
        return a, b, c
    end
end

function R.escalateWrap(original)
    return function(player, actorOrFaction, deed, ...)
        if deed == "attack" or (deed == "kill" and (actorOrFaction == nil or actorOrFaction ~= R.killing)) then
            pcall(R.noteHarm, player, actorOrFaction, deed)
        end
        return original(player, actorOrFaction, deed, ...)
    end
end

-- A-Life's keep-out answer for a stored NPC (Population.keptOut: ms to hold them stored, or nil to go on and spawn), asked
-- right after restoresInPlace on the same try. For a resident the in-place wake just refused (seen, or no room):
-- R.wake.holdMs, so A-Life holds them as "kept_out" and asks again, instead of running its own search - never handed to it
-- from here: after R.wake.holdMaxMs of holds in a row it would run with its line of sight off (Population.stuck), widen
-- and sample on the stored floor, the roofs again. Instead, past R.wake.holdMaxMs we place them ourselves (R.placeHeld:
-- Lost.lua's bring-home, forced) every R.wake.placeEveryMs while still held. A run ends when R.wake.holdGapMs pass without a
-- hold, or they wake. Lost.lua's own bring-home (a player of the base nearby: out of sight after 30 s, forced after a
-- minute) comes first. Returns ms, or nil.
function R.keptHold(actor, now)
    local uid = type(actor) == "table" and actor.uid or nil
    if type(uid) ~= "string" then return nil end
    local w = R.wake
    local why = w.deferred[uid]
    w.deferred[uid] = nil
    if why == nil then return nil end
    now = tonumber(now) or J.nowMs()
    local run = w.holding[uid]
    if run == nil or now - run.lastMs > w.holdGapMs or now < run.lastMs then
        run = { sinceMs = now, lastMs = now }
        w.holding[uid] = run
        R.server.wakeHolds = (R.server.wakeHolds or 0) + 1
    end
    run.lastMs = now
    if now - run.sinceMs >= w.holdMaxMs and now - (run.placedAt or -math.huge) >= w.placeEveryMs then
        run.placedAt = now
        R.server.wakeHoldsPlaced = (R.server.wakeHoldsPlaced or 0) + 1
        local ok, done, err = pcall(R.placeHeld, actor)
        if not ok or done ~= true then
            J.log(string.format("residents: %s (%s) held at home for %d+ min (%s); couldn't place them yet: %s",
                J.nameOf(actor, uid), uid, math.floor(w.holdMaxMs / 60000), R.wakeText(why), tostring(ok and err or done)))
        end
    end
    return w.holdMs
end

-- Our own placement for a long-held resident: Lost.lua's bring-home (a free spot inside their base A-Life's in-place
-- search takes, out of sight where there is one), with the wake at home forced. Returns true, or nil, why.
function R.placeHeld(actor)
    local L = R.lost
    if L == nil then return nil, "no_lost" end
    local reg = actors()
    local record = reg and type(reg.read) == "function" and reg.read(actor.uid) or nil
    if type(record) ~= "table" or record.lifecycle ~= "dormant" then return nil, "not_dormant" end
    local base = L.homeBase(record)
    if base == nil then return nil, "no_base" end
    return L.bringHome(record, base, J.nowMs(), "held")
end

-- From R.tick, per resident: log a wake at home on the way from stored to awake, and now and then why one can't yet.
function R.noteWake(record, nowMs)
    local w, uid = R.wake, record.uid
    local approved = w.approved[uid]
    if approved ~= nil and nowMs - approved.atMs > w.approvalMs then w.approved[uid], approved = nil, nil end
    if record.lifecycle == "active" then
        w.held[uid], w.holding[uid], w.deferred[uid] = nil, nil, nil
        if R.lost ~= nil then R.lost.forced[uid] = nil end
        if approved == nil then return false end
        w.approved[uid] = nil
        R.server.wokeHome = (R.server.wokeHome or 0) + 1
        local x, y = J.xy(record.worldPosition)
        local resident = R.residentOf(record)
        J.log(string.format("residents: %s (%s) woke at home, base %s, at %s (%s)", J.nameOf(record, uid), tostring(uid),
            tostring(resident and resident.baseId), x and (math.floor(x) .. "," .. math.floor(y) .. "," .. J.floorOf(record.worldPosition.z)) or "?",
            R.wakeText(approved.why)))
        return true
    end
    local held = w.held[uid]
    if record.lifecycle == "dormant" and (held == nil or nowMs - held.atMs > w.heldFreshMs) then
        local okW, wont = pcall(R.alifeWontTry, record)
        if okW and w.stuck[wont] then held = { atMs = nowMs, why = wont } end
    end
    if record.lifecycle ~= "dormant" or held == nil or nowMs - held.atMs > w.heldFreshMs then return false end
    if nowMs - (w.explainedAt[uid] or -math.huge) < w.explainMs then return false end
    w.explainedAt[uid] = nowMs
    J.log(string.format("residents: %s (%s) can't wake at home yet: %s", J.nameOf(record, uid), tostring(uid), R.wakeText(held.why)))
    return false
end

-- A-Life's next try at bringing this record on (Population.retryAtMs, retryCount): ms from now and the try, or nil.
local function nextTry(uid, nowMs)
    local P = ProjectALife and ProjectALife.Population
    local at = type(P) == "table" and type(P.retryAtMs) == "table" and tonumber(P.retryAtMs[uid]) or nil
    if at == nil or at <= nowMs then return nil end
    return at - nowMs, type(P.retryCount) == "table" and tonumber(P.retryCount[uid]) or 0
end

-- A-Life doubles its wait after every try it couldn't place anyone (Population's scheduleRetry: 2, 4, 8 ... 60 s), and
-- while a player looks at the house every try fails. So once they turn away or walk off, a resident who could wake at
-- home that moment might not be tried for up to a minute (the 20:00 full test: two came 53 s after the player was back).
-- Once a game minute (R.tick), a stored resident who would wake at home now (R.wakeCheck) with A-Life's next try more
-- than R.wake.nudgeMs off is tried at A-Life's next pass instead; each at most once every R.wake.nudgeEveryMs (a spawn
-- that keeps failing keeps A-Life's own back-off). Returns true when brought forward.
function R.nudgeWake(record, nowMs)
    if type(record) ~= "table" or record.lifecycle ~= "dormant" or type(record.uid) ~= "string" then return false end
    local w, uid = R.wake, record.uid
    local wait = nextTry(uid, nowMs)
    if wait == nil or wait <= w.nudgeMs or nowMs - (w.nudged[uid] or -math.huge) < w.nudgeEveryMs then return false end
    local ok, yes, why = pcall(R.wakeCheck, record, nowMs)
    if not ok or yes ~= true then return false end
    ProjectALife.Population.retryAtMs[uid] = nowMs
    w.nudged[uid] = nowMs
    R.server.wakeNudged = (R.server.wakeNudged or 0) + 1
    J.log(string.format("residents: %s (%s) can wake at home now (%s); A-Life's next try was %d s off: brought forward",
        J.nameOf(record, uid), uid, R.wakeText(why), math.ceil(wait / 1000)))
    return true
end

-- Why a resident isn't on screen, in words (the full test's back-to-base wait names each one): where they're stored
-- and how far from the nearest player, the wake-at-home answer (R.wakeCheck) and A-Life's next try.
function R.heldText(record, nowMs)
    if type(record) ~= "table" then return "no record" end
    local name = J.nameOf(record, record.uid)
    if record.lifecycle ~= "dormant" then return name .. " " .. tostring(record.lifecycle) end
    local x, y = J.xy(record.worldPosition)
    local out = name .. " stored at " .. (x and (math.floor(x) .. "," .. math.floor(y)) or "?")
    if x ~= nil then
        local best
        for _, p in ipairs(playerPositions()) do
            local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
            if best == nil or d < best then best = d end
        end
        if best then out = out .. string.format(" (%.0f tiles from you)", best) end
    end
    local ok, yes, why = pcall(R.wakeCheck, record, nowMs)
    out = out .. ": " .. (not ok and ("wake check failed: " .. tostring(yes)) or yes and ("would wake at home (" .. R.wakeText(why) .. ")") or R.wakeText(why))
    local wait, try = nextTry(record.uid, nowMs)
    if wait then out = out .. string.format("; A-Life tries again in %d s (try %d)", math.ceil(wait / 1000), try) end
    return out
end

-- Somewhere outside a base's wake box that A-Life can spawn an ordinary NPC: R.wake.outBeyond tiles past the box
-- towards the nearest road node (a mission's exit, further out), else further along or the next direction round; in no
-- base's wake box (else the hourly move-out would bounce them between two bases), on open ground where the square is
-- loaded (an unloaded square is fine for a stored record). A tile { x, y, z }, or nil.
function R.openOutside(x, y)
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, 0)
    if sq == nil then return true end
    local _, free = J.call(sq, "isFree", false)
    local _, building = J.call(sq, "getBuilding")
    return free == true and building == nil and not J.isWater(sq)
end

-- Inside a spot A-Life never spawns an ordinary NPC: a player base it knows (the buildings players spend time in, plus
-- ours), with its margin. Coordinates only (no loaded square needed).
function R.alifeProtected(x, y)
    local SP = ProjectALife and ProjectALife.SpawnPolicy
    if type(SP) ~= "table" then return false end
    local p = { x = x + 0.5, y = y + 0.5, z = 0 }
    if type(SP.inPlayerBase) == "function" then
        local ok, yes = pcall(SP.inPlayerBase, p, tonumber(SP.safehouseMargin) or 8)
        if ok and yes == true then return true end
    end
    return false   -- (A-Life's safehouse test is private to its file; safehouses sit inside player bases anyway)
end

function R.outsideSpot(base)
    local box = R.wakeBox(base)
    if box == nil then return nil end
    local cx, cy = (box.x1 + box.x2) / 2, (box.y1 + box.y2) / 2
    local hw, hh = (box.x2 - box.x1) / 2 + R.wake.outBeyond, (box.y2 - box.y1) / 2 + R.wake.outBeyond
    local graph = ProjectALife and ProjectALife.RoadGraph
    local angle = 0
    if type(graph) == "table" and type(graph.nearest) == "function" then
        local ok, nodeId = pcall(graph.nearest, cx, cy)
        local node = ok and nodeId ~= nil and type(graph.nodes) == "table" and graph.nodes[nodeId] or nil
        if type(node) == "table" and tonumber(node.x) and tonumber(node.y) and (node.x ~= cx or node.y ~= cy) then
            angle = math.atan2(node.y - cy, node.x - cx)
        end
    end
    local unprotected, first   -- best: open and unprotected; then unprotected; then at least outside every base box
    for turn = 0, 7 do
        local a = angle + (turn % 2 == 1 and 1 or -1) * math.ceil(turn / 2) * math.pi / 4
        local c, s = math.cos(a), math.sin(a)
        local t = math.min(math.abs(c) > 1e-6 and hw / math.abs(c) or math.huge, math.abs(s) > 1e-6 and hh / math.abs(s) or math.huge)
        for _, extra in ipairs(R.wake.outSteps) do
            local x, y = math.floor(cx + c * (t + extra)), math.floor(cy + s * (t + extra))
            if R.wakeBaseAt(x, y, nil) == nil then
                first = first or { x = x, y = y, z = 0 }
                if not R.alifeProtected(x, y) then
                    unprotected = unprotected or { x = x, y = y, z = 0 }
                    if R.openOutside(x, y) then return { x = x, y = y, z = 0 } end
                end
            end
        end
    end
    return unprotected or first
end

-- A resident being sent away while stored inside a base: where they go (nil: they stay where they are).
function R.leavingSpot(record)
    if type(record) ~= "table" or record.lifecycle ~= "dormant" then return nil end
    local resident = R.residentOf(record)
    local x, y = J.xy(record.worldPosition)
    if resident == nil or x == nil then return nil end
    local base = R.wakeBaseAt(x, y, B().base(resident.baseId))
    return base and R.outsideSpot(base) or nil
end

function R.noteMovedOut(record, spot, why)
    R.server.movedOut = (R.server.movedOut or 0) + 1
    J.log(string.format("residents: %s (%s) was stored inside a base (%s): moved to %d,%d outside it, so A-Life can bring them back",
        J.nameOf(record, record.uid), tostring(record.uid), why, spot.x, spot.y))
end

-- People who used to live at a base (the groups free() gives them) and are stored inside a base's box: sent away while
-- awake, they were stored where they stood. Moved outside it once a game hour.
function R.exResident(record)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local g = m and m.groupId
    return m ~= nil and m.jimmyResident == nil and type(g) == "string"
        and (string.sub(g, 1, 11) == "solo:jimmy:" or string.sub(g, 1, 12) == "group:jimmy:")
end

function R.moveOutStored(hours)
    hours = tonumber(hours) or 0
    if hours - (R.wake.sweptAt or -math.huge) < R.wake.sweepHours then return 0 end
    R.wake.sweptAt = hours
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" or type(reg.update) ~= "function" then return 0 end
    local found = {}
    pcall(reg.each, function(record)
        if type(record) == "table" and record.lifecycle == "dormant" and R.exResident(record) then
            local x, y = J.xy(record.worldPosition)
            local base = x ~= nil and R.wakeBaseAt(x, y, nil) or nil
            if base ~= nil then found[#found + 1] = { uid = record.uid, revision = record.revision, base = base } end
        end
    end)
    local n = 0
    for _, entry in ipairs(found) do
        local spot = R.outsideSpot(entry.base)
        local done = spot and reg.update(entry.uid, entry.revision, function(r)
            if r.lifecycle == "dormant" then
                r.worldPosition = { x = spot.x + 0.5, y = spot.y + 0.5, z = 0 }
                if type(r.memory) == "table" then r.memory.home = { x = spot.x + 0.5, y = spot.y + 0.5, z = 0 } end
            end
        end) or nil
        if done ~= nil and done.lifecycle == "dormant" then
            n = n + 1
            R.noteMovedOut(done, spot, "after they left")
        end
    end
    return n
end

-- Housekeeping: pending conversions, post changes, off-screen arrivals, gone sites.
-- Every half game hour: would anyone stand somewhere else now (a shift change, night, a body in
-- the way)? Then everyone gets their spot again.
R.relayout = { everyHours = 0.5, at = {}, sig = {} }

-- The residents at home (not on a mission, nor away with a player as A-Life's companion), in arrival order: who the
-- layout places.
function R.atHome(baseId)
    local home = {}
    for _, record in ipairs(R.residents(baseId)) do
        if record.memory.jimmyMission == nil and not R.companionAway(record) then home[#home + 1] = record end
    end
    return home
end

-- On the schedule it starts with the shift's slot (Shifts.lua), so each shift change is one retag: the call's own; and each
-- person's kind, so someone whose shift changed on the same tile (a guard whose next shift is Guard on the same post is not
-- one of them) still counts as changed.
function R.layoutSignature(base)
    local home = R.atHome(base.id)
    local layout = R.layout(base, home)
    local parts = {}
    local st = R.shifts and R.shifts.on(base) and R.shifts.current(base) or nil
    if st then parts[1] = "watch=" .. tostring(st.slot) end
    for _, record in ipairs(home) do
        local p = layout[record.uid]
        local sp = p and p.spot
        parts[#parts + 1] = record.uid .. "=" .. (sp and (math.floor(sp.x) .. "," .. math.floor(sp.y) .. "," .. math.floor(sp.z or 0)) or "-")
            .. (p and p.now ~= nil and ("/" .. tostring(p.now)) or "")
    end
    return table.concat(parts, ";")
end

-- Everyone gets their spot again now, and the half-hourly check is told (else it would do it again).
function R.relayoutNow(baseId)
    local base = B().base(baseId)
    if base == nil then return false end
    R.postsDirty[baseId] = nil
    R.reassign(baseId)
    R.relayout.sig[baseId] = R.layoutSignature(base)
    return true
end

function R.checkLayout(base, hours)
    if hours - (R.relayout.at[base.id] or -math.huge) < R.relayout.everyHours then return false end
    R.relayout.at[base.id] = hours
    local sig = R.layoutSignature(base)
    local changed = R.relayout.sig[base.id] ~= nil and R.relayout.sig[base.id] ~= sig
    R.relayout.sig[base.id] = sig
    if changed then R.postsDirty[base.id] = true end
    return changed
end

-- ---------------------------------------------------------------- own people, put right once
-- Saves from before the own-people fix may hold residents turned on their own base's people: a robbery their profile
-- forced (moduleOverrides.robbery "on") gone wrong ended in A-Life's careful turn, a grudge (hostileToPlayerKeys) on
-- every one of them, its turned stamp, and a robbery's state left behind. Once a save (R.data().ownRepair), every
-- resident's grudges and bad opinions (below 0: A-Life's baseline again) against a player of their own base go,
-- with that state, and robbery is switched off. Later grudges (Friendly fire's one-person turn) are left to run.
R.ownRepairVersion = 1

-- Is the player with this key one of the base's people? (R.isMember, from a key)
function R.isMemberKey(base, key)
    if type(base) ~= "table" or type(key) ~= "string" then return false end
    if base.createdBy == key or (base.ownerKind == "player" and base.owner == key) then return true end
    if not J.isMultiplayer() then return true end
    return base.ownerKind == "faction" and base.owner ~= nil and J.factionOfKey(key) == base.owner
end

-- The fixes one resident's memory needs (a table to apply, or nil: nothing to put right).
function R.ownFixes(base, memory)
    if type(memory) ~= "table" then return nil end
    local fix, any = { keys = {}, opinions = {} }, false
    for key, on in pairs(type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys or {}) do
        if on and R.isMemberKey(base, key) then fix.keys[#fix.keys + 1] = key any = true end
    end
    for key, row in pairs(type(memory.opinion) == "table" and memory.opinion or {}) do
        if type(row) == "table" and (tonumber(row.v) or 0) < 0 and R.isMemberKey(base, key) then fix.opinions[#fix.opinions + 1] = key any = true end
    end
    local robbery = type(memory.robbery) == "table" and memory.robbery or nil
    if robbery ~= nil and (robbery.playerKey == nil or R.isMemberKey(base, robbery.playerKey)) then fix.robbery = true any = true end
    if memory.carefulTurnedAtMs ~= nil and #fix.keys > 0 then fix.turned = true end
    local overrides = type(memory.moduleOverrides) == "table" and memory.moduleOverrides or {}
    if overrides.robbery ~= "off" then fix.switch = true any = true end
    return any and fix or nil
end

function R.repairOwn()
    local data = R.data()
    if (tonumber(data.ownRepair) or 0) >= R.ownRepairVersion then return nil end
    local runtime = ProjectALife and ProjectALife.Runtime
    if type(runtime) == "table" and runtime.started ~= true then return nil end
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" or type(reg.each) ~= "function" then return nil end
    -- One registry traversal builds the live resident lists for every base. The old
    -- per-base R.residents() calls each scanned the complete registry again.
    local seen, byBase = 0, {}
    local scanOk = pcall(reg.each, function(record)
        seen = seen + 1
        local resident = R.residentOf(record)
        if resident ~= nil and resident.baseId ~= nil and record.lifecycle ~= "dead" then
            local list = byBase[resident.baseId]
            if list == nil then list = {}; byBase[resident.baseId] = list end
            list[#list + 1] = record
        end
    end)
    if not scanOk or seen == 0 then return nil end
    for _, list in pairs(byBase) do
        table.sort(list, function(a, b)
            return (tonumber(R.residentOf(a).index) or 0) < (tonumber(R.residentOf(b).index) or 0)
        end)
    end
    local people, grudges, opinions, busy = 0, 0, 0, 0
    for _, base in pairs(B().data().bases) do
        if base.siteId ~= nil then
            for _, record in ipairs(byBase[base.id] or {}) do
                local fix = R.ownFixes(base, record.memory)
                if fix ~= nil and reg.update(record.uid, record.revision, function(r)
                    local m = r.memory
                    for _, key in ipairs(fix.keys) do m.hostileToPlayerKeys[key] = nil end
                    for _, key in ipairs(fix.opinions) do m.opinion[key] = nil end
                    if fix.robbery then m.robbery = nil end
                    if fix.turned then m.carefulTurnedAtMs = nil end
                    m.moduleOverrides = type(m.moduleOverrides) == "table" and m.moduleOverrides or {}
                    m.moduleOverrides.robbery = "off"
                end) ~= nil then
                    people, grudges, opinions = people + 1, grudges + #fix.keys, opinions + #fix.opinions
                elseif fix ~= nil then
                    busy = busy + 1   -- (A-Life held the record: tried again next minute)
                end
            end
        end
    end
    if busy == 0 then data.ownRepair = R.ownRepairVersion end
    if grudges > 0 or opinions > 0 then
        J.log(string.format("residents: own people put right: %d grudge(s) and %d bad opinion(s) against their own base's people let go (%d resident(s))",
            grudges, opinions, people))
    end
    return people
end

local function tickBody(hours)
    local nowMs = J.nowMs()
    local bases = B().data().bases
    do
        local okOwn, errOwn = pcall(R.repairOwn)
        if not okOwn then J.log("residents: putting own people right failed: " .. tostring(errOwn)) end
    end
    if not R.nameSync.done then
        local okNames, errNames = pcall(R.syncNames)
        if not okNames then R.nameSync.done = true J.log("residents: the name pass failed: " .. tostring(errNames)) end
    end
    pcall(R.moveOutStored, hours or J.worldHours())
    -- (the mode first, docs/schedule.md §4.2: on the first tick where a base's shift mode differs from the mode it last
    -- ran, its facts move store - rows to pins and jobs or back - before any base is ticked or laid out)
    if R.roster and R.roster.modeTick then
        local ok, err = pcall(R.roster.modeTick, hours or J.worldHours())
        if not ok then J.log("residents: the mode flip failed: " .. tostring(err)) end
    end

    -- Build the per-base membership index once for this whole Residents tick. Callers
    -- still receive fresh records through ActorRegistry.read(), not stale table snapshots.
    local regForTick = actors()
    if regForTick ~= nil and type(regForTick.each) == "function" and type(regForTick.read) == "function" then
        local byBase, seenByBase = {}, {}
        -- An empty list is still an indexed result: callers for a base with no residents
        -- must not fall back to scanning the complete registry.
        for _, base in pairs(bases) do
            if base.id ~= nil then
                byBase[base.id], seenByBase[base.id] = {}, {}
            end
        end
        local indexOk = pcall(regForTick.each, function(record)
            local resident = R.residentOf(record)
            if resident ~= nil and resident.baseId ~= nil and record.lifecycle ~= "dead" and record.uid ~= nil then
                local list = byBase[resident.baseId]
                if list == nil then list = {}; byBase[resident.baseId] = list end
                list[#list + 1] = record.uid
                local seen = seenByBase[resident.baseId]
                if seen == nil then seen = {}; seenByBase[resident.baseId] = seen end
                seen[record.uid] = true
            end
        end)
        if indexOk then
            R.tickResidentIds, R.tickResidentSeen = byBase, seenByBase
        end
    end

    local okCell, cell = pcall(getCell)
    for _, base in pairs(bases) do
        if base.siteId ~= nil then
            pcall(R.clearSiteFaction, base)
            -- (clock watches first: a watch's call makes its own reassign, which the check must not repeat without the hand-over)
            if R.shifts then
                local ok, err = pcall(R.shifts.tickBase, base, hours or J.worldHours())
                if not ok then J.log("residents watches failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
            end
            -- (the day plan next, apart from the watches: it runs in tiredness mode and at bases with no posts, where their
            -- tick returns early; with the plan off it sweeps once, DayPlan.lua)
            if R.dayPlan then
                local ok, err = pcall(R.dayPlan.tick, base, hours or J.worldHours())
                if not ok then J.log("residents day plan failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
            end
            -- (the woodcutters' fellings before the stations, Felling.lua: a phase decides a woodcutter's station)
            local felledLay   -- (the layout the felling read: the stations' too, this minute)
            if R.felling then
                local ok, err, lay = pcall(R.felling.tick, base, hours or J.worldHours())
                if not ok then J.log("residents felling failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
                if ok and type(lay) == "table" then felledLay = lay end
            end
            -- (each worker's station first, Stations.lua: the work blocks below are written on it)
            if R.stations then
                local ok, err = pcall(R.stations.tick, base, hours or J.worldHours(), felledLay)
                if not ok then J.log("residents stations failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
            end
            -- (work you can see with the day plan off: WorkActs.lua; with it on the day plan writes the work blocks)
            if R.workActs then
                local ok, err = pcall(R.workActs.tick, base, hours or J.worldHours())
                if not ok then J.log("residents work acts failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
            end
            -- (a felling out past the bounds is an errand, after any retag above put the bounds back: Felling.lua)
            if R.felling then
                local ok, err = pcall(R.felling.errandTick, base)
                if not ok then J.log("residents felling errands failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
            end
            -- (then the base alarm, BaseAlarm.lua: a real threat gathering gets everyone at home up, and those off a post to it)
            if R.baseAlarm then
                local ok, err = pcall(R.baseAlarm.tick, base, hours or J.worldHours())
                if not ok then J.log("residents alarm failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
            end
            pcall(R.checkLayout, base, hours or J.worldHours())
        end
        if okCell then pcall(B().upgradeRooms, base.id, cell) end   -- (rooms marked before 0.4.1, once loaded)
    end
    for baseId in pairs(R.postsDirty) do R.postsDirty[baseId] = nil R.reassign(baseId) end
    R.applyPending(nowMs)
    -- Build the pending-base membership once; the previous per-base scan was O(bases * pending residents).
    local pendingByBase = {}
    for _, entry in pairs(R.pending) do
        if type(entry) == "table" and entry.baseId ~= nil then pendingByBase[entry.baseId] = true end
    end
    local crewDirty = false
    local reg = actors()
    local players = playerPositions()
    for _, base in pairs(bases) do
        if base.siteId ~= nil then
            local site = R.site(base)
            local residents = R.residents(base.id)
            local away = R.missions and R.missions.away(base.id) or 0
            local okCrew, changedCrew = pcall(R.syncCrew, base, residents)
            if okCrew and changedCrew then crewDirty = true end
            if R.syncHeadcount(base, #residents + away) then crewDirty = true end
            local pending = pendingByBase[base.id] == true
            if site == nil or (#residents + away == 0 and not pending) then   -- gone, or nobody left (e.g. a raid)
                if site ~= nil and type(registry().expire) == "function" then
                    pcall(registry().expire, site.id, site.revision, hours, "jimmy_empty")
                end
                J.log(string.format("residents: base %s '%s' has no crew any more", base.id, base.name))
                base.siteId = nil
                base.crew, base.crewKey, base.headcount = nil, nil, nil
                crewDirty = true
                J.emit("residentsGone", { baseId = base.id })
            else
                if (site.state ~= "garrisoned" and #residents > 0) or (away > 0 and site.garrisonDeadHours ~= nil) then
                    -- Keep the site while people are away (A-Life would expire an empty garrison after a day).
                    registry().update(site.id, site.revision, function(s)
                        s.state = "garrisoned"
                        s.garrisonCount = math.max(1, #residents)
                        s.garrisonDeadHours = nil
                    end)
                end
                local repairLayout   -- (the layout, read once per base and only when a repair is due)
                -- (a companion away with a player is A-Life's to walk and wake: none of the upkeep below, R.companionAway)
                local here = R.notAway(residents)
                for _, record in ipairs(here) do
                    if record.memory.behaviorProfile ~= "patrol" and record.memory.jimmyMission == nil then
                        -- Residents from before this fix (profile "defend", no padded bounds): redo them. With the layout's place,
                        -- as R.reassign queues one: a bare entry's retag cleared jimmyResident.now (the schedule's kind) until the
                        -- next call, and Needs and Mover read them as off duty meanwhile.
                        if R.pending[record.uid] == nil then
                            if repairLayout == nil then
                                local home = {}
                                for _, r in ipairs(here) do if r.memory.jimmyMission == nil then home[#home + 1] = r end end
                                local okLay, lay = pcall(R.layout, base, home)
                                repairLayout = okLay and type(lay) == "table" and lay or {}
                            end
                            local place = repairLayout[record.uid]
                            R.pending[record.uid] = { baseId = base.id, index = tonumber(record.memory.jimmyResident.index) or 1,
                                untilMs = J.nowMs() + R.pendingMs, info = R.placeInfo(place),
                                spot = place and place.spot, hasPost = place and place.hasPost }
                        end
                    end
                    pcall(R.noteWake, record, nowMs)
                    if record.lifecycle == "dormant" then pcall(R.nudgeWake, record, nowMs) end
                    local okSweep, swept = pcall(R.sweepJob, record, base.id, nowMs)
                    if okSweep and swept then record = reg.read(record.uid) or record end
                    local okStale, unstuck = pcall(R.sweepMission, record, base.id, nowMs)
                    if okStale and unstuck then record = reg.read(record.uid) or record end
                    if record.lifecycle == "active" then pcall(R.walk, record) end
                    local post = type(record.memory.jimmyTarget) == "table" and record.memory.jimmyTarget or record.memory.garrisonPost
                    local x, y = J.xy(record.worldPosition)
                    -- (someone a player called over the radio is on their way to that player: RadioCalls.lua moves them)
                    if R.radio and R.radio.travelling and R.radio.travelling(record) then x = nil end
                    if record.lifecycle == "dormant" and type(post) == "table" and x ~= nil then pcall(R.approach, record, x, y, post, players, nowMs) end
                    if record.lifecycle == "dormant" and type(post) == "table" and x ~= nil
                            and (x - post.x) ^ 2 + (y - post.y) ^ 2 > R.arriveFrom ^ 2
                            and clear(x, y, players, R.arriveClear) and clear(post.x, post.y, players, R.arriveClear) then
                        -- (at home they wake again through R.wakesAtHome; the tile's centre: a post already at a
                        -- centre plus 0.5 was the next tile over)
                        if reg.update(record.uid, record.revision, function(r)
                            r.worldPosition = centre(post)
                            r.memory.garrisonPost = centre(post)
                            r.memory.home = centre(post)
                            if r.memory.jimmyMission == nil and type(r.memory.jimmyBounds) == "table" then
                                r.memory.garrisonBounds = copy(r.memory.jimmyBounds)
                            end
                            r.memory.holdPost = false
                        end) ~= nil then
                            R.server.arrived = R.server.arrived + 1
                            J.log(string.format("residents: %s (%s) arrived off screen at their spot %d,%d (was at %d,%d)", J.nameOf(record, record.uid),
                                tostring(record.uid), math.floor(post.x), math.floor(post.y), math.floor(x), math.floor(y)))
                        end
                    end
                end
            end
        end
    end
    if crewDirty then B().transmit() end   -- (the crews that changed, sent once: R.syncCrew)
end

function R.tick(hours)
    -- Always clear the temporary index, including when a subsystem throws.
    R.tickResidentIds, R.tickResidentSeen = nil, nil
    local ok, err = pcall(tickBody, hours)
    R.tickResidentIds, R.tickResidentSeen = nil, nil
    if not ok then error(err, 0) end
end

J.on("basePostsChanged", function(event)
    if type(event) == "table" and event.baseId ~= nil then R.postsDirty[event.baseId] = true end
end)

-- Live base sites (optionally in one city), so A-Life's caps can leave them out.
function R.baseSiteCount(cityKey)
    local sites = registry()
    local ok, list = pcall(function() return sites and sites.list() or {} end)
    local n = 0
    for _, site in ipairs(ok and type(list) == "table" and list or {}) do
        if R.isBaseSite(site) and site.state ~= "expired" and (cityKey == nil or site.cityKey == cityKey) then n = n + 1 end
    end
    return n
end

-- A-Life 1.5.2's outpost keep-out (OutpostKeepout; Director.keepoutReview for a standing outpost, keepoutAbandon for one
-- being built) expires an outpost with things a player made near it once no player is close, and then deletes everyone
-- carrying its id, leaving no bodies. Every base is one of its outposts and every resident carries the base's id, so a
-- player who died or walked away lost the whole crew. A base's own site is never one it may drain.
function R.keepoutWrap(original)
    return function(site, ...)
        if R.isBaseSite(site) then return false end
        return original(site, ...)
    end
end

J.addInstaller("residents", function()
    -- Player bases don't use up A-Life's outpost slots (its site cap and per-city quota).
    J.wrap("residents", "ProjectALife.OutpostRegistry", "count", function(original)
        return function(...)
            local n = original(...)
            if not J.enabled("residents") then return n end
            local ok, bases = pcall(R.baseSiteCount, nil)
            return math.max(0, (tonumber(n) or 0) - (ok and bases or 0))
        end
    end)
    J.wrap("residents", "ProjectALife.OutpostRegistry", "countIn", function(original)
        return function(cityKey, ...)
            local n = original(cityKey, ...)
            if not J.enabled("residents") then return n end
            local ok, bases = pcall(R.baseSiteCount, cityKey)
            return math.max(0, (tonumber(n) or 0) - (ok and bases or 0))
        end
    end)
    -- Nor is a base's site one A-Life 1.5.2's keep-out may drain (R.keepoutWrap).
    for _, fn in ipairs({ "keepoutReview", "keepoutAbandon" }) do
        if J.resolve("ProjectALife.OutpostDirector." .. fn) ~= nil then
            J.wrap("residents", "ProjectALife.OutpostDirector", fn, R.keepoutWrap)
        end
    end
    -- Nor one of its outdoor slots: the base preset is a "clearing", so A-Life's propose() counted the hidden site as a
    -- camp outside town (Outposts_OutsideCity, 2 by default) and refused outdoor outposts with "outside_city_cap".
    J.wrap("residents", "ProjectALife.OutpostDirector", "countOutdoor", function(original)
        return function(sites, ...)
            if J.enabled("residents") and type(sites) == "table" then
                local rest = {}
                for _, site in ipairs(sites) do
                    if not R.isBaseSite(site) then rest[#rest + 1] = site end
                end
                sites = rest
            end
            return original(sites, ...)
        end
    end)
    -- Hurting a resident (A-Life's Reputation.escalate: attack or kill) counts against the crew's patience. A kill is
    -- taken at onPlayerKilledActor: A-Life 1.5 returns from there before escalate for a robber's or an aggressor's kill.
    J.wrap("residents", "ProjectALife.Reputation", "escalate", R.escalateWrap)
    J.wrap("residents", "ProjectALife.Reputation", "onPlayerKilledActor", R.killedWrap)
    -- A-Life's site upkeep (Director.upkeepLights -> OutpostLights.tick, through the table) switches on every fixture
    -- inside a garrisoned site's bounds once a game hour, and a base's site is one. Sandbox Residents_BaseLights off:
    -- not at a base. What's lit stays lit, and the switches are the players' again.
    if J.resolve("ProjectALife.OutpostLights") ~= nil then
        J.wrap("residents", "ProjectALife.OutpostLights", "tick", R.lightsTickWrap)
    end
    -- Residents stored at home wake there, out of sight (R.wakesAtHome): A-Life's restore-in-place answer, which is
    -- the one spawn path that stays on their own tile. A-Life's own yes still comes first.
    J.wrap("residents", "ProjectALife.Population", "restoresInPlace", function(original)
        return function(actor, now, ...)
            if type(actor) == "table" and type(actor.uid) == "string" then R.wake.deferred[actor.uid] = nil end
            local own = original(actor, now, ...)
            if own then return own end
            local ok, yes = pcall(R.wakesAtHome, actor, now)
            return ok and yes == true
        end
    end)
    -- ...and while a player could see the spot, they're held stored at home rather than sent to A-Life's own search
    -- (R.keptHold). A-Life's own hold still comes first.
    local population = J.resolve("ProjectALife.Population")
    if type(population) == "table" and type(population.keptOut) == "function" then
        J.wrap("residents", "ProjectALife.Population", "keptOut", R.keptOutWrap)
    end
    -- A resident's profile copy is frozen from A-Life's plan without its seasonal dress (Adopt.lua A.neutralPlan): while
    -- the adoption asks for it, the clothes go back as they came. Every other plan is dressed as A-Life dresses it.
    J.wrap("residents", "ProjectALife.ProfileHydrator", "seasonalDress", function(original)
        return function(entries, ...)
            if R.adoption ~= nil and R.adoption.neutralDress == true then return entries end
            return original(entries, ...)
        end
    end)
    -- A-Life never spawns anyone at a base site (e.g. a garrison wave after a restart).
    J.wrap("residents", "ProjectALife.DebugService", "spawnEncounter", function(original)
        return function(player, args, ...)
            if J.enabled("residents") and type(args) == "table" and args.outpostId ~= nil then
                local sites = registry()
                local site = sites and type(sites.read) == "function" and sites.read(args.outpostId) or nil
                if R.isBaseSite(site) then
                    R.server.blockedSpawns = R.server.blockedSpawns + 1
                    return nil, "jimmy_player_base"
                end
            end
            return original(player, args, ...)
        end
    end)
end)

-- The bases someone can be invited to from a conversation, nearest first: those the player manages as a member
-- (admins: the nearest R.inviteAdminMax of every base, if they have none of their own: the list is a menu).
R.inviteAdminMax = 8
function R.basesFor(player)
    local who = B().who(player)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    px, py = tonumber(px) or 0, tonumber(py) or 0
    for _, admin in ipairs({ false, who.admin == true }) do
        local list = {}
        for _, base in pairs(B().data().bases) do
            local b = R.bounds(base.id)
            if b and B().canManage(base, who.key, who.faction, admin) then
                list[#list + 1] = { base = base, d = ((b.x1 + b.x2) / 2 - px) ^ 2 + ((b.y1 + b.y2) / 2 - py) ^ 2 }
            end
        end
        if #list > 0 then
            -- (the id breaks ties: Kahlua's sort doesn't keep equal items in order)
            table.sort(list, function(a, b)
                if a.d ~= b.d then return a.d < b.d end
                return tostring(a.base.id) < tostring(b.base.id)
            end)
            local out = {}
            for i, e in ipairs(list) do
                if admin and i > R.inviteAdminMax then break end
                out[i] = e.base
            end
            return out
        end
    end
    return {}
end

-- The nearest of them, or nil.
function R.baseFor(player) return R.basesFor(player)[1] end

local talkRefusals = {
    not_allied = "IGUI_ALJ_Residents_TalkNotAllied",
    busy = "IGUI_ALJ_Residents_TalkBusy",
    full = "IGUI_ALJ_Residents_TalkFull",
    no_beds = "IGUI_ALJ_Residents_TalkNoBeds",
    no_quarters = "IGUI_ALJ_Residents_TalkNoBeds",
    full_cap = "IGUI_ALJ_Residents_TalkFull",
    beds_unknown = "IGUI_ALJ_Residents_TalkBedsUnknown",
    garrison = "IGUI_ALJ_Residents_TalkGarrison",
    resident = "IGUI_ALJ_Residents_TalkResident",
    moving = "IGUI_ALJ_Residents_TalkMoving",
    on_trip = "IGUI_ALJ_Residents_TalkOnTrip",
    companion = "IGUI_ALJ_Residents_TalkCompanion",
}

-- The base picked in the conversation's base list (InvitePick.lua sends it with the choice as args.jimmyBase), kept
-- while A-Life's Talk.choose answers that choice; nil for a plain "Come live at our base".
R.invitePicked = nil

-- What the base list shows for each base: { id, name, free (nil: beds unknown), why (nil: the crew fits), whyKey (its
-- text) }.
function R.inviteList(bases, n)
    local out = {}
    for _, base in ipairs(bases) do
        local free, why = R.inviteRoom(base, n)
        local rough, freeBeds
        if why == nil then rough, freeBeds = R.roughFor(base, n) end
        out[#out + 1] = { id = base.id, name = base.name, free = free, why = why, whyKey = why and R.explainKey(why) or nil,
            uncounted = why == "beds_unknown" and #R.uncountedList(base) > 0 and R.namesList(R.uncountedList(base)) or nil,
            rough = rough, freeBeds = freeBeds }
    end
    return out
end

-- With beds a comfort (J.bedRule): how many of a crew of n would have no free bed at base (they sleep rough; nil for
-- none), and the free beds there now. Both nil while the beds aren't counted, or where beds aren't a comfort.
function R.roughFor(base, n)
    if J.bedRule() ~= "comfort" then return nil end
    local beds = R.beds(base)
    if beds == nil then return nil end
    local have = R.headcount(base.id)
    local rough = have + (tonumber(n) or 0) - beds
    return rough > 0 and math.min(rough, tonumber(n) or 0) or nil, math.max(0, beds - have)
end

-- The base list goes to the player's window (InvitePick.lua).
function R.sendInviteList(player, data)
    if J.isMultiplayer() then J.reply(player, "invitePick", data)
    elseif J.InvitePick ~= nil and type(J.InvitePick.receive) == "function" then J.InvitePick.receive(data) end
end

local function talkRefused(why, base)
    R.server.refused = R.server.refused + 1
    local line = J.t(talkRefusals[why] or "IGUI_ALJ_Residents_TalkNotNow")
    if base == nil then return J.t("IGUI_ALJ_Residents_TalkRefusal", line, R.explain(why)) end
    return J.t("IGUI_ALJ_Residents_TalkRefusalAt", line, base.name, R.explainAt(why, base))
end

-- "Come live at our base" from the conversation window. Returns what they say. With one base they're invited there;
-- with more, they ask which, and the player's window lists them (with the room each has for the crew) unless baseId
-- says which was picked from that list.
function R.talkInvite(player, record, baseId)
    local bases = R.basesFor(player)
    if #bases == 0 then return J.t("IGUI_ALJ_Residents_TalkNoBase") end
    local base
    if baseId ~= nil then
        for _, b in ipairs(bases) do if tostring(b.id) == tostring(baseId) then base = b break end end
        if base == nil then return talkRefused("no_base") end
    elseif #bases == 1 then
        base = bases[1]
    else
        -- (anything that stops them whichever base it is comes first: no list for a "no")
        local n, why = R.recruit(player, record.uid, bases[1].id, false, { check = true })
        if n == nil then return talkRefused(why) end
        R.sendInviteList(player, { uid = record.uid, crew = n, bases = R.inviteList(bases, n) })
        return J.t("IGUI_ALJ_Residents_TalkWhichBase")
    end
    local n, why = R.recruit(player, record.uid, base.id, false)
    if n then
        say(player, "IGUI_ALJ_Residents_HeadingTo", n, base.name)
        return J.t(n > 1 and "IGUI_ALJ_Residents_TalkComingMany" or "IGUI_ALJ_Residents_TalkComingOne", base.name)
    end
    return talkRefused(why, base)
end

-- A-Life's Talk.choose: the base picked from the list, kept while it answers (cleared after: a choice A-Life stops
-- before answering mustn't leave its base for a later invite).
function R.wrapChoose(original)
    return function(player, args, ...)
        local pick = type(args) == "table" and args.choice == "JIMMY_INVITE" and args.jimmyBase or nil
        R.invitePicked = (type(pick) == "string" and #pick <= 80 or type(pick) == "number") and tostring(pick) or nil
        local r1, r2, r3 = original(player, args, ...)
        R.invitePicked = nil
        return r1, r2, r3
    end
end

J.addInstaller("residents", function()
    J.talkAnswer("residents_invite", 20, function(ctx)
        if ctx.choiceIntent ~= "JIMMY_INVITE" or not J.isAuthority() or ctx.record == nil then return nil end
        local picked = R.invitePicked
        R.invitePicked = nil
        local ok, said = pcall(R.talkInvite, ctx.player, ctx.record, picked)
        if ok then return said, "answered" end
        J.log("residents talk invite failed: " .. tostring(said))
        return J.t("IGUI_ALJ_Residents_TalkNotNow"), "answered"
    end)
    -- the base picked from the list rides on the choice (A-Life's talkChoose passes its args to Talk.choose)
    if J.resolve("ProjectALife.Talk.choose") ~= nil then
        J.wrap("residents", "ProjectALife.Talk", "choose", R.wrapChoose)
    end
end)

J.command("recruit", function(player, args)
    if type(args) ~= "table" then return end
    local n, why = R.recruit(player, args.uid, args.baseId, args.force == true)
    local base = B().base(args.baseId)
    if n then say(player, "IGUI_ALJ_Residents_HeadingTo", n, base and base.name or J.t("IGUI_ALJ_Residents_YourBase"))
    else
        R.server.refused = R.server.refused + 1
        local key, arg = R.explainKeyAt(why, base)
        say(player, key or tostring(why), arg)
    end
end)

-- Debug (admins): this NPC's crew counts you as allied (crew points to 60), to test
-- the real invite path.
function R.befriend(player, uid)
    local who = B().who(player)
    local reg, standing = actors(), J.StandingService
    if not who.admin then return nil, "admins only" end
    local record = reg and reg.read(uid)
    local groupId = record and type(record.memory) == "table" and record.memory.groupId or nil
    if record == nil or standing == nil then return nil, "unavailable" end
    if groupId == nil then return nil, "they have no crew" end
    local have = standing.groupPoints(who.key, groupId)
    if have < 60 then standing.addGroup(who.key, groupId, record.factionId, 60 - have) end
    J.log(string.format("residents debug: %s's crew %s (%s) now allied with %s", tostring(uid), tostring(groupId),
        tostring(record.factionId), tostring(who.key)))
    return groupId
end

J.command("befriendCrew", function(player, args)
    if type(args) ~= "table" then return end
    local groupId, why = R.befriend(player, args.uid)
    say(player, groupId and "IGUI_ALJ_Residents_CrewAllied" or tostring(why))
end)

J.command("dismissResidents", function(player, args)
    if type(args) ~= "table" then return end
    local n, why = R.dismiss(player, args.baseId)
    if n then say(player, "IGUI_ALJ_Residents_SentAway", n) else say(player, R.explainKey(why) or tostring(why)) end
end)

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() then return end
        local ok, err = pcall(R.tick, J.worldHours())
        if not ok then J.log("residents tick failed: " .. tostring(err)) end
    end)
end

return R
