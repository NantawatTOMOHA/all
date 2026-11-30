-- Full test (admin, DESTRUCTIVE, single player): [A-Life Jimmy] > Debug > Self-test > Full test. Plays the whole mod
-- for real on a throwaway save: teleports you to a series of stations (a base house, a house to break into, open
-- ground, far away), waits for the world to load, sets each one up, runs its steps and tidies up, and writes one
-- report with a summary table: Zomboid/Lua/alj_fulltest.txt (and "[ALIFE-JIMMY] full test:" lines in console.txt).
-- Same guard as the scenario test (single player, sandbox Scenario_Allow or a save named with "test").
--
-- This file is the framework: stations register with F.station{...} (Services/FullTestBase.lua and the station files
-- the Self-test menu requires; this file never requires them), F.build turns a plan into the runner's step list
-- (shared Services/SelfTest.lua), and every change to the world is an undo entry kept in ModData, so the Clean up
-- menu (and Resume) still work after a crash or quit. World helpers: FullTestWorld.lua (F.W); where to go:
-- FullTestSites.lua (F.Sites). Every number here is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/SelfTest"
require "ProjectALifeJimmy/Services/ScenarioTest"
require "ProjectALifeJimmy/Services/FullTestWorld"
require "ProjectALifeJimmy/Services/FullTestSites"
local J = ProjectALifeJimmy

local F = J.FullTest or {}
J.FullTest = F

F.fileName = "alj_fulltest.txt"
F.baseName = "ALJ Full test"
F.KEY = "ProjectALifeJimmy.FullTest"
F.stations = F.stations or {}
F.byId = F.byId or {}
F.undoKinds = F.undoKinds or {}
F.W = J.FullTestWorld
F.Sites = J.FullTestSites

