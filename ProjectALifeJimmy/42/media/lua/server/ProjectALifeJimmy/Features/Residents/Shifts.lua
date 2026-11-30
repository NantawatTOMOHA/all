-- The schedule's engine (Residents, server or single player; docs/schedule.md §2.4-§2.8, §2.13): who stands which post
-- by each resident's roster, the hand-over between two shifts, and each person's sleep window. Per base: the base's shift
-- mode is 2, "The schedule" (R.shiftMode: the base's own choice from the Schedule tab, else sandbox Residents_ShiftMode;
-- by tiredness it is Server.lua's R.shiftOrder); Residents_Shifts is the master switch. Three 8-hour shifts (day 06-14, evening 14-22, night 22-06); the 12-hour
-- option is retired (S14f: a saved Residents_ShiftHours is ignored; two Guard cells in a row make a 16 h guard). A base with no guard posts is on the schedule too (§2.13): the call turns the shift
-- over, workers leave the store and sleepers go to bed; there is simply nothing to hand over.
--   Roster  each resident's row (Roster.lua): what they are on this shift is Roster.kindNow, and who guards is Roster.guards:
--           a Guard cell naming a post stands it, "any post" guards fill the free posts in list order (R.fillPosts: post 1
--           first, a short shift leaves the last ones empty, a guard keeps the post they hold). Someone with no row is off
--           duty (Free, Free, Sleep at night) until the assigner deals them in (Roster.autoTick, each minute before the
--           call, where the base's Auto-schedule switch is on: a frozen run between calls, a full one at a call, §2A.5).
--           Work, Train, Sleep and Free shifts never stand a post.
--   Call    20 min before a shift starts, each post whose guard goes off gets a hand-over: the relief walks to a free
--           tile by it off the guard's way to their next spot (Sh.sideTile, Sh.wayOut; none, as in a corridor one tile wide:
--           the guard's next spot moves for the slot to a rest tile whose way doesn't cross hers, Sh.restAside - in a pocket
--           of one tile the tile beside the post, where R.markAside has them stand only on it, never on the post; R.layout keeps
--           the guard on the post and puts the relief there, standing); once the relief stands on it (within 0.8 of its
--           centre while it's free - the guard beside it on the post doesn't take it - 1.5 when it's taken: Sh.arrived), on
--           its side of every wall, they swap ("Your watch." /
--           "Get some rest.", and a salute), and the relief steps onto the post's own tile once the guard is off it (Mover). A
--           waiting tile on the guard's way (only when no tile off it is free, and only with a free tile beside it, h.aside):
--           she steps onto that tile before the swap and holds the post from there until the guard is past (st.clearing,
--           jimmyResident.clear, M.clearAside). 60 min after the call they
--           swap anyway while the relief is still at the base (the unstick and the out-of-sight snap bring them); a
--           relief who's gone is replaced by the next spare guard of the shift. Both off screen, they swap at once. The same
--           post in two shifts running: no hand-over, they stay. Nobody on the shift for a post (decision 2): a guard whose
--           next shift is Sleep goes off on time and the post stands empty; one whose next shift is Free, Work or Train
--           stays on (overtime) for 2 h at most, sooner at 90 tiredness; one News note per shift ("No relief for ...").
--           The call retags only whoever moves (Sh.retagChanged), never the base: a player's follow order survives it.
--   Pools   the relief named in a hand-over who is gone is replaced by whoever the assigner has since named for the post
--           (Sh.namedRelief), else from this shift's spare any-post guards, else the overtime rule; a guard at 90 tiredness is relieved early by a spare any-post guard, else someone on a Free
--           shift, at 40 or less, for the rest of the shift. Never anyone on Work, Train or Sleep.
--   Named   a guard named for a post who comes home mid-shift to a stand-in on it gets a hand-over from the stand-in
--           (Sh.namedTick), never the post at once; the stand-in gives way at the swap (st.yielded).
--   Edits   a player's command that writes rows mid-shift reads the call's open hand-overs against them (Sh.reconcile): the
--           outgoing guard named for the post again stays on, someone else named for it becomes the relief.
--   Sleep   each sleeps in their Sleep shift's window (15-45 min into it by uid, to its end, or to the call when a task
--           follows; §2.10) beside a bed in their room: memory.jimmyDay = { act = "sleep", spot, untilH, since, n },
--           which R.restSpotFor places them by and Needs rests them by. A start or end retags only who changed. With the
--           day plan on (Residents_DayPlan) its chooser (DayPlan.lua) writes every block instead, the sleeps included.
--   Trips   at a shift's start the people whose Trip cell starts in it leave on the roster's trips (Roster.tripTick, after
--           the call each minute: once a day per trip and shift, in parties of four; S17a).
-- Kept in memory on the server (lost on a restart: the layout then puts whoever is on the shift on the posts): the shift
-- last called at each base, hand-overs, covers (overtime, early relief, a stand-in) and who yielded a post this shift.
-- Every number is in docs/tuning.md ("Daily life (Phase 1: watches)" and "Daily life (Phase 6: the schedule)").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Server"
require "ProjectALifeJimmy/Features/Residents/News"
require "ProjectALifeJimmy/Features/Residents/Mover"
require "ProjectALifeJimmy/Features/Residents/RosterRules"
require "ProjectALifeJimmy/Features/Residents/Roster"
local J = ProjectALifeJimmy
local R = J.Residents
local RR, Ro = J.RosterRules, R.roster

local Sh = { callLead = 20 / 60, clearHours = 0.25, arriveTiles = 1.5, wayOutTiles = 6, lateHours = 1, overtimeHours = 2, exhausted = 90, early = 90,
    sleepHours = 8, sleepLead = { 0.25, 0.75 }, jitterHours = 0.5, calledWithinHours = 1, slotSlack = 10, state = {}, swept = {}, ordered = {},
    watches8 = { { id = "day", from = 6, to = 14 }, { id = "evening", from = 14, to = 22 }, { id = "night", from = 22, to = 6 } },
    nameKeys = { day = "IGUI_ALJ_Shifts_Day", evening = "IGUI_ALJ_Shifts_Evening", night = "IGUI_ALJ_Shifts_Night", auto = "IGUI_ALJ_Shifts_Auto" },
    sideDirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } },
    -- two tiles off, nearest first (2, then 2.2, then 2.8 from the post's centre)
    sideDirs2 = { { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 2, 1 }, { 2, -1 }, { -2, 1 }, { -2, -1 }, { 1, 2 }, { -1, 2 }, { 1, -2 }, { -1, -2 },
        { 2, 2 }, { -2, 2 }, { 2, -2 }, { -2, -2 } },
    swapsAt = {},   -- base id -> { arrived = n, late = n, unseen = n }: how this base's hand-overs ended (metrics are every base's)
    metrics = { calls = 0, handovers = 0, arrived = 0, late = 0, unseen = 0, overtime = 0, early = 0, noRelief = 0, slept = 0, emptied = 0 } }
R.shifts = Sh

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- ---------------------------------------------------------------- the mode and the clock
-- The schedule's clock runs at this base (its mode; with no base, the world default).
function Sh.clock(base) return R.scheduleOn(base) end
function Sh.hours() return 8 end   -- (a saved Residents_ShiftHours is ignored: the roster has three shifts; the option is gone since S14f)
function Sh.watches() return Sh.watches8 end
function Sh.watch(id)
    for _, w in ipairs(Sh.watches()) do if w.id == id then return w end end
    return nil
end
function Sh.validShift(id) return Sh.watch(id) ~= nil end

-- The schedule at this base: the base is on it (§2.13: no guard post is needed; the test "is there something to guard" is
-- #base.posts > 0, which every loop over the posts makes by itself).
function Sh.on(base) return type(base) == "table" and Sh.clock(base) end

-- The watch on at hour tod (0-24).
function Sh.watchAt(tod)
    for _, w in ipairs(Sh.watches()) do if J.inHours(tod, w.from, w.to) then return w end end
    return Sh.watches()[1]
end

-- The hour a watch's relief is called: callLead before it starts.
function Sh.callHour(w) return J.mod(w.from - Sh.callLead, 24) end

-- The watch the roster is for at hour tod: the one on callLead later (its relief is called then).
function Sh.rosterAt(tod) return Sh.watchAt(J.mod(tod + Sh.callLead, 24)) end

-- This roster's slot: when its call was, in whole world minutes (the same all watch long, across midnight too), and the
-- watch. J.mod, not %: the game's % truncates, so just after midnight it went negative.
function Sh.slotAt(nowH, tod)
    local w = Sh.rosterAt(tod)
    return math.floor((nowH - J.mod(tod - Sh.callHour(w), 24)) * 60 + 0.5), w
end

-- ---------------------------------------------------------------- sleep windows (§2.10)
-- A resident's offset for a window (hours, -jitterHours to +jitterHours), from their uid: the day plan's "none" window.
function Sh.jitter(uid) return (J.hash01(tostring(uid) .. ":sleep") * 2 - 1) * Sh.jitterHours end

-- A resident's lead into their Sleep shift (hours, sleepLead[1] to sleepLead[2]), from their uid.
function Sh.sleepLeadOf(uid) return Sh.sleepLead[1] + J.hash01(tostring(uid) .. ":sleep") * (Sh.sleepLead[2] - Sh.sleepLead[1]) end

-- Their Sleep shift's window: the hour it starts (15-45 min into the shift), how long it is (to the shift's end, or to the
-- call before it when a task follows: Guard, Work or Train), and the shift. nil with the schedule off at the base. Every
-- row has one Sleep cell; with no row they sleep at night (Roster.defaultRow).
function Sh.sleepWindowFor(base, record)
    if Ro == nil or not Sh.on(base) then return nil end
    local row = Ro.of(record) or Ro.defaultRow
    for _, id in ipairs(RR.shifts) do
        local cell = row[id]
        if type(cell) == "table" and cell.k == "sleep" then
            local w, nxt = Sh.watch(id), RR.nextShift(id)
            local from = J.mod(w.from + Sh.sleepLeadOf(record.uid), 24)
            local k = Ro.kindAt(record, base, nxt)
            local to = (k == "guard" or k == "work" or k == "train") and Sh.callHour(Sh.watch(nxt)) or w.to
            return from, J.mod(to - from, 24), id
        end
    end
    return nil
