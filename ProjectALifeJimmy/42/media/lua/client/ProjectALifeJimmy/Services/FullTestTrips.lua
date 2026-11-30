-- Full test stations (part 2): the long walks.
--   missions  a scavenging party's exit (50 tiles out, never in water), walking out, leaving the map once you're away,
--             coming back (the same people) and walking in; an area patrol reaching its waypoints; an escort following you
--             out of the grounds and upstairs; a party recalled while still leaving.
--   traders   a forced visit arrives from the most open side and waits outside the grounds; stops and faces you; leaves
--             and is gone once you're away; a provoked party flees and the base is shunned; a waiting party put away
--             comes back beside its spot; a visit from the least open side still arrives.
--   longwalk  at open ground 75-85 tiles out: one recruit walks home while you're far away (off-screen arrival), then a
--             crew invited the talk way walks home with you shadowing them (legs, stairs to an upstairs post).
-- The framework is Services/FullTest.lua; shared helpers FullTestMoves.lua. Every number is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv = F.W, F.Mv

local Tr = F.trips or {}
F.trips = Tr
Tr.exitSlack = 10          -- the exit's distance from the base's middle may be off by this (rounding, a turned direction)
Tr.walkOut = 10            -- "walks out": this much closer to the exit
Tr.awayFrom = 70           -- where you go so the party can leave (they need nobody within 45)
Tr.awayClear = 60
Tr.backTimeoutMs = 240000
Tr.patrolReach = 3         -- a waypoint counts as reached within this (Missions area.near)
Tr.escortOut = 15
Tr.escortNear = 5
Tr.recallAfterMs = 10000
Tr.trader = { reseats = 5, party = 2, arriveMs = 180000, serveGap = 3, faceMs = 10000, serveMs = 20000, leaveMs = 60000, goneMs = 120000,
    goneAway = 60, provokeAfterMs = 20000, fleeMs = 150000, stallNear = 12, backMs = 240000 }
Tr.walk = { shadowFar = 20, shadowBack = 10, crewSize = 2, spawnNear = 10, talkMs = 20000, homeMs = 300000, extraBeds = 3 }

local function R() return J.Residents end
local function V() return J.Traders and J.Traders.visits end
local function S(ctx) return Mv.state(ctx) end
-- A-Life's own counts of why it held a stored NPC back (Population.metrics, its dormant branch).
Tr.holds = { "heldForView", "heldForEdge", "heldForCapacity", "heldForGhost" }
local function population() return ProjectALife and ProjectALife.Population end

-- ---------------------------------------------------------------- shared
function Tr.centre(ctx)
    local b = R().bounds(ctx.base.id)
    if b then return (b.x1 + b.x2) / 2, (b.y1 + b.y2) / 2, b end
    local cx, cy = F.Sites.centre(ctx.rect)
    return cx, cy, Mv.grounds(ctx)
end