F.loadMs = 45000         -- a travel's load and checks, per try
F.waitMs = 60000         -- then what it waits for (NPCs coming back on screen)
F.retryMs = 20000        -- nothing loaded this long after a teleport: teleport again, one tile over (once)
F.settleTicks = 8        -- ticks (250 ms each) to let a loaded place settle
F.maxTries = 3           -- places a travel step tries before giving up
F.stowDistance = 60      -- test NPCs further than this from where you're going are put away before you jump
F.approach = 35          -- coming back to NPCs: land this far out (outside A-Life's 12 and 30 tile keep-outs)
F.hopMarginMs = 500      -- the last hop waits until every NPC on screen has been so for A-Life's activation grace (3 s) plus this
F.hopHoldMs = 10000      -- ... but no longer than this (NPCs keep coming on screen in a busy place)
F.clearRadius = 40       -- zombies removed round you at each station's start
F.keepClearRadius = 40   -- zombies removed this far round the base house before each walk and every keepClearMs ...
F.keepClearMs = 20000    -- ... during a station's steps that don't need zombies (step.zombies)
F.keepClearNear = 60     -- ... while you're this near the house (the far stations are left alone)
F.bleedMatchMs = 3000    -- a death this near a bleed-out (Injuries' bledOut counter) was that bleed-out
F.singleKinds = { sandbox = "key", alifeSandbox = "key", playerModData = "key", time = true, speed = true, godMode = true, encounters = true, raids = true }   -- first original wins

local T = J.SelfTest
local W = F.W

-- ---------------------------------------------------------------- small helpers
function F.allowed()
    local ok = J.ScenarioTest.allowed()
    if ok then return true end
    if J.isMultiplayer() then return false, "IGUI_ALJ_FullTest_WhyMultiplayer" end
    return false, "IGUI_ALJ_FullTest_WhyNotTestSave"
end

-- A shallow copy of a step with some fields changed (the originals in T.steps / S.steps are shared: never edit them).
function F.use(step, over)
    local s = {}
    for k, v in pairs(step or {}) do s[k] = v end
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end

function F.fromList(list, id, over)
    for _, s in ipairs(list or {}) do if s.id == id then return F.use(s, over) end end
    return { id = id, start = function() return "SKIP", "no step '" .. tostring(id) .. "' to reuse (renamed?)" end }
end
function F.selfTestStep(id, over) return F.fromList(T.steps, id, over) end
function F.scenarioStep(id, over) return F.fromList(J.ScenarioTest.steps, id, over) end

function F.info(ctx, text) T.info(ctx, tostring(ctx.ft and ctx.ft.station or "?") .. "/" .. tostring(text)) end

function F.gm(n) return (tonumber(n) or 0) * (F.minuteMs or W.minuteMs()) end

function F.residents(ctx)
    local R = J.Residents
    return ctx.base and R and type(R.residents) == "function" and R.residents(ctx.base.id) or {}
end

function F.fmtTime(ms)
    local s = math.floor((tonumber(ms) or 0) / 1000)
    return string.format("%d:%02d", math.floor(s / 60), J.mod(s, 60))
end

-- ---------------------------------------------------------------- stations
-- F.station{ id, nameKey (a literal key), order, part, needs = { "base" }, minutes, player = "visible" | "ghost",
--            kind = "first" | "last" (preflight, cleanup), build = function(F, plan) return { steps } end,
--            residents = true (it uses the base's residents, starting at the base: any who died are replaced first) }
-- A step that needs zombies near the base says zombies = true (F.keepClear leaves them alone then).
function F.station(def)
    assert(type(def) == "table" and type(def.id) == "string" and type(def.build) == "function", "a station needs an id and build")
    def.order, def.minutes, def.part = tonumber(def.order) or 50, tonumber(def.minutes) or 5, def.part or 1
    def.needs = type(def.needs) == "table" and def.needs or {}
    if F.byId[def.id] == nil then F.stations[#F.stations + 1] = def
    else for i, s in ipairs(F.stations) do if s.id == def.id then F.stations[i] = def end end end
    F.byId[def.id] = def
    table.sort(F.stations, function(a, b) return a.order < b.order end)
    return def
end

-- The stations you can run (not preflight or cleanup), in order.
function F.normal()
    local out = {}
    for _, s in ipairs(F.stations) do if s.kind == nil then out[#out + 1] = s end end
    return out
end

function F.needs(station, what)
    for _, n in ipairs(station and station.needs or {}) do if n == what then return true end end
    return false
end

-- ---------------------------------------------------------------- ModData and undo
function F.data()
    local data = ModData ~= nil and ModData.getOrCreate(F.KEY) or (F.memoryData or {})
    if ModData == nil then F.memoryData = data end
    data.undo = type(data.undo) == "table" and data.undo or {}
    data.stationsDone = type(data.stationsDone) == "table" and data.stationsDone or {}
    data.npcs = type(data.npcs) == "table" and data.npcs or {}
    return data
end

-- Forget the run (keeping any undo entries that couldn't be done, and where you started while there are some).
function F.clearData(leftover)
    local data = F.data()
    local keepOrigin = type(leftover) == "table" and #leftover > 0
    for _, k in ipairs({ "runId", "startedMs", "plan", "keep", "finished", "base" }) do data[k] = nil end
    if not keepOrigin then data.origin = nil end
    data.stationsDone, data.npcs, data.undo = {}, {}, type(leftover) == "table" and leftover or {}
end

-- Record a change to put back later: { kind = "...", ... plain data }. Tagged with the station running; final = true:
-- only at the end of the run; base = true: belongs to the test base (kept between single-station runs).
function F.undo(ctx, entry)
    local data = F.data()
    entry.station = entry.station or (ctx and ctx.ft and ctx.ft.station) or "cleanup"
    local single = F.singleKinds[entry.kind]
    if single then
        for _, e in ipairs(data.undo) do
            if e.kind == entry.kind and (single ~= "key" or e.key == entry.key) then return e end
        end
    end
    data.undo[#data.undo + 1] = entry
    return entry
end

-- Undo the entries filter(entry) picks (all when nil), newest first. A handler returns ok, detail, again
-- (again = keep it to try later). Returns how many were undone, and what failed.
function F.runUndo(player, filter)
    local data = F.data()
    local done, failed, rest = 0, {}, {}
    for i = #data.undo, 1, -1 do
        local e = data.undo[i]
        if filter == nil or filter(e) then
            local handler = F.undoKinds[e.kind]
            local ok, detail, again = false, "nothing undoes a '" .. tostring(e.kind) .. "'", false
            if handler then
                local okC, a, b, c = pcall(handler, e, player)
                if okC then ok, detail, again = a == true, b, c == true else detail = "error: " .. tostring(a) end
            end
            if ok then
                done = done + 1
                if e.kind == "npc" then data.npcs[e.uid] = nil end
            else
                failed[#failed + 1] = tostring(e.kind) .. " (" .. tostring(detail) .. ")"
                if again then table.insert(rest, 1, e) end
            end
        else
            table.insert(rest, 1, e)
        end
    end
    data.undo = rest
    return done, failed
end

-- An NPC the test made: removed by the tidy step (or, base = true, with the base). Once per NPC.
function F.track(ctx, uid, opts)
    opts = opts or {}
    ctx.ft.spawned = ctx.ft.spawned or {}
    if ctx.ft.spawned[uid] ~= nil then return end
    ctx.ft.spawned[uid] = ctx.ft.station
    F.data().npcs[uid] = true
    F.undo(ctx, { kind = "npc", uid = uid, base = opts.base == true or nil, final = opts.final == true or nil })
end

function F.stationDone(ctx, id)
    F.data().stationsDone[id or (ctx and ctx.ft and ctx.ft.station)] = true
end

-- ---------------------------------------------------------------- the base's posts
function F.postIndex(base, x, y, z)
    for i, p in ipairs(type(base) == "table" and base.posts or {}) do
        if p.x == math.floor(x) and p.y == math.floor(y) and (p.z or 0) == math.floor(tonumber(z) or 0) then return i end
    end
    return nil
end

-- A post on the test base, undone by the station's tidy step. Returns the post and its index, or nil, why.
function F.addPost(ctx, x, y, z, opts)
    local B = J.BaseAreas
    local post, why = B.addPost(ctx.base.id, x, y, z, B.who(ctx.player))
    if post == nil then return nil, why end
    F.undo(ctx, { kind = "post", baseId = ctx.base.id, x = post.x, y = post.y, z = post.z, base = opts and opts.base or nil })
    return post, F.postIndex(ctx.base, post.x, post.y, post.z)
end

-- ---------------------------------------------------------------- the player
-- "visible" / "ghost" (invisible: A-Life ignores you) with god mode always on (forced: the plain calls silently do
-- nothing without -debug); "restore": what saved had.
function F.playerMode(player, mode, saved)
    if mode == "restore" then
        J.call(player, "setGhostMode", type(saved) == "table" and saved.ghost == true, true)
        J.call(player, "setGodMod", type(saved) == "table" and saved.god == true, true)
        return
    end
    J.call(player, "setGodMod", true, true)
    J.call(player, "setGhostMode", mode == "ghost", true)
end

function F.getSpeed()
    if type(getGameSpeed) == "function" then
        local ok, s = pcall(getGameSpeed)
        if ok and tonumber(s) then return tonumber(s) end
    end
    return nil
end

function F.setSpeed(n)
    if n == nil then return true end
    if type(setGameSpeed) == "function" and pcall(setGameSpeed, n) then return true end
    local ok, controls = pcall(function() return UIManager.getSpeedControls() end)
    if ok and controls ~= nil then return (J.call(controls, "SetCurrentGameSpeed", n)) end
    return false
end

function F.saveOrigin(ctx)
    local data = F.data()
    if data.origin == nil then
        local x, y, z = W.playerPos(ctx.player)
        if x then data.origin = { x = math.floor(x), y = math.floor(y), z = z or 0 } end
    end
    ctx.ft.origin = data.origin
    return data.origin
end

-- Asked every tick (the runner's guard): the tick's upkeep first, then whether you died (that stops the run).
function F.guard(ctx)
    pcall(F.everyTick, ctx)
    local _, dead = J.call(ctx.player, "isDead")
    if dead == true then
        T.note(ctx.player, "IGUI_ALJ_FullTest_Died")
        return "you died"
    end
    return nil
end

function F.everyTick(ctx)
    if type(ctx) ~= "table" or type(ctx.ft) ~= "table" then return end
    local now = J.nowMs()
    F.keepClear(ctx)
    F.noteBleeds(ctx, now)
    F.resolveDeaths(ctx, now, false)
end

-- ---------------------------------------------------------------- zombies kept clear of the base
function F.currentStep(ctx) return type(ctx) == "table" and type(ctx.steps) == "table" and ctx.steps[ctx.index] or nil end

-- The base house's middle, or nil (no test base yet).
function F.housePoint(ctx)
    local b, h = ctx.ft and ctx.ft.base, ctx.ft and ctx.ft.house
    local r = (b and b.def) or (h and h.def) or ctx.rect
    if type(r) ~= "table" or tonumber(r.x1) == nil or tonumber(r.y2) == nil then return nil end
    return F.Sites.centre(r)
end

-- Real zombies (never NPC shells) within F.keepClearRadius of the base house go: before every walk (force) and every
-- F.keepClearMs, while a normal station runs with you within F.keepClearNear of the house and its step isn't one that
-- needs zombies (step.zombies). Zombies wandering in fought the residents all through the paths station, which only
-- cleared them at its start (two residents died, 2026-09-28). Returns how many went (counted per station for its tidy line).
function F.keepClear(ctx, force)
    local ft = type(ctx) == "table" and ctx.ft or nil
    local st = ft and F.byId[ft.station]
    if st == nil or st.kind ~= nil then return 0 end
    local step = F.currentStep(ctx)
    if step ~= nil and step.zombies then return 0 end
    local now = J.nowMs()
    if not force and now < (ft.clearAt or 0) then return 0 end
    local cx, cy = F.housePoint(ctx)
    if cx == nil then return 0 end
    ft.clearAt = now + F.keepClearMs
    local px, py = W.playerPos(ctx.player)
    if px == nil or W.dist(px, py, cx, cy) > F.keepClearNear then return 0 end
    local n = W.clearZombies(cx, cy, F.keepClearRadius)
    ft.cleared = ft.cleared or {}
    ft.cleared[st.id] = (ft.cleared[st.id] or 0) + n
    return n
end

-- ---------------------------------------------------------------- the test base's people who die
-- Every death of the test base's people while a run is on (A-Life's kill-attributed death, J.on "actorDied"): who, at
-- which station and step, and how. Bled out: Injuries' bledOut counter rose within F.bleedMatchMs of the death (the kill and
-- the count come in one call; A-Life's death event may come later). Else A-Life's attribution: zombie, NPC, player, unknown.
-- A bleed-out passes the last attacker, or the NPC itself, which A-Life calls "zombie" once the attacker's flags are gone,
-- so "zombie" isn't proof. Kept in ctx.ft.deaths: the crew top-up's WARN (FullTestBase.lua) and the summary name them.
-- kills: anyone else an NPC killed while a run is on (uid -> the killer's uid, the step), so a step can tell a raider one of
-- the base's people put down from one the zombies got (the social station's raid, Pe.raidTally).
function F.deathLog(ctx)
    ctx.ft.deaths = ctx.ft.deaths or { list = {}, bleeds = {}, missing = {}, kills = {} }
    ctx.ft.deaths.kills = ctx.ft.deaths.kills or {}
    return ctx.ft.deaths
end

local function inList(list, v)
    for _, x in ipairs(type(list) == "table" and list or {}) do if x == v then return true end end
    return false
end

-- Is this record one of the test base's people (its crew, or a resident of it)?
function F.isCrew(ctx, record)
    if type(record) ~= "table" or record.uid == nil then return false end
    if inList(ctx.ft.base and ctx.ft.base.crew, record.uid) then return true end
    local R = J.Residents
    local res = R and type(R.residentOf) == "function" and R.residentOf(record) or nil
    return res ~= nil and ctx.base ~= nil and res.baseId == ctx.base.id
end

function F.onDied(e)
    local ctx = T.active
    if type(e) ~= "table" or type(ctx) ~= "table" or not ctx.fullTest or type(ctx.ft) ~= "table" or type(e.actor) ~= "table" then return false end
    if not F.isCrew(ctx, e.actor) then
        if e.kind == "actor" and e.key ~= nil and e.actor.uid ~= nil then
            local step = F.currentStep(ctx)
            F.deathLog(ctx).kills[e.actor.uid] = { key = tostring(e.key), step = step and tostring(step.id) or "?", atMs = J.nowMs() }
        end
        return false
    end
    local log = F.deathLog(ctx)
    for _, d in ipairs(log.list) do if d.uid == e.actor.uid then return false end end
    local step = F.currentStep(ctx)
    local d = { uid = e.actor.uid, name = T.nameOf(e.actor), station = tostring(ctx.ft.station or "?"), step = step and tostring(step.id) or "?",
        kind = e.kind, key = e.key ~= nil and tostring(e.key) or nil, atMs = J.nowMs() }
    log.list[#log.list + 1] = d
    J.log(string.format("full test: %s (%s) died at %s/%s (A-Life: %s)", d.name, tostring(d.uid), d.station, d.step, F.killedBy(d.kind, d.key)))
    return true
end

-- Injuries' bled-out counter, read every tick: each rise is a bleed-out then.
function F.noteBleeds(ctx, now)
    local inj = J.Injuries
    local n = inj and type(inj.metrics) == "table" and tonumber(inj.metrics.bledOut) or nil
    if n == nil then return end
    local log = F.deathLog(ctx)
    if log.bled ~= nil then for _ = 1, n - log.bled do log.bleeds[#log.bleeds + 1] = { atMs = now } end end
    log.bled = math.max(log.bled or n, n)
end

function F.killedBy(kind, key)
    if kind == "zombie" then return "zombie" end
    if kind == "actor" then return "NPC" end
    if kind == "player" then return "player " .. tostring(key or "?") end
    if kind ~= nil then return tostring(kind) end
    return "unknown"
end

-- How each death came about, once that can be told: each bleed-out goes to the undecided death nearest it in time
-- (within F.bleedMatchMs either side), and a death with none that near, once that long has passed (or all = true), is
-- A-Life's attribution.
function F.resolveDeaths(ctx, now, all)
    local log = F.deathLog(ctx)
    for _, b in ipairs(log.bleeds) do
        if not b.used then
            local best, bestGap
            for _, d in ipairs(log.list) do
                local gap = math.abs(b.atMs - d.atMs)
                if d.how == nil and gap <= F.bleedMatchMs and (bestGap == nil or gap < bestGap) then best, bestGap = d, gap end
            end
            if best then
                b.used = true
                best.how = "bled out" .. ((best.kind == "actor" and " (last hit by an NPC)") or (best.kind == "player" and (" (last hit by player " .. tostring(best.key) .. ")")) or "")
            end
        end
    end
    for _, d in ipairs(log.list) do
        if d.how == nil and (all or (tonumber(now) or 0) - d.atMs > F.bleedMatchMs) then d.how = F.killedBy(d.kind, d.key) end
    end
end

function F.deathText(d)
    return string.format("%s died at %s/%s (%s)", tostring(d.name), tostring(d.station), tostring(d.step), tostring(d.how or F.killedBy(d.kind, d.key)))
end

-- ---------------------------------------------------------------- travel
-- Test NPCs that would be left far behind are put away first: safer than letting A-Life's own 90-tile put-away race
-- the teleport (it can lose shells). Returns how many.
function F.stow(ctx, target)
    local service = ProjectALife and ProjectALife.SpawnService
    if service == nil or type(service.dehydrate) ~= "function" then return 0 end
    local uids, seen = {}, {}
    for uid in pairs(ctx.ft.spawned or {}) do if not seen[uid] then seen[uid] = true uids[#uids + 1] = uid end end
    for _, uid in ipairs(ctx.ft.base and ctx.ft.base.crew or {}) do if not seen[uid] then seen[uid] = true uids[#uids + 1] = uid end end
    local n = 0
    for _, uid in ipairs(uids) do
        local record = W.record(uid)
        local x, y = W.pos(uid)
        if record and record.lifecycle == "active" and x and W.dist(x, y, target.x, target.y) > F.stowDistance then
            local ok, done = pcall(service.dehydrate, uid, "jimmy_fulltest_travel")
            if ok and done then n = n + 1 end
        end
    end
    return n
end

local function label(t) return t.label or string.format("%d,%d", math.floor(t.x), math.floor(t.y)) end

-- The NPC that came on screen most recently, if that was within A-Life's activation grace (Population.activeSinceMs,
-- activationGraceMs 3 s) plus F.hopMarginMs: { uid, age, unseen, bound }, and that limit. Hopping away from a shell that
-- young makes A-Life record it "lost" (shell_missing / shell_identity_mismatch) instead of putting it away cleanly: the
-- landing 35 tiles out woke NPCs there, the hop came 2-3 s later, and a resident and a trader were lost that way (triage
-- 2026-09-28). Population.tick only reaches 5 records every 500 ms, so an NPC just bound to a shell (Watchdog.bindings,
-- boundAtMs) may have no activeSinceMs entry yet: A-Life reads a missing entry as age 0 (ALifePopulation.lua:398), so an
-- active one counts as brand new (age 0, unseen; bound: ms since it came on screen) until the pass has reached it.
function F.youngestActive(nowMs)
    local P = ProjectALife and ProjectALife.Population
    local D = ProjectALife and ProjectALife.Watchdog
    local since = P and type(P.activeSinceMs) == "table" and P.activeSinceMs or {}
    local bindings = D and type(D.bindings) == "table" and D.bindings or {}
    local limit = (P and tonumber(P.activationGraceMs) or 3000) + F.hopMarginMs
    local now = tonumber(nowMs) or 0
    local young
    local function consider(uid, age, bound)
        if age >= 0 and age < limit and (young == nil or age < young.age) then young = { uid = uid, age = age, unseen = bound ~= nil or nil, bound = bound } end
    end
    for uid, at in pairs(since) do consider(uid, now - (tonumber(at) or 0)) end
    for uid, b in pairs(bindings) do
        if since[uid] == nil and type(b) == "table" then
            local r = W.record(uid)
            if r and r.lifecycle == "active" then
                local at = tonumber(b.boundAtMs)
                consider(uid, 0, at and math.max(0, now - at) or -1)
            end
        end
    end
    return young, limit
end

-- Where to land: the place itself, or approach tiles out from it towards where you are (or opts.from).
local function landingFor(ctx, tr)
    local t = tr.target
    if not tr.approach or tr.approach <= 0 then return { x = math.floor(t.x), y = math.floor(t.y), z = 0 } end
    local fx, fy = nil, nil
    if type(tr.from) == "table" then fx, fy = tr.from.x, tr.from.y else fx, fy = W.playerPos(ctx.player) end
    local dx, dy = (fx or t.x + 1) - t.x, (fy or t.y) - t.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 5 then dx, dy, len = 1, 0, 1 end
    return { x = math.floor(t.x + dx / len * tr.approach), y = math.floor(t.y + dy / len * tr.approach), z = 0 }
end

-- at: the step's elapsed time (pause-compensated by the runner), which every phase is timed by.
local function go(ctx, tr, at)
    tr.landing = landingFor(ctx, tr)
    local points = { tr.landing }
    for _, p in ipairs(tr.target.need or { { x = tr.target.x, y = tr.target.y, z = 0 } }) do points[#points + 1] = p end
    tr.points = points
    tr.phase, tr.phaseAt, tr.ticks, tr.retried, tr.hopped, tr.climbed = "load", at or 0, 0, false, false, false
    tr.landedAt, tr.holdAt, tr.heldMs, tr.hopNote, tr.sawYoung = nil, nil, nil, nil, nil
    W.teleport(ctx.player, tr.landing.x, tr.landing.y, 0)
end

local function arrived(tr)
    local out = string.format("%s: loaded in %.1f s", label(tr.target), (tr.loadedMs or 0) / 1000)
    if tr.approach then out = out .. string.format(", landed %d tiles out first", tr.approach) end
    if (tr.stowed or 0) > 0 then out = out .. ", " .. tr.stowed .. " test NPC(s) put away first" end
    if tr.sawYoung and (tr.heldMs or 0) >= 1000 then out = out .. string.format(", hopped in after %.1f s more (NPCs coming on screen out there)", tr.heldMs / 1000) end
    if tr.hopNote then out = out .. "; " .. tr.hopNote end
    if tr.tries > 1 then out = out .. " (try " .. tr.tries .. ")" end
    if tr.waitNote then return "WARN", out .. "; " .. tr.waitNote end
    return "PASS", out
end

local function travelCheck(ctx, step, tr, elapsed)
    local now, t = tonumber(elapsed) or 0, tr.target
    if tr.phase == "load" then
        local ok, missing = W.loaded(tr.points)
        local _, sq = J.call(ctx.player, "getCurrentSquare")
        if ok and sq ~= nil then
            tr.loadedMs = now - tr.phaseAt
            if tr.approach then
                local spot = W.outdoorTileNear(tr.landing.x, tr.landing.y, 10, { baseMargin = 0 })
                if spot and (spot.x ~= tr.landing.x or spot.y ~= tr.landing.y) then W.teleport(ctx.player, spot.x, spot.y, 0) tr.landing = spot end
            elseif (t.z or 0) > 0 then
                W.climb(ctx.player, t.x, t.y, t.z)
            end
            tr.phase, tr.phaseAt, tr.ticks, tr.landedAt = "settle", now, 0, now
            return nil
        end
        if not tr.retried and now - tr.phaseAt >= F.retryMs and #missing == #tr.points then
            tr.retried = true
            W.teleport(ctx.player, tr.landing.x + 1, tr.landing.y, 0)
            F.info(ctx, tostring(step.id) .. " - nothing loaded after " .. F.retryMs / 1000 .. " s: teleported again, one tile over")
        end
        if now - tr.phaseAt >= tr.loadMs then return "FAIL", label(t) .. ": never loaded " .. W.pointsText(missing) end
        return nil
    end
    if tr.phase == "settle" then
        tr.ticks = tr.ticks + 1
        if tr.ticks < F.settleTicks then return nil end
        tr.phase = "validate"
    end
    if tr.phase == "validate" then
        if type(t.validate) == "function" then
            local okV, good, why = pcall(t.validate, ctx, t)
            if not okV then good, why = false, "error: " .. tostring(good) end
            if not good then
                local okN, nxt = false, nil
                if type(t.next) == "function" then okN, nxt = pcall(t.next, ctx, why) end
                if okN and type(nxt) == "table" and tr.tries < F.maxTries then
                    tr.tries = tr.tries + 1
                    F.info(ctx, tostring(step.id) .. " - " .. label(t) .. " won't do (" .. tostring(why) .. "): trying " .. label(nxt))
                    tr.target = nxt
                    go(ctx, tr, now)
                    return nil
                end
                return "FAIL", label(t) .. ": " .. tostring(why)
            end
        end
        tr.phase, tr.phaseAt = "wait", now
    end
    if tr.phase == "wait" then
        if type(tr.waitFor) == "function" then
            local okW, done, detail = pcall(tr.waitFor, ctx, t)
            if not (okW and done == true) then
                if now - tr.phaseAt < F.waitMs then return nil end
                tr.waitNote = "waited " .. F.waitMs / 1000 .. " s: " .. tostring(okW and (detail or "not yet") or done)
                if tr.waitRequired then return "FAIL", label(t) .. ": " .. tr.waitNote end
            end
        end
        if tr.approach and not tr.hopped then
            -- not before NPCs woken by the landing are past A-Life's activation grace (and the landing itself is that old)
            local young, limit = F.youngestActive(J.nowMs())
            tr.holdAt = tr.holdAt or now
            if young ~= nil then tr.sawYoung = true end   -- (only then is the hold worth a note: the landing's own age holds it too)
            if (young ~= nil or now - (tr.landedAt or 0) < limit) and now - tr.holdAt < F.hopHoldMs then return nil end
            tr.heldMs = now - tr.holdAt
            if young ~= nil then
                local what = young.unseen and ("on screen " .. (young.bound >= 0 and (math.floor(young.bound) .. " ms") or "(since when unknown)")
                    .. " but not yet reached by A-Life's population pass") or ("on screen only " .. math.floor(young.age) .. " ms")
                tr.hopNote = "hopped with " .. tostring(young.uid) .. " " .. what .. " (held " .. F.hopHoldMs / 1000 .. " s)"
            end
            tr.hopped = true
            W.teleport(ctx.player, t.x, t.y, 0)
            tr.phase, tr.phaseAt, tr.ticks = "hop", now, 0
            return nil
        end
        return arrived(tr)
    end
    if tr.phase == "hop" then
        local ok = W.loaded({ { x = t.x, y = t.y, z = 0 } })
        local _, sq = J.call(ctx.player, "getCurrentSquare")
        if not (ok and sq ~= nil) then
            if now - tr.phaseAt >= tr.loadMs then return "FAIL", label(t) .. ": the last hop never loaded" end
            return nil
        end
        if (t.z or 0) > 0 and not tr.climbed then tr.climbed = true W.climb(ctx.player, t.x, t.y, t.z) end
        tr.ticks = tr.ticks + 1
        if tr.ticks < F.settleTicks then return nil end
        return arrived(tr)
    end
    return nil
end

-- A step that goes somewhere and waits until it's usable. opts: id, to(ctx) -> target | nil, why; approach (tiles);
-- waitFor(ctx, target) -> true | false, detail (60 s more: WARN, or FAIL with waitRequired); timeoutMs (load, per try);
-- sectionRequired; always; from(ctx) -> { x, y } (the side to land on with approach).
-- target: { x, y, z, label, need = { points that must load }, validate(ctx, target) -> ok, why, next(ctx, why) -> target,
-- approach, waitFor }. The player lands on the ground floor, then goes up to z once that floor has loaded.
function F.travel(opts)
    local step = { id = opts.id or "travel", sectionRequired = opts.sectionRequired, always = opts.always, skipIf = opts.skipIf,
        timeoutMs = (opts.timeoutMs or F.loadMs) * (F.maxTries + 1) + F.waitMs + 60000, opts = opts }   -- (opts: for the offline tests)
    step.start = function(ctx)
        local ok, target, why = pcall(opts.to, ctx)
        if not ok then target, why = nil, "error: " .. tostring(target) end
        if type(target) ~= "table" or tonumber(target.x) == nil then
            return opts.sectionRequired and "FAIL" or "SKIP", tostring(why or "nowhere to go")
        end
        F.saveOrigin(ctx)
        local tr = { target = target, tries = 1, loadMs = opts.timeoutMs or F.loadMs, approach = target.approach or opts.approach,
            waitFor = target.waitFor or opts.waitFor, waitRequired = opts.waitRequired }
        if type(opts.from) == "function" then local okF, from = pcall(opts.from, ctx) if okF then tr.from = from end end
        ctx.ft.travel = tr
        tr.stowed = F.stow(ctx, target)
        go(ctx, tr, 0)
    end
    step.check = function(ctx, elapsed) return travelCheck(ctx, step, ctx.ft.travel, elapsed) end
    step.onTimeout = function(ctx)
        local tr = ctx.ft.travel or {}
        return "stuck in phase " .. tostring(tr.phase) .. " going to " .. (tr.target and label(tr.target) or "?")
    end
    return step
end

-- ---------------------------------------------------------------- the test base
-- Every base named F.baseName (or just onlyId): its residents removed for good first (sent away, they'd stay in the
-- world as persistent strangers), then the base. Returns how many bases went.
function F.removeTestBases(player, onlyId)
    local B, R = J.BaseAreas, J.Residents
    if B == nil then return 0 end
    local ids = {}
    for id, base in pairs(B.data().bases) do
        if base.name == F.baseName and (onlyId == nil or id == onlyId) then ids[#ids + 1] = id end
    end
    local removed = 0
    for _, id in ipairs(ids) do
        local base = B.base(id)
        for _, record in ipairs(R and type(R.residents) == "function" and R.residents(id) or {}) do W.purge(record.uid) end
        if R and R.missions and type(R.missions.orphan) == "function" then pcall(R.missions.orphan, id) end
        local emptied = R and type(R.cleanupEmpty) == "function" and select(2, pcall(R.cleanupEmpty, base, "jimmy_fulltest")) == true
        if not emptied and base.siteId ~= nil then J.emit("residentsGone", { baseId = id }) end
        base.siteId = nil
        if B.remove(id, B.who(player)) then removed = removed + 1 end
    end
    return removed
end

function F.countTestBases()
    local n, B = 0, J.BaseAreas
    for _, base in pairs(B and B.data().bases or {}) do if base.name == F.baseName then n = n + 1 end end
    return n
end

-- The base a single station can attach to (kept from an earlier run), as ModData has it, or nil.
function F.savedBase()
    local data = F.data()
    local saved = type(data.base) == "table" and data.base or nil
    local B = J.BaseAreas
    local base = saved and B and B.base(saved.id) or nil
    if base == nil or base.name ~= F.baseName then return nil end
    return saved, base
end

-- Does this run keep the test base it finds? A station on the kept base (attach), and one station (or a resumed one)
-- that doesn't need the base: the base stays for the next station. A run that builds the base starts afresh.
function F.keepsBase(plan)
    if type(plan) ~= "table" then return false end
    if plan.attach then return true end
    if not plan.single or F.savedBase() == nil then return false end
    for _, id in ipairs(plan.ids or {}) do if id == "base" then return false end end
    return true
end

-- The kept base's people (a set of uids): its saved crew, its residents now, and every NPC undo entry that goes with
-- the base. A station that didn't attach has no ctx.ft.base to ask.
function F.keptCrew()
    local crew, data = {}, F.data()
    local saved, base = F.savedBase()
    for _, uid in ipairs(saved and type(saved.crew) == "table" and saved.crew or {}) do crew[uid] = true end
    local R = J.Residents
    for _, r in ipairs(base and R and type(R.residents) == "function" and R.residents(base.id) or {}) do crew[r.uid] = true end
    for _, e in ipairs(data.undo) do if e.kind == "npc" and e.base and e.uid ~= nil then crew[e.uid] = true end end
    return crew
end

-- ---------------------------------------------------------------- plan, build, run
F.retestStations = { "rest", "breach", "missions", "traders" }
F.retestKey = "ContextMenu_ALJ_FullTest_Retest"

-- opts: only = station id (keep the base, stay where you end up), resume = true (the stations not done yet),
-- stations = a list of station ids (just those, in that order, then the clean-up like a full run).
function F.plan(opts)
    opts = type(opts) == "table" and opts or {}
    local data = F.data()
    local plan = { ids = {}, keep = false, single = false, resume = false, attach = false }
    if opts.only ~= nil then
        if F.byId[opts.only] then plan.ids = { opts.only } end
        plan.keep, plan.single = true, true
    elseif opts.resume then
        plan.resume, plan.keep, plan.single = true, data.keep == true, data.keep == true
        for _, id in ipairs(type(data.plan) == "table" and data.plan or {}) do
            if F.byId[id] and F.byId[id].kind == nil and not data.stationsDone[id] then plan.ids[#plan.ids + 1] = id end
        end
    elseif type(opts.stations) == "table" then
        plan.listed = true
        local seen = {}
        for _, id in ipairs(opts.stations) do
            if F.byId[id] and F.byId[id].kind == nil and not seen[id] then plan.ids[#plan.ids + 1], seen[id] = id, true end
        end
    else
        for _, s in ipairs(F.normal()) do plan.ids[#plan.ids + 1] = s.id end
    end
    local needsBase, hasBase = false, false
    for _, id in ipairs(plan.ids) do
        if id == "base" then hasBase = true end
        if F.needs(F.byId[id], "base") then needsBase = true end
    end
    if needsBase and not hasBase then
        if F.savedBase() ~= nil then plan.attach = true elseif F.byId.base then plan.ids[#plan.ids + 1] = "base" end
    end
    -- A listed or resumed run keeps its list's order (the base, when added, first); every rank is different, so
    -- Kahlua's unstable sort can't swap any.
    if plan.listed or plan.resume then
        local rank = {}
        for i, id in ipairs(plan.ids) do rank[id] = id == "base" and 0 or i end
        table.sort(plan.ids, function(a, b) return rank[a] < rank[b] end)
    else
        table.sort(plan.ids, function(a, b) return F.byId[a].order < F.byId[b].order end)
    end
    return plan
end

function F.minutes(plan)
    local n = 0
    for _, s in ipairs(F.stations) do if s.kind ~= nil then n = n + s.minutes end end
    for _, id in ipairs(plan and plan.ids or {}) do n = n + (F.byId[id] and F.byId[id].minutes or 0) end
    if plan and plan.attach then n = n + 2 end
    return math.floor(n + 0.5)
end

-- Each station: an INFO "start" step (where you are, the halo note, player mode, zombies cleared), its steps, and
-- an always "tidy" step that undoes what it changed.
function F.stationStart(ctx, st, k, n)
    ctx.ft.station = st.id
    ctx.ft.times[st.id] = ctx.ft.times[st.id] or J.nowMs()
    if k > 0 then T.note(ctx.player, "IGUI_ALJ_FullTest_Station", st.nameKey, k, n) end
    if F.needs(st, "base") and (ctx.sectionFailed.base ~= nil or ctx.ft.base == nil) then
        ctx.sectionFailed[st.id] = "base"
        return "SKIP", "needs the test base, which isn't there (see the base steps)"
    end
    if st.kind ~= "first" then F.playerMode(ctx.player, st.player or "visible") end
    local x, y, z = W.playerPos(ctx.player)
    local cleared = (st.kind == nil and x) and W.clearZombies(x, y, F.clearRadius) or 0
    return "INFO", string.format("at %s%s%s", x and string.format("%d,%d,%d", math.floor(x), math.floor(y), z or 0) or "?", k > 0 and string.format(" (%d of %d)", k, n) or "",
        cleared > 0 and (", " .. cleared .. " zombie(s) cleared") or "")
end

function F.stationTidy(ctx, st)
    local done, failed = F.runUndo(ctx.player, function(e) return e.station == st.id and not e.final and not e.base end)
    if not ctx.abort and ctx.sectionFailed[st.id] ~= "base" then F.stationDone(ctx, st.id) end
    local cleared = ctx.ft and type(ctx.ft.cleared) == "table" and ctx.ft.cleared[st.id] or 0
    local extra = cleared > 0 and ("; " .. cleared .. " zombie(s) kept clear of the base during the station") or ""
    if #failed > 0 then return "WARN", "couldn't undo: " .. table.concat(failed, "; ") .. extra end
    return "PASS", (done == 0 and "nothing to undo" or (done .. " change(s) undone")) .. extra
end

local function sectioned(st, list)
    local out = {}
    for _, step in ipairs(type(list) == "table" and list or {}) do
        local s = F.use(step, { section = st.id })
        if st.kind == "last" then s.always = true end
        out[#out + 1] = s
    end
    return out
end

local function built(st, plan)
    local ok, list = pcall(st.build, F, plan)
    if ok then return sectioned(st, list) end
    return { { id = "build", section = st.id, start = function() return "FAIL", "couldn't build the station: " .. tostring(list) end } }
end

function F.build(plan)
    local steps = {}
    local function append(list) for _, s in ipairs(list) do steps[#steps + 1] = s end end
    local n = #plan.ids
    local pre, last = F.byId.preflight, F.byId.cleanup
    if pre then
        append({ { id = "start", section = pre.id, start = function(ctx) return F.stationStart(ctx, pre, 0, n) end } })
        append(built(pre, plan))
    end
    if plan.attach and type(F.attachSteps) == "function" then append(sectioned({ id = "base" }, F.attachSteps(F, plan))) end
    for k, id in ipairs(plan.ids) do
        local st = F.byId[id]
        append({ { id = "start", section = id, start = function(ctx) return F.stationStart(ctx, st, k, n) end } })
        -- (a station that uses the residents: the dead replaced first, and named - FullTestBase.lua)
        if st.residents and type(F.topUpSteps) == "function" then append(sectioned(st, F.topUpSteps(F, st))) end
        append(built(st, plan))
        append({ { id = "tidy", section = id, always = true, start = function(ctx) return F.stationTidy(ctx, st) end } })
    end
    if last then append(built(last, plan)) end
    steps[#steps + 1] = { id = "summary", section = last and last.id or "cleanup", always = true, start = function(ctx) return F.finishRun(ctx) end }
    return steps
end

function F.newState(plan, previous)
    return { station = "preflight", plan = plan, keep = plan.keep == true, single = plan.single == true, attach = plan.attach == true,
        resume = plan.resume == true, previous = previous, origin = F.data().origin, sites = { bases = {}, breach = {}, field = {}, far = {} }, spawned = {}, req = {}, m = {}, s = {},
        times = {}, capture = {}, scans = {}, minuteMs = F.minuteMs or W.minuteMs() }
end

function F.start(player, opts)
    opts = type(opts) == "table" and opts or {}
    local ok, why = F.allowed()
    if not ok then T.note(player, "IGUI_ALJ_FullTest_Refused", why) return false end
    if T.active ~= nil then T.note(player, "IGUI_ALJ_SelfTest_Busy") return false end
    local data = F.data()
    local plan = F.plan(opts)
    local steps = F.build(plan)
    local previous = { runId = data.runId, finished = data.finished, undo = #data.undo }
    if not plan.resume then
        if not F.keepsBase(plan) then data.stationsDone = {} end
        data.plan, data.keep = {}, plan.keep or nil
        for i, id in ipairs(plan.ids) do data.plan[i] = id end
    end
    data.runId, data.startedMs, data.finished = tostring(J.nowMs()), J.nowMs(), nil
    J.log(string.format("full test: starting %s (%s)%s", table.concat(plan.ids, ", "), plan.resume and "resumed" or (plan.single and "one station" or (plan.listed and "listed stations" or "all stations")),
        plan.attach and ", on the kept base" or ""))
    return T.start(player, nil, { steps = steps, fileName = F.fileName, startedKey = "IGUI_ALJ_FullTest_Started", doneKey = "IGUI_ALJ_FullTest_Done",
        flush = true, logPrefix = "full test: ", summary = F.summary, guard = F.guard, ctx = { fullTest = true, ft = F.newState(plan, previous) } })
end

function F.running() return T.active ~= nil and T.active.fullTest == true end

function F.stop(player)
    if not F.running() then return false end
    T.stop(player, "stopped from the menu")
    T.note(player, "IGUI_ALJ_FullTest_Stopping")
    return true
end

-- An unfinished run's next station (for "Resume"), or nil.
function F.resumeNext()
    if F.running() then return nil end
    local data = F.data()
    if data.runId == nil or data.finished == true or type(data.plan) ~= "table" then return nil end
    for _, id in ipairs(data.plan) do
        local st = F.byId[id]
        if st and st.kind == nil and not data.stationsDone[id] then return st end
    end
    return F.byId.cleanup
end

-- The run's last step: the run is over (a single station keeps its base and ModData for the next one).
function F.finishRun(ctx)
    local data = F.data()
    data.finished = true
    if not ctx.ft.keep then F.clearData(data.undo) end
    local n = 0
    for _ in pairs(data.stationsDone or {}) do n = n + 1 end
    return "INFO", ctx.ft.keep and ("the test base is kept for the next station (Full test: clean up removes it)")
        or ("run over" .. (#data.undo > 0 and ("; " .. #data.undo .. " change(s) couldn't be undone: try Full test: clean up") or ""))
end

-- Debug > Self-test > Full test: clean up (straight away, no teleport waits): every test NPC, door and window, base
-- and setting put back, and you back where the first run started.
function F.cleanup(player)
    if T.active ~= nil then T.note(player, "IGUI_ALJ_SelfTest_Busy") return false end
    local data = F.data()
    local npcs, openings = 0, 0
    for _, e in ipairs(data.undo) do
        if e.kind == "npc" then npcs = npcs + 1 elseif e.kind == "openings" then openings = openings + #(e.list or {}) end
    end
    local before = F.countTestBases()
    for uid in pairs(data.npcs) do if W.record(uid) ~= nil then W.purge(uid) end end
    local _, failed = F.runUndo(player, nil)   -- (god mode goes back as it was with its own entry)
    F.removeTestBases(player)
    local bases = before - F.countTestBases()
    local origin = data.origin
    if origin then W.teleport(player, origin.x, origin.y, origin.z) end
    F.clearData(#failed > 0 and data.undo or nil)
    J.log(string.format("full test: cleaned up %d base(s), %d NPC(s), %d door(s) and window(s)%s", bases, npcs, openings,
        #failed > 0 and ("; couldn't undo " .. table.concat(failed, "; ")) or ""))
    T.note(player, "IGUI_ALJ_FullTest_Cleaned", bases, npcs, openings)
    return true
end

-- ---------------------------------------------------------------- the report's summary
function F.summary(ctx)
    local order, by, failed, warned = {}, {}, {}, {}
    local total = { PASS = 0, FAIL = 0, WARN = 0, SKIP = 0, ms = 0 }
    for _, r in ipairs(ctx.results or {}) do
        local name = r.section or "-"
        local row = by[name]
        if row == nil then row = { PASS = 0, FAIL = 0, WARN = 0, SKIP = 0, ms = 0 } by[name] = row order[#order + 1] = name end
        if row[r.status] ~= nil then row[r.status], total[r.status] = row[r.status] + 1, total[r.status] + 1 end
        row.ms, total.ms = row.ms + (r.ms or 0), total.ms + (r.ms or 0)
        if r.status == "FAIL" then failed[#failed + 1] = name .. "/" .. tostring(r.id) end
        if r.status == "WARN" then warned[#warned + 1] = name .. "/" .. tostring(r.id) end
    end
    local function line(name, row)
        return string.format("%-12s %4d %4d %4d %4d %7s", name, row.PASS, row.FAIL, row.WARN, row.SKIP, F.fmtTime(row.ms))
    end
    local out = { "---- summary ----", string.format("%-12s %4s %4s %4s %4s %7s", "station", "PASS", "FAIL", "WARN", "SKIP", "time") }
    for _, name in ipairs(order) do out[#out + 1] = line(name, by[name]) end
    out[#out + 1] = line("total", total) .. ((ctx.pausedMs or 0) > 0 and ("   (paused " .. F.fmtTime(ctx.pausedMs) .. ")") or "")
    if #failed > 0 then out[#out + 1] = "FAILED: " .. table.concat(failed, "; ") end
    if #warned > 0 then out[#out + 1] = "WARNED: " .. table.concat(warned, "; ") end
    local ft = type(ctx.ft) == "table" and ctx.ft or nil
    if ft and type(ft.deaths) == "table" then
        F.resolveDeaths(ctx, J.nowMs(), true)
        local dead = {}
        for _, d in ipairs(ft.deaths.list or {}) do dead[#dead + 1] = F.deathText(d) end
        for _, text in ipairs(ft.deaths.missing or {}) do dead[#dead + 1] = text end
        if #dead > 0 then out[#out + 1] = "DIED: " .. table.concat(dead, "; ") end
    end
    if ft and (ft.toppedUp or 0) > 0 then out[#out + 1] = "TOPPED UP: " .. ft.toppedUp .. " replacement resident(s) recruited (see each station's crew topped up line)" end
    return out
end

-- ---------------------------------------------------------------- undo kinds (Parts 2 and 3 add their own)
F.undoKinds.npc = function(e)
    local ok, why = W.purge(e.uid)
    return ok, why, not ok
end

F.undoKinds.openings = function(e, player)
    local ok, failed, unloaded = W.restoreOpenings(e.list, player)
    if ok then return true end
    if #unloaded > 0 then e.list = unloaded return false, table.concat(failed, "; "), true end
    return false, table.concat(failed, "; ")
end

F.undoKinds.post = function(e, player)
    local B = J.BaseAreas
    if B == nil or B.base(e.baseId) == nil then return true, "base gone" end
    local ok, why = B.removePost(e.baseId, e.x, e.y, B.who(player), e.z)
    if ok or why == "no_post" then return true end
    return false, why
end

F.undoKinds.sandbox = function(e)
    if type(SandboxVars) ~= "table" or type(SandboxVars.ALifeJimmy) ~= "table" then return false, "no sandbox options here" end
    SandboxVars.ALifeJimmy[e.key] = e.value
    return true
end

-- One of A-Life's own sandbox options (SandboxVars.ALife), put back as it was.
F.undoKinds.alifeSandbox = function(e)
    if type(SandboxVars) ~= "table" or type(SandboxVars.ALife) ~= "table" then return false, "no A-Life sandbox options here" end
    SandboxVars.ALife[e.key] = e.value
    return true
end

F.undoKinds.playerModData = function(e, player)
    local _, data = J.call(player, "getModData")
    if type(data) ~= "table" then return false, "no player data" end
    data[e.key] = e.value
    return true
end

F.undoKinds.bedsOverride = function(e, player)
    local R, B = J.Residents, J.BaseAreas
    if B == nil or B.base(e.baseId) == nil then return true, "base gone" end
    if R == nil or type(R.setBedsOverride) ~= "function" then return false, "residents aren't loaded" end
    return R.setBedsOverride(player, e.baseId, e.value) ~= nil
end

F.undoKinds.traders = function(e, player)
    local V = J.Traders and J.Traders.visits
    if V == nil or type(V.debug) ~= "table" or type(V.debug.purge) ~= "function" then return true, "no traders here" end
    local ok, err = pcall(V.debug.purge, player)
    return ok, err
end

F.undoKinds.traderBan = function(e)
    local stock = J.TraderStock
    if stock and type(stock.base) == "function" then
        local ok, b = pcall(stock.base, e.baseId)
        if ok and type(b) == "table" then b.bannedUntil, b.refugeesBannedUntil = nil, nil end
    end
    return true
end

F.undoKinds.routine = function(e, player)
    local S = J.Residents and J.Residents.schedule
    if S and type(S.control) == "function" then pcall(S.control, player, "stop", e.id) end
    return true
end

-- (the mission kind is FullTestTrips.lua's: a party out is brought home with its helper)

-- A zombie the test made (W.testZombies): the one made, if it's still in the world and still a zombie (the game reuses
-- zombie objects, and an A-Life NPC's shell is one: never removed); after a reload, the real zombies round where it was made.
F.undoKinds.zombie = function(e)
    local zombie = W.made[e.id]
    if zombie ~= nil then
        W.made[e.id] = nil
        local _, here = J.call(zombie, "isExistInTheWorld")
        local _, dead = J.call(zombie, "isDead")
        if here == true and dead ~= true and W.isShell(zombie) then return true, "reused as an NPC's shell: left alone" end
        if here == true and dead ~= true then
            J.call(zombie, "removeFromWorld")
            J.call(zombie, "removeFromSquare")
            return true, "removed"
        end
        return true, "already gone"
    end
    local n = W.clearZombies(e.x or 0, e.y or 0, e.r or W.zombieUndoRadius)
    return true, n .. " cleared round " .. W.pointsText({ e })
end

F.undoKinds.time = function(e)
    if type(getGameTime) ~= "function" or tonumber(e.hours) == nil then return false, "no clock" end
    local ok, gt = pcall(getGameTime)
    return (J.call(ok and gt or nil, "setTimeOfDay", e.hours))
end

F.undoKinds.speed = function(e) return F.setSpeed(e.value) end

F.undoKinds.godMode = function(e, player)
    F.playerMode(player, "restore", e)
    return true
end

F.undoKinds.base = function(e, player)
    local n = F.removeTestBases(player, e.id)
    return true, n .. " removed"
end

-- A-Life's own random encounters and scout-led raids, off for the run (preflight's quiet world): back as they were.
F.undoKinds.encounters = function(e)
    local director = ProjectALife and ProjectALife.EncounterDirector
    if director == nil or type(director.configure) ~= "function" then return true, "no encounter director here" end
    director.configure({ enabled = e.enabled ~= false })
    return true
end

F.undoKinds.raids = function(e)
    local raids = ProjectALife and ProjectALife.RaidDirector
    if raids == nil or type(raids.settings) ~= "table" then return true, "no raid director here" end
    raids.settings.enabled = e.enabled == true
    return true
end

-- Door and window markers a step set (DoorMarks): removed as an admin (already gone is fine).
F.undoKinds.doorMarks = function(e, player)
    local DM = J.DoorMarks
    if DM == nil or type(DM.apply) ~= "function" then return true, "markers aren't loaded" end
    DM.apply("remove", e.edges, nil, nil, { key = "fulltest", admin = true }, player)
    return true
end

J.on("actorDied", function(e) F.onDied(e) end)

return F