end

function Sh.inSleepWindowFor(base, record, tod)
    local from, len = Sh.sleepWindowFor(base, record)
    tod = tod or J.timeOfDay()
    if from == nil or tod == nil then return false end
    return J.mod(tod - from, 24) < len
end

-- ---------------------------------------------------------------- the roster
-- Stands a post this shift: their kind now is guard (Roster.kindNow: a Guard cell, either side of an open hand-over, a
-- cover's holder), and no clean-up duty. base: theirs (read from the record when the caller has none).
function Sh.standsWatch(r, base)
    if R.onDuty(r) then return false end
    base = base or R.baseOf(r)
    if Ro == nil or not Sh.on(base) then return not R.offDuty(r, base) end
    return Ro.kindNow(r, base) == "guard"
end

-- The base's shift state (made on first use: a fresh start, whoever is on the shift now takes the posts; fresh = true until
-- the tick has relaid the base out for it). nil when the game has no clock.
function Sh.current(base, nowH, tod)
    local st = Sh.state[base.id]
    if st ~= nil then return st end
    tod = tod or J.timeOfDay()
    if tod == nil then return nil end
    local slot, w = Sh.slotAt(nowH or J.worldHours(), tod)
    st = { slot = slot, watch = w.id, handovers = {}, covers = {}, relievedIn = {}, yielded = {}, clearing = {}, fresh = true }
    Sh.state[base.id] = st
    return st
end

-- Relieved early this shift (they rest until the next one).
function Sh.relieved(st, uid) return st.relievedIn[uid] ~= nil and st.relievedIn[uid] == st.slot end