-- A-Life reads which way you face through SpawnPolicy.forwardOf (its view-cone keep-out), and the mouse turns you back:
-- run 3 turned you away on landing and found you facing the house 60 s later, 2 of 7 back. While a base wait lasts,
-- A-Life reads "away" (Tr.holdFacing, renewed each check); it lets go Tr.facingHoldMs after the last one, so a stopped
-- test can't leave it held, and the travel's end puts A-Life's own function back (Tr.releaseFacing).
Tr.facingHoldMs = 5000
-- Landed approach tiles out, the residents' spots can sit at the edge of the loaded area, where A-Life holds a spawn
-- (Population.nearWindowEdge: run 3, 38-43 tiles out, 1 of 4 in 60 s). Then hop step tiles closer, at most steps times,
-- everyMs apart (the first everyMs after the wait starts), never within clear tiles of a resident still to come
-- (Residents' keep-out for waking at home is 12 + 3).
Tr.edge = { step = 6, steps = 3, everyMs = 5000, clear = 17 }

function Tr.holdFacing(ctx, t)
    local SP = ProjectALife and ProjectALife.SpawnPolicy
    if type(SP) ~= "table" or type(SP.forwardOf) ~= "function" or type(t) ~= "table" then return false end
    local px, py = W.playerPos(ctx.player)
    if px == nil then return false end
    local dx, dy = px - t.x, py - t.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then return false end
    Tr.facing = { player = ctx.player, x = dx / len, y = dy / len, untilMs = J.nowMs() + Tr.facingHoldMs }
    -- (and the exact line of sight waking at home asks, Population.inPlayerView: the game's own square:isCanSee from the
    -- way you really face, which the mouse turned back to the house - run 4, traders/back to base: "a player can see the
    -- spot", 28 tiles out, you facing -1.00,0.02)
    local Pop = ProjectALife and ProjectALife.Population
    if type(Pop) == "table" and type(Pop.inPlayerView) == "function" and (Tr.viewWrap == nil or Pop.inPlayerView ~= Tr.viewWrap) then
        local originalView = Pop.inPlayerView
        Tr.viewOriginal = originalView
        Tr.viewWrap = function(position, ...)
            local f = Tr.facing
            if f ~= nil and J.nowMs() < f.untilMs then return false end
            return originalView(position, ...)
        end
        Pop.inPlayerView = Tr.viewWrap
    end
    if Tr.facingWrap == nil or SP.forwardOf ~= Tr.facingWrap then
        local original = SP.forwardOf
        Tr.facingOriginal = original
        Tr.facingWrap = function(player, ...)
            local f = Tr.facing
            if f ~= nil and player == f.player and J.nowMs() < f.untilMs then return { x = f.x, y = f.y } end
            return original(player, ...)
        end
        SP.forwardOf = Tr.facingWrap
    end
    return true
end

function Tr.releaseFacing()
    Tr.facing = nil
    local SP = ProjectALife and ProjectALife.SpawnPolicy
    if type(SP) == "table" and Tr.facingWrap ~= nil and SP.forwardOf == Tr.facingWrap and Tr.facingOriginal ~= nil then
        SP.forwardOf = Tr.facingOriginal
    end
    Tr.facingWrap, Tr.facingOriginal = nil, nil
    local Pop = ProjectALife and ProjectALife.Population
    if type(Pop) == "table" and Tr.viewWrap ~= nil and Pop.inPlayerView == Tr.viewWrap and Tr.viewOriginal ~= nil then
        Pop.inPlayerView = Tr.viewOriginal
    end
    Tr.viewWrap, Tr.viewOriginal = nil, nil
end

-- One hop closer when a resident still to come is held at the edge of the loaded area, or is past A-Life's spawn distance
-- (R.wakeCheck's too_far comes before its window_edge since 0.4.3) (Tr.edge). true when it hopped.
function Tr.edgeHop(ctx, t, missing, now)
    local Rs = R()
    if Rs == nil or type(Rs.wakeCheck) ~= "function" or type(t) ~= "table" or #missing == 0 then return false end
    t.edgeHops, t.edgeAt = t.edgeHops or 0, t.edgeAt or now
    if t.edgeHops >= Tr.edge.steps or now - t.edgeAt < Tr.edge.everyMs then return false end
    local atEdge, spots = false, {}
    for _, r in ipairs(missing) do
        local record = W.record(r.uid) or r
        local ok, yes, why = pcall(Rs.wakeCheck, record, now)
        if ok and yes ~= true and (why == "window_edge" or why == "too_far") then atEdge = true end
        local x, y = J.xy(record.worldPosition)
        if x ~= nil then spots[#spots + 1] = { x = x, y = y } end
    end
    if not atEdge then return false end
    local px, py = W.playerPos(ctx.player)
    if px == nil then return false end
    local dx, dy = t.x - px, t.y - py
    local len = math.sqrt(dx * dx + dy * dy)
    if len < Tr.edge.step then return false end
    local nx, ny = math.floor(px + dx / len * Tr.edge.step), math.floor(py + dy / len * Tr.edge.step)
    local spot = W.outdoorTileNear(nx, ny, 3, { baseMargin = 0 }) or { x = nx, y = ny }
    for _, s in ipairs(spots) do
        if (s.x - spot.x - 0.5) ^ 2 + (s.y - spot.y - 0.5) ^ 2 < Tr.edge.clear ^ 2 then return false end
    end
    W.teleport(ctx.player, spot.x, spot.y, 0)
    t.edgeHops, t.edgeAt = t.edgeHops + 1, now
    F.info(ctx, "the residents' spots were at the edge of the loaded area: moved " .. Tr.edge.step .. " tiles closer (hop " .. t.edgeHops .. ")")
    return true
end

-- Why each resident still to come isn't on screen (the back-to-base wait's report), plainly. Their hold (R.heldText:
-- where they're stored, the wake check's answer, A-Life's next try), and then who's refusing them: the wake check's own
-- refusal ("refused: <why>") when it gives one that holds them (answers that aren't a hold get no label, Tr.notHeld:
-- awake, stored outside the base, Residents off...); when the wake check says they'd wake and has cleared them since the
-- wait began (our nudge brought A-Life's try forward, or A-Life asked where they'd wake and our answer was yes:
-- R.wake.nudged / approved, followed tick by tick in t.cleared), still stored Tr.clearedGraceMs after the first time
-- (A-Life's population pass reaches 5 records every 500 ms, the nudge runs at most every 20 s), that A-Life holds them
-- for a reason the wake check doesn't report (the residents' side answers for the check). Not A-Life's try count
-- (Population.retryCount): it adds up the whole time they're stored, stops at 6 and rises with every try A-Life
-- schedules, in view or not, so "try 6" says nothing about the wait (review of the fix).
-- Which way you face only when a hold is about being seen (Tr.viewHolds): run 5's four waits each listed "you face ..."
-- after a resident the wake check said would wake, cleared to wake 10 times over and never brought on - the facing
-- (held away by Tr.holdFacing all along) wasn't it. Last, A-Life's own hold counts since the wait began
-- (Population.metrics: every NPC's, not only theirs).
Tr.viewHolds = { in_view = true, seen = true }
Tr.notHeld = { not_dormant = true, not_resident = true, no_base = true, no_position = true, outside = true, off = true, unavailable = true }
Tr.clearedGraceMs = 20000
function Tr.baseWhy(ctx, missing, now, t)
    local why, viewed = {}, false
    local Rs, pop = R(), population()
    local w = Rs and type(Rs.wake) == "table" and Rs.wake or {}
    local since = type(t) == "table" and tonumber(t.waitFromMs) or now
    local cleared = {}
    if type(t) == "table" then
        t.cleared = t.cleared or {}
        cleared = t.cleared
    end
    for _, r in ipairs(missing or {}) do
        local record = W.record(r.uid) or r
        local text = J.nameOf(record, tostring(r.uid))
        if Rs and type(Rs.heldText) == "function" then
            local ok, held = pcall(Rs.heldText, record, now)
            text = ok and tostring(held) or ("? " .. tostring(held))
        end
        local okC, yes, reason = false, nil, nil
        if Rs and type(Rs.wakeCheck) == "function" then okC, yes, reason = pcall(Rs.wakeCheck, record, now) end
        local c = cleared[r.uid] or { nudges = 0 }
        cleared[r.uid] = c
        local nudged = type(w.nudged) == "table" and tonumber(w.nudged[r.uid]) or nil
        if nudged ~= nil and nudged >= since and nudged ~= c.lastNudge then
            c.nudges, c.lastNudge, c.first = c.nudges + 1, nudged, c.first or nudged
        end
        local asked = type(w.approved) == "table" and w.approved[r.uid] or nil
        if type(asked) == "table" and tonumber(asked.atMs) and asked.atMs >= since then
            c.asked, c.first = true, math.min(c.first or asked.atMs, asked.atMs)
        end
        if okC and yes == true then
            if c.first ~= nil and now - c.first >= Tr.clearedGraceMs then
                local how = {}
                if c.asked then how[#how + 1] = "A-Life asked where they'd wake and our answer was yes" end
                if c.nudges > 0 then how[#how + 1] = string.format("the nudge brought A-Life's try forward %d time%s", c.nudges, c.nudges == 1 and "" or "s") end
                text = text .. string.format(" - cleared to wake since the wait began (%s), still stored %d s on: A-Life holds them for a reason the wake check doesn't report (not which way you're looking)",
                    table.concat(how, ", "), math.floor((now - c.first) / 1000))
            end
        elseif okC and reason ~= nil and not Tr.notHeld[reason] then
            if Tr.viewHolds[reason] then viewed = true
            else text = text .. " - refused: " .. (type(Rs.wakeText) == "function" and tostring(Rs.wakeText(reason)) or tostring(reason)) .. " (not which way you're looking)" end
        end
        why[#why + 1] = text
    end
    if viewed then
        local lookers = V() and type(V().lookers) == "function" and V().lookers() or {}
        for _, p in ipairs(lookers) do
            if tonumber(p.fx) and tonumber(p.fy) then why[#why + 1] = string.format("you face %.2f,%.2f", p.fx, p.fy) end
        end
    end
    local metrics = type(pop) == "table" and pop.metrics or nil
    if type(metrics) == "table" and ctx.ft and ctx.ft.m and ctx.ft.m["base:held"] ~= nil then
        local rose = {}
        for _, key in ipairs(Tr.holds) do
            local d = W.delta(ctx, "base:held", metrics, key)
            if d > 0 then rose[#rose + 1] = string.format("%s +%d", key, d) end
        end
        if #rose > 0 then why[#why + 1] = "A-Life held NPCs back since the wait began: " .. table.concat(rose, ", ") end
    end
    return why
end

-- Back to the test base: land approach tiles out (towards from, else where you are), wait for the residents (but
-- except) to come back on screen, then hop in. You face away from the base first (opts.lookAway = false: don't), and
-- A-Life reads you as facing away while the wait lasts (Tr.holdFacing); spots at the edge of the loaded area bring you
-- closer (Tr.edgeHop). Nobody comes on screen in a
-- player's view cone (A-Life's 60 tiles, 60 degrees each way, walls not counted; residents at home the same, R.wakeCheck),
-- and a teleport keeps the way you faced: the 20:00 run landed 35 tiles out looking at the house, 0 of 3 and 0 of 4 came
-- in 60 s. A wait that runs out names each missing one's hold and who refuses them (Tr.baseWhy; which way you face only
-- for a hold about being seen). Once the travel is
-- over (hopped in, the wait ran out, or the step timed out) you face the way you did before it (Tr.faceBack): the hop
-- keeps your facing, and the steps after it (flee, put away, walks back in) ran facing away from the base otherwise.
function Tr.toBase(id, opts)
    opts = opts or {}
    local lookAway = opts.lookAway ~= false
    local step = F.travel{ id = id, approach = opts.approach or F.approach, sectionRequired = opts.sectionRequired,
        from = opts.from,
        to = function(ctx)
            local b = ctx.ft.base
            if b == nil or b.entry == nil then return nil, "no test base to go back to" end
            return { x = b.entry.x, y = b.entry.y, z = 0, label = "the test base", need = F.Sites.needFor(b.info) }
        end,
        waitFor = function(ctx, t)
            if lookAway and type(t) == "table" and not t.lookedAway then
                t.lookedAway = true
                local px, py = W.playerPos(ctx.player)
                if px and (px - t.x) ^ 2 + (py - t.y) ^ 2 > 1 then
                    local _, fx = J.call(ctx.player, "getForwardDirectionX")
                    local _, fy = J.call(ctx.player, "getForwardDirectionY")
                    if tonumber(fx) and tonumber(fy) then t.facedBefore = { x = tonumber(fx), y = tonumber(fy) } end
                    J.call(ctx.player, "faceLocation", px + (px - t.x), py + (py - t.y))
                end
            end
            local skip = opts.except and opts.except(ctx) or {}
            local list, shells, want, missing = F.residents(ctx), 0, 0, {}
            for _, r in ipairs(list) do
                if not skip[r.uid] then
                    want = want + 1
                    if W.shell(r.uid) ~= nil then shells = shells + 1 else missing[#missing + 1] = r end
                end
            end
            if shells >= want then return true end
            local now = J.nowMs()
            if lookAway then Tr.holdFacing(ctx, t) end
            Tr.edgeHop(ctx, t, missing, now)
            if type(t) == "table" and t.popSnap == nil then
                t.popSnap, t.waitFromMs = true, now
                local pop = population()
                W.snap(ctx, "base:held", type(pop) == "table" and pop.metrics or nil)
            end
            local why = Tr.baseWhy(ctx, missing, now, t)
            if type(t) == "table" and (t.edgeHops or 0) > 0 then
                why[#why + 1] = string.format("moved %d tiles closer: spots at the edge of the loaded area", t.edgeHops * Tr.edge.step)
            end
            return false, shells .. " of " .. want .. " residents back on screen" .. (#why > 0 and (" (" .. table.concat(why, "; ") .. ")") or "")
        end }
    if lookAway then
        local check = step.check
        step.check = function(ctx, elapsed)
            local status, detail = check(ctx, elapsed)
            if status ~= nil then Tr.faceBack(ctx) Tr.releaseFacing() end
            return status, detail
        end
        local onTimeout = step.onTimeout
        step.onTimeout = function(ctx) Tr.faceBack(ctx) Tr.releaseFacing() return onTimeout(ctx) end
    end
    return step
end

-- After a travel that turned you away (Tr.toBase lookAway): face the way you did before it. true when turned.
function Tr.faceBack(ctx)
    local tr = type(ctx.ft) == "table" and ctx.ft.travel or nil
    local t = type(tr) == "table" and tr.target or nil
    local f = type(t) == "table" and t.facedBefore or nil
    if f == nil then return false end
    t.facedBefore = nil
    local px, py = W.playerPos(ctx.player)
    if px == nil then return false end
    J.call(ctx.player, "faceLocation", px + f.x * 10, py + f.y * 10)
    return true
end

-- A point dist tiles from the base's middle in the direction (dx, dy), turned 45 degrees at a time until it's at least
-- clear tiles from every point in avoid.
function Tr.pointAway(ctx, dx, dy, dist, avoid, clear)
    local cx, cy = Tr.centre(ctx)
    local base = math.atan2(dy, dx)
    for turn = 0, 7 do
        local a = base + (J.mod(turn, 2) == 1 and 1 or -1) * math.ceil(turn / 2) * math.pi / 4
        local x, y = math.floor(cx + math.cos(a) * dist), math.floor(cy + math.sin(a) * dist)
        local ok = true
        for _, p in ipairs(avoid or {}) do if W.dist(x, y, p.x, p.y) < clear then ok = false end end
        if ok then return { x = x, y = y, z = 0 } end
    end
    return { x = math.floor(cx + math.cos(base) * dist), y = math.floor(cy + math.sin(base) * dist), z = 0 }
end

-- Two residents for the trips: C (not the guard) and B (another).
function Tr.cast(ctx)
    local s = S(ctx)
    local others = {}
    for _, r in ipairs(F.residents(ctx)) do
        if r.uid ~= ctx.guard and type(r.memory) == "table" and r.memory.jimmyMission == nil then others[#others + 1] = r.uid end
    end
    s.C, s.B = others[1], others[2] or others[1]
    return s
end

-- ---------------------------------------------------------------- missions
function Tr.mission(ctx, id) return R().missions.data().list[id] end

function Tr.start(ctx, kind, uids, args)
    local id, why = R().missions.start(ctx.player, kind, uids, args or {})
    if id then F.undo(ctx, { kind = "mission", id = id }) end
    return id, why
end

-- The squad the mission's people became, as returnHome wants it: A-Life's squad, or (off the map) everyone back well.
function Tr.homeParty(m)
    local squads = ProjectALife and ProjectALife.SquadLedger
    if m.squadId and squads and type(squads.read) == "function" then
        local ok, q = pcall(squads.read, m.squadId)
        if ok and type(q) == "table" then return q end
    end
    local q = { members = {}, supplies = tonumber(m.startSupplies) or 0 }
    for _, snap in ipairs(m.snapshots or {}) do
        local memory = type(snap.memory) == "table" and snap.memory or {}
        q.members[#q.members + 1] = { identitySeed = memory.identitySeed or tostring(snap.uid), health = 100 }   -- (as Missions squadMembers)
    end
    return q
end

-- A mission the test started. Out (off the map, a squad or a trip without one): brought home at once as everyone, well,
-- as "comes back" does (a recall only sets the time to head home, which takes game hours, and removing the test base
-- would orphan the squad: its people would stay in the world as strangers nothing tracks). Otherwise: called back.
F.undoKinds.mission = function(e, player)
    local M = J.Residents and J.Residents.missions
    if M == nil or type(M.data) ~= "function" then return true, "no missions here" end
    local m = M.data().list[e.id]
    if m == nil then return true, "over" end
    if m.phase == "out" and type(M.returnHome) == "function" then
        local ok, err = pcall(M.returnHome, m, Tr.homeParty(m), J.worldHours())
        if ok then return true, "brought home" end
        return false, "couldn't bring them home: " .. tostring(err)
    end
    if type(M.recall) == "function" then pcall(M.recall, player, e.id) end
    return true
end

-- The side with the most standable waypoints for an area patrol next to the house (13 x 13, 3 tiles out).
function Tr.patrolArea(ctx)
    local d = ctx.ft.base.def or ctx.rect
    local cx, cy = F.Sites.centre(d)
    local M = R().missions
    local sides = {
        { x1 = d.x2 + 3, x2 = d.x2 + 15, y1 = cy - 6, y2 = cy + 6 }, { x1 = d.x1 - 15, x2 = d.x1 - 3, y1 = cy - 6, y2 = cy + 6 },
        { x1 = cx - 6, x2 = cx + 6, y1 = d.y2 + 3, y2 = d.y2 + 15 }, { x1 = cx - 6, x2 = cx + 6, y1 = d.y1 - 15, y2 = d.y1 - 3 } }
    local best, bestN
    for _, a in ipairs(sides) do
        local n = 0
        for _, wp in ipairs(M.waypoints(a)) do if W.standable(wp.x, wp.y, 0) then n = n + 1 end end
        if bestN == nil or n > bestN then best, bestN = a, n end
    end
    return best, bestN
end

local function missionsSteps()
    local steps = {}

    steps[#steps + 1] = { id = "cast", sectionRequired = true, needs = "residents", start = function(ctx)
        local s = Tr.cast(ctx)
        if s.C == nil then return "FAIL", "the test base needs a resident besides the guard" end
        Mv.standAt(ctx, "E", 3)
        W.snap(ctx, "missions", R().missions.metrics)
        return "PASS", "scavenger " .. Mv.name(s.C) .. ", patroller and escort " .. Mv.name(s.B)
    end }

    -- PF-15: the exit is about 50 tiles past the base, towards the road, on open ground (never in water).
    steps[#steps + 1] = { id = "exit", sectionRequired = true, needs = "residents", start = function(ctx)
        local s = S(ctx)
        local id, why = Tr.start(ctx, "scavenge", { s.C })
        if id == nil then return "FAIL", "couldn't send them scavenging: " .. tostring(why) end
        s.mission = id
        local m = Tr.mission(ctx, id)
        s.exit = { x = m.exit.x, y = m.exit.y }
        local cx, cy, b = Tr.centre(ctx)
        local reach = math.max(b.x2 - b.x1, b.y2 - b.y1) / 2 + R().missions.exitBeyond
        local d = W.dist(m.exit.x, m.exit.y, cx, cy)
        local detail = string.format("exit %s, %.0f tiles from the base's middle (%.0f expected)", Mv.xyz(m.exit), d, reach)
        if math.abs(d - reach) > Tr.exitSlack then return "FAIL", detail end
        local sq = W.square(m.exit.x, m.exit.y, 0)
        if sq and W.water(sq) then return "WARN", "known bug: the exit is in water (Missions.openTile asks square:Is, which B42 doesn't have); " .. detail end
        return "PASS", detail .. (sq and ", dry" or ", not loaded here (water not checked)")
    end }

    steps[#steps + 1] = { id = "walks out", needs = "residents", timeoutMs = 60000, timeoutStatus = "WARN",
        check = function(ctx)
            local s = S(ctx)
            local m = Tr.mission(ctx, s.mission)
            if m == nil then return "FAIL", "the mission vanished" end
            local x, y = W.pos(s.C)
            if x == nil then return nil end
            local d = W.dist(x, y, m.exit.x + 0.5, m.exit.y + 0.5)
            s.d0 = s.d0 or d
            if m.phase == "leaving" and s.d0 - d >= Tr.walkOut then return "PASS", string.format("%s is walking out: %.0f -> %.0f tiles from the exit", Mv.name(s.C), s.d0, d) end
        end,
        onTimeout = function(ctx) local s = S(ctx) return "not " .. Tr.walkOut .. " tiles nearer the exit after 60 s: " .. W.explain(s.C) end }

    steps[#steps + 1] = F.travel{ id = "travel away", to = function(ctx)
        local s = S(ctx)
        local m = Tr.mission(ctx, s.mission)
        if m == nil then return nil, "no mission" end
        local cx, cy = Tr.centre(ctx)
        local x, y = W.pos(s.C)
        return Tr.pointAway(ctx, cx - m.exit.x, cy - m.exit.y, Tr.awayFrom, { m.exit, { x = x or m.exit.x, y = y or m.exit.y } }, Tr.awayClear)
    end }

    -- Nobody within 45 tiles: they leave the map (a squad, or a trip without one).
    steps[#steps + 1] = { id = "leaves the map", needs = "residents", timeoutMs = 900000,   -- (backstop: the step times itself by the clock)
        start = function(ctx) S(ctx).limitMs = math.max(120000, F.gm(20)) end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local M = R().missions
            local m = Tr.mission(ctx, s.mission)
            if m and m.phase == "out" and W.delta(ctx, "missions", M.metrics, "departed") >= 1 then
                return "PASS", Mv.name(s.C) .. " left the map " .. (m.abstract and "(a trip without a squad: A-Life's list is full)" or ("as squad " .. tostring(m.squadId)))
            end
            if not s.ticked and elapsed > 3 * F.gm(10) then
                s.ticked = true
                pcall(M.tick, J.worldHours())
                F.info(ctx, "leaves the map - missions ticked by the test after " .. math.floor(elapsed / 1000) .. " s")
            end
            if elapsed > s.limitMs then
                local record = W.record(s.C)
                return "FAIL", string.format("still %s after %d s (%s is %s)", m and tostring(m.phase) or "gone", math.floor(elapsed / 1000), Mv.name(s.C), record and tostring(record.lifecycle) or "removed")
            end
        end,
        onTimeout = function() return "never left" end }

    -- PF-16: called back, they come back as the same people at the exit.
    steps[#steps + 1] = { id = "comes back", needs = "residents", timeoutMs = 60000,
        start = function(ctx)
            local s = S(ctx)
            local M = R().missions
            local m = Tr.mission(ctx, s.mission)
            if m and m.abstract then
                -- (a trip without a squad comes back on a roll, sometimes one short: brought home whole instead)
                s.forced = true
                local ok, err = pcall(M.returnHome, m, Tr.homeParty(m), J.worldHours())
                F.info(ctx, "comes back - a trip without a squad: returnHome called by the test" .. (ok and "" or (" (failed: " .. tostring(err) .. ")")))
                return nil
            end
            local ok, why = M.recall(ctx.player, s.mission)
            if not ok then return "FAIL", "couldn't call them back: " .. tostring(why) end
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local M = R().missions
            local m = Tr.mission(ctx, s.mission)
            if m == nil and W.record(s.C) ~= nil and W.delta(ctx, "missions", M.metrics, "returned") >= 1 then
                return "PASS", string.format("%s is back (same uid)%s: %s", Mv.name(s.C), s.forced and ", brought home by the test" or "", tostring(J.shown(M.data().recent[ctx.base.id])))
            end
            if m and not s.forced and elapsed > 20000 then
                s.forced = true
                local ok, err = pcall(M.returnHome, m, Tr.homeParty(m), J.worldHours())
                F.info(ctx, "comes back - their trip home would take game hours: returnHome called by the test" .. (ok and "" or (" (failed: " .. tostring(err) .. ")")))
            end
        end,
        onTimeout = function(ctx) local s = S(ctx) return "not back in 60 s (record " .. (W.record(s.C) and "exists" or "missing") .. ")" end }

    steps[#steps + 1] = Tr.toBase("travel back", { from = function(ctx) return S(ctx).exit end, lookAway = true,
        except = function(ctx) return { [S(ctx).C or ""] = true } end })

    -- PF-14: from the exit, they walk in to their spot.
    steps[#steps + 1] = { id = "walks back in", needs = "residents", timeoutMs = Tr.backTimeoutMs, timeoutStatus = "WARN",
        check = function(ctx, elapsed)
            local s = S(ctx)
            -- (off duty they wander the grounds, A-Life's patrol round home: anywhere in them counts, as walk home: Tr.crewHome)
            local home, where = Tr.crewHome(ctx, s.C)
            if home then return "PASS", string.format("%s walked back in (%s) in %d s", Mv.name(s.C), tostring(where), math.floor(elapsed / 1000)) end
        end,
        onTimeout = function(ctx) local s = S(ctx) return "not back at their spot after " .. Tr.backTimeoutMs / 1000 .. " s: " .. W.explain(s.C) end }

    -- PF-18: an area patrol; they must reach two different waypoints (a stuck skip doesn't count).
    steps[#steps + 1] = { id = "area patrol", needs = "residents", timeoutMs = 150000, timeoutStatus = "WARN",
        start = function(ctx)
            local s = S(ctx)
            local area, n = Tr.patrolArea(ctx)
            if area == nil or n < 2 then return "SKIP", "no side of the house with two open waypoints" end
            local id, why = Tr.start(ctx, "patrolArea", { s.B }, { area = area, hours = 4 })
            if id == nil then return "FAIL", "couldn't start an area patrol: " .. tostring(why) end
            s.patrol = { id = id, wps = R().missions.waypoints(area), reached = {}, area = area }
        end,
        check = function(ctx)
            local s = S(ctx)
            local x, y = W.pos(s.B)
            if x == nil then return nil end
            local got = {}
            for i, wp in ipairs(s.patrol.wps) do
                if W.dist(x, y, wp.x + 0.5, wp.y + 0.5) <= Tr.patrolReach then s.patrol.reached[i] = true end
            end
            for i in pairs(s.patrol.reached) do got[#got + 1] = i end
            if #got >= 2 then
                table.sort(got)
                pcall(R().missions.recall, ctx.player, s.patrol.id)
                return "PASS", Mv.name(s.B) .. " reached waypoints " .. table.concat(got, ", ") .. " of the patrol round " .. Mv.xyz({ x = s.patrol.area.x1, y = s.patrol.area.y1 })
            end
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            pcall(R().missions.recall, ctx.player, s.patrol.id)
            local got = 0
            for _ in pairs(s.patrol.reached) do got = got + 1 end
            return got .. " waypoint(s) reached in 150 s: " .. W.explain(s.B)
        end }

    steps[#steps + 1] = { id = "patrol ends", needs = "residents", timeoutMs = 60000, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).patrol == nil then return "no patrol" end end,
        check = function(ctx)
            local s = S(ctx)
            local spot = Mv.layoutSpot(ctx, s.B)
            if Tr.mission(ctx, s.patrol.id) == nil and spot and Mv.at(s.B, spot, 2.5, true) then return "PASS", Mv.name(s.B) .. " is back at " .. Mv.xyz(spot) end
        end,
        onTimeout = function(ctx) local s = S(ctx) return "not back after the patrol: " .. W.explain(s.B) end }

    -- PF-19: an escort follows you out of the grounds, and upstairs.
    steps[#steps + 1] = { id = "escort", needs = "residents", timeoutMs = 45000, timeoutStatus = "WARN",
        start = function(ctx)
            local s = S(ctx)
            local id, why = Tr.start(ctx, "escort", { s.B })
            if id == nil then return "FAIL", "couldn't start an escort: " .. tostring(why) end
            s.escort = id
            local spot
            for _, side in ipairs({ "E", "W", "S", "N" }) do
                local x, y = Mv.sidePoint(Mv.grounds(ctx), side, Tr.escortOut)
                spot = spot or W.outdoorTileNear(x, y, 6)
            end
            if spot == nil then return "SKIP", "no open ground 15 tiles outside the grounds" end
            W.teleport(ctx.player, spot.x, spot.y, 0)
        end,
        check = function(ctx)
            local s = S(ctx)
            local x, y = W.pos(s.B)
            local px, py = W.playerPos(ctx.player)
            if x and px and W.dist(x, y, px, py) <= Tr.escortNear then return "PASS", Mv.name(s.B) .. " followed you out of the grounds" end
        end,
        onTimeout = function(ctx) local s = S(ctx) return "not within 5 tiles of you after 45 s: " .. W.explain(s.B) end }

    steps[#steps + 1] = { id = "escort upstairs", needs = "residents", timeoutMs = 60000, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).escort == nil then return "no escort" end end,
        start = function(ctx)
            local s, L = S(ctx), ctx.ft.layout or {}
            local tile
            for z = 1, 3 do
                for _, t in ipairs(L.open and L.open[z] or {}) do tile = tile or t end
            end
            if tile == nil then pcall(R().missions.recall, ctx.player, s.escort) return "SKIP", "no floor upstairs to stand on" end
            W.teleport(ctx.player, tile.x, tile.y, tile.z)
            local _, _, pz = W.playerPos(ctx.player)
            if pz ~= tile.z then W.climb(ctx.player, tile.x, tile.y, tile.z) end
            s.upTile = tile
        end,
        check = function(ctx)
            local s = S(ctx)
            local x, y, z = W.pos(s.B)
            local px, py, pz = W.playerPos(ctx.player)
            if x and px and z == pz and W.dist(x, y, px, py) <= Tr.escortNear then
                pcall(R().missions.recall, ctx.player, s.escort)
                return "PASS", Mv.name(s.B) .. " followed you up to floor " .. (pz + 1)
            end
        end,
        onTimeout = function(ctx) local s = S(ctx) pcall(R().missions.recall, ctx.player, s.escort) return "didn't follow you upstairs in 60 s: " .. W.explain(s.B) end }

    -- PF-17: recalled while still walking out, they turn round.
    steps[#steps + 1] = { id = "recall while leaving", needs = "residents", timeoutMs = 60000 + Tr.recallAfterMs, timeoutStatus = "WARN",
        start = function(ctx)
            local s = S(ctx)
            Mv.standAt(ctx, "E", 3)
            local id, why = Tr.start(ctx, "scavenge", { s.C })
            if id == nil then return "FAIL", "couldn't send them scavenging: " .. tostring(why) end
            s.again, s.recalled = id, nil
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            if s.recalled == nil then
                if elapsed < Tr.recallAfterMs then return nil end
                local ok, why = R().missions.recall(ctx.player, s.again)
                if not ok then return "FAIL", "couldn't call them back: " .. tostring(why) end
                s.recalled = elapsed
            end
            local home, where = Tr.crewHome(ctx, s.C)
            if Tr.mission(ctx, s.again) == nil and home then
                return "PASS", string.format("called back after %d s, %s turned round and is back (%s)", Tr.recallAfterMs / 1000, Mv.name(s.C), tostring(where))
            end
        end,
        onTimeout = function(ctx) local s = S(ctx) return "mission " .. (Tr.mission(ctx, s.again) and "still open" or "closed") .. "; " .. W.explain(s.C) end }
    return steps
end

F.station{ id = "missions", nameKey = "IGUI_ALJ_FullTest_Station_Missions", order = 50, part = 2, needs = { "base" }, residents = true, minutes = 12, player = "visible",
    build = function() return missionsSteps() end }

-- ---------------------------------------------------------------- traders
function Tr.box(ctx) return V().box(ctx.base.id) end

-- How many buildings lie between a side's arrival point and its waiting spot (sampled): the side's "openness".
-- A side whose arrival point or waiting spot is on a building (the map index: it answers unloaded too) is left out:
-- V.placement takes an unloaded tile as open, so which sides it offered depended on what happened to be loaded
-- (quiet side's W arrival turned out to be inside the breach house once that loaded). Returns the list, and the sides
-- left out ({ side, why }).
function Tr.sides(ctx)
    local box = Tr.box(ctx)
    local out, dropped = {}, {}
    for _, d in ipairs(V().dirs) do
        local ok, place = pcall(V().placement, ctx.base, box, V().players(), Tr.trader.party, nil, d[1])
        local onBuilding
        if ok and place then
            for _, p in ipairs({ { "arrival", place.arrive }, { "waiting spot", place.wait } }) do
                local x, y = J.xy(p[2])
                if onBuilding == nil and x and W.buildingAt(math.floor(x), math.floor(y), 0) ~= nil then onBuilding = p[1] .. " " .. Mv.xyz(p[2]) end
            end
            if onBuilding then dropped[#dropped + 1] = { side = d[1], why = "its " .. onBuilding .. " is on a building" } end
        end
        if ok and place and onBuilding == nil then
            local hits = 0
            for k = 0, 12 do
                local x = place.arrive.x + (place.wait.x - place.arrive.x) * k / 12
                local y = place.arrive.y + (place.wait.y - place.arrive.y) * k / 12
                if W.buildingAt(math.floor(x), math.floor(y), 0) ~= nil then hits = hits + 1 end
            end
            out[#out + 1] = { side = d[1], hits = hits }
        end
    end
    table.sort(out, function(a, b) if a.hits ~= b.hits then return a.hits < b.hits end return a.side < b.side end)
    return out, dropped
end

function Tr.visit(ctx, party, side)
    local Vv = V()
    pcall(Vv.debug.purge, ctx.player)
    local visit, why, detail = Vv.start(ctx.base, J.worldHours(), Vv.players(), { force = true, party = party, side = side })
    if visit == nil and detail ~= nil then why = tostring(why) .. " (" .. tostring(detail) .. ")" end   -- (no_spot: what kept each side)
    return visit, why
end

function Tr.members(visit)
    local out = {}
    for _, m in ipairs(visit and visit.members or {}) do
        if not m.dead and not m.gone then out[#out + 1] = m end
    end
    return out
end

function Tr.whereAre(visit)
    local parts = {}
    for _, m in ipairs(visit and visit.members or {}) do
        local r = W.record(m.uid)
        local x, y   -- (not "r and livePosition(r)": an and keeps one value, so every y read 0)
        if r then x, y = V().livePosition(r) end
        parts[#parts + 1] = string.format("%s %s at %s (wait %d,%d)", tostring(m.uid), r and tostring(r.lifecycle) or "gone",
            x and Mv.xyz({ x = x, y = y }) or "?", math.floor(m.waitAt.x), math.floor(m.waitAt.y))
    end
    return "phase " .. tostring(visit and visit.phase) .. ": " .. table.concat(parts, "; ")
end

-- Why A-Life can't bring each stored member on where they are (V.canArrive with the view: close / window_edge / in_view)
-- and when it tries again; then which way you face and how often A-Life held someone back since the step began (by
-- view, window edge, capacity, ghost: every NPC's). The 14:16 run's two no-shows were put down to the view by elimination,
-- but two visits came on from that same point with you standing in the same place: this says which it was.
function Tr.heldText(visit, ctx)
    local Vv, parts = V(), {}
    if Vv == nil then return "" end
    local players, now = Vv.players(), J.nowMs()
    local lookers = type(Vv.lookers) == "function" and Vv.lookers() or {}
    local pop = population()
    for _, m in ipairs(visit and visit.members or {}) do
        local r = W.record(m.uid)
        local x, y = J.xy(r and r.worldPosition)
        if r and r.lifecycle == "dormant" and x and type(Vv.canArrive) == "function" then
            local ok, why = Vv.canArrive(x, y, players, now, lookers)
            if not ok and type(Vv.holds) == "function" then   -- (every hold, not just the first: the 20:00 run's said window_edge only)
                local all = Vv.holds(x, y, players, now, lookers)
                if #all > 0 then why = table.concat(all, ", ") end
            end
            local far = Vv.nearest(x, y, players)
            local retry = type(pop) == "table" and type(pop.retryAtMs) == "table" and tonumber(pop.retryAtMs[m.uid]) or nil
            local tries = type(pop) == "table" and type(pop.retryCount) == "table" and tonumber(pop.retryCount[m.uid]) or nil
            local again = (retry and retry > now) and string.format(" (A-Life tries again in %d s, try %d)", math.ceil((retry - now) / 1000), tries or 0) or ""
            if not ok then parts[#parts + 1] = string.format("%s held: %s%s", tostring(m.uid), tostring(why), again)
            elseif far > Vv.C.maxPlayerGap then parts[#parts + 1] = string.format("%s held: %.0f tiles from you%s", tostring(m.uid), far, again)
            elseif again ~= "" then parts[#parts + 1] = tostring(m.uid) .. again end
        end
    end
    for _, p in ipairs(lookers) do
        if tonumber(p.fx) and tonumber(p.fy) then parts[#parts + 1] = string.format("you face %.2f,%.2f", p.fx, p.fy) end
    end
    local metrics = type(pop) == "table" and pop.metrics or nil
    if ctx ~= nil and type(metrics) == "table" then
        local rose = {}
        for _, key in ipairs(Tr.holds) do rose[#rose + 1] = string.format("%s +%d", key, W.delta(ctx, "traders:held", metrics, key)) end
        parts[#parts + 1] = "A-Life since the step began: " .. table.concat(rose, ", ")
    end
    return #parts > 0 and ("; " .. table.concat(parts, "; ")) or ""
end

-- Why a step that follows a waiting party can't run (nil: it can): no visit, or it never reached "waiting" (nobody came
-- on screen: its arrive step already said so, and leave / back at the stall would only time out on it).
function Tr.notWaiting(visit)
    if visit == nil or not J.TraderStock.isOpen(visit) then return "no visit" end
    if visit.phase ~= "waiting" then return "the party never started waiting (phase " .. tostring(visit.phase) .. "): see its arrive step" end
    return nil
end

-- The least open side, worked out again where the sides step stood (E of the house): by now you've been hopped about,
-- so what's loaded (and the station's first list) is stale.
function Tr.quietSide(ctx, s)
    Mv.standAt(ctx, "E", 3)
    local sides = Tr.sides(ctx)
    if #sides < 2 then return nil, "only " .. #sides .. " side(s) have room for a visit now" end
    s.quiet = sides[#sides].side
    return s.quiet
end

-- A step waiting for a visit (started in start) to reach "waiting". While the party is arriving A-Life reads you as facing
-- away from the lead's arrival point (Tr.holdFacing, renewed each check): its 120 degree view-cone keep-out (and the
-- visit's own re-aim, V.reaim) held both traders dormant for the whole step when the mouse had you facing their way in.
-- Let go (Tr.releaseFacing) once they stop arriving, and when the step ends or times out.
function Tr.arriveStep(id, party, sideFn, extra)
    return { id = id, needs = "traders", timeoutMs = Tr.trader.arriveMs,
        skipIf = extra and extra.skipIf,
        start = function(ctx)
            local s = S(ctx)
            local side, whySide = sideFn(ctx, s)
            if side == nil then return "SKIP", tostring(whySide or "no side for the visit") end
            local visit, why = Tr.visit(ctx, party, side)
            if visit == nil then return "FAIL", "no visit from the " .. tostring(side) .. ": " .. tostring(why) end
            s.visit, s.side = visit, side
            W.snap(ctx, "traders:walk", J.Traders.metrics)
            W.snap(ctx, "traders:held", population() and population().metrics)
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local visit = s.visit
            local lead = type(visit.members) == "table" and visit.members[1] or nil
            if visit.phase == "arriving" and type(lead) == "table" and type(lead.arriveAt) == "table" then Tr.holdFacing(ctx, lead.arriveAt)
            else Tr.releaseFacing() end
            if visit.phase ~= "waiting" then return nil end
            ctx.ft.traderArrived = true   -- (the News writes TraderArrived when a visit starts waiting: tags/the run's news expects it only then)
            local gap = V().gap(Tr.box(ctx), visit.wait.x, visit.wait.y)
            local leadRec = W.record(visit.members[1].uid)
            local detail = string.format("%s (%s) from the %s waiting %d tiles outside the grounds after %d s, %d goods; lead's intent %s, turns +%d",
                tostring(visit.faction), tostring(visit.archetype), tostring(visit.side), math.floor(gap), math.floor(elapsed / 1000), J.TraderStock.left(visit),
                tostring(leadRec and leadRec.intent), W.delta(ctx, "traders:walk", J.Traders.metrics, "turned"))
            if gap < V().C.waitGap then return "FAIL", detail .. " - inside or against the grounds" end
            if J.TraderStock.left(visit) <= 0 then return "WARN", detail .. " - nothing to sell" end
            return "PASS", detail
        end,
        onTimeout = function(ctx)
            local text = "not waiting after " .. Tr.trader.arriveMs / 1000 .. " s: " .. Tr.whereAre(S(ctx).visit) .. Tr.heldText(S(ctx).visit, ctx)
            Tr.releaseFacing()   -- (after the text: it prints the way you really face)
            return text
        end }
end

local function tradersSteps()
    local steps = {}

    steps[#steps + 1] = { id = "sides", sectionRequired = true, needs = "traders", start = function(ctx)
        local s = S(ctx)
        if not J.enabled("hand_gifts") then return "FAIL", "hand_gifts is off (traders need it)" end
        if V() == nil then return "FAIL", "the traders' server part isn't loaded" end
        F.undo(ctx, { kind = "traders" })
        pcall(V().debug.purge, ctx.player)
        Mv.standAt(ctx, "E", 3)
        local sides, dropped = Tr.sides(ctx)
        local left = {}
        for _, d in ipairs(dropped) do left[#left + 1] = d.side .. " (" .. d.why .. ")" end
        if #sides == 0 then return "FAIL", "no side of the base has room for a visit (V.placement)" .. (#left > 0 and ("; left out: " .. table.concat(left, ", ")) or "") end
        s.open, s.quiet = sides[1].side, #sides > 1 and sides[#sides].side or nil
        local parts = {}
        for _, e in ipairs(sides) do parts[#parts + 1] = e.side .. " " .. e.hits end
        return "PASS", "sides with room (buildings in the way): " .. table.concat(parts, ", ") .. "; most open " .. s.open .. ", least " .. tostring(s.quiet)
            .. (#left > 0 and ("; left out: " .. table.concat(left, ", ")) or "")
    end }

    -- PF-32: they walk in and wait 3+ tiles outside the grounds.
    steps[#steps + 1] = Tr.arriveStep("arrive", Tr.trader.party, function(ctx, s) return s.open end)

    -- PF-33: you walk up: the lead stops, faces you and stays put.
    steps[#steps + 1] = { id = "serve and face", needs = "traders", timeoutMs = Tr.trader.serveMs + 5000, timeoutStatus = "WARN",
        skipIf = function(ctx) local s = S(ctx) if s.visit == nil or s.visit.phase ~= "waiting" then return "no waiting visit" end end,
        start = function(ctx)
            local s = S(ctx)
            local lead = s.visit.members[1].uid
            local x, y = W.pos(lead)
            if x == nil or W.shell(lead) == nil then return "SKIP", "the lead trader isn't on screen" end
            local spot = W.outdoorTileNear(math.floor(x) + Tr.trader.serveGap, math.floor(y), 2, { allowBase = true })
            if spot == nil then return "SKIP", "no open tile 3 from the trader" end
            W.teleport(ctx.player, spot.x, spot.y, 0)
            s.lead = lead
            W.snap(ctx, "traders:face", J.Traders.metrics)
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local x, y = W.pos(s.lead)
            -- (run 4: you were 7.4 tiles off at the end, past their 4-tile stop radius, so they never turned to you - in
            -- all four runs. Keep you within stopRadius - 1 of them, at most Tr.trader.reseats times.)
            local px, py = W.playerPos(ctx.player)
            local reach = (tonumber(J.Traders.stopRadius) or 4) - 1
            if x and px and (x - px) ^ 2 + (y - py) ^ 2 > reach * reach and (s.reseats or 0) < Tr.trader.reseats then
                for _, off in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 2, 2 }, { -2, -2 } }) do
                    local spot = W.outdoorTileNear(math.floor(x) + off[1], math.floor(y) + off[2], 1, { allowBase = true })
                    if spot and (spot.x + 0.5 - x) ^ 2 + (spot.y + 0.5 - y) ^ 2 <= reach * reach then
                        W.teleport(ctx.player, spot.x, spot.y, 0)
                        s.reseats = (s.reseats or 0) + 1
                        break
                    end
                end
            end
            Mv.track(s, s.lead, x, y, elapsed)
            local drift = Mv.drift(s, s.lead, Tr.trader.faceMs, elapsed)
            local record = W.record(s.lead)
            local faced = W.delta(ctx, "traders:face", J.Traders.metrics, "faced")
            if drift ~= nil and drift < 1 and (faced >= 1 or (record and record.intent == "trader_serve")) then
                return "PASS", string.format("the trader stopped and faced you (faced +%d, intent %s), moved %.1f tiles in 10 s", faced, tostring(record and record.intent), drift)
            end
        end,
        -- (three runs in a row: faced +0, intent trader_wait. Say whether the trader's own check sees you and what A-Life
        -- has them doing, so the next run tells a module that never ran from one that didn't find you.)
        onTimeout = function(ctx)
            local s = S(ctx)
            local record = W.record(s.lead)
            local out = string.format("faced +%d, intent %s, drift %s, put back beside them %d time(s)", W.delta(ctx, "traders:face", J.Traders.metrics, "faced"), tostring(record and record.intent),
                tostring(Mv.drift(s, s.lead, Tr.trader.faceMs, Tr.trader.serveMs)), s.reseats or 0)
            local x, y = W.pos(s.lead)
            local px, py = W.playerPos(ctx.player)
            if x and px then
                local T = J.Traders
                local okW, seen, d = pcall(T.playerWithin, x, y, T.stopRadius)
                out = out .. string.format("; you %.1f tiles off, their check %s (stop radius %s)", math.sqrt((x - px) ^ 2 + (y - py) ^ 2),
                    not okW and ("failed: " .. tostring(seen)) or seen ~= nil and string.format("sees you at %.1f", tonumber(d) or -1) or "doesn't see you",
                    tostring(T.stopRadius))
            end
            return out .. "; " .. W.explain(s.lead)
        end }

    -- PF-34: sent off (admin leave), they walk towards their exits.
    steps[#steps + 1] = { id = "leave", needs = "traders", timeoutMs = Tr.trader.leaveMs, timeoutStatus = "WARN",
        skipIf = function(ctx) return Tr.notWaiting(S(ctx).visit) end,
        start = function(ctx)
            local s = S(ctx)
            Mv.standAt(ctx, "W", 3)
            if string.find(tostring(s.visit.side), "W", 1, true) then Mv.standAt(ctx, "E", 3) end
            V().debug.leave(ctx.player)
            s.d0 = {}
            for _, m in ipairs(Tr.members(s.visit)) do
                local x, y = W.pos(m.uid)
                if x then s.d0[m.uid] = W.dist(x, y, m.exitAt.x, m.exitAt.y) end
            end
        end,
        check = function(ctx)
            local s = S(ctx)
            if s.visit.phase ~= "leaving" then return nil end
            local ok, parts = true, {}
            for _, m in ipairs(Tr.members(s.visit)) do
                local x, y = W.pos(m.uid)
                local d0 = s.d0[m.uid]
                if x and d0 then
                    local d = W.dist(x, y, m.exitAt.x, m.exitAt.y)
                    if d0 - d < 10 then ok = false end
                    parts[#parts + 1] = string.format("%.0f -> %.0f", d0, d)
                end
            end
            if ok and #parts > 0 then return "PASS", "walking to their exits (" .. table.concat(parts, ", ") .. " tiles)" end
        end,
        onTimeout = function(ctx) return Tr.whereAre(S(ctx).visit) end }

    steps[#steps + 1] = F.travel{ id = "travel away", to = function(ctx)
        local s = S(ctx)
        local cx, cy = Tr.centre(ctx)
        local e = s.visit and s.visit.exit or { x = cx + 1, y = cy }
        local avoid = {}
        for _, m in ipairs(Tr.members(s.visit)) do local x, y = W.pos(m.uid) if x then avoid[#avoid + 1] = { x = x, y = y } end avoid[#avoid + 1] = m.exitAt end
        return Tr.pointAway(ctx, cx - e.x, cy - e.y, Tr.trader.goneAway, avoid, 50)
    end }

    steps[#steps + 1] = { id = "gone", needs = "traders", timeoutMs = Tr.trader.goneMs, timeoutStatus = "WARN",
        check = function(ctx)
            local s = S(ctx)
            local visit = s.visit
            if visit == nil then return "SKIP", "no visit" end
            if J.TraderStock.isOpen(visit) and J.TraderStock.data().visits[visit.id] ~= nil then return nil end
            for _, m in ipairs(visit.members) do if W.record(m.uid) ~= nil then return nil end end
            local news = false
            local N = R() and R().news
            for _, item in ipairs(N and N.recent({ ctx.base }, 40) or {}) do if item.k == "IGUI_ALJ_News_TraderLeft" then news = true end end
            return "PASS", "the visit closed (" .. tostring(visit.closedReason) .. ") and they're off the map" .. (news and "; the News has it" or "")
        end,
        onTimeout = function(ctx) return "still about after " .. Tr.trader.goneMs / 1000 .. " s: " .. Tr.whereAre(S(ctx).visit) end }

    steps[#steps + 1] = Tr.toBase("back to base", { lookAway = true })

    -- PF-34b: a provoked party flees, and the base is shunned.
    steps[#steps + 1] = { id = "flee", needs = "traders", timeoutMs = Tr.trader.arriveMs + Tr.trader.fleeMs,
        start = function(ctx)
            local s = S(ctx)
            Mv.standAt(ctx, "E", 3)
            local visit, why = Tr.visit(ctx, 1, s.open)
            if visit == nil then return "FAIL", "no visit: " .. tostring(why) end
            s.flee = { visit = visit }
            F.undo(ctx, { kind = "traderBan", baseId = ctx.base.id })
            W.snap(ctx, "traders:v", V().metrics)
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local f = s.flee
            local uid = f.visit.members[1].uid
            if f.provokedAt == nil then
                if W.shell(uid) == nil then
                    if elapsed > Tr.trader.arriveMs then return "SKIP", "the trader never came on screen: " .. Tr.whereAre(f.visit) end
                    return nil
                end
                f.activeAt = f.activeAt or elapsed
                if elapsed - f.activeAt < Tr.trader.provokeAfterMs then return nil end
                local record = W.record(uid)
                local keys = Mv.copy(type(record.memory.hostileToPlayerKeys) == "table" and record.memory.hostileToPlayerKeys or {})
                keys[J.playerKey(ctx.player)] = true
                if not Mv.setField(ctx, uid, "hostileToPlayerKeys", keys) then return nil end
                f.provokedAt = elapsed
                return nil
            end
            local banned = tonumber(J.TraderStock.base(ctx.base.id).bannedUntil) or 0
            local fled = f.visit.phase == "fled" or W.delta(ctx, "traders:v", V().metrics, "fled") >= 1
            if fled and banned > J.worldHours() then
                J.TraderStock.base(ctx.base.id).bannedUntil = nil
                J.TraderStock.base(ctx.base.id).refugeesBannedUntil = nil
                pcall(V().debug.purge, ctx.player)
                return "PASS", string.format("provoked, the party fled (%s) and the base was shunned for %.0f h (ban lifted and traders removed again)", tostring(f.visit.phase), banned - J.worldHours())
            end
            if elapsed - f.provokedAt > Tr.trader.fleeMs then
                pcall(V().debug.purge, ctx.player)
                return "FAIL", string.format("provoked %d s ago: phase %s, fled +%d, banned until %.1f (now %.1f)", math.floor((elapsed - f.provokedAt) / 1000), tostring(f.visit.phase),
                    W.delta(ctx, "traders:v", V().metrics, "fled"), banned, J.worldHours())
            end
        end,
        onTimeout = function(ctx) pcall(V().debug.purge, ctx.player) return Tr.whereAre(S(ctx).flee and S(ctx).flee.visit) end }

    -- PF-35: a waiting party put away while you're far comes back beside its spot (a guard at a post, not an arrival).
    steps[#steps + 1] = Tr.arriveStep("put away: arrives", 1, function(ctx, s) return s.open end)

    steps[#steps + 1] = F.travel{ id = "put away: travel far", skipIf = function(ctx) local s = S(ctx) if s.visit == nil or s.visit.phase ~= "waiting" then return "no waiting visit" end end,
        to = function(ctx)
            local s = S(ctx)
            s.stored = 0
            for _, m in ipairs(Tr.members(s.visit)) do
                local r = W.record(m.uid)
                if r and r.lifecycle == "active" and W.putAway(m.uid, "jimmy_fulltest_travel") then s.stored = s.stored + 1 end
            end
            local far = ctx.ft.sites.far and ctx.ft.sites.far[1]
            if far then return { x = far.x, y = far.y, z = 0, label = "the far point" } end
            local cx, cy = Tr.centre(ctx)
            return { x = math.floor(cx) + 140, y = math.floor(cy), z = 0, label = "140 tiles east" }
        end }

    steps[#steps + 1] = { id = "put away: stored", needs = "traders", timeoutMs = 60000, timeoutStatus = "WARN",
        skipIf = function(ctx) local s = S(ctx) if s.visit == nil or s.visit.phase ~= "waiting" then return "no waiting visit" end end,
        check = function(ctx)
            local s = S(ctx)
            for _, m in ipairs(Tr.members(s.visit)) do
                local r = W.record(m.uid)
                if r == nil or r.lifecycle ~= "dormant" then return nil end
            end
            return "PASS", "the party is stored while you're away (" .. (s.stored or 0) .. " put away by the test before the jump, as a long jump can lose shells)"
        end,
        onTimeout = function(ctx) return Tr.whereAre(S(ctx).visit) end }

    steps[#steps + 1] = Tr.toBase("put away: travel back")

    steps[#steps + 1] = { id = "put away: back at the stall", needs = "traders", timeoutMs = Tr.trader.backMs, timeoutStatus = "WARN",
        skipIf = function(ctx) return Tr.notWaiting(S(ctx).visit) end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local ok, parts = true, {}
            for _, m in ipairs(Tr.members(s.visit)) do
                local x, y = W.pos(m.uid)
                local near = x and W.shell(m.uid) and W.dist(x, y, m.waitAt.x, m.waitAt.y) <= Tr.trader.stallNear
                if not near then ok = false end
                parts[#parts + 1] = x and string.format("%.0f tiles from the stall", W.dist(x, y, m.waitAt.x, m.waitAt.y)) or "not back"
            end
            if ok and #parts > 0 then
                pcall(V().debug.purge, ctx.player)
                return "PASS", "back beside their stall after " .. math.floor(elapsed / 1000) .. " s (" .. table.concat(parts, ", ") .. ")"
            end
        end,
        onTimeout = function(ctx) local detail = Tr.whereAre(S(ctx).visit) pcall(V().debug.purge, ctx.player) return detail end }

    -- B11: a visit from the least open side (buildings or fences between) still gets there.
    steps[#steps + 1] = Tr.arriveStep("quiet side", 1, Tr.quietSide,
        { skipIf = function(ctx) local s = S(ctx) if s.quiet == nil or s.quiet == s.open then return "only one side has room for a visit" end end })

    steps[#steps + 1] = { id = "traders gone", needs = "traders", start = function(ctx)
        pcall(V().debug.purge, ctx.player)
        return "INFO", "every test visit removed"
    end }
    return steps
end

F.station{ id = "traders", nameKey = "IGUI_ALJ_FullTest_Station_Traders", order = 55, part = 2, needs = { "base" }, minutes = 14, player = "visible",
    build = function() return tradersSteps() end }

-- ---------------------------------------------------------------- longwalk
local function fieldTarget(ctx, i)
    local f = ctx.ft.sites.field and ctx.ft.sites.field[i]
    if f == nil then return nil, "no open ground was found round the base (see choose sites)" end
    return { x = f.x, y = f.y, z = 0, label = "open ground " .. tostring(f.dir or "") .. " " .. f.x .. "," .. f.y,
        validate = function(c, t)
            local bad = 0
            for dx = -2, 2 do
                for dy = -2, 2 do
                    local sq = W.square(t.x + dx, t.y + dy, 0)
                    if sq == nil or not W.outdoor(sq) or W.water(sq) or not W.standable(t.x + dx, t.y + dy, 0) then bad = bad + 1 end
                end
            end
            if bad > 5 then return false, bad .. " of the middle 25 tiles are blocked, indoors or water" end
            local hostile = F.Sites.fieldHostile(c, t, i, F.maxTries)
            if hostile then return false, hostile end
            return true
        end,
        next = function(c) return fieldTarget(c, i + 1) end }
end

local function farTarget(ctx, i)
    local f = ctx.ft.sites.far and ctx.ft.sites.far[i]
    if f == nil then return nil, "no far point" end
    return { x = f.x, y = f.y, z = 0, label = "far point " .. tostring(f.dir or ""), next = function(c) return farTarget(c, i + 1) end }
end

-- A test NPC near you at open ground (friendly, patrol radius 6), for recruiting.
function Tr.recruitArgs(ctx, count)
    local px, py = W.playerPos(ctx.player)
    if px == nil then return nil, "no position" end
    local spot = Mv.spawnSpot(math.floor(px) + Tr.walk.spawnNear, math.floor(py), 6) or Mv.spawnSpot(math.floor(px) - Tr.walk.spawnNear, math.floor(py), 6)
    if spot == nil then return nil, "no open ground 10 tiles from you" end
    return { mode = "guard", count = count, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
end

function Tr.beds(ctx)
    local s = S(ctx)
    if s.beds then return end
    s.beds = true
    F.undo(ctx, { kind = "bedsOverride", baseId = ctx.base.id, value = ctx.base.bedsOverride })
    R().setBedsOverride(ctx.player, ctx.base.id, #F.residents(ctx) + Tr.walk.extraBeds)
end

function Tr.isResident(ctx, uid)
    local res = R().residentOf(W.record(uid))
    return res ~= nil and res.baseId == ctx.base.id
end

-- Is this member of the new crew home? At the spot the base's layout gives them (2.5 tiles, their floor), or - off duty,
-- with no post in the layout - anywhere on screen inside the base's grounds: A-Life's off-duty patrol keeps a resting
-- resident walking round them (run 5 FAILed walk home on one "Off duty, resting - 7 tiles away" in the yard while the
-- pinned walker stood on their post). No spot at all (the layout failed, or left them out) isn't home. Returns home,
-- where (words).
function Tr.crewHome(ctx, uid)
    if uid == nil then return true, "nobody" end
    local spot, hasPost = Mv.layoutSpot(ctx, uid)
    if spot ~= nil and Mv.at(uid, spot, 2.5, true) then return true, "at " .. Mv.xyz(spot) end
    if spot == nil or hasPost ~= false then return false, nil end
    local x, y, _, shell = W.pos(uid)
    if x == nil or shell == nil then return false, nil end
    local base = J.BaseAreas and J.BaseAreas.baseAt(x, y, 0)
    if base ~= nil and base.id == ctx.base.id then return true, string.format("off duty in the grounds at %d,%d", math.floor(x), math.floor(y)) end
    return false, nil
end

local function longwalkSteps()
    local steps = {}
    steps[#steps + 1] = F.travel{ id = "travel field", sectionRequired = true, to = function(ctx) return fieldTarget(ctx, 1) end }

    -- One recruit left to walk home on their own.
    steps[#steps + 1] = Mv.npcStep{ id = "lone recruit", key = "lone", friendly = true, needs = "residents", watchMs = 20000,
        args = function(ctx) return Tr.recruitArgs(ctx, 1) end,
        ready = function(ctx, s, uid)
            Tr.beds(ctx)
            s.arrived0 = R().server.arrived or 0
            local n, why = R().recruit(ctx.player, uid, ctx.base.id, true)
            if n == nil then return "FAIL", "recruit refused: " .. tostring(why) end
            s.lone = uid
        end,
        watch = function(ctx, s, uid)
            if Tr.isResident(ctx, uid) then return "PASS", Mv.name(uid) .. " joined the base (forced) and will walk home" end
        end,
        onTimeout = function(ctx, s, uid) return Mv.name(uid) .. " never counted as a resident" end }

    steps[#steps + 1] = F.travel{ id = "travel far", skipIf = function(ctx) if S(ctx).lone == nil then return "no recruit to leave behind" end end,
        to = function(ctx) return farTarget(ctx, 1) end }

    -- PF-13: dormant, 30+ tiles from their spot, nobody within 60 of either: they're moved there.
    steps[#steps + 1] = { id = "off-screen arrival", needs = "residents", timeoutMs = 1200000, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).lone == nil then return "no recruit" end end,
        start = function(ctx) S(ctx).limitMs = math.max(120000, F.gm(30)) end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local record = W.record(s.lone)
            if record == nil then return "FAIL", "the recruit's record is gone" end
            local m = record.memory
            local spot = type(m.jimmyTarget) == "table" and m.jimmyTarget or m.garrisonPost
            local x, y = J.xy(record.worldPosition)
            if (R().server.arrived or 0) > s.arrived0 and spot and x and W.dist(x, y, spot.x + 0.5, spot.y + 0.5) <= 3 then
                return "PASS", string.format("unseen, %s arrived at %s while you were away (%s)", Mv.name(s.lone), Mv.xyz(spot), tostring(record.lifecycle))
            end
            if elapsed > s.limitMs then
                return "WARN", string.format("after %d s: %s is %s at %s, spot %s, arrivals +%d", math.floor(elapsed / 1000), Mv.name(s.lone), tostring(record.lifecycle),
                    x and Mv.xyz({ x = x, y = y }) or "?", spot and Mv.xyz(spot) or "?", (R().server.arrived or 0) - s.arrived0)
            end
        end,
        onTimeout = function() return "never arrived" end }

    steps[#steps + 1] = F.travel{ id = "travel field again", sectionRequired = true, to = function(ctx) return fieldTarget(ctx, 1) end }

    -- R1's talk path: a crew of 2 made allied (debug), then invited from the conversation ("Come live at our base").
    steps[#steps + 1] = { id = "new crew", needs = "residents", sectionRequired = true, timeoutMs = Mv.spawnMs + Mv.presentMs + Tr.walk.talkMs + 30000,
        start = function(ctx)
            local s = S(ctx)
            Tr.beds(ctx)
            local args, why = Tr.recruitArgs(ctx, Tr.walk.crewSize)
            if args == nil then return "FAIL", why end
            local ok, whyS = W.spawn(ctx, "crew", args)
            if not ok then return "FAIL", whyS end
            s.crew = { phase = "spawning" }
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local c = s.crew
            if c.phase == "spawning" then
                local uids, why = W.spawned(ctx, "crew", Tr.walk.crewSize)
                if uids == nil then
                    if why then return "FAIL", "the crew didn't spawn: " .. why end
                    if elapsed > Mv.spawnMs then return "FAIL", "the crew never turned up" end
                    return nil
                end
                c.uids, c.phase = uids, "present"
            end
            if c.phase == "present" then
                for _, uid in ipairs(c.uids) do if W.shell(uid) == nil then return nil end end
                for _, uid in ipairs(c.uids) do
                    if Mv.hostile(ctx, uid) then return "FAIL", "the crew came hostile to you (their faction's standing)" end
                end
                local groupId, whyB = R().befriend(ctx.player, c.uids[1])
                if groupId == nil then return "FAIL", "couldn't make the crew allied: " .. tostring(whyB) end
                c.phase, c.at = "talk", elapsed
                local base = R().baseFor(ctx.player)
                local talk = ProjectALife and ProjectALife.Talk
                if base == nil or base.id ~= ctx.base.id then c.note = "the conversation would invite them to another base"
                elseif talk == nil or type(talk.respond) ~= "function" then c.note = "A-Life's Talk.respond isn't here"
                else
                    local record, shell = W.record(c.uids[1]), W.shell(c.uids[1])
                    local x, y = W.pos(c.uids[1])
                    local px, py = W.playerPos(ctx.player)
                    local listener = { record = record, shell = shell, distance = (x and px) and W.dist(x, y, px, py) or 3, inCone = true }
                    local ok, err = pcall(talk.respond, ctx.player, listener, "", J.nowMs(), "JIMMY_INVITE")
                    if not ok then c.note = "Talk.respond failed: " .. tostring(err) end
                end
                return nil
            end
            if c.phase == "talk" then
                local all = true
                for _, uid in ipairs(c.uids) do if not Tr.isResident(ctx, uid) then all = false end end
                if all and c.note == nil then return "PASS", Mv.name(c.uids[1]) .. "'s crew accepted the invitation in conversation and joined the base" end
                if all then return "WARN", "joined, but not by talking: " .. c.note end
                if c.note or elapsed - c.at > Tr.walk.talkMs then
                    c.note = c.note or "no answer to the invitation in 20 s"
                    local n, why = R().recruit(ctx.player, c.uids[1], ctx.base.id, true)
                    c.phase = "forced"
                    if n == nil then return "FAIL", "talk invite failed (" .. c.note .. ") and a forced recruit was refused: " .. tostring(why) end
                end
                return nil
            end
            if c.phase == "forced" then
                local all = true
                for _, uid in ipairs(c.uids) do if not Tr.isResident(ctx, uid) then all = false end end
                if all then return "WARN", "talk invite failed: " .. tostring(c.note) .. "; recruited with force instead" end
            end
            return nil
        end,
        onTimeout = function(ctx) local c = S(ctx).crew or {} return "the crew didn't join (phase " .. tostring(c.phase) .. ", " .. tostring(c.note) .. ")" end }

    steps[#steps + 1] = { id = "pin upstairs", needs = "residents", start = function(ctx)
        local s = S(ctx)
        local c = s.crew
        if c == nil or c.uids == nil then return "SKIP", "no crew" end
        local post
        for _, p in ipairs(ctx.posts or {}) do if (p.z or 0) >= 1 then post = p break end end
        post = post or (ctx.posts or {})[2] or (ctx.posts or {})[1]
        if post == nil then return "SKIP", "the base has no posts" end
        local ok, why = Mv.pinTo(ctx, c.uids[1], post)
        if not ok then return "FAIL", "couldn't pin: " .. tostring(why) end
        s.upPost = post
        return "PASS", Mv.name(c.uids[1]) .. " pinned to " .. Mv.xyz(post) .. ((post.z or 0) >= 1 and " (upstairs)" or " (no post upstairs)")
    end }

    -- PF-12 / PF-3: the long walk home in legs, you shadowing 10 tiles behind (under 12: the snap can't hide a failure).
    steps[#steps + 1] = { id = "walk home", needs = "residents", timeoutMs = Tr.walk.homeMs,
        skipIf = function(ctx) if S(ctx).upPost == nil then return "no crew pinned" end end,
        start = function(ctx)
            local s = S(ctx)
            s.home = { snaps0 = R().server.snapped or 0, stuck = 0, inAir = nil }
        end,
        check = function(ctx)
            local s = S(ctx)
            local h, uids = s.home, s.crew.uids
            local cx, cy = Tr.centre(ctx)
            local lx, ly = W.pos(uids[1])
            local px, py = W.playerPos(ctx.player)
            if lx and px and W.dist(lx, ly, px, py) > Tr.walk.shadowFar then
                local back = Mv.behind({ x = lx, y = ly }, { x = cx, y = cy }, Tr.walk.shadowBack)
                local spot = W.outdoorTileNear(back.x, back.y, 6, { allowBase = true })
                if spot then W.teleport(ctx.player, spot.x, spot.y, 0) end
            end
            for _, uid in ipairs(uids) do
                local record = W.record(uid)
                local leg = record and record.memory.garrisonPost
                if h.inAir == nil and Mv.legInAir(leg, function(x, y) return W.buildingAt(x, y, 0) end) then h.inAir = { x = leg.x, y = leg.y, z = leg.z } end
                local walk = R().walking and R().walking[uid]
                if type(walk) == "table" then h.stuck = math.max(h.stuck, tonumber(walk.stuck) or 0) end
            end
            -- (the pinned walker has to reach their post; the other is home at their spot, or off duty anywhere in the grounds)
            local up = Mv.at(uids[1], s.upPost, 2.5, true)
            local two, where2 = Tr.crewHome(ctx, uids[2])
            if not (up and two) then return nil end
            local snapped = (R().server.snapped or 0) - h.snaps0
            local detail = string.format("both home: %s on %s%s%s; most stuck minutes %d", Mv.name(uids[1]), Mv.xyz(s.upPost), (s.upPost.z or 0) >= 1 and " (upstairs)" or "",
                uids[2] and (", " .. Mv.name(uids[2]) .. " " .. tostring(where2)) or "", h.stuck)
            if h.inAir then return "WARN", "a far leg is above open ground (since 0.4.1 legs are on the ground, or the walker's floor inside their building), leg " .. Mv.xyz(h.inAir) .. " is above open ground; " .. detail end
            if snapped > 0 then return "WARN", detail .. "; " .. snapped .. " snap(s) happened (someone was out of sight)" end
            return "PASS", detail
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            local parts = {}
            for _, uid in ipairs(s.crew.uids) do parts[#parts + 1] = W.explain(uid) end
            return "not home in " .. Tr.walk.homeMs / 1000 .. " s" .. (s.home.inAir and (" (a leg in the air at " .. Mv.xyz(s.home.inAir) .. ")") or "") .. ": " .. table.concat(parts, " | ")
        end }

    steps[#steps + 1] = Tr.toBase("back to base")
    return steps
end

F.station{ id = "longwalk", nameKey = "IGUI_ALJ_FullTest_Station_Longwalk", order = 70, part = 2, needs = { "base" }, minutes = 12, player = "ghost",
    build = function() return longwalkSteps() end }

return Tr