-- Gave a post up to its named guard at a swap this shift (they don't stand in on it again this shift).
function Sh.yielded(st, uid) return st.yielded ~= nil and st.yielded[uid] ~= nil and st.yielded[uid] == st.slot end

-- ---------------------------------------------------------------- hand-overs and covers in the layout
local function tile(p) return { x = math.floor(p.x), y = math.floor(p.y), z = math.floor(tonumber(p.z) or 0) } end
local function tileKey(p) return math.floor(p.x) .. "," .. math.floor(p.y) .. "," .. math.floor(tonumber(p.z) or 0) end
local function postSpot(base, i) local p = base.posts[i] return { x = p.x, y = p.y, z = p.z or 0 } end
local function byUid(list) local out = {} for _, r in ipairs(list) do out[r.uid] = r end return out end

function Sh.inHandover(st, uid)
    for _, h in pairs(st.handovers) do if h.out == uid or h.inn == uid then return true end end
    return false
end

-- Under a player's order (following or waiting: jimmyOrder) or out on a mission (an escort, a trip): never a hand-over's
-- relief. Named as one, A-Life's order module lost to the post: each walk it refused fell back to the routine, which
-- walked them back to the waiting tile mid-escort.
function Sh.underOrders(record)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    return m ~= nil and (type(m.jimmyOrder) == "table" or m.jimmyMission ~= nil)
end

-- A hand-over under way: its outgoing guard keeps the post, the relief waits on the side tile (standing: hasPost), and
-- `relieves` names the guard for the mover (jimmyResident.relieves): they count against her tile only standing on it.
function Sh.placeHandovers(base, residents, st, taken, out)
    local people = byUid(residents)
    for _, h in pairs(st.handovers) do
        local i = R.postIndexAt(base, h.post)
        local g, r = people[h.out], people[h.inn]
        if i and not taken[i] and g and r and out[g.uid] == nil and out[r.uid] == nil and Sh.standsWatch(g, base) and Sh.standsWatch(r, base) then
            taken[i] = true
            out[g.uid] = { spot = postSpot(base, i), hasPost = true }
            if not Sh.underOrders(r) then   -- (under orders: the guard stays on, the relief isn't sent; Sh.handoverTick picks another)
                local at = h.stage == "aside" and type(h.aside) == "table" and h.aside or h.side   -- (stepped aside off the guard's way)
                out[r.uid] = { spot = { x = at.x, y = at.y, z = at.z or 0 }, hasPost = true, relieves = g.uid }
            end
        end
    end
end

-- A relief who waited on the outgoing guard's way out (h.clear, Sh.sideTile) holds the post from the swap, with clear =
-- "x,y,z k k ... | k ...": the tile she stepped aside to, the way's tiles up to her waiting tile, the rest of it. Her mover
-- (M.clearAside) keeps her on that tile while anyone is on the post or on those tiles, and walks her on once the guard is
-- past: sent straight to the post, she walked back onto the guard's way and they met head-on in the narrow spot.
function Sh.markClearing(base, st, out)
    for _, c in pairs(st.clearing or {}) do
        local p = out[c.inn]
        local i = R.postIndexAt(base, c.post)
        if type(p) == "table" and p.hasPost and i ~= nil and R.postIndexAt(base, p.spot) == i then
            p.clear = string.format("%d,%d,%d %s", math.floor(c.aside.x), math.floor(c.aside.y), math.floor(tonumber(c.aside.z) or 0), c.way)
        end
    end
end

-- The cover on post i (st.covers), or nil.
function Sh.coverOf(base, st, i)
    local p = type(base.posts) == "table" and base.posts[i] or nil
    return p ~= nil and type(st.covers) == "table" and st.covers[tileKey(p)] or nil
end

-- A guard staying on past their watch (overtime), or on it in someone's place (early relief, a stand-in relief).
function Sh.placeCovers(base, residents, st, taken, out)
    local people = byUid(residents)
    for _, c in pairs(st.covers) do
        local i = R.postIndexAt(base, c.post)
        local g = people[c.uid]
        if i and not taken[i] and g and out[g.uid] == nil and Sh.standsWatch(g, base) then
            taken[i] = true
            out[g.uid] = { spot = postSpot(base, i), hasPost = true }
        end
    end
end

-- Is c (a neighbour of p) open to it for the relief: across nothing or a door, open or shut, that the mover's own
-- routes take them through stepping from c to p (cost: M.crossCost - never a barricaded or obstructed door, or one a
-- door marker refuses them; J.edgeBetween: never a window, a fence or a wall), or for a diagonal a clear line? Squares
-- not loaded here: no. Any door counted at first: the relief was sent to stand outside a barricaded front door, swapped
-- there as arrived, and then had to walk round the house to the post (review of the 2026-10-01 fix).
local function openTo(p, c, z, cost)
    local M = R.mover
    if c.x ~= p.x and c.y ~= p.y then return M.lineClear(p, c) end
    local px, py, cx, cy = math.floor(p.x), math.floor(p.y), math.floor(c.x), math.floor(c.y)
    local okCell, cell = pcall(getCell)
    local _, a = J.call(okCell and cell or nil, "getGridSquare", px, py, z)
    local _, b = J.call(okCell and cell or nil, "getGridSquare", cx, cy, z)
    if a == nil or b == nil then return false end
    local kind, object = J.edgeBetween(a, b)
    if kind ~= "open" and kind ~= "opendoor" and kind ~= "door" then return false end
    return cost(kind, object, cx, cy, px, py, z) ~= nil
end

-- The guard's way off post p (floor z), for the tile their relief waits on: a search over the tiles someone can stand on
-- within wayOutTiles of the post (a step as openTo allows it with the guard's own edge rule `cost`; a diagonal only with
-- both tiles beside it open, the way the engine cuts a corner), straight steps first. Its end: dest (their next spot) when
-- the search reaches it, else the tile it reached nearest to dest; with no dest, or one on another floor, the nearest tile
-- out of the post's room (its way out). nil when the search reached nothing or found no end (an outdoor post with no dest).
-- Else { route = { [key] = true } (the way's tiles, not the post's own), from (key -> the key the search came from),
-- start (the post's key), destKey (dest's, when reached), outer = { [key] = true } (reached without the post's tile from
-- the room's ways out or the search's edge, else from the way's end: never a pocket behind the post), step (a, b) }.
-- Keys are "x,y".
function Sh.wayOut(p, dest, z, cost)
    local M = R.mover
    if M == nil then return nil end
    local px, py, n = math.floor(p.x), math.floor(p.y), Sh.wayOutTiles
    local function key(x, y) return x .. "," .. y end
    local stand, edges = {}, {}
    local function step(ax, ay, bx, by)
        local k = ax .. "," .. ay .. ">" .. bx .. "," .. by
        if edges[k] == nil then
            local sk = key(bx, by)
            if stand[sk] == nil then stand[sk] = J.standable(bx, by, z, z > 0) == true end
            edges[k] = stand[sk] and openTo({ x = bx, y = by }, { x = ax, y = ay }, z, cost) == true
        end
        return edges[k]
    end
    local function move(ax, ay, bx, by)
        if ax ~= bx and ay ~= by then
            return step(ax, ay, bx, ay) and step(bx, ay, bx, by) and step(ax, ay, ax, by) and step(ax, by, bx, by)
        end
        return step(ax, ay, bx, by)
    end
    local start = key(px, py)
    local function search(starts, avoid)
        local seen, from, order, head = {}, {}, {}, 1
        for _, t in ipairs(starts) do
            local k = key(t.x, t.y)
            if seen[k] == nil and k ~= avoid then seen[k] = true order[#order + 1] = t end
        end
        while head <= #order do
            local a = order[head]
            head = head + 1
            for _, d in ipairs(Sh.sideDirs) do
                local bx, by = a.x + d[1], a.y + d[2]
                local kb = key(bx, by)
                if seen[kb] == nil and kb ~= avoid and math.abs(bx - px) <= n and math.abs(by - py) <= n and move(a.x, a.y, bx, by) then
                    seen[kb], from[kb] = true, key(a.x, a.y)
                    order[#order + 1] = { x = bx, y = by }
                end
            end
        end
        return seen, from, order
    end
    local seen, from, order = search({ { x = px, y = py } })
    local target, destKey
    local dz = type(dest) == "table" and tonumber(dest.x) ~= nil and math.floor(tonumber(dest.z) or 0) or nil
    if dz == z then
        local dx, dy = math.floor(dest.x), math.floor(dest.y)
        if seen[key(dx, dy)] and key(dx, dy) ~= start then
            target, destKey = { x = dx, y = dy }, key(dx, dy)
        else
            local bestD
            for k = 2, #order do
                local t = order[k]
                local d2 = (t.x + 0.5 - dest.x) ^ 2 + (t.y + 0.5 - dest.y) ^ 2
                if bestD == nil or d2 < bestD then target, bestD = t, d2 end
            end
        end
    else
        for k = 2, #order do
            local t = order[k]
            if target == nil and not M.sameRoom(p, { x = t.x, y = t.y, z = z }) then target = t end
        end
    end
    if target == nil then return nil end
    local route, k = {}, key(target.x, target.y)
    while k ~= nil and k ~= start do route[k] = true k = from[k] end
    local seeds = {}
    for k2 = 2, #order do
        local t = order[k2]
        if math.abs(t.x - px) == n or math.abs(t.y - py) == n or not M.sameRoom(p, { x = t.x, y = t.y, z = z }) then seeds[#seeds + 1] = t end
    end
    if #seeds == 0 then seeds[1] = target end
    local outer = search(seeds, start)
    return { route = route, from = from, start = start, destKey = destKey, outer = outer, step = step }
end

-- Is the tile (key) on the search's way from the post to `to` (its tree: the way the guard is reckoned to walk)?
local function onWay(way, to, k)
    local at = to
    while at ~= nil and at ~= way.start do
        if at == k then return true end
        at = way.from[at]
    end
    return false
end

-- May the relief wait on tile c while the guard leaves by `way` (Sh.wayOut)? Not in a pocket behind the post (reached only
-- through the post's tile: she'd walk through the guard to get there), not on the guard's next spot nor with it on her own
-- way in to the post, and off the guard's way - or on it with room to step aside: a free tile beside it (straight, open to
-- it) that is neither the post, the way, the guard's next spot nor another relief's (nor one `free`, if given, refuses:
-- free(x, y)). A tile out of the room keeps the front door's case: the relief outside the door has the yard round her.
-- Returns true and, for a tile on the way, that free tile ({ x, y }: where she steps aside at the swap, h.aside).
function Sh.offWay(way, c, used, free)
    if way == nil then return true end
    local cx, cy = math.floor(c.x), math.floor(c.y)
    local k = cx .. "," .. cy
    if not way.outer[k] or k == way.destKey then return false end
    if way.destKey ~= nil and onWay(way, k, way.destKey) then return false end
    if not way.route[k] then return true end
    for _, d in ipairs(J.steps4) do
        local nx, ny = cx + d[1], cy + d[2]
        local nk = nx .. "," .. ny
        if nk ~= way.start and not way.route[nk] and nk ~= way.destKey and not (used and used[nk]) and way.outer[nk] and way.step(cx, cy, nx, ny)
                and (free == nil or free(nx, ny)) then
            return true, { x = nx, y = ny }
        end
    end
    return false
end

-- The way's tiles from the post up to and including tile c (the search's tree: the stretch the guard walks before they
-- are past her), as "x,y" keys separated by spaces, or nil when c isn't reached.
function Sh.wayTo(way, c)
    local k = math.floor(c.x) .. "," .. math.floor(c.y)
    if way == nil or way.from[k] == nil then return nil end
    local list = {}
    while k ~= nil and k ~= way.start do list[#list + 1] = k k = way.from[k] end
    return table.concat(list, " ")
end

-- h.clear for a waiting tile c on the way: the way's tiles up to c (Sh.wayTo), then " | " and the rest of the way's tiles
-- (sorted): the first part keeps her aside while anyone is on it, the second only keeps her from stepping onto it when the
-- tile aside is taken (M.clearAside).
function Sh.clearOf(way, c)
    local prefix = Sh.wayTo(way, c)
    if prefix == nil then return nil end
    local mine, more = {}, {}
    for k in string.gmatch(prefix, "%S+") do mine[k] = true end
    for k in pairs(way.route) do if not mine[k] then more[#more + 1] = k end end
    table.sort(more)
    return #more > 0 and (prefix .. " | " .. table.concat(more, " ")) or prefix
end

-- A free tile by post i for the relief to wait on: standable, not a post or another relief's tile, and the first of:
-- beside it in the post's room (or both outdoors) with a clear line to it, beside before diagonal; beside it across a
-- doorway the relief (their record, for door markers) can come through or into another room (a post just inside the
-- front door: the tile outside it); two tiles off in its room with a clear line. Each pass takes only a tile off the
-- outgoing guard's way (Sh.wayOut towards dest, their next spot; Sh.offWay): in a corridor one tile wide the relief
-- waiting on the guard's only way out met them head-on at the swap, and neither could step aside (the post at the end
-- of a strip between a bed and the wall, the guard's rest spot at the other end). None: the guard's next spot moves
-- instead (Sh.restAside, with dest), so the relief waits on the first tile the passes give without the way (still never a
-- pocket behind the post); else that tile all the same; else the post itself (the mover then has the relief wait beside
-- the guard and step on once the guard has left: M.postTileFree). An explicit tile: the mover's replacement for a blocked
-- spot doesn't keep the relief off the guard's own tile. Post 1 of the 2026-10-01 Full test was the one open tile of a 1x4
-- hall at the front door (furniture beside it, the garage and outdoors round it): the relief was sent to the guard's own
-- tile. guard: the outgoing guard's record (nil: no way is reckoned); dest: where they go next (nil: their room's way out);
-- rests: they rest next (the layout's rest placement is what reads a moved spot: not a worker at the store); sleeps: their
-- next shift is Sleep (a moved spot only beside a bed: their sleep block is written on it); others: { home, plan } (the
-- call's residents and plan layout: the tiles others rest on, Sh.claimedTiles).
function Sh.sideTile(base, i, st, relief, guard, dest, rests, sleeps, others)
    local p = base.posts[i]
    local z = math.floor(tonumber(p.z) or 0)
    local used = {}
    for _, h in pairs(st.handovers) do
        if type(h.side) == "table" then used[math.floor(h.side.x) .. "," .. math.floor(h.side.y)] = true end
        if type(h.aside) == "table" then used[math.floor(h.aside.x) .. "," .. math.floor(h.aside.y)] = true end
    end
    local M = R.mover
    local function free(c) return R.postIndexAt(base, c) == nil and not used[math.floor(c.x) .. "," .. math.floor(c.y)] and J.standable(c.x, c.y, z, z > 0) end
    if M == nil then
        for _, d in ipairs(Sh.sideDirs) do
            local c = { x = p.x + d[1], y = p.y + d[2], z = z }
            if free(c) then return c end
        end
        return tile(p)
    end
    local cost = M.crossCost(relief, true)
    local way = guard ~= nil and Sh.wayOut(p, dest, z, M.crossCost(guard, true)) or nil
    local function pick(ok)
        for _, d in ipairs(Sh.sideDirs) do
            local c = { x = p.x + d[1], y = p.y + d[2], z = z }
            if free(c) and M.sameRoom(p, c) and M.lineClear(p, c) and ok(c) then return c end
        end
        for _, d in ipairs(Sh.sideDirs) do
            local c = { x = p.x + d[1], y = p.y + d[2], z = z }
            if free(c) and openTo(p, c, z, cost) and ok(c) then return c end
        end
        for _, d in ipairs(Sh.sideDirs2) do
            local c = { x = p.x + d[1], y = p.y + d[2], z = z }
            if free(c) and M.sameRoom(p, c) and M.lineClear(p, c) and ok(c) then return c end
        end
        return nil
    end
    -- (a tile clear of the way first: one on it with a free tile beside, taken first in the passes' order, had the relief
    -- waiting on the guard's way out while a tile off it stood free)
    local c = pick(function(t) return Sh.offWay(way, t, used) and not (way ~= nil and way.route[math.floor(t.x) .. "," .. math.floor(t.y)]) end)
    if c ~= nil or way == nil then return c or tile(p) end
    local aside
    -- (the tile aside is never one somebody rests on, holds or was moved to - Sh.claimedTiles, st.restAt, the guard's own
    -- included - nor one somebody stands on now: taken, it left her on the guard's way until the late swap. Not the relief's
    -- own spot: she is leaving it)
    local otherHome = {}
    for _, r in ipairs(others and others.home or {}) do if relief == nil or r.uid ~= relief.uid then otherHome[#otherHome + 1] = r end end
    local claimed = Sh.claimedTiles(st, otherHome, others and others.plan, guard.uid)
    local moved = Sh.restAtFor(st, guard.uid)
    if moved ~= nil then claimed[tileKey(moved)] = true end
    local function sideFree(x, y)
        local t = { x = x, y = y, z = z }
        return R.postIndexAt(base, t) == nil and J.standable(x, y, z, z > 0) == true and not claimed[tileKey(t)]
            and not M.tileTaken(t, relief and relief.uid or nil, nil, guard.uid)
    end
    c = pick(function(t)
        local ok, a = Sh.offWay(way, t, used, sideFree)
        aside = a
        return ok
    end)
    if c ~= nil then
        -- on the way with room beside it: she steps aside onto that tile before the swap, and onto the post only once the
        -- guard is past her (h.aside, h.clear: Sh.handoverTick, M.clearAside)
        aside = aside and { x = aside.x, y = aside.y, z = z } or nil
        return c, aside, aside and Sh.clearOf(way, c) or nil
    end
    c = pick(function(t) return way.outer[math.floor(t.x) .. "," .. math.floor(t.y)] == true end)
    if c == nil then return tile(p) end
    local spot, beside
    if dest ~= nil and rests then
        local claimed = Sh.claimedTiles(st, others and others.home, others and others.plan, guard.uid)
        spot, beside = Sh.restAside(base, p, guard, c, way, used, sleeps, claimed)
    end
    if spot ~= nil then
        st.restAt = st.restAt or {}
        st.restAt[guard.uid] = { spot = spot, slot = st.slot, aside = beside or nil }
        J.log(string.format("residents: %s's way off %s at %s runs through every waiting tile: they rest at %s instead%s, the relief waits at %s",
            J.nameOf(guard, guard.uid), tileKey(p), tostring(base.id), tileKey(spot), beside and " (the pocket beside the post)" or "", tileKey(c)))
    else
        J.log(string.format("residents: no waiting tile off %s's way off %s at %s: the relief waits at %s on it", J.nameOf(guard, guard.uid),
            tileKey(p), tostring(base.id), tileKey(c)))
    end
    return c
end

-- The outgoing guard's next spot moved off their way (Sh.sideTile found no waiting tile off it): the first rest candidate of
-- their room (R.restCandidates: the bed sides, then the room's tiles; only the bed sides when they sleep next) on the post's
-- floor, in the post's room, that the way's search reached, other than the waiting tile w, whose way from the post doesn't
-- pass w and isn't on the relief's way in from w, nor another relief's tile (used), and whose centre is more than M.arrive
-- + M.tileClear from the post's: a resting resident is "there" within M.arrive of their spot (the mover; a walk ends A-Life's
-- 0.8 short), so the post's tile is free (M.tileTaken) wherever they stop: a bed side right behind the post kept the guard
-- on its tile and the relief beside it. Here (the post at the end of a corridor between a bed and the wall) the bed's far
-- side, two tiles behind the post: the guard steps off it one way, the relief on from the other. None that far (a pocket
-- of one tile: the bed's far side behind the post isn't free floor): a candidate straight beside the post in a pocket
-- behind it (reached only through the post's tile: not outer), not on the relief's way in. The guard is then "there"
-- only on that tile, by an exact walk, never on the post (R.layout's aside, the mover), and the post's holder counts them
-- against its tile only standing on it (relieves): without it nothing moved, and the guard walked out through the relief.
-- sleeps: their next shift is Sleep (the sleep block is written on the spot, and the day plan keeps only a bed side).
-- claimed: tiles someone else rests on, holds or was moved to ("x,y,z" keys, Sh.claimedTiles): the pocket's tile is never
-- one of them, nor taken while anyone is in it (M.tileTaken). It is left only through the post: the guard waited on the
-- post for whoever lay there, and they had the guard and the relief to pass to get out (the 05:40 call sent the night
-- guard into the pocket the evening guard slept in, moved there by the night call). A tile clear of the post may be
-- shared: stopped short of someone on it, the guard is still off the post.
-- { x, y, z }, beside (true: the pocket beside the post) or nil.
function Sh.restAside(base, p, guard, w, way, used, sleeps, claimed)
    local M = R.mover
    local c = M ~= nil and R.restCandidates(base, nil, R.roomOf(base, guard)) or nil
    if c == nil or way == nil then return nil end
    local z = math.floor(tonumber(p.z) or 0)
    local px, py = math.floor(p.x), math.floor(p.y)
    local wk = math.floor(w.x) .. "," .. math.floor(w.y)
    local clear = (M.arrive + M.tileClear) ^ 2
    local list = {}
    for _, t in ipairs(c.beds or {}) do list[#list + 1] = t end
    if not sleeps then for _, room in ipairs(c.rooms or {}) do for _, t in ipairs(room) do list[#list + 1] = t end end end
    local pocket
    for _, t in ipairs(list) do
        local tx, ty = math.floor(t.x), math.floor(t.y)
        local tk = tx .. "," .. ty
        if math.floor(tonumber(t.z) or 0) == z and tk ~= wk and tk ~= way.start and way.from[tk] ~= nil
                and not (used and used[tk]) and M.sameRoom(p, t) and not onWay(way, tk, wk) and not onWay(way, wk, tk) then
            if (tx - px) ^ 2 + (ty - py) ^ 2 > clear then return { x = tx, y = ty, z = z }, false end
            if pocket == nil and math.abs(tx - px) + math.abs(ty - py) == 1 and not way.outer[tk] and not (claimed and claimed[tk .. "," .. z])
                    and not M.tileTaken({ x = tx, y = ty, z = z }, guard.uid) then
                pocket = { x = tx, y = ty, z = z }
            end
        end
    end
    if pocket ~= nil then return pocket, true end
    return nil
end

-- The tiles residents other than uid rest on or hold for the slot ("x,y,z" keys): their spot in the call's plan layout (a
-- sleeper's block spot among them: R.restSpotFor) and a spot moved for this slot (st.restAt). Not their live target: the
-- relief's is the rest spot she is about to leave for her waiting tile.
function Sh.claimedTiles(st, home, plan, uid)
    local out = {}
    local function add(t) if type(t) == "table" and tonumber(t.x) ~= nil and tonumber(t.y) ~= nil then out[tileKey(t)] = true end end
    for _, r in ipairs(home or {}) do
        if r.uid ~= uid then add(type(plan) == "table" and type(plan[r.uid]) == "table" and plan[r.uid].spot or nil) end
    end
    for other in pairs(type(st) == "table" and type(st.restAt) == "table" and st.restAt or {}) do
        if other ~= uid then add(Sh.restAtFor(st, other)) end
    end
    return out
end

-- Their rest spot for the rest of the slot, set when their way off a post had no waiting tile (Sh.restAside), or nil.
function Sh.restAtFor(st, uid)
    local e = type(st) == "table" and type(st.restAt) == "table" and st.restAt[uid] or nil
    if e == nil or e.slot ~= st.slot or type(e.spot) ~= "table" then return nil end
    return { x = e.spot.x, y = e.spot.y, z = e.spot.z or 0 }
end

-- Is the record within reach (default arriveTiles) of the tile's centre, on its floor (where they really are:
-- R.livePosition), and on its side of every wall (its room, or a clear line to it; a door between counts as their side:
-- they're at it)?
function Sh.near(record, spot, reach)
    local x, y, z = R.livePosition(record)
    if x == nil then return false end
    reach = reach or Sh.arriveTiles
    if z ~= math.floor(tonumber(spot.z) or 0)
            or (x - math.floor(spot.x) - 0.5) ^ 2 + (y - math.floor(spot.y) - 0.5) ^ 2 > reach ^ 2 then
        return false
    end
    local M = R.mover
    local here, c = { x = x, y = y, z = z }, { x = math.floor(spot.x) + 0.5, y = math.floor(spot.y) + 0.5, z = z }
    return M == nil or M.sameRoom(here, c) or M.lineClear(here, c, true)
end

-- Has the relief arrived at their waiting tile? While it is free (loaded here, standable, nobody else on it or within
-- M.tileClear of its centre; the outgoing guard `out` only standing on it) only within M.tileClear of its centre - the
-- mover walks them onto it, as onto a post's own tile, with the same rule for the guard (jimmyResident.relieves); taken (the
-- post itself, the guard on it; someone else standing there) or not loaded here, within arriveTiles. 1.5 counted a relief a
-- tile short (on the next tile of a corridor) as arrived, and the guard was sent off into them. The guard on the post beside
-- the tile: an exact walk onto it ends up to M.legTolerance short, 0.7 from the waiting tile's centre on the side they came
-- in by, and counted as taking it brought 1.5 back.
function Sh.arrived(record, spot, out)
    local M = R.mover
    local z = math.floor(tonumber(spot.z) or 0)
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(spot.x), math.floor(spot.y), z)
    if M ~= nil and sq ~= nil and J.standable(spot.x, spot.y, z, z > 0) and not M.tileTaken(spot, record.uid, nil, out) then
        return Sh.near(record, spot, M.tileClear)
    end
    return Sh.near(record, spot)
end

-- Asleep: a live sleep block. Another block of their day (relaxing: the day plan) doesn't keep them from a relief or a
-- routine.
function Sh.asleep(record, nowH)
    local day = R.liveDay(record, nowH)
    return day ~= nil and day.act == "sleep"
end

-- Someone free to take a post now (the two pools of §2.6): at home, not on a post or in a hand-over, not relieved this
-- shift, not asleep, on no errand, alert or order, on no clean-up duty; "guard": this shift's spare any-post guards (a
-- Guard cell with no post to stand, kinds[uid].post == nil), "free": people on a Free shift. The pools in the order
-- given, the least tired first within one. maxFatigue: only at or under it. except: not them. Never anyone on Work, Train
-- or Sleep, nor (decision 24) anyone with no row: they are off duty.
function Sh.freeRelief(base, home, st, lay, except, maxFatigue, pools)
    lay = lay or R.layout(base, home)
    pools = pools or { "guard" }
    local kinds = Ro ~= nil and Ro.kinds(base, home) or {}
    local rank = {}
    for i, k in ipairs(pools) do rank[k] = i end
    local best, bestKey
    for _, r in ipairs(home) do
        local p, m, f = lay[r.uid], r.memory, R.fatigueOf(r)
        local e = kinds[r.uid]
        local pool = e ~= nil and rank[e.k] or nil
        if pool ~= nil and e.k == "guard" and e.post ~= nil then pool = nil end   -- (a named guard: their own post)
        if pool ~= nil and e.why == "handover" then pool = nil end
        if r.uid ~= except and r.lifecycle ~= "dead" and pool ~= nil and not R.onDuty(r) and not (p and p.hasPost) and not Sh.inHandover(st, r.uid)
                and not Sh.relieved(st, r.uid) and not Sh.asleep(r) and m.jimmyAlert == nil and not Sh.underOrders(r)
                and not R.onErrand(r, base.id) and (maxFatigue == nil or f <= maxFatigue) then
            local key = pool * 1000 + f
            if bestKey == nil or key < bestKey then best, bestKey = r, key end
        end
    end
    return best
end

-- Whoever is now named for post i this shift (§2A.6: the relief of a hand-over died, the assigner dealt the slot to someone
-- on a Free shift in the same tick, and that person takes the hand-over before §2.6's pool is asked), or nil: at home, their
-- kind now guard with that post, not the outgoing guard, not in a hand-over, on no clean-up duty, under no order.
function Sh.namedRelief(base, home, st, i, except)
    local kinds = Ro ~= nil and Ro.kinds(base, home) or nil
    if kinds == nil then return nil end
    for _, r in ipairs(home) do
        local e = kinds[r.uid]
        if e ~= nil and e.k == "guard" and e.post == i and r.uid ~= except and r.lifecycle ~= "dead" and not Sh.inHandover(st, r.uid) and not R.onDuty(r)
                and not Sh.underOrders(r) then
            return r
        end
    end
    return nil
end

-- The News note for the base's people: posts with no relief this watch (once a watch).
function Sh.notify(base, st, labels)
    if #labels == 0 or st.noticed == st.slot then return false end
    st.noticed = st.slot
    Sh.metrics.noRelief = Sh.metrics.noRelief + 1
    local text = {}   -- (the posts' labels as keys, J.keyed: each reader's language)
    for i, label in ipairs(labels) do
        if i > 1 then text[#text + 1] = ", " end
        text[#text + 1] = label
    end
    if R.news then R.news.add(base.id, "IGUI_ALJ_Shifts_NoRelief", { text }, true) end
    J.log(string.format("residents: %s has no relief at %s this watch (%s): the guard stays on", J.shown(text), tostring(base.id), tostring(st.watch)))
    return true
end

-- ---------------------------------------------------------------- the call
-- A shift starts in callLead: each post whose guard goes off gets its relief called, or (decision 2) its guard stays on
-- for overtime when their own next shift is Free, Work or Train, and goes off on time when it is Sleep. Then one light
-- retag (Sh.retagChanged: only whoever moves; a player's order is left alone), whose signature (with the new slot) is kept
-- so the half-hourly check doesn't repeat it.
function Sh.call(base, st, slot, w, nowH)
    local home = R.atHome(base.id)
    st.handovers = {}   -- (the last shift's: none can still be open an hour after its call; a stray one ends here)
    st.restAt = {}      -- (rest spots moved off a post's way: for that slot only)
    st.clearing = {}    -- (reliefs waiting aside for the last shift's guards to pass: over by now)
    for key, c in pairs(st.covers) do if c.kind ~= "overtime" then st.covers[key] = nil end end
    st.slot, st.watch = slot, w.id
    local plan = R.layout(base, home, { plan = true })
    local others = { home = home, plan = plan }
    local kinds = Ro ~= nil and Ro.kinds(base, home, { plan = true }) or {}
    local held, target, planned = {}, {}, {}
    for _, r in ipairs(home) do
        local i = R.heldPost(base, r)
        if i and held[i] == nil then held[i] = r end
        local p = plan[r.uid]
        local j = p and p.hasPost and R.postIndexAt(base, p.spot) or nil
        if j then target[j], planned[r.uid] = r, j end
    end
    local empty, kept = {}, {}
    for i, p in ipairs(base.posts or {}) do
        local key = tileKey(p)
        kept[key] = true
        local g, t = held[i], target[i]
        local sub
        if g ~= nil and t ~= nil and t.uid ~= g.uid and planned[g.uid] == nil and Sh.underOrders(t) then
            -- (the rows name someone following a player for it: another named for it, else a spare guard of the shift, else
            -- the overtime rule)
            local named = Sh.namedRelief(base, home, st, i, g.uid)
            -- (read against the plan: live, the post is free with the follower passed over, and a spare would stand it)
            local nxt = named or Sh.freeRelief(base, home, st, plan, t.uid, nil, { "guard" })
            J.log(string.format("residents: %s (%s) is named for %s at %s but is under an order: %s", J.nameOf(t, t.uid), tostring(t.uid), key,
                tostring(base.id), (nxt and nxt.uid ~= g.uid) and (J.nameOf(nxt, nxt.uid) .. " relieves " .. J.nameOf(g, g.uid) .. " instead") or "no relief"))
            t = (nxt and nxt.uid ~= g.uid) and nxt or nil
            sub = (t ~= nil and named == nil) or nil
        end
        if g ~= nil and (t == nil or t.uid ~= g.uid) and planned[g.uid] == nil then
            if t ~= nil then
                local nextSpot = plan[g.uid] and plan[g.uid].spot or nil   -- (where the guard goes now: their way off the post)
                local rests = plan[g.uid] ~= nil and not plan[g.uid].hasPost and plan[g.uid].now ~= "work"
                local sleeps = rests and plan[g.uid].now == "sleep"
                local side, aside, clear = Sh.sideTile(base, i, st, t, g, nextSpot, rests, sleeps, others)
                st.handovers[key] = { out = g.uid, inn = t.uid, post = tile(p), side = side, aside = aside, clear = clear, since = nowH, stage = "called",
                    sub = sub }
                st.covers[key] = nil
                local moved = Sh.restAtFor(st, g.uid)
                J.log(string.format("residents: %s (%s) is called to relieve %s (%s) at %s, %s: waits at %s, the guard goes to %s%s", J.nameOf(t, t.uid),
                    tostring(t.uid), J.nameOf(g, g.uid), tostring(g.uid), key, tostring(base.id), tileKey(st.handovers[key].side),
                    (moved or nextSpot) and tileKey(moved or nextSpot) or "?", moved and " (moved off the post's way)" or ""))
                Sh.metrics.handovers = Sh.metrics.handovers + 1
            else   -- nobody on this shift for it: the overtime rule
                local c = st.covers[key]
                local nk = kinds[g.uid] and kinds[g.uid].k or nil
                if c ~= nil and c.uid == g.uid and c.kind == "overtime" then
                    st.covers[key] = nil
                    Sh.metrics.emptied = Sh.metrics.emptied + 1
                    J.log(string.format("residents: %s (%s) goes off %s at %s after a whole shift of overtime: nobody on this shift either",
                        J.nameOf(g, g.uid), tostring(g.uid), key, tostring(base.id)))
                elseif nk == "sleep" then
                    st.covers[key] = nil
                    Sh.metrics.emptied = Sh.metrics.emptied + 1
                    J.log(string.format("residents: %s (%s) goes off %s at %s on time: nobody relieves them and their next shift is Sleep",
                        J.nameOf(g, g.uid), tostring(g.uid), key, tostring(base.id)))
                else
                    st.covers[key] = { uid = g.uid, post = tile(p), since = nowH, kind = "overtime" }
                    Sh.metrics.overtime = Sh.metrics.overtime + 1
                end
                empty[#empty + 1] = J.BaseAreas.postLabelKeyed(p, i)
            end
        else
            st.covers[key] = nil
            -- (its guard is on this shift too but needed at a post higher up the list, or nobody held it and nobody is
            -- coming: this one goes empty)
            if t == nil then empty[#empty + 1] = J.BaseAreas.postLabelKeyed(p, i) end
        end
    end
    for key in pairs(st.covers) do if not kept[key] then st.covers[key] = nil end end   -- (a post removed)
    Sh.notify(base, st, empty)
    Sh.metrics.calls = Sh.metrics.calls + 1
    local n = 0
    for _ in pairs(st.handovers) do n = n + 1 end
    J.log(string.format("residents: %s shift called at %s: %d hand-over(s), %d post(s) with no relief", w.id, tostring(base.id), n, #empty))
    Sh.retagChanged(base)
end

-- ---------------------------------------------------------------- each minute
-- The relief and the guard swap: the relief takes the post (the roster already puts them there, unless they stand in
-- for someone: then a cover holds it for them), the guard goes to their rest spot or sleep.
function Sh.swap(base, st, key, h, g, r, why, nowH)
    st.handovers[key] = nil
    if h.sub or h.early then st.covers[key] = { uid = r.uid, post = h.post, since = nowH, kind = h.early and "early" or "sub" } end
    if h.early then st.relievedIn[g.uid] = st.slot end
    if h.named then st.yielded[g.uid] = st.slot end   -- (a stand-in giving the post to its named guard: not a stand-in again this shift)
    Sh.metrics[why] = (Sh.metrics[why] or 0) + 1
    local mine = Sh.swapsAt[base.id] or {}
    Sh.swapsAt[base.id] = mine
    mine[why] = (mine[why] or 0) + 1
    if R.announce and type(R.announce.handover) == "function" then pcall(R.announce.handover, g, r) end
    J.log(string.format("residents: %s (%s) relieved %s (%s) at %s, %s (%s)", J.nameOf(r, r.uid), tostring(r.uid), J.nameOf(g, g.uid),
        tostring(g.uid), tileKey(h.post), tostring(base.id), why))
end

function Sh.handoverTick(base, st, nowH, home, changed)
    local people = byUid(home)
    for key, h in pairs(st.handovers) do
        local i = R.postIndexAt(base, h.post)
        local g, r = people[h.out], people[h.inn]
        if i == nil or g == nil or not Sh.standsWatch(g, base) then   -- the post or its guard is gone (dead, away)
            st.handovers[key] = nil
            changed.any = true
        elseif r == nil or not Sh.standsWatch(r, base) or Sh.underOrders(r) then   -- the relief is gone, or under an order
            Sh.repick(base, st, key, h, home, nowH, i, g, r)
            changed.any = true
        else
            local why
            local aside = type(h.aside) == "table" and type(h.clear) == "string" and h.aside or nil
            if aside == nil and Sh.arrived(r, h.side, h.out) then why = "arrived"
            elseif aside ~= nil and h.stage == "aside" and not (R.mover ~= nil and R.mover.tileTaken(aside, r.uid, nil, h.out))
                    and Sh.arrived(r, aside, h.out) then why = "arrived"   -- (someone on the tile aside: she waits, until the late swap)
            elseif g.lifecycle ~= "active" and r.lifecycle ~= "active" then why = "unseen"   -- (nobody sees either of them)
            elseif aside ~= nil and h.stage ~= "aside" and Sh.arrived(r, h.side, h.out) then
                h.stage = "aside"   -- (on the guard's way: she steps aside first, the guard still on the post)
                changed.any = true
            elseif nowH - (tonumber(h.since) or nowH) >= Sh.lateHours then why = "late" end
            if why then
                Sh.swap(base, st, key, h, g, r, why, nowH)
                if aside ~= nil and why ~= "unseen" then
                    st.clearing = st.clearing or {}
                    st.clearing[key] = { inn = r.uid, out = g.uid, post = h.post, aside = aside, way = h.clear, since = nowH }
                end
                changed.any = true
            end
        end
    end
    Sh.clearTick(base, st, nowH, people, changed)
end

-- A hand-over's relief is gone, or under an order (Sh.underOrders: an escort or a follow order started after the call):
-- whoever is now named for the post, else a spare guard of the shift, else the overtime rule (the guard stays on: a
-- cover), or with Sleep next the guard goes off on time and the post stands empty (decision 2). Its new relief is a sub.
function Sh.repick(base, st, key, h, home, nowH, i, g, r)
    local named = Sh.namedRelief(base, home, st, i, h.out)
    local nxt = named or (not h.named and Sh.freeRelief(base, home, st, nil, h.inn, nil, { "guard" })) or nil
    if nxt and nxt.uid == h.out then nxt = nil end
    J.log(string.format("residents: %s, the relief at %s, %s: %s", r and J.nameOf(r, r.uid) or tostring(h.inn), key,
        r and Sh.underOrders(r) and "is under an order" or "is gone", nxt and (J.nameOf(nxt, nxt.uid) .. " relieves instead") or "nobody else"))
    if nxt then
        h.inn, h.since, h.sub, h.stage = nxt.uid, nowH, (named == nil) or nil, "called"
    elseif h.named or h.early then   -- (not the call's: the stand-in, or the tired guard, simply keeps the post)
        st.handovers[key] = nil
    elseif Ro ~= nil and Ro.kindAt(g, base, st.watch) == "sleep" then
        st.handovers[key] = nil
        Sh.metrics.emptied = Sh.metrics.emptied + 1
        Sh.notify(base, st, { J.BaseAreas.postLabelKeyed(base.posts[i], i) })
    else
        st.handovers[key] = nil
        st.covers[key] = { uid = g.uid, post = h.post, since = nowH, kind = "overtime" }
        Sh.metrics.overtime = Sh.metrics.overtime + 1
        Sh.notify(base, st, { J.BaseAreas.postLabelKeyed(base.posts[i], i) })
    end
end

-- An order or a mission started (Friendlies' npcOrdered, Missions' missionStarted): any open hand-over at these bases
-- whose relief is now under it, or gone on it, gets another at once rather than at the next minute's tick, and whoever
-- moves is retagged. baseIds: { [id] = true }.
function Sh.ordersStarted(baseIds)
    local n = 0
    for id in pairs(baseIds) do
        local base = J.BaseAreas and J.BaseAreas.base(id) or nil
        local st = base and Sh.on(base) and Sh.state[base.id] or nil
        if st ~= nil then
            local home = R.atHome(base.id)
            local people, nowH, any = byUid(home), J.worldHours(), false
            for key, h in pairs(st.handovers) do
                local i, g, r = R.postIndexAt(base, h.post), people[h.out], people[h.inn]
                if i ~= nil and g ~= nil and Sh.standsWatch(g, base) and (r == nil or Sh.underOrders(r)) then
                    Sh.repick(base, st, key, h, home, nowH, i, g, r)
                    any = true
                    n = n + 1
                end
            end
            if any then Sh.retagChanged(base) end
        end
    end
    return n
end

local function baseIdsOf(uids)
    local reg, out = actors(), {}
    for _, uid in ipairs(type(uids) == "table" and uids or {}) do
        local record = reg and reg.read(uid) or nil
        local res = record and R.residentOf(record) or nil
        if res ~= nil and res.baseId ~= nil then out[res.baseId] = true end
    end
    return out
end
J.on("npcOrdered", function(e) if type(e) == "table" and e.kind ~= "clear" then Sh.ordersStarted(baseIdsOf(e.uids)) end end)
J.on("missionStarted", function(e) if type(e) == "table" and e.baseId ~= nil then Sh.ordersStarted({ [e.baseId] = true }) end end)

-- A relief held aside (st.clearing) is done with it once she stands on the post's tile, once she or the post is gone, or
-- after clearHours (anyone left on the way - the guard stuck elsewhere, a passer-by - no longer keeps her off the post).
-- (While the layout puts her elsewhere, Sh.markClearing simply doesn't mark her.)
function Sh.clearTick(base, st, nowH, people, changed)
    for key, c in pairs(st.clearing or {}) do
        local r = people[c.inn]
        local x, y, z
        if r ~= nil then x, y, z = R.livePosition(r) end
        local onPost = x ~= nil and math.floor(x) == math.floor(c.post.x) and math.floor(y) == math.floor(c.post.y)
            and math.floor(tonumber(z) or 0) == math.floor(tonumber(c.post.z) or 0)
        if r == nil or onPost or R.postIndexAt(base, c.post) == nil or nowH - (tonumber(c.since) or nowH) >= Sh.clearHours then
            st.clearing[key] = nil
            changed.any = true
        end
    end
end

-- An edit or a deal mid-shift takes effect at once (docs/schedule.md §2.8) for the hand-overs already open too: after a
-- player's command wrote rows (Manage.setRoster, and the assigner's run inside a command), each hand-over of the call is
-- read against the rows for the shift that is on (Roster.guards with opts.plan: the rows alone). The rows name its outgoing
-- guard for that post: it ends and they stay on (no walk off and back). They name someone else, at home and in no other
-- hand-over: that person is the relief (no walk by someone the rows have moved elsewhere). Nobody: it goes on as it was.
-- An early relief or a named guard's hand-over from a stand-in isn't the call's, and is left alone. Returns how many changed.
function Sh.reconcile(base, nowH)
    local st = Sh.on(base) and Sh.state[base.id] or nil
    if st == nil or Ro == nil then return 0 end
    local home = R.atHome(base.id)
    local named = Ro.guards(base, home, { plan = true })
    local n = 0
    for key, h in pairs(st.handovers) do
        local i = not h.early and not h.named and R.postIndexAt(base, h.post) or nil
        local r = i and named[i] or nil
        if r ~= nil and r.uid == h.out then
            st.handovers[key] = nil
            n = n + 1
            J.log(string.format("residents: %s (%s) is named for %s at %s again: the hand-over to %s ends, they stay on", J.nameOf(r, r.uid), tostring(r.uid),
                key, tostring(base.id), tostring(h.inn)))
        elseif r ~= nil and r.uid ~= h.inn and not Sh.inHandover(st, r.uid) and not Sh.underOrders(r) then
            J.log(string.format("residents: %s (%s) is named for %s at %s now: they relieve %s instead of %s", J.nameOf(r, r.uid), tostring(r.uid),
                key, tostring(base.id), tostring(h.out), tostring(h.inn)))
            h.inn, h.since, h.sub, h.stage = r.uid, nowH or h.since, nil, "called"
            n = n + 1
        end
    end
    return n
end

-- Covers that end: its guard gone, or overtime at its 2 h or the guard exhausted (the post is left empty).
function Sh.coverTick(base, st, nowH, home, changed)
    local people = byUid(home)
    for key, c in pairs(st.covers) do
        local g = people[c.uid]
        if R.postIndexAt(base, c.post) == nil or g == nil or not Sh.standsWatch(g, base) then
            st.covers[key] = nil
            changed.any = true
        elseif c.kind == "overtime" and st.handovers[key] == nil and (nowH - (tonumber(c.since) or nowH) >= Sh.overtimeHours
                or R.fatigueOf(g) >= Sh.exhausted) then
            st.covers[key] = nil
            changed.any = true
            Sh.metrics.emptied = Sh.metrics.emptied + 1
            J.log(string.format("residents: %s (%s) left %s at %s after %.1f h of overtime%s", J.nameOf(g, g.uid), tostring(g.uid),
                key, tostring(base.id), nowH - (tonumber(c.since) or nowH), R.fatigueOf(g) >= Sh.exhausted and ", exhausted" or ""))
        end
    end
end

-- A guard named for a post who is home and not on it while a stand-in holds it (an any-post guard, a cover's holder; never
-- someone named for a post, nor one who yielded this shift): a hand-over from the stand-in, the early relief's code
-- (§2.8, "a named guard comes home mid-shift"). Until it is written the layout leaves the stand-in on the post. One a minute.
function Sh.namedTick(base, st, nowH, home, lay, changed)
    if Ro == nil then return false end
    local kinds = Ro.kinds(base, home)
    if kinds == nil then return false end
    local byPost = {}
    for _, r in ipairs(home) do
        local p = lay[r.uid]
        local i = p and p.hasPost and R.postIndexAt(base, p.spot) or nil
        if i and byPost[i] == nil then byPost[i] = r end
    end
    for _, r in ipairs(home) do
        local e = kinds[r.uid]
        local i = e ~= nil and e.k == "guard" and e.post or nil
        local s = i ~= nil and byPost[i] or nil
        local key = i ~= nil and tileKey(base.posts[i]) or nil
        if s ~= nil and s.uid ~= r.uid and st.handovers[key] == nil and not Sh.inHandover(st, r.uid) and not Sh.inHandover(st, s.uid)
                and not R.onDuty(r) and not Sh.asleep(r) and r.memory.jimmyAlert == nil and type(r.memory.jimmyOrder) ~= "table" and not R.onErrand(r, base.id) then
            local se = kinds[s.uid]
            if se ~= nil and se.k == "guard" and se.post == nil then   -- (a stand-in: never someone named for a post)
                local side, aside, clear = Sh.sideTile(base, i, st, r, s, nil, nil, nil, { home = home, plan = lay })
                st.handovers[key] = { out = s.uid, inn = r.uid, post = tile(base.posts[i]), side = side, aside = aside, clear = clear, since = nowH,
                    stage = "called", named = true }
                st.covers[key] = nil
                Sh.metrics.handovers = Sh.metrics.handovers + 1
                changed.any = true
                J.log(string.format("residents: %s (%s) is home for %s: %s (%s) stood in and hands it over", J.nameOf(r, r.uid), tostring(r.uid),
                    key, J.nameOf(s, s.uid), tostring(s.uid)))
                return true
            end
        end
    end
    return false
end

-- A guard at `early` tiredness with someone free at R.shift.rested or less - a spare guard of the shift, else someone on a
-- Free shift (§2.6's early-relief pool) - is relieved now (one a minute).
function Sh.earlyTick(base, st, nowH, home, lay, changed)
    if not J.enabled("needs") or J.opt("Needs_Fatigue", true) ~= true then return false end
    for _, r in ipairs(home) do
        local p = lay[r.uid]
        local i = p and p.hasPost and R.postIndexAt(base, p.spot) or nil
        local key = i and tileKey(base.posts[i]) or nil
        if key and st.handovers[key] == nil and R.fatigueOf(r) >= Sh.early and not Sh.inHandover(st, r.uid) then
            local nxt = Sh.freeRelief(base, home, st, lay, r.uid, R.shift.rested, { "guard", "free" })
            if nxt then
                local side, aside, clear = Sh.sideTile(base, i, st, nxt, r, nil, nil, nil, { home = home, plan = lay })
                st.handovers[key] = { out = r.uid, inn = nxt.uid, post = tile(base.posts[i]), side = side, aside = aside, clear = clear, since = nowH,
                    stage = "called", early = true }
                Sh.metrics.early = Sh.metrics.early + 1
                changed.any = true
                J.log(string.format("residents: %s (%s) is exhausted at %s: %s (%s) relieves them early", J.nameOf(r, r.uid), tostring(r.uid),
                    key, J.nameOf(nxt, nxt.uid), tostring(nxt.uid)))
                return true
            end
        end
    end
    return false
end

-- Sleep blocks: in their Sleep shift's window (Sh.sleepWindowFor) and resting (no post), on no errand, alert or order:
-- memory.jimmyDay sleep, beside a bed (the layout's sleep spot, kept in the block). Out of it: ended. A block left over
-- past its end (a load): a new one, or none. A block on whose bed (furn, R.bedFurn) no longer matches their bed place -
-- written before they had one (BedAssign runs every ten game minutes), by an older version, or before a move - is given
-- the one they have now, its serial kept (an act playing on it carries on).
-- The same bed place on two blocks' furniture (both none, or the same group and place)?
function Sh.sameFurn(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return type(a) ~= "table" and type(b) ~= "table" end
    return a.key == b.key and a.place == b.place and a.places == b.places
end

-- Why a sleep block has no bed (furn nil), for the log.
function Sh.noBedWhy(record)
    if not R.bedsOn() then return "sleeping in beds is off" end
    if R.bedOf == nil or R.bedOf(record) == nil then return "no bed place of their own (BedAssign)" end
    return "their spot is over 3 tiles from their bed"
end

-- In their sleep window but given no sleep block: why (the first reason that holds), or nil when nothing holds them.
function Sh.noSleepWhy(r, p, base)
    local m = r.memory
    if p == nil then return "the layout has no place for them" end
    if p.hasPost then return "on a post (a guard who stays on, or no relief yet)" end
    if m.jimmyAlert ~= nil then return "on alert" end
    if type(m.jimmyOrder) == "table" then return "under an order (" .. tostring(m.jimmyOrder.kind) .. ")" end
    if R.onErrand(r, base.id) then return "on an errand" end
    return nil
end

Sh.noSleepSaid = Sh.noSleepSaid or {}   -- uid -> the sleep window (its start, world hours) whose missing block was logged

function Sh.sleepTick(base, st, nowH, tod, home, lay, changed)
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" then return 0 end
    local writes = {}
    for _, r in ipairs(home) do
        local m, p = r.memory, lay[r.uid]
        local from, len = Sh.sleepWindowFor(base, r)
        local inWindow = from ~= nil and J.mod(tod - from, 24) < len and r.lifecycle ~= "dead"
        local want = inWindow and p ~= nil and not p.hasPost and m.jimmyAlert == nil
            and type(m.jimmyOrder) ~= "table" and not R.onErrand(r, base.id)
        local day = R.liveDay(r, nowH)
        local asleep = day ~= nil and day.act == "sleep"
        if inWindow and not want then
            -- (once per resident per window: in their sleep time, but something keeps them from a sleep block)
            local start = math.floor((nowH - J.mod(tod - from, 24)) * 4 + 0.5) / 4
            if Sh.noSleepSaid[r.uid] ~= start then
                Sh.noSleepSaid[r.uid] = start
                J.log(string.format("residents: %s (%s) is in their sleep time at %s but gets no sleep block: %s", J.nameOf(r, r.uid), tostring(r.uid),
                    tostring(base.id), tostring(Sh.noSleepWhy(r, p, base))))
            end
        end
        if want and not asleep then
            local into = J.mod(tod - from, 24)
            local old = type(m.jimmyDay) == "table" and m.jimmyDay or {}
            local spot = tile(p.spot)
            -- (lying in their own bed beside this spot when they have one: BedAssign.lua R.bedFurn, DayActs.lua)
            local furn = R.bedFurn ~= nil and R.bedFurn(r, spot) or nil
            local n = (tonumber(old.n) or 0) + 1
            writes[#writes + 1] = { uid = r.uid, day = { act = "sleep", spot = spot, since = nowH - into, untilH = nowH + len - into,
                n = n, last = old.last, furn = furn, pose = furn ~= nil and "bed" or nil } }
            writes[#writes].said = (string.format("residents: %s (%s) sleep block %d at %s: spot %d,%d,%d for %.1f h, %s", J.nameOf(r, r.uid), tostring(r.uid), n,
                tostring(base.id), math.floor(spot.x), math.floor(spot.y), math.floor(tonumber(spot.z) or 0), len - into,
                furn ~= nil and string.format("in their bed %s place %s", tostring(furn.key), tostring(furn.place)) or ("no bed: " .. Sh.noBedWhy(r))))
        elseif (asleep and not want) or (not asleep and type(m.jimmyDay) == "table" and not R.workBlock(m.jimmyDay)) then   -- (work blocks: WorkActs.lua's)
            writes[#writes + 1] = { uid = r.uid, day = false }
        elseif want and asleep and R.bedFurn ~= nil then
            local furn = R.bedFurn(r, day.spot)
            if not Sh.sameFurn(day.furn, furn) then
                local renewed = {}
                for k, v in pairs(day) do renewed[k] = v end
                renewed.furn, renewed.pose = furn, furn ~= nil and "bed" or nil
                writes[#writes + 1] = { uid = r.uid, day = renewed }
            end
        end
    end
    local n = 0
    for _, w in ipairs(writes) do
        local record = reg.read(w.uid)
        if record ~= nil and reg.update(w.uid, record.revision, function(x) x.memory.jimmyDay = w.day or nil end) ~= nil then
            n = n + 1
            changed.any = true
            if w.day then Sh.metrics.slept = Sh.metrics.slept + 1 end
            if w.said ~= nil then J.log(w.said) end
        end
    end
    return n
end

-- Whoever the layout now puts somewhere else than they're headed is retagged (R.pending, one record each), and the
-- half-hourly check is given the new signature.
-- Also their kind (jimmyResident.now against the layout's): someone whose shift changed on the same tile is retagged too
-- (§2A.5), so the NPC's machine reads the new kind (Mover's M.offDuty); and the guard a relief waits beside
-- (jimmyResident.relieves, Sh.placeHandovers), the post a rest spot sits beside (jimmyResident.aside, R.markAside), and the
-- tile a relief waits aside on for the guard to pass (jimmyResident.clear, Sh.markClearing).
function Sh.sameSpot(record, place)
    local m = type(record.memory) == "table" and record.memory or {}
    local t, hold = m.jimmyTarget, m.jimmyTargetHold
    if m.jimmyPost ~= nil then t, hold = m.jimmyPost, m.jimmyPostHold end
    local s = place.spot
    local res = type(m.jimmyResident) == "table" and m.jimmyResident or {}
    return type(t) == "table" and tonumber(t.x) ~= nil and math.floor(t.x) == math.floor(s.x) and math.floor(t.y) == math.floor(s.y)
        and math.floor(tonumber(t.z) or 0) == math.floor(tonumber(s.z) or 0) and (hold == true) == (place.hasPost == true)
        and res.now == place.now and res.relieves == place.relieves and res.aside == place.aside and res.clear == place.clear
end

-- Not whoever is under an order (following or waiting for a player, R.snapExempt's): R.retag clears jimmyOrder, so a
-- block ending (the day plan's, or a clock watch's sleep) cancelled the order within a game minute. They're remembered
-- (Sh.ordered) and placed the minute the order ends (Sh.ordersEnded).
function Sh.retagChanged(base)
    local home = R.atHome(base.id)
    local lay = R.layout(base, home)
    local nowMs, n = J.nowMs(), 0
    for _, r in ipairs(home) do
        local p = lay[r.uid]
        if p and type(r.memory.jimmyOrder) == "table" then
            if not Sh.sameSpot(r, p) then Sh.ordered[r.uid] = base.id end
        elseif p and not Sh.sameSpot(r, p) then
            R.pending[r.uid] = { baseId = base.id, index = tonumber(R.residentOf(r).index) or 1, untilMs = nowMs + R.pendingMs,
                info = R.placeInfo(p), spot = p.spot, hasPost = p.hasPost }
            n = n + 1
        end
    end
    if n > 0 then R.applyPending(nowMs) end
    R.relayout.sig[base.id] = R.layoutSignature(base)
    return n
end

-- Someone the light retag left alone under an order (Sh.retagChanged) whose order is over (or who is gone): the retag
-- again, now that it places them. Every game minute from Sh.tickBase, in either shift mode.
function Sh.ordersEnded(base)
    local reg = actors()
    if type(base) ~= "table" or reg == nil or type(reg.read) ~= "function" then return 0 end
    local due = false
    for uid, baseId in pairs(Sh.ordered) do
        if baseId == base.id then
            local r = reg.read(uid)
            if r == nil or type(r.memory) ~= "table" or type(r.memory.jimmyOrder) ~= "table" then
                Sh.ordered[uid] = nil
                due = true
            end
        end
    end
    return due and Sh.retagChanged(base) or 0
end

-- The schedule off here (the mode): once, any sleep block left over ends and the base is relaid out. Not
-- the blocks while the day plan is on: its chooser writes them in either mode (DayPlan.lua; its sweep ends them once the
-- plan goes off).
function Sh.off(base)
    local had = Sh.state[base.id] ~= nil
    Sh.state[base.id] = nil
    if not had and Sh.swept[base.id] then return false end
    Sh.swept[base.id] = true
    local reg, n = actors(), 0
    for _, r in ipairs(R.dayPlanOn() and {} or R.residents(base.id)) do
        if type(r.memory.jimmyDay) == "table" and not R.workBlock(r.memory.jimmyDay) and reg and reg.update(r.uid, r.revision, function(x) x.memory.jimmyDay = nil end) ~= nil then n = n + 1 end
    end
    if had or n > 0 then R.relayoutNow(base.id) end
    return had or n > 0
end

-- Every game minute from R.tick (before the day plan's tick and the half-hourly check), per base with a crew. Its early
-- returns (tiredness mode, a fresh start) never keep the day plan from running: R.tick calls that apart.
function Sh.tickBase(base, nowH)
    pcall(Sh.ordersEnded, base)   -- (first: tiredness mode returns just below)
    if not Sh.on(base) then return Sh.off(base) end
    Sh.swept[base.id] = nil
    local tod = J.timeOfDay()
    if tod == nil then return false end
    nowH = nowH or J.worldHours()
    local st = Sh.current(base, nowH, tod)
    if st.fresh then   -- (a fresh start: whoever is on the shift now takes the posts)
        st.fresh = nil
        R.relayoutNow(base.id)
        return true
    end
    local slot, w = Sh.slotAt(nowH, tod)
    -- (slotSlack minutes: the world hours and the time of day are separate readings, and a float in the game: never the
    -- same shift called twice; shifts are hours apart)
    local called = math.abs(slot - st.slot) > Sh.slotSlack
    local changed = {}
    -- (the assigner first, §2A.5: a full run at a call, before the call reads the crew and builds its plan; a frozen run
    -- between calls; its rows are then placed by the tick's light retag, and a relief it names is found by handoverTick)
    if Ro ~= nil then
        local ok, err = pcall(Ro.autoTick, base, st, nowH, called, changed, called and w.id or st.watch)
        if not ok then J.log("residents: the deal failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
    end
    if called then Sh.call(base, st, slot, w, nowH) end
    local home = R.atHome(base.id)
    -- (roster trips, §2.12: at the shift's own hour, once a day; a party that leaves is out of R.atHome from this minute, so
    -- the list is read again only when one did)
    if Ro ~= nil and type(Ro.tripTick) == "function" then
        local ok, sent = pcall(Ro.tripTick, base, st, nowH, tod, nil, home)
        if not ok then J.log("residents: the roster trips failed at " .. tostring(base.id) .. ": " .. tostring(sent))
        elseif (tonumber(sent) or 0) > 0 then home = R.atHome(base.id) end
    end
    Sh.handoverTick(base, st, nowH, home, changed)
    -- (someone at home came under an order, or out of one: the live layout passes them over for their post, so whoever
    -- stands it instead is retagged now, and the half-hourly check never reads the move as a change to redo - its full
    -- retag would cancel the order)
    local ordered = {}
    for _, r in ipairs(home) do if Sh.underOrders(r) then ordered[#ordered + 1] = tostring(r.uid) end end
    ordered = table.concat(ordered, ",")
    if st.orderedSig ~= nil and st.orderedSig ~= ordered then changed.any = true end
    st.orderedSig = ordered
    local lay = R.layout(base, home)
    if Sh.namedTick(base, st, nowH, home, lay, changed) then lay = R.layout(base, home) end   -- (a named guard home to a stand-in)
    Sh.earlyTick(base, st, nowH, home, lay, changed)   -- (before the covers: someone rested relieves an exhausted guard
    Sh.coverTick(base, st, nowH, home, changed)        -- on overtime rather than the post being left)
    if changed.any then lay = R.layout(base, home) end
    if not R.dayPlanOn() then Sh.sleepTick(base, st, nowH, tod, home, lay, changed) end   -- (on: DayPlan.lua is the one writer)
    if changed.any then Sh.retagChanged(base) end
    return called or changed.any == true
end

-- ---------------------------------------------------------------- what the rest of Residents asks
-- The post this resident is on the way to relieve (its index, and the hand-over), or nil.
function Sh.relieving(base, record)
    local st = Sh.on(base) and Sh.state[base.id] or nil
    for _, h in pairs(st and st.handovers or {}) do
        if h.inn == record.uid then
            local i = R.postIndexAt(base, h.post)
            if i then return i, h end
        end
    end
    return nil
end

-- The post they're staying on past their watch (overtime), or nil.
function Sh.overtime(base, record)
    local st = Sh.on(base) and Sh.state[base.id] or nil
    for _, c in pairs(st and st.covers or {}) do
        if c.uid == record.uid and c.kind == "overtime" then return R.postIndexAt(base, c.post) end
    end
    return nil
end

-- Not free for a daily routine (Schedule.lua): Roster.busy since S14c (asleep in either mode; on the schedule anyone not on
-- a Free shift, on a post, or with a task shift called within calledWithinHours).
function Sh.busy(base, record, nowH, tod)
    if Ro == nil then return Sh.asleep(record, nowH) end
    return Ro.busy(base, record, nowH, tod)
end

-- For the faction window (the old Shift... menu and the base card's Watch line, until S15a's Schedule tab): the shifts
-- with how many Guard cells each (people at home), the shift on now, the mode; and uid -> the first shift they guard.
function Sh.coverage(base)
    local out = { clock = Sh.on(base), mode = Sh.on(base) and "clock" or (J.opt("Residents_Shifts", true) == true and "tiredness" or "off"),
        hours = Sh.hours(), posts = #(base.posts or {}), watches = {} }
    local st = out.clock and Sh.current(base) or nil
    local counts, first = {}, {}
    for _, w in ipairs(Sh.watches()) do counts[w.id] = 0 end
    if Ro ~= nil then
        for _, r in ipairs(R.atHome(base.id)) do
            local row = Ro.of(r)
            for _, id in ipairs(RR.shifts) do
                if row ~= nil and out.clock and Ro.kindAt(r, base, id) == "guard" then
                    counts[id] = counts[id] + 1
                    first[r.uid] = first[r.uid] or id
                end
            end
        end
    end
    out.now = st and st.watch or nil
    for _, w in ipairs(Sh.watches()) do
        out.watches[#out.watches + 1] = { id = w.id, nameKey = Sh.nameKeys[w.id], from = w.from, to = w.to, people = counts[w.id] or 0 }
    end
    return out, first
end

return Sh
