-- Full test stations (part 3): life at the base.
--   routines  a daily routine made, its refusals, run now (a mission with the person picked), the keep-home rule, a clean-up
--             duty (off guard, first sent for a body) and its end in the News, pause and resume, and a run skipped once it's
--             too late (a synthetic clock: an alert keeps it waiting, then 6 h late it's skipped and the News says so).
--   stores    loot by kind into the Food / Medical / Materials stores, a gun delivery into the weapon store, the pantry
--             topping supplies up to its target and no further, nothing taken with you by the store, the faction window's
--             readings, a resident fetching a loadout (rounds from the Ammo store first), the faction window's base
--             card counting rounds put in the Ammo store and its person panel following the spare rounds on someone in
--             view (docs/schedule.md S13), a tool in a Weapons + Tools store never arms, training (a leader) and leader orders held back at home, medicine healing a stored
--             resident (after the loadout: see "arming"), and a resident's weapon still in hand after being put away
--             and coming back.
--   trade     gift worth on real items, a stranger's quote, standing still while you trade, "want to trade?", a gift
--             handed over, a trade (and what you traded isn't sold back), one weapon per trade, and buying from a trader.
-- The framework is Services/FullTest.lua; shared helpers FullTestMoves.lua. Every number is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
require "ProjectALifeJimmy/Services/FullTestBase"
require "ProjectALifeJimmy/Services/FullTestPaths"
require "ProjectALifeJimmy/Services/FullTestTrips"
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv, T = F.W, F.Mv, J.SelfTest

local Lf = F.life or {}
F.life = Lf
Lf.hours = { add = 3, notYours = 4, keep = 5, cleanup = 6, late = 7 }   -- routine hours: now + these (same kind and hour replaces)
Lf.dutyMs = 180000
Lf.fetchMs = 150000
Lf.leaderWatchMs = 20000
Lf.respawnMs = 180000
Lf.respawnAway = 38        -- step this far from a resident put away (A-Life won't bring an arrival back within 30)
Lf.stranger = { out = 15, gap = 3, quoteTries = 3, holdMs = 24000, quoteEveryMs = 8000, drift = 1, talkNear = 5 }
Lf.maxPay = 40             -- items a payment may take, at most
Lf.windowRounds = 7        -- rounds put in the Ammo store, and spare rounds put on a resident, for the faction window to count
Lf.windowMs = 90000        -- their machine's report (at most every 30 s) and the window's pulse (10 s), twice over

local function R() return J.Residents end
local function S(ctx) return Mv.state(ctx) end

-- ---------------------------------------------------------------- small pure pieces
-- A routine hour k hours after the clock's hour (J.mod: the game's % truncates).
function Lf.hourFrom(tod, k) return J.mod(math.floor(tonumber(tod) or 0) + (k or 0), 24) end

-- How many items worth unit each make up need (with a margin), or nil when max won't do.
function Lf.payFor(need, unit, max, margin)
    need, unit = tonumber(need) or 0, tonumber(unit) or 0
    if need <= 0 then return 1 end
    if unit <= 0 then return nil end
    local n = math.ceil(need * (margin or 1.2) / unit)
    if n > (max or Lf.maxPay) then return nil end
    return math.max(1, n)
end

-- What gift worth makes of real items (GiftWorth.kind and worth; 0.4.1 fixes): { fullType, kind, standing (nil: any), rounds }.
Lf.giftExpect = {
    { "Base.AlcoholWipes", "medical", 3 },   -- first aid, not drink
    { "Base.BeerEmpty", "other" },           -- empties are rubbish
    { "Base.Bullets9mmBox", "ammo", 12.5, 50 },
    { "Base.ShotgunShellsBox", "ammo", 6.25, 25 },
    { "Base.Whiskey", "vice", 2 },
    { "Base.Plank", "other" },               -- a swingable material isn't a weapon
    { "Base.Pistol", "gun", 8 },
}

-- ---------------------------------------------------------------- the base's stores
function Lf.tileBoxes(st)
    local stores = R() and R().stores
    if st == nil or stores == nil or type(stores.tileContainers) ~= "function" then return {} end
    return stores.tileContainers(st.x, st.y, st.z or 0) or {}
end

function Lf.tileCount(st, fullType)
    local n = 0
    for _, box in ipairs(Lf.tileBoxes(st)) do n = n + W.count(box, fullType) end
    return n
end

function Lf.store(ctx, kind) return ctx.ft.base and ctx.ft.base.stores and ctx.ft.base.stores[kind] or nil end

-- The test pistol's rounds in a store tile: loose, boxes and cartons, each by what it holds (GiftWorth.rounds). Counting
-- boxes alone missed the loose rounds an opened box leaves (a second run took those and read "none taken").
Lf.pistolAmmo = { "Base.Bullets9mm", "Base.Bullets9mmBox", "Base.Bullets9mmCarton" }
function Lf.pistolRounds(st)
    local GW, n = J.GiftWorth, 0
    for _, t in ipairs(Lf.pistolAmmo) do n = n + Lf.tileCount(st, t) * (GW and GW.rounds(t) or 1) end
    return n
end

function Lf.addTo(st, fullType, n)
    local box = Lf.tileBoxes(st)[1]
    return box and W.add(box, fullType, n) or 0
end

-- Take up to n of fullType out of a tile's containers. Returns how many went.
function Lf.takeFrom(st, fullType, n)
    local gone = 0
    for _, box in ipairs(Lf.tileBoxes(st)) do
        local _, items = J.call(box, "getItems")
        for _, item in ipairs(W.toTable(items)) do
            if gone >= (n or 1) then return gone end
            local _, t = J.call(item, "getFullType")
            if t == fullType and J.call(box, "Remove", item) then gone = gone + 1 end
        end
    end
    return gone
end

-- Residents other than the guard, on screen first: who a station uses.
function Lf.spare(ctx, skip)
    local out = {}
    skip = skip or {}
    for _, onScreen in ipairs({ true, false }) do
        for _, r in ipairs(F.residents(ctx)) do
            local m = type(r.memory) == "table" and r.memory or {}
            if r.uid ~= ctx.guard and not skip[r.uid] and m.jimmyMission == nil and (W.shell(r.uid) ~= nil) == onScreen then out[#out + 1] = r.uid end
        end
    end
    return out
end

-- ---------------------------------------------------------------- the player's own things
-- Items put into your inventory for a test go again with the tidy step (by id). Returns the item, or nil.
function Lf.give(ctx, fullType)
    local _, inventory = J.call(ctx.player, "getInventory")
    local ok, item = J.call(inventory, "AddItem", fullType)
    if not ok or item == nil then return nil end
    local _, id = J.call(item, "getID")
    Lf.forget(ctx, id)
    return item, id
end

-- An item that came to you in a test (a trade): removed with the tidy step too.
function Lf.forget(ctx, id)
    if id == nil then return end
    local s = S(ctx)
    if s.itemsEntry == nil then
        s.itemsEntry = F.undo(ctx, { kind = "playerItems", ids = {} })
    end
    s.itemsEntry.ids[#s.itemsEntry.ids + 1] = id
end

function Lf.idOf(item) local _, id = J.call(item, "getID") return id end

-- Your standing with a faction, put back by the tidy step (once per faction and station): a gift, a trade's surplus or a
-- hold-up changes it.
function Lf.keepStanding(ctx, factionId)
    local s, standing = S(ctx), J.StandingService
    if factionId == nil or standing == nil then return end
    s.kept = s.kept or {}
    if s.kept["f:" .. factionId] then return end
    s.kept["f:" .. factionId] = true
    local key = J.playerKey(ctx.player)
    F.undo(ctx, { kind = "standing", key = key, factionId = factionId, points = standing.points(key, factionId) or false })
end

-- How many of fullType something's own inventory holds (a resident's shell, the player).
function Lf.holding(character, fullType)
    local _, inventory = J.call(character, "getInventory")
    return inventory and W.count(inventory, fullType) or 0
end

-- Take one of fullType out of your inventory (something a test bought for you).
function Lf.drop(ctx, fullType)
    local _, inventory = J.call(ctx.player, "getInventory")
    local _, items = J.call(inventory, "getItems")
    for _, item in ipairs(W.toTable(items)) do
        local _, t = J.call(item, "getFullType")
        if t == fullType then
            J.call(ctx.player, "removeFromHands", item)
            return (J.call(inventory, "Remove", item))
        end
    end
    return false
end

-- ---------------------------------------------------------------- routines
local function routinesOff()
    if J.opt("Residents_Routines", true) ~= true then return "Residents_Routines is off" end
    return nil
end

local function Sch() return R().schedule end

local function routineOf(id) return id and Sch().data().list[id] or nil end

local function missionOf(id) return id and R().missions.data().list[id] or nil end

-- A late run, on a synthetic clock (the world clock is never touched): with an alert on at the base the routine waits
-- ("alert"); lateHours and a bit later it's skipped (News, metrics). The fake alert is set and removed here, so Sweep's
-- own tick never sees it. Returns { ok, waited, skipped, fired, last }.
function Lf.lateSkip(schedule, e, base, nowH, tod)
    local sweep = R() and R().sweep
    if type(sweep) ~= "table" or type(sweep.alerts) ~= "table" then return { ok = false, why = "no sweep alerts here" } end
    local old = sweep.alerts[base.id]
    local skipped0 = tonumber(schedule.metrics.skipped) or 0
    e.hour, e.lastSlot, e.lastFired, e.wait, e.paused, e.missionId = math.floor(tod), -1e9, nil, nil, nil, nil
    sweep.alerts[base.id] = { test = true }
    local ok1, r1 = pcall(schedule.tickOne, e, base, nowH, tod)
    local waited = e.wait
    local later = (tonumber(schedule.lateHours) or 6) + 0.1
    local ok2, r2 = pcall(schedule.tickOne, e, base, nowH + later, J.mod(tod + later, 24))
    sweep.alerts[base.id] = old
    return { ok = ok1 and ok2, why = not ok1 and tostring(r1) or (not ok2 and tostring(r2) or nil), waited = waited,
        skipped = (tonumber(schedule.metrics.skipped) or 0) - skipped0, fired = r1 == true or r2 == true, last = e.last and e.last.k }
end

-- Does the News of the base have key (among the latest n)?
function Lf.news(ctx, key, n)
    local N = R() and R().news
    for _, item in ipairs(N and N.recent({ ctx.base }, n or 40) or {}) do if item.k == key then return true end end
    return false
end

-- A body lying on open ground by one of the house's outside doors (else in the yard). Returns the spot, or nil.
function Lf.body(ctx)
    local D, P = R().bodies, F.paths
    local dump = D.dumpOf(ctx.base)
    local spot
    for _, d in ipairs(P and P.openings(ctx, "door", true) or {}) do
        local out = Mv.outsideOf(d, function(x, y, z) return W.outdoor(W.square(x, y, z)) end)
        if out and dump and W.dist(out.x, out.y, dump.x, dump.y) > 4 then spot = out break end
    end
    spot = spot or F.base.yardSpot(ctx, 2)
    if spot == nil or dump == nil then return nil end
    local sq = W.square(spot.x, spot.y, 0)
    if type(createRandomDeadBody) == "function" then pcall(createRandomDeadBody, sq, 5) end
    if D.bodyOn(sq) == nil then for _, z in ipairs(W.zombies(spot.x, spot.y, 0, 1)) do J.call(z, "Kill", nil) end end
    if D.bodyOn(sq) == nil then return nil end
    D.nextScan[ctx.base.id] = 0
    return spot
end

local function routinesSteps()
    local steps = {}

    steps[#steps + 1] = { id = "cast", sectionRequired = true, needs = "residents", skipIf = routinesOff, start = function(ctx)
        local s = F.trips.cast(ctx)
        if s.C == nil then return "FAIL", "the test base needs a resident besides the guard" end
        Mv.standAt(ctx, "E", 3)
        s.tod = J.timeOfDay() or 12
        W.snap(ctx, "routines", Sch().metrics)
        return "PASS", "routines for " .. Mv.name(s.C) .. " and " .. Mv.name(s.B) .. string.format(" (clock %.2f h)", s.tod)
    end }

    steps[#steps + 1] = { id = "add", needs = "residents", skipIf = routinesOff, start = function(ctx)
        local s = S(ctx)
        local e, why = Sch().add(ctx.player, { kind = "scavenge", hour = Lf.hourFrom(s.tod, Lf.hours.add), every = 1, party = 1, uid = s.C })
        if e == nil then return "FAIL", "refused: " .. tostring(why) end
        F.undo(ctx, { kind = "routine", id = e.id })
        s.e = e.id
        return "PASS", string.format("%s: scavenge at %s every day, party 1, %s picked", e.id, Sch().hourText(e.hour), Mv.name(s.C))
    end }

    -- A14: a uid that isn't anyone's resident, an hour of 25, a kind that doesn't exist.
    steps[#steps + 1] = { id = "refusals", needs = "residents", skipIf = routinesOff, start = function(ctx)
        local s = S(ctx)
        local tries = { { { kind = "scavenge", hour = 25, uid = s.C }, "hour" }, { { kind = "x", hour = 5, uid = s.C }, "kind" },
            { { kind = "patrol", hour = Lf.hourFrom(s.tod, Lf.hours.notYours), uid = "jimmy_fulltest_nobody" }, "not_resident" } }
        local wrong, fine = {}, {}
        for _, t in ipairs(tries) do
            local e, why = Sch().add(ctx.player, t[1])
            if e ~= nil then Sch().control(ctx.player, "stop", e.id) wrong[#wrong + 1] = t[2] .. " was allowed"
            elseif why ~= t[2] then wrong[#wrong + 1] = t[2] .. " refused as " .. tostring(why)
            else fine[#fine + 1] = why end
        end
        if #wrong > 0 then return "FAIL", table.concat(wrong, "; ") end
        return "PASS", "refused as they should be: " .. table.concat(fine, ", ")
    end }

    -- N7: Run now starts the mission with the person picked (then called back).
    steps[#steps + 1] = { id = "run now", needs = "residents", skipIf = routinesOff, start = function(ctx)
        local s = S(ctx)
        local ok, why, detail = Sch().control(ctx.player, "run", s.e)
        if not ok then
            if why == "alert" then return "SKIP", "a zombie alert is on at the base (routines wait for it)" end
            return "FAIL", "Run now refused: " .. tostring(why) .. (detail and (" (" .. tostring(detail) .. ")") or "")
        end
        local e = routineOf(s.e)
        local m = e and missionOf(e.missionId)
        if m == nil then return "FAIL", "it said it ran, but there's no mission (" .. tostring(e and e.missionId) .. ")" end
        F.undo(ctx, { kind = "mission", id = e.missionId })
        local member = false
        for _, uid in ipairs(m.members or {}) do if uid == s.C then member = true end end
        pcall(R().missions.recall, ctx.player, e.missionId)
        if not member then return "WARN", "a mission went (" .. e.missionId .. "), but without " .. Mv.name(s.C) .. " who was picked" end
        return "PASS", string.format("%s went scavenging at once (%s, the routine as its maker); called back", Mv.name(s.C), e.missionId)
    end }

    -- Never so many that fewer than Residents_RoutineKeepHome stay home.
    steps[#steps + 1] = { id = "keep home", needs = "residents", skipIf = routinesOff, start = function(ctx)
        local s = S(ctx)
        local home = 0
        for _, r in ipairs(F.residents(ctx)) do if type(r.memory) == "table" and r.memory.jimmyMission == nil then home = home + 1 end end
        local keep = math.max(0, math.floor(tonumber(J.opt("Residents_RoutineKeepHome", 2)) or 2))
        local allowed = math.max(0, home - keep)
        local e, why = Sch().add(ctx.player, { kind = "scavenge", hour = Lf.hourFrom(s.tod, Lf.hours.keep), every = 1, party = 4, uid = s.B })
        if e == nil then return "FAIL", "refused: " .. tostring(why) end
        F.undo(ctx, { kind = "routine", id = e.id })
        local ok, whyR = Sch().control(ctx.player, "run", e.id)
        if not ok then
            if whyR == "nobody_free" and allowed <= 0 then return "PASS", string.format("nobody sent: all %d at home must stay (keep home %d)", home, keep) end
            if whyR == "alert" then return "SKIP", "a zombie alert is on at the base" end
            return "FAIL", "Run now refused: " .. tostring(whyR) .. string.format(" (%d home, keep %d)", home, keep)
        end
        local m = missionOf(e.missionId)
        local n = m and #(m.members or {}) or 0
        if m then F.undo(ctx, { kind = "mission", id = e.missionId }) pcall(R().missions.recall, ctx.player, e.missionId) end
        Sch().control(ctx.player, "stop", e.id)
        local detail = string.format("party of 4 asked, %d went: %d at home, %d must stay", n, home, keep)
        if n < 1 or n > allowed then return "FAIL", detail end
        return "PASS", detail
    end }

    -- One resident off guard duty for a while: they're the first sent for a body (and it counts for the duty).
    steps[#steps + 1] = { id = "clean-up duty", needs = "residents", zombies = true, timeoutMs = Lf.dutyMs, timeoutStatus = "WARN",
        skipIf = function(ctx)
            local off = routinesOff()
            if off then return off end
            if J.opt("Residents_ClearBodies", true) ~= true then return "Residents_ClearBodies is off" end
        end,
        start = function(ctx)
            local s = S(ctx)
            local e, why = Sch().add(ctx.player, { kind = "cleanup", hour = Lf.hourFrom(s.tod, Lf.hours.cleanup), uid = s.B })
            if e == nil then return "FAIL", "refused: " .. tostring(why) end
            F.undo(ctx, { kind = "routine", id = e.id })
            s.duty = e.id
            local ok, whyR = Sch().control(ctx.player, "run", e.id)
            if not ok then return "FAIL", "Run now refused: " .. tostring(whyR) end
            local res = R().residentOf(W.record(s.B))
            if not (res and type(res.duty) == "table" and res.duty.kind == "cleanup") then
                local d = routineOf(e.id) and routineOf(e.id).duty
                if not (type(d) == "table" and d.uid ~= nil) then return "FAIL", "no clean-up duty written on anyone" end
                s.dutyUid = d.uid
            end
            s.dutyUid = s.dutyUid or s.B
            W.snap(ctx, "routines:bodies", R().bodies.metrics)
            s.dutyBody = Lf.body(ctx)
            if s.dutyBody == nil then return "WARN", Mv.name(s.dutyUid) .. " is on clean-up duty, but no body could be made to carry" end
        end,
        check = function(ctx)
            local s = S(ctx)
            local job = R().bodies.jobs[ctx.base.id]
            if job and job.uid == s.dutyUid then s.worked = true end
            local e = routineOf(s.duty)
            local moved = e and type(e.duty) == "table" and tonumber(e.duty.moved) or 0
            if (moved or 0) >= 1 then return "PASS", Mv.name(s.dutyUid) .. " (on clean-up duty) carried the body to the dump; the duty counts it" end
            if s.worked and W.delta(ctx, "routines:bodies", R().bodies.metrics, "moved") >= 1 then
                return "PASS", Mv.name(s.dutyUid) .. " (on clean-up duty) was sent for the body and it reached the dump"
            end
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            local job = R().bodies.jobs[ctx.base.id]
            return string.format("no body carried by %s in %d s (%s)", Mv.name(s.dutyUid), Lf.dutyMs / 1000,
                job and ("the job went to " .. Mv.name(job.uid) .. (job.uid == s.dutyUid and "" or ", not the one on duty")) or "no job")
        end }

    steps[#steps + 1] = { id = "duty ends", needs = "residents", timeoutMs = 10000, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).duty == nil or routineOf(S(ctx).duty) == nil then return "no clean-up duty" end end,
        start = function(ctx)
            local s = S(ctx)
            local ok, why = Sch().control(ctx.player, "stop", s.duty)
            if not ok then return "FAIL", "couldn't stop it: " .. tostring(why) end
        end,
        check = function(ctx)
            local s = S(ctx)
            local res = R().residentOf(W.record(s.dutyUid))
            local done = Lf.news(ctx, "IGUI_ALJ_Routine_NewsCleanupDone") or Lf.news(ctx, "IGUI_ALJ_Routine_NewsCleanupNone")
            if (res == nil or res.duty == nil) and done then return "PASS", Mv.name(s.dutyUid) .. " is back on guard duty and the News says how many bodies went" end
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            local res = R().residentOf(W.record(s.dutyUid))
            return "duty " .. ((res and res.duty) and "still on them" or "cleared") .. ", News line " .. ((Lf.news(ctx, "IGUI_ALJ_Routine_NewsCleanupDone")
                or Lf.news(ctx, "IGUI_ALJ_Routine_NewsCleanupNone")) and "there" or "missing")
        end }

    steps[#steps + 1] = { id = "pause and resume", needs = "residents", skipIf = routinesOff, start = function(ctx)
        local s = S(ctx)
        local e = routineOf(s.e)
        if e == nil then return "SKIP", "no routine" end
        local okP = Sch().control(ctx.player, "pause", s.e)
        local paused = routineOf(s.e) and routineOf(s.e).paused
        local okR = Sch().control(ctx.player, "resume", s.e)
        local after = routineOf(s.e) and routineOf(s.e).paused
        if okP and paused == "user" and okR and after == nil then return "PASS", "paused (by you), then resumed" end
        return "FAIL", string.format("pause %s (paused = %s), resume %s (paused = %s)", tostring(okP), tostring(paused), tostring(okR), tostring(after))
    end }

    -- A13: an alert keeps a due routine waiting; lateHours later it's skipped (News), never run late.
    steps[#steps + 1] = { id = "skipped when late", needs = "residents", skipIf = routinesOff, start = function(ctx)
        local s = S(ctx)
        local e, why = Sch().add(ctx.player, { kind = "scavenge", hour = Lf.hourFrom(s.tod, Lf.hours.late), every = 1, party = 1, uid = s.C })
        if e == nil then return "FAIL", "refused: " .. tostring(why) end
        F.undo(ctx, { kind = "routine", id = e.id })
        local tod = J.timeOfDay() or s.tod
        local r = Lf.lateSkip(Sch(), e, ctx.base, J.worldHours(), tod)
        Sch().control(ctx.player, "stop", e.id)
        if not r.ok then return "FAIL", "the routine tick failed: " .. tostring(r.why) end
        local news = Lf.news(ctx, "IGUI_ALJ_Routine_Skipped")
        local detail = string.format("waited for '%s', then skipped (+%d)%s%s", tostring(r.waited), r.skipped, r.fired and ", but it RAN" or "",
            news and ", News says so" or ", no News line")
        if r.waited == "alert" and r.skipped >= 1 and not r.fired and news then return "PASS", detail end
        return "FAIL", detail
    end }
    return steps
end

F.station{ id = "routines", nameKey = "IGUI_ALJ_FullTest_Station_Routines", order = 30, part = 3, needs = { "base" }, residents = true, minutes = 5, player = "visible",
    build = function() return routinesSteps() end }

-- ---------------------------------------------------------------- stores
local function Mg() return R().manage end

-- A resident (not skip) the weapons tick would arm before anyone else, with the best weapon in stock: put away (dormant,
-- not spawning), on no mission, with no loadout and no weapon at all, theirs or from us (Manage.tickWeapons,
-- Armory.armed). Their uid, or nil.
function Lf.armedFirst(ctx, skip)
    local armory = J.ArmoryService
    for _, r in ipairs(F.residents(ctx)) do
        local record = W.record(r.uid)
        local m = record and type(record.memory) == "table" and record.memory or nil
        local armed = m ~= nil and type(m.jimmyWeapon) == "table"
        if m ~= nil and not armed and armory and type(armory.armed) == "function" then armed = armory.armed(record) == true end
        if m and r.uid ~= skip and record.lifecycle == "dormant" and m.jimmyMission == nil and not armed then
            local res = R().residentOf(record)
            if res == nil or res.loadout == nil then return r.uid end
        end
    end
    return nil
end

-- The weapon a resident holds now (their shell's primary hand).
function Lf.inHand(uid)
    local _, item = J.call(W.shell(uid), "getPrimaryHandItem")
    local _, t = J.call(item, "getFullType")
    return t
end

local function storesSteps()
    local steps = {}

    steps[#steps + 1] = { id = "stand clear", sectionRequired = true, needs = "residents", start = function(ctx)
        local stores = R().stores
        if stores == nil then return "FAIL", "the residents' stores aren't loaded" end
        local spot = F.base.yardSpot(ctx, 5) or F.base.yardSpot(ctx, 4)
        if spot then W.teleport(ctx.player, spot.x, spot.y, 0) end
        F.undo(ctx, { kind = "supplies", baseId = ctx.base.id, value = tonumber(stores.data().supplies[ctx.base.id]) or 0 })
        local n = 0
        for _ in pairs(ctx.ft.base.stores or {}) do n = n + 1 end
        if n == 0 then return "FAIL", "the test base has no stores (see base/stores)" end
        return "INFO", "you stand in the yard" .. (spot and (" at " .. Mv.xyz(spot)) or " (no yard tile: stayed put)") .. ", 4+ tiles from every store; " .. n .. " store kinds"
    end }

    -- A3: a scavenging haul goes to the store of its kind (food, medical, materials).
    steps[#steps + 1] = { id = "loot by kind", needs = "residents", start = function(ctx)
        local base = ctx.base
        local items = { food = "Base.TinnedBeans", medical = "Base.Bandage", materials = "Base.Plank" }
        local before, missing = {}, {}
        for kind, t in pairs(items) do
            local st = Lf.store(ctx, kind)
            if st then before[kind] = Lf.tileCount(st, t) else missing[#missing + 1] = kind end
        end
        local old = base.lootDeliveries
        base.lootDeliveries = { items.food, items.medical, items.materials }
        local ok, n = pcall(Mg().deliverLoot, base)
        local left = base.lootDeliveries
        base.lootDeliveries = old
        if not ok then return "FAIL", "delivering failed: " .. tostring(n) end
        local wrong, fine = {}, {}
        for kind, t in pairs(items) do
            local st = Lf.store(ctx, kind)
            if st then
                local now = Lf.tileCount(st, t)
                if now >= (before[kind] or 0) + 1 then fine[#fine + 1] = kind else wrong[#wrong + 1] = string.format("%s: %s went elsewhere (%d -> %d)", kind, t, before[kind] or 0, now) end
            end
        end
        table.sort(fine)
        local detail = "into their stores: " .. (#fine > 0 and table.concat(fine, ", ") or "none") .. (left and (" (" .. #left .. " waiting)") or "")
        if #wrong > 0 then return "FAIL", table.concat(wrong, "; ") .. "; " .. detail end
        if #missing > 0 then return "WARN", detail .. "; no store for " .. table.concat(missing, ", ") end
        return "PASS", detail
    end }

    -- B11: a gun brought home goes into the weapon store (Missions.deliver, then the weapons tick).
    steps[#steps + 1] = { id = "gun delivery", needs = "residents", start = function(ctx)
        local st = Lf.store(ctx, "weapons")
        local site = R().site(ctx.base)
        if st == nil then return "SKIP", "no weapon store" end
        if site == nil then return "SKIP", "the base has no A-Life site (no residents?)" end
        local before = Lf.tileCount(st, "Base.Pistol")
        R().missions.deliver(ctx.base, "Base.Pistol")
        local ok, err = pcall(Mg().tickWeapons, ctx.base, site)
        if not ok then return "FAIL", "the weapons tick failed: " .. tostring(err) end
        local now = Lf.tileCount(st, "Base.Pistol")
        if now >= before + 1 and (ctx.base.deliveries == nil or #ctx.base.deliveries == 0) then
            Lf.takeFrom(st, "Base.Pistol", 1)
            return "PASS", string.format("the pistol went into the weapon store (%d -> %d; taken out again)", before, now)
        end
        return "FAIL", string.format("weapon store pistols %d -> %d, %d still waiting", before, now, #(ctx.base.deliveries or {}))
    end }

    -- C1: the Food store tops supplies up to the target and no further.
    steps[#steps + 1] = { id = "pantry", needs = "residents", start = function(ctx)
        local stores, st = R().stores, Lf.store(ctx, "food")
        if st == nil then return "SKIP", "no Food store" end
        local added = Lf.addTo(st, "Base.TinnedBeans", 20)
        if added < 20 then return "SKIP", "couldn't fill the Food store (" .. added .. " beans went in)" end
        local res = R().residents(ctx.base.id)
        stores.data().supplies[ctx.base.id] = 0
        local beans0 = Lf.tileCount(st, "Base.TinnedBeans")
        local okP, taken = pcall(stores.pantry, ctx.base, res, {})
        if not okP then return "FAIL", "the pantry failed: " .. tostring(taken) end
        local have = tonumber(stores.data().supplies[ctx.base.id]) or 0
        local target = stores.pantryTarget(res)
        local left = Lf.tileCount(st, "Base.TinnedBeans")
        local detail = string.format("supplies 0 -> %.1f (target %.1f for %d), %d of %d beans taken", have, target, #res, beans0 - left, beans0)
        if have < target then return "FAIL", detail .. ": short of the target" end
        if left <= 0 then return "FAIL", detail .. ": it emptied the store (should stop at the target)" end
        return "PASS", detail
    end }

    steps[#steps + 1] = { id = "nothing vanishes in front of you", needs = "residents", start = function(ctx)
        local stores, st = R().stores, Lf.store(ctx, "food")
        if st == nil then return "SKIP", "no Food store" end
        stores.data().supplies[ctx.base.id] = 0
        local okP, taken = pcall(stores.pantry, ctx.base, R().residents(ctx.base.id), { { x = st.x, y = st.y } })
        if not okP then return "FAIL", "the pantry failed: " .. tostring(taken) end
        if (tonumber(taken) or 0) == 0 then return "PASS", "with you by the Food store, nothing was taken from it" end
        return "FAIL", taken .. " item(s) taken from the Food store with you right there"
    end }

    steps[#steps + 1] = { id = "readings", needs = "residents", start = function(ctx)
        local stores = R().stores
        local ok, err = pcall(stores.readStores, ctx.base, J.worldHours())
        if not ok then return "FAIL", "counting failed: " .. tostring(err) end
        local rows = stores.readings(ctx.base)
        local K = J.StoreKinds
        local wrong, parts = {}, {}
        for _, row in ipairs(rows) do
            local mine = 0
            for _, tile in ipairs(J.BaseAreas.storesOf(ctx.base, row.k)) do
                for _, box in ipairs(Lf.tileBoxes(tile)) do
                    local _, items = J.call(box, "getItems")
                    for _, item in ipairs(W.toTable(items)) do if K.of(item) == row.k then mine = mine + 1 end end
                end
            end
            if row.k ~= "weapons" and row.n ~= nil and row.n ~= mine then wrong[#wrong + 1] = string.format("%s: window %d, containers %d", row.k, row.n, mine) end
            parts[#parts + 1] = row.k .. " " .. tostring(row.n)
        end
        if #rows == 0 then return "WARN", "no readings (no store tiles?)" end
        if #wrong > 0 then return "WARN", table.concat(wrong, "; ") end
        return "PASS", "the faction window's Stores line matches the containers: " .. table.concat(parts, ", ")
    end }

    -- PF-20: a loadout: the resident walks to the weapon store and swaps there (rounds from the Ammo store first).
    -- (Put-away residents with no loadout and no weapon are armed first by the weapons tick setLoadout runs, with the
    -- best gun in stock: the test pistol. So "medicine", which puts one away, comes after this.)
    steps[#steps + 1] = { id = "arming", needs = "residents", timeoutMs = Lf.fetchMs, timeoutStatus = "WARN",
        start = function(ctx)
            local s = S(ctx)
            local wst, ast = Lf.store(ctx, "weapons"), Lf.store(ctx, "ammo")
            if wst == nil then return "SKIP", "no weapon store" end
            s.armer = ctx.guard
            if s.armer == nil or W.shell(s.armer) == nil then return "SKIP", "the guard isn't on screen" end
            local first = Lf.armedFirst(ctx, s.armer)
            if first then return "SKIP", Mv.name(first) .. " is put away with no weapon: the weapons tick would arm them with the test pistol first" end
            if Lf.addTo(wst, "Base.Pistol", 1) < 1 then return "SKIP", "couldn't put a pistol in the weapon store" end
            if ast then Lf.addTo(ast, "Base.Bullets9mmBox", 1) end
            local rec = W.record(s.armer)
            local res = R().residentOf(rec)
            F.undo(ctx, { kind = "loadout", uid = s.armer, value = res and res.loadout or false })
            s.arm = { pistols = Lf.tileCount(wst, "Base.Pistol"), ammo = ast and Lf.pistolRounds(ast) or nil,
                weaponsAmmo = Lf.pistolRounds(wst), had = type(rec.memory.jimmyWeapon) == "table" and rec.memory.jimmyWeapon.fullType or nil,
                armory = (J.ArmoryService and R().site(ctx.base)) and tonumber(J.ArmoryService.of(R().site(ctx.base).id).ammo) or 0 }
            local ok, why = Mg().setLoadout(ctx.player, s.armer, "Base.Pistol")
            if not ok then return "FAIL", "the loadout was refused: " .. tostring(why) end
        end,
        check = function(ctx)
            local s = S(ctx)
            if Mg().fetching[s.armer] then s.arm.fetched = true end
            local rec = W.record(s.armer)
            local weapon = rec and type(rec.memory.jimmyWeapon) == "table" and rec.memory.jimmyWeapon.fullType or nil
            local shell = W.shell(s.armer)
            if weapon == "Base.Pistol" and Mg().fetching[s.armer] == nil and (Lf.inHand(s.armer) == "Base.Pistol" or Lf.holding(shell, "Base.Pistol") > 0) then
                local wst = Lf.store(ctx, "weapons")
                local pistols = Lf.tileCount(wst, "Base.Pistol")
                s.arm.done = true
                local detail = string.format("%s fetched the pistol and %s it (store pistols %d -> %d%s)", Mv.name(s.armer),
                    Lf.inHand(s.armer) == "Base.Pistol" and "holds" or "carries", s.arm.pistols, pistols,
                    s.arm.had and (", the old " .. s.arm.had .. " back in the store") or "")
                if pistols > s.arm.pistols - 1 and s.arm.had ~= "Base.Pistol" then return "WARN", detail .. ": the store didn't lose a pistol" end
                return "PASS", detail
            end
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            local wst = Lf.store(ctx, "weapons")
            local spot = wst and Mg().standSpot(wst)
            return string.format("%s%s in %d s; stand spot %s: %s", Mv.name(s.armer), s.arm and s.arm.fetched and " set off but never swapped" or " was never sent (tickFetch)",
                Lf.fetchMs / 1000, spot and Mv.xyz(spot) or "?", W.explain(s.armer))
        end }

    steps[#steps + 1] = { id = "rounds from the ammo store first", needs = "residents",
        skipIf = function(ctx) local a = S(ctx).arm if not (a and a.done) then return "nobody was armed" end if a.ammo == nil then return "no Ammo store" end end,
        start = function(ctx)
            local a = S(ctx).arm
            local ammo = Lf.pistolRounds(Lf.store(ctx, "ammo"))
            local weaponsAmmo = Lf.pistolRounds(Lf.store(ctx, "weapons"))
            local detail = string.format("Ammo store 9mm rounds %d -> %d, weapon store %d -> %d (armory had %d loose rounds)", a.ammo, ammo, a.weaponsAmmo, weaponsAmmo, a.armory)
            if ammo < a.ammo then return "PASS", detail end
            if (tonumber(a.armory) or 0) >= Mg().roundsPerGun and weaponsAmmo >= a.weaponsAmmo then
                return "SKIP", detail .. ": the armory's loose rounds (used first) covered the pistol"
            end
            if weaponsAmmo < a.weaponsAmmo then return "FAIL", detail .. ": rounds came from the weapon store first" end
            return "WARN", detail .. ": no rounds were taken from a store"
        end }

    -- S13 (docs/schedule.md §5.2): the faction window's base card counts rounds put in the Ammo store, and the person panel
    -- follows the rounds on someone in view within a pulse or two (their own machine's report, Residents/Kit.lua, then the
    -- window's pulse). The spare rounds added on their body are taken off again as the step ends (and by the tidy step).
    local function windowDone(ctx)
        local win = S(ctx).win
        local FW = J.FactionWindow
        if win ~= nil and win.entry ~= nil and (tonumber(win.entry.add) or 0) > 0 then
            if F.undoKinds.spareRounds(win.entry) then win.entry.add = 0 end
        end
        if FW ~= nil and FW.window ~= nil then
            pcall(function()
                FW.window:setVisible(false)
                FW.window:removeFromUIManager()
            end)
            FW.window = nil
        end
    end
    steps[#steps + 1] = { id = "window: rounds in the stores and on people", needs = "residents", timeoutMs = Lf.windowMs, timeoutStatus = "WARN",
        start = function(ctx)
            local s = S(ctx)
            local FW, FC, page, kit = J.FactionWindow, J.FactionCards, R().page, R().kit
            if FW == nil or FC == nil or page == nil or kit == nil then return "SKIP", "no faction window here" end
            local function row()
                local ok, report = pcall(page.report, ctx.player)
                if not ok or type(report) ~= "table" then return nil, nil, tostring(report) end
                for _, b in ipairs(report.bases) do if b.id == ctx.base.id then return b, report end end
                return nil, report, "the report has no row for the test base"
            end
            local before, _, why = row()
            if before == nil then return "FAIL", "no report: " .. tostring(why) end
            -- the card: loose rounds of the crew's first calibre into the Ammo store
            local ast = Lf.store(ctx, "ammo")
            local cal = type(before.ammo) == "table" and before.ammo[1] or nil
            local win = { cardOk = false }
            s.win = win
            if ast == nil then win.card = "no Ammo store: the card's count wasn't checked"
            elseif cal == nil then win.card = "nobody's gun takes rounds: the card has no calibre row to check"
            elseif cal.stores == nil then win.card = "the Ammo and Weapons stores aren't all counted yet: the card says ?"
            else
                local added = Lf.addTo(ast, cal.t, Lf.windowRounds)
                local after = row()
                local now = after and FC.calRow(after, cal.t) or nil
                Lf.takeFrom(ast, cal.t, added)
                local name = FC.itemName(cal.t, cal.name)
                if added < 1 then win.card = "couldn't put " .. name .. " in the Ammo store"
                elseif now == nil or now.stores ~= cal.stores + added then
                    return "FAIL", string.format("%d %s put in the Ammo store: the card's count went %s -> %s", added, name, tostring(cal.stores), tostring(now and now.stores))
                else
                    win.card, win.cardOk = string.format("the card's %s went %d -> %d with %d put in the Ammo store", name, cal.stores, now.stores, added), true
                end
            end
            -- the panel: someone on screen holding a gun; spare rounds added on their body
            local who, shell, body
            for _, r in ipairs(F.residents(ctx)) do
                local sh = W.shell(r.uid)
                local k = sh ~= nil and kit.read(sh) or nil
                if who == nil and k ~= nil and k.loaded ~= nil and k.inf ~= true then who, shell, body = r.uid, sh, k end
            end
            if who == nil then return "WARN", win.card .. "; nobody on screen holds a gun: the panel's rounds weren't checked" end
            local _, data = J.call(shell, "getModData")
            local _, item = J.call(shell, "getPrimaryHandItem")
            if type(data) ~= "table" then return "WARN", win.card .. "; " .. Mv.name(who) .. "'s body has no mod data" end
            local key = kit.reserveKey(data, item)
            win.entry = F.undo(ctx, { kind = "spareRounds", uid = who, key = key, add = Lf.windowRounds })
            data[key] = body.reserve + Lf.windowRounds
            win.uid, win.old, win.want, win.at = who, body.reserve, body.reserve + Lf.windowRounds, J.nowMs()
            -- the window on the People section with them picked (the pulse runs only there)
            local _, report = row()
            if report == nil then windowDone(ctx) return "FAIL", "no report to show" end
            FW.filter.base, FW.filter.who = nil, "all"
            local okShow, err = pcall(FW.show, report)
            if not okShow then windowDone(ctx) return "FAIL", "the faction window didn't open: " .. tostring(err) end
            pcall(FW.showSection, "people")
            local at = FW.rowOf(who)
            if at == nil then windowDone(ctx) return "FAIL", Mv.name(who) .. " isn't in the People list" end
            FW.list.selected = at
            FW.showPerson()
        end,
        check = function(ctx)
            local win = S(ctx).win
            local FW = J.FactionWindow
            local at = FW.rowOf(win.uid)
            local p = at and FW.list.items[at].item or nil
            local k = p and type(p.kit) == "table" and p.kit or nil
            win.seen = k and string.format("%s loaded + %s in reserve (%s)", tostring(k.loaded), tostring(k.reserve), tostring(k.src)) or "no kit in their row"
            if k == nil or k.src ~= "live" or k.reserve ~= win.want then return nil end
            local shown = false
            for _, line in ipairs(type(FW.sheetTexts) == "function" and FW.sheetTexts() or {}) do
                if string.find(tostring(line), tostring(win.want), 1, true) then shown = true end
            end
            if FW.list.selected == at and not shown then return nil end   -- (the row has it: the sheet follows in the same pulse)
            windowDone(ctx)
            local detail = string.format("%s; %s's sheet followed %d spare rounds added on their body (%d -> %d) in %d s", win.card, Mv.name(win.uid),
                Lf.windowRounds, win.old, win.want, math.floor((J.nowMs() - win.at) / 1000))
            return win.cardOk and "PASS" or "WARN", detail
        end,
        onTimeout = function(ctx)
            local win = S(ctx).win
            local rec = W.record(win.uid)
            local stored = rec and type(rec.memory) == "table" and rec.memory.jimmyKit or nil
            windowDone(ctx)
            return string.format("%s; %s's sheet still says %s after %d s, with %d spare rounds on their body; their record's report: %s", win.card, Mv.name(win.uid),
                tostring(win.seen), Lf.windowMs / 1000, win.want,
                type(stored) == "table" and string.format("%s + %s at world hour %.2f", tostring(stored.loaded), tostring(stored.reserve), tonumber(stored.h) or -1) or "none")
        end }

    -- B4: a tool in a store that's Weapons and Tools both is never armed with (a bat still is).
    steps[#steps + 1] = { id = "tools never arm", needs = "residents", start = function(ctx)
        local B, wst = J.BaseAreas, Lf.store(ctx, "weapons")
        if wst == nil then return "SKIP", "no weapon store" end
        local entry = B.storeAt(ctx.base, wst.x, wst.y, wst.z)
        local already = entry and type(entry.kinds) == "table" and entry.kinds.tools == true
        if not already then
            local ok, why = B.setStore(ctx.base.id, wst.x, wst.y, wst.z, "tools", true, B.who(ctx.player))
            if not ok then return "SKIP", "couldn't mark the weapon store as Tools too: " .. tostring(why) end
            F.undo(ctx, { kind = "storeKind", baseId = ctx.base.id, x = wst.x, y = wst.y, z = wst.z or 0, store = "tools" })
        end
        local axe, bat = Lf.addTo(wst, "Base.Axe", 1), Lf.addTo(wst, "Base.BaseballBat", 1)
        if axe < 1 or bat < 1 then return "SKIP", "couldn't put an axe and a bat in the store" end
        local list = Mg().containers(ctx.base)
        local stock = list and Mg().stock(list) or { weapons = {} }
        local hasAxe, hasBat = false, false
        for _, w in ipairs(stock.weapons) do
            if w.t == "Base.Axe" then hasAxe = true elseif w.t == "Base.BaseballBat" then hasBat = true end
        end
        Lf.takeFrom(wst, "Base.Axe", 1)
        Lf.takeFrom(wst, "Base.BaseballBat", 1)
        if list == nil then return "SKIP", "the weapon store isn't loaded" end
        if hasBat and not hasAxe then return "PASS", "in a Weapons + Tools store the bat can arm the crew and the axe can't" end
        return "FAIL", string.format("bat %s, axe %s in what the crew can be armed with", hasBat and "listed" or "missing", hasAxe and "LISTED" or "not listed")
    end }

    -- R13 and B9: training (a leader, with a supply or three), finished at once; at home a leader's orders are held back.
    steps[#steps + 1] = { id = "training", needs = "residents", start = function(ctx)
        local s, stores = S(ctx), R().stores
        local D = Lf.spare(ctx, { [s.medicated or ""] = true })[1] or s.medicated
        if D == nil then return "SKIP", "no resident to train" end
        local rec = W.record(D)
        if rec == nil then return "SKIP", "no record" end
        if rec.memory.conduct == "leader" then return "SKIP", Mv.name(D) .. " is a leader already" end
        for _, field in ipairs({ "conduct", "moduleOverrides", "jimmyTraining" }) do
            local v = rec.memory[field]
            F.undo(ctx, { kind = "memoryField", uid = D, field = field, value = v ~= nil and Mv.copy(v) or false })
        end
        stores.addSupplies(ctx.base.id, Mg().trainCost + 1)
        local ok, why = Mg().train(ctx.player, D, "leader")
        if not ok then return "FAIL", "training refused: " .. tostring(why) end
        local n = Mg().finishNow(ctx.player, ctx.base.id)
        local fresh = W.record(D)
        local m = fresh and fresh.memory or {}
        s.leader = D
        local overrides = type(m.moduleOverrides) == "table" and m.moduleOverrides or {}
        if m.conduct == "leader" and overrides.leader == "on" and m.jimmyTraining == nil then
            return "PASS", string.format("%s trained as a leader (%d finished), the leader module switched on", Mv.name(D), n)
        end
        return "FAIL", string.format("conduct %s, leader module %s, training %s", tostring(m.conduct), tostring(overrides.leader), m.jimmyTraining and "still on" or "gone")
    end }

    steps[#steps + 1] = { id = "leader held back", needs = "residents", timeoutMs = Lf.leaderWatchMs,
        skipIf = function(ctx) if S(ctx).leader == nil then return "no leader was trained" end end,
        start = function(ctx) Mv.snapMoves(ctx, "leader") S(ctx).leaderOrders = {} end,
        check = function() return nil end,
        sample = function(ctx)
            local s = S(ctx)
            for _, r in ipairs(F.residents(ctx)) do
                local o = W.orderOf(r.uid)
                if type(o) == "table" and o.source == "leader" then s.leaderOrders[r.uid] = true end
            end
        end,
        report = function(ctx)
            local s = S(ctx)
            local held = 0
            for _ in pairs(s.leaderOrders) do held = held + 1 end
            local released = Mv.movesDelta(ctx, "leader").leaderReleased
            if held > 0 then return "WARN", held .. " resident(s) got a leader's order at home over 20 s (released " .. released .. ")" end
            return "PASS", "no leader orders on residents at home over 20 s" .. (released > 0 and (" (" .. released .. " cleared by the mover)") or "")
        end }

    -- A22: medicine heals a resident who's put away (put away, hurt and treated in one go: A-Life would bring them back).
    -- After arming (see there); the trip out and back for "armed after respawn" brings them back on screen.
    steps[#steps + 1] = { id = "medicine", needs = "residents", start = function(ctx)
        local s, stores, st = S(ctx), R().stores, Lf.store(ctx, "medical")
        if st == nil then return "SKIP", "no Medical store" end
        local D = Lf.spare(ctx, { [s.leader or ""] = true })[1] or Lf.spare(ctx)[1]
        if D == nil then return "SKIP", "no resident to spare" end
        if Lf.addTo(st, "Base.Bandage", 2) < 2 then return "SKIP", "couldn't put bandages in the Medical store" end
        local bandages0 = Lf.tileCount(st, "Base.Bandage")
        local away, why = W.putAway(D, "jimmy_fulltest")
        if not away then return "SKIP", "couldn't put " .. Mv.name(D) .. " away: " .. tostring(why) end
        local reg = ProjectALife.ActorRegistry
        local rec = reg.read(D)
        local state = rec and type(rec.memory) == "table" and rec.memory.shellState or nil
        if rec == nil or rec.lifecycle ~= "dormant" or type(state) ~= "table" then return "SKIP", Mv.name(D) .. " didn't go dormant with a saved state" end
        local max = tonumber(state.maximumHealth) or 100
        local half = max / 2
        if reg.update(D, rec.revision, function(r) r.memory.shellState.health = half end) == nil then return "SKIP", "couldn't hurt " .. Mv.name(D) .. " (record busy)" end
        local okM, healed = pcall(stores.medicate, ctx.base, R().residents(ctx.base.id), {})
        if not okM then return "FAIL", "medicine failed: " .. tostring(healed) end
        local fresh = reg.read(D)
        local health = fresh and tonumber(fresh.memory.shellState.health) or 0
        local used = bandages0 - Lf.tileCount(st, "Base.Bandage")
        s.medicated = D
        local detail = string.format("%s put away at %.0f of %.0f health: healed %d, now %.0f, %d bandage(s) used", Mv.name(D), half, max, tonumber(healed) or 0, health, used)
        if (tonumber(healed) or 0) >= 1 and health > half and used >= 1 then return "PASS", detail end
        return "FAIL", detail
    end }

    -- armed_guards: put away and back, they still hold the weapon they were given.
    steps[#steps + 1] = { id = "armed after respawn", needs = "armed_guards", timeoutMs = Lf.respawnMs, timeoutStatus = "WARN",
        skipIf = function(ctx) local a = S(ctx).arm if not (a and a.done) then return "nobody was armed" end end,
        start = function(ctx)
            local s = S(ctx)
            local x, y = W.pos(s.armer)
            if x == nil then return "SKIP", "couldn't find " .. Mv.name(s.armer) end
            local away, why = W.putAway(s.armer, "jimmy_fulltest")
            if not away then return "SKIP", "couldn't put " .. Mv.name(s.armer) .. " away: " .. tostring(why) end
            W.snap(ctx, "armed", J.ArmedGuards and J.ArmedGuards.metrics)
            local cx, cy = F.Sites.centre(ctx.rect)
            if W.dist(x, y, cx, cy) < 3 then cx = x - 3 end   -- (at the middle of the house: step off east)
            local back = Mv.behind({ x = x, y = y }, { x = cx, y = cy }, Lf.respawnAway)
            local spot = W.outdoorTileNear(back.x, back.y, 8, { allowBase = true })
            if spot == nil then return "SKIP", "no open ground " .. Lf.respawnAway .. " tiles from them" end
            W.teleport(ctx.player, spot.x, spot.y, 0)
            s.respawnFrom = { x = x, y = y }
        end,
        check = function(ctx)
            local s = S(ctx)
            if W.shell(s.armer) == nil then return nil end
            local rec = W.record(s.armer)
            local want = rec and type(rec.memory.jimmyWeapon) == "table" and rec.memory.jimmyWeapon.fullType or nil
            local held = Lf.inHand(s.armer)
            local armed = W.delta(ctx, "armed", J.ArmedGuards and J.ArmedGuards.metrics, "armed")
            s.backAt = s.backAt or J.nowMs()
            if held == want then return "PASS", string.format("%s came back holding the %s (armed +%d)", Mv.name(s.armer), tostring(want), armed) end
            if J.nowMs() - s.backAt < 5000 then return nil end
            if held == nil and want and Lf.holding(W.shell(s.armer), want) > 0 then
                return "PASS", string.format("%s came back carrying the %s (armed +%d)", Mv.name(s.armer), tostring(want), armed)
            end
            return "FAIL", string.format("%s came back holding %s, should be %s (armed +%d)", Mv.name(s.armer), tostring(held), tostring(want), armed)
        end,
        onTimeout = function(ctx) local s = S(ctx) return Mv.name(s.armer) .. " didn't come back on screen: " .. W.explain(s.armer) end }

    local back = F.trips.toBase("back to base")
    back.skipIf = function(ctx) if S(ctx).respawnFrom == nil then return "you never left the base" end end
    steps[#steps + 1] = back
    return steps
end

F.station{ id = "stores", nameKey = "IGUI_ALJ_FullTest_Station_Stores", order = 35, part = 3, needs = { "base" }, residents = true, minutes = 7, player = "visible",
    build = function() return storesSteps() end }

-- ---------------------------------------------------------------- trade
local function H() return J.HandGifts end

-- A listener for a talk choice aimed at this NPC (A-Life's addressee would pick whoever you face, else the nearest).
function Lf.listener(record, shell, distance)
    return { record = record, shell = shell, distance = tonumber(distance) or 3, inCone = true }
end

-- A quote, asked up to tries times (record positions can lag: "far"). Returns the quote.
function Lf.quote(ctx, uid)
    local q
    for _ = 1, Lf.stranger.quoteTries do
        local ok, got = pcall(H().quote, ctx.player, uid)
        q = ok and got or { ok = false, why = tostring(got) }
        if q.ok then return q end
    end
    return q
end

-- The cheapest of their things: entry, value.
function Lf.cheapest(theirs)
    local best
    for _, e in ipairs(theirs or {}) do
        if tonumber(e.value) and tonumber(e.value) > 0 and (best == nil or e.value < best.value) then best = e end
    end
    return best
end

-- Pay for need with the item type worth most to them (worth(item) -> value; 0: they won't take it). Adds the items to
-- your inventory (removed again by the tidy step) and returns their ids and what they come to, or nil, why.
-- (no weapons: one weapon changes hands per trade, the rest would stay with you and the payment fall short)
Lf.payTypes = { "Base.TinnedBeans", "Base.Bandage", "Base.Bullets9mmBox", "Base.Nails", "Base.CigarettePack", "Base.Whiskey" }
function Lf.pay(ctx, need, worth, first)
    if type(instanceItem) ~= "function" then return nil, "no item factory here" end
    local bestType, bestValue
    for _, t in ipairs(Lf.payTypes) do
        local ok, item = pcall(instanceItem, t)
        local value = ok and item ~= nil and tonumber(worth(item)) or 0
        if value > 0 and (bestValue == nil or value > bestValue) then bestType, bestValue = t, value end
    end
    local ids, total, firstId = {}, 0, nil
    if first then
        local item, id = Lf.give(ctx, first)
        if item then ids[#ids + 1], firstId = id, id total = total + (tonumber(worth(item)) or 0) end
    end
    if total >= (tonumber(need) or 0) * 1.2 then return ids, total, firstId end
    if bestType == nil then return nil, "they want nothing of what the test can offer" end
    local n = Lf.payFor((tonumber(need) or 0) * 1.2 - total, bestValue, Lf.maxPay, 1)
    if n == nil then return nil, string.format("it would take more than %d %s", Lf.maxPay, bestType) end
    for _ = 1, n do
        local item, id = Lf.give(ctx, bestType)
        if item then ids[#ids + 1] = id total = total + bestValue end
    end
    return ids, total, firstId
end

-- Is an item (by id) in your inventory?
function Lf.carrying(ctx, id)
    local _, inventory = J.call(ctx.player, "getInventory")
    local ok, item = J.call(inventory, "getItemWithIDRecursiv", id)
    if not ok or item == nil then ok, item = J.call(inventory, "getItemWithID", id) end
    return ok and item ~= nil, item
end

-- Is this NPC in a fight now (A-Life's combat state, or its talk's own test)? A few words on who with, or nil.
-- (A-Life's own NPCs fight each other by faction: the 2026-09-28 14:16 run's escapee was set on by a deputies' support
-- squad, and combat comes before a talk hold.)
function Lf.fightOf(uid)
    local st = W.stateOf(uid)
    local talk = ProjectALife and ProjectALife.Talk
    local record = W.record(uid)
    local fighting = type(st) == "table" and st.kind == "combat"
    if not fighting and talk and type(talk.inCombat) == "function" and record then
        local ok, yes = pcall(talk.inCombat, record)
        fighting = ok and yes == true
    end
    if not fighting then return nil end
    local threat = type(st) == "table" and st.threat or nil
    local _, data = J.call(threat, "getModData")
    if type(data) == "table" and data.ProjectALifeUID then return "with " .. Mv.name(data.ProjectALifeUID) end
    if J.isa(threat, "IsoPlayer") then return "with a player" end
    return threat ~= nil and "with a zombie" or "in combat"
end

function Lf.strangerArgs(ctx)
    for _, side in ipairs({ "E", "W", "S", "N" }) do
        local x, y = Mv.sidePoint(Mv.grounds(ctx), side, Lf.stranger.out)
        local spot = Mv.spawnSpot(x, y, 6)
        if spot then return { mode = "patrol", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false } end
    end
    return nil, "no open ground " .. Lf.stranger.out .. " tiles outside the grounds"
end

local function tradeSteps()
    local steps = {}

    -- F14 / F15: what gift worth makes of real items.
    steps[#steps + 1] = { id = "gift worth", needs = "hand_gifts", start = function()
        local Wg = J.GiftWorth
        if Wg == nil or type(instanceItem) ~= "function" then return "SKIP", "no item factory here" end
        local wrong, n = {}, 0
        for _, e in ipairs(Lf.giftExpect) do
            local ok, item = pcall(instanceItem, e[1])
            if ok and item ~= nil then
                n = n + 1
                local kind, _, standing, rounds = Wg.worth(item)
                if kind ~= e[2] then wrong[#wrong + 1] = e[1] .. " is " .. tostring(kind) .. " (want " .. e[2] .. ")"
                elseif e[3] and math.abs((tonumber(standing) or 0) - e[3]) > 0.01 then wrong[#wrong + 1] = e[1] .. " worth " .. tostring(standing) .. " (want " .. e[3] .. ")"
                elseif e[4] and tonumber(rounds) ~= e[4] then wrong[#wrong + 1] = e[1] .. " has " .. tostring(rounds) .. " rounds (want " .. e[4] .. ")" end
            end
        end
        local okA, apple = pcall(instanceItem, "Base.Apple")
        local rotten = "not tried"
        if okA and apple ~= nil then
            J.call(apple, "setAge", 1000)
            local _, isRotten = J.call(apple, "isRotten")
            if isRotten == true then
                local _, _, standing = Wg.worth(apple)
                rotten = (tonumber(standing) or 0) == 0 and "worthless" or ("worth " .. tostring(standing))
                if (tonumber(standing) or 0) ~= 0 then wrong[#wrong + 1] = "a rotten apple is " .. rotten end
            else rotten = "wouldn't rot" end
        end
        if n == 0 then return "SKIP", "couldn't make the test items" end
        if #wrong > 0 then return "FAIL", table.concat(wrong, "; ") end
        return "PASS", n .. " items valued as they should be; a rotten apple " .. rotten
    end }

    -- A stranger just outside the grounds: you walk up and ask what they'd trade.
    steps[#steps + 1] = Mv.npcStep{ id = "stranger", key = "stranger", friendly = true, needs = "hand_gifts", watchMs = 15000,
        args = function(ctx) return Lf.strangerArgs(ctx) end,
        ready = function(ctx, s, uid)
            local x, y = W.pos(uid)
            local spot = x and W.outdoorTileNear(math.floor(x) + Lf.stranger.gap, math.floor(y), 3, { allowBase = true })
            if spot == nil then return "SKIP", "no open tile beside the stranger" end
            W.teleport(ctx.player, spot.x, spot.y, 0)
            s.stranger = uid
        end,
        watch = function(ctx, s, uid, t)
            if t < 1500 then return nil end
            local q = Lf.quote(ctx, uid)
            s.q = q
            if not q.ok then
                if t > 8000 then return "FAIL", "no quote from " .. Mv.name(uid) .. ": " .. tostring(q.why) end
                return nil
            end
            local detail = string.format("%s (%s): standing %s, %d of their things on offer, markup %s", Mv.name(uid), tostring(q.faction), tostring(q.label),
                #(q.theirs or {}), tostring(q.markup))
            if q.label == nil then return "FAIL", detail .. ": no standing label" end
            if #(q.theirs or {}) == 0 then return "WARN", detail .. (q.theirsUnloaded and " (not loaded here)" or " (they carry nothing to trade)") end
            return "PASS", detail
        end,
        onTimeout = function(ctx, s) return "no quote: " .. tostring(s.q and s.q.why) end }

    -- N3: asked every 8 s (as the Trade window does), they stand still and face you.
    steps[#steps + 1] = { id = "stands still", needs = "hand_gifts", timeoutMs = Lf.stranger.holdMs + 4000, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).stranger == nil or W.shell(S(ctx).stranger) == nil then return "no stranger on screen" end end,
        start = function(ctx) S(ctx).nextQuote = 0 end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            if elapsed >= s.nextQuote then pcall(H().quote, ctx.player, s.stranger) s.nextQuote = elapsed + Lf.stranger.quoteEveryMs end
            local x, y = W.pos(s.stranger)
            Mv.track(s, "still", x, y, elapsed)
            if s.fought == nil then
                s.fought = Lf.fightOf(s.stranger)
                if s.fought then   -- (how far they'd gone before it: a fight after a real break in the hold mustn't hide it)
                    s.movedBeforeFight = 0
                    local t = s.trail and s.trail.still or {}
                    for _, p in ipairs(t) do s.movedBeforeFight = math.max(s.movedBeforeFight, W.dist(p.x, p.y, t[1].x, t[1].y)) end
                end
            end
            local drift = Mv.drift(s, "still", Lf.stranger.holdMs, elapsed)
            if drift ~= nil then
                if drift < Lf.stranger.drift then return "PASS", string.format("%s moved %.1f tiles in %d s of trading", Mv.name(s.stranger), drift, Lf.stranger.holdMs / 1000) end
                if s.fought and (s.movedBeforeFight or 0) < Lf.stranger.drift then   -- (the Trade window doesn't hold anyone in a fight: the quote says busy)
                    return "SKIP", string.format("%s got into a fight (%s) and moved %.1f tiles: A-Life's combat comes before a talk hold, so this says nothing about trading",
                        Mv.name(s.stranger), s.fought, drift)
                end
                return "WARN", string.format("%s moved %.1f tiles while you traded%s", Mv.name(s.stranger), drift,
                    s.fought and string.format(" (%.1f of them before a fight %s)", s.movedBeforeFight or 0, s.fought) or "")
            end
        end,
        onTimeout = function(ctx) return "never watched long enough: " .. W.explain(S(ctx).stranger) end }

    -- N2 and B12: "Want to trade?" in conversation opens the Trade window (the window itself is swapped for a recorder).
    steps[#steps + 1] = { id = "ask to trade", needs = "hand_gifts",
        skipIf = function(ctx) if S(ctx).stranger == nil then return "no stranger" end end,
        start = function(ctx)
            local s = S(ctx)
            local talk = ProjectALife and ProjectALife.Talk
            local window = J.GiftWindow
            if talk == nil or type(talk.respond) ~= "function" then return "SKIP", "A-Life's Talk.respond isn't here" end
            if type(window) ~= "table" then return "SKIP", "no Trade window here" end
            local got = {}
            local x, y = W.pos(s.stranger)
            local px, py = W.playerPos(ctx.player)
            -- Walk up first, as you would: the conversation window offers its choices only within 6 tiles (A-Life's
            -- Talk.choose). The 14:16 run asked a stranger a fight had taken 10 tiles off, past the trade's reach.
            if x and px and W.dist(x, y, px, py) > Lf.stranger.talkNear then
                local spot = W.outdoorTileNear(math.floor(x) + Lf.stranger.gap, math.floor(y), 3, { allowBase = true })
                if spot then W.teleport(ctx.player, spot.x, spot.y, 0) px, py = W.playerPos(ctx.player) end
            end
            local real = window.receive
            window.receive = function(command, data) got[#got + 1] = { command = command, data = data } end
            local listener = Lf.listener(W.record(s.stranger), W.shell(s.stranger), (x and px) and W.dist(x, y, px, py) or 3)
            local ok, said = pcall(talk.respond, ctx.player, listener, "", J.nowMs(), "ASK_TRADE")
            window.receive = real
            if not ok then return "FAIL", "Talk.respond failed: " .. tostring(said) end
            for _, g in ipairs(got) do
                if g.command == "tradeOpen" and type(g.data) == "table" and g.data.uid == s.stranger then
                    return "PASS", "\"Want to trade?\" opens the Trade window with " .. Mv.name(s.stranger) .. (said and (" (they said: " .. tostring(said) .. ")") or "")
                end
            end
            local okC, allowed, why = pcall(H().check, ctx.player, W.record(s.stranger))
            local fight = Lf.fightOf(s.stranger)
            return "WARN", "no tradeOpen for " .. Mv.name(s.stranger) .. " (" .. #got .. " window message(s); answered " .. tostring(said)
                .. "; the trade check says " .. (okC and (allowed and "yes" or tostring(why)) or "?") .. (fight and ("; in a fight " .. fight) or "")
                .. (x and px and string.format(", %.1f tiles away", W.dist(x, y, px, py)) or "") .. ")"
        end }

    -- B11: a gift from your inventory (the Give window's way): they take it, you gain standing.
    steps[#steps + 1] = { id = "gift given", needs = "hand_gifts",
        skipIf = function(ctx) if S(ctx).stranger == nil or W.record(S(ctx).stranger) == nil then return "no stranger" end end,
        start = function(ctx)
            local s = S(ctx)
            local item = Lf.give(ctx, "Base.Bandage")
            if item == nil then return "SKIP", "couldn't make a bandage" end
            local record = W.record(s.stranger)
            Lf.keepStanding(ctx, record.factionId)
            local given0 = H().metrics.given
            local ok, n, points = pcall(H().giveItems, ctx.player, record, { item }, H().stanceOf(record, ctx.player))
            if not ok then return "FAIL", "giving failed: " .. tostring(n) end
            local gone = not Lf.carrying(ctx, Lf.idOf(item))
            local detail = string.format("%d given, %+.1f standing (the daily cap may hold it to 0), the bandage %s your inventory", tonumber(n) or 0,
                tonumber(points) or 0, gone and "left" or "is STILL IN")
            if (tonumber(n) or 0) >= 1 and H().metrics.given > given0 and gone then return "PASS", detail end
            return "FAIL", detail
        end }

    -- A trade: their cheapest thing for over their price (a box of nails among it: not food, so they keep it).
    steps[#steps + 1] = { id = "execute", needs = "hand_gifts",
        skipIf = function(ctx) if S(ctx).stranger == nil or W.record(S(ctx).stranger) == nil then return "no stranger" end end,
        start = function(ctx)
            local s = S(ctx)
            local q = Lf.quote(ctx, s.stranger)
            if not q.ok then return "SKIP", "no quote: " .. tostring(q.why) end
            if q.tradeRefused then return "SKIP", "they won't trade with you (" .. tostring(q.tradeRefused) .. ")" end
            local theirs = Lf.cheapest(q.theirs)
            if theirs == nil then return "SKIP", "they carry nothing worth trading" end
            local Wg = J.GiftWorth
            local need = theirs.value * (tonumber(q.markup) or 1)
            local ids, total, nails = Lf.pay(ctx, need, function(item) return Wg.tradeValue(item, q.wants) end, "Base.Nails")
            if ids == nil then return "SKIP", "couldn't make up a payment: " .. tostring(total) end
            Lf.keepStanding(ctx, W.record(s.stranger).factionId)
            local trades0 = J.Trade.metrics.trades
            local ok, result = pcall(J.Trade.execute, ctx.player, W.record(s.stranger), ids, { theirs.id })
            if not ok then return "FAIL", "the trade failed: " .. tostring(result) end
            if not result.ok then return "FAIL", string.format("refused: %s (offered %.1f, they need %.1f)", tostring(result.why), tonumber(result.offer) or total, tonumber(result.need) or need) end
            Lf.forget(ctx, theirs.id)
            s.nails = nails
            local have = Lf.carrying(ctx, theirs.id)
            local detail = string.format("%d of yours (worth %.1f to them) for their %s (asking %.1f at x%.2f)", result.gave or 0, total, tostring(theirs.name), theirs.value, tonumber(q.markup) or 1)
            if J.Trade.metrics.trades == trades0 + 1 and have then return "PASS", detail end
            return "FAIL", detail .. (have and "" or ": their item isn't in your inventory")
        end }

    -- F16: what you traded them isn't offered back.
    steps[#steps + 1] = { id = "no buy-back", needs = "hand_gifts",
        skipIf = function(ctx) if S(ctx).nails == nil then return "no trade happened" end end,
        start = function(ctx)
            local s = S(ctx)
            local q = Lf.quote(ctx, s.stranger)
            if not q.ok then return "SKIP", "no quote: " .. tostring(q.why) end
            for _, e in ipairs(q.theirs or {}) do
                if tostring(e.id) == tostring(s.nails) then return "FAIL", "the nails you traded them are on offer again (buy-back)" end
            end
            return "PASS", "the nails you traded them aren't offered back (" .. #(q.theirs or {}) .. " things on offer)"
        end }

    steps[#steps + 1] = { id = "one weapon per trade", needs = "hand_gifts", start = function()
        if type(instanceItem) ~= "function" then return "SKIP", "no item factory here" end
        local okP, pistol = pcall(instanceItem, "Base.Pistol")
        local okB, bat = pcall(instanceItem, "Base.BaseballBat")
        local okN, nails = pcall(instanceItem, "Base.Nails")
        if not (okP and okB and okN and pistol and bat and nails) then return "SKIP", "couldn't make the test items" end
        local out, kept = H().oneWeapon({ bat, nails, pistol })
        local weapons, gun = 0, false
        for _, item in ipairs(out) do
            if item == pistol then weapons, gun = weapons + 1, true elseif item == bat then weapons = weapons + 1 end
        end
        if #out == 2 and weapons == 1 and gun and kept == 1 then return "PASS", "a pistol and a bat offered: the pistol goes, the bat stays with you" end
        return "FAIL", string.format("%d item(s) go, %d weapon(s) among them (the pistol %s), %d kept", #out, weapons, gun and "yes" or "no", kept)
    end }

    -- N1: buying from a visiting trader.
    steps[#steps + 1] = { id = "trader side", needs = "traders", start = function(ctx)
        local s = S(ctx)
        local V = J.Traders and J.Traders.visits
        if V == nil then return "SKIP", "the traders' server part isn't loaded" end
        F.undo(ctx, { kind = "traders" })
        pcall(V.debug.purge, ctx.player)
        Mv.standAt(ctx, "E", 3)
        local sides = F.trips.sides(ctx)
        if #sides == 0 then return "SKIP", "no side of the base has room for a visit" end
        s.open = sides[1].side
        return "INFO", "the visit comes from the " .. s.open
    end }

    steps[#steps + 1] = F.trips.arriveStep("trader arrives", 1, function(ctx, s) return s.open end,
        { skipIf = function(ctx) if S(ctx).open == nil then return "no side for a visit" end end })

    steps[#steps + 1] = { id = "trader buy", needs = "traders",
        skipIf = function(ctx) local s = S(ctx) if s.visit == nil or s.visit.phase ~= "waiting" then return "no trader waiting" end end,
        start = function(ctx)
            local s = S(ctx)
            local visit = s.visit
            local lead = visit.members[1] and visit.members[1].uid
            local x, y = W.pos(lead)
            if x == nil or W.shell(lead) == nil then return "SKIP", "the trader isn't on screen" end
            local spot = W.outdoorTileNear(math.floor(x) + Lf.stranger.gap, math.floor(y), 3, { allowBase = true })
            if spot then W.teleport(ctx.player, spot.x, spot.y, 0) end
            local q = Lf.quote(ctx, lead)
            if not q.ok then return "SKIP", "no quote from the trader: " .. tostring(q.why) end
            if not q.isTrader then return "FAIL", "the quote doesn't know them as a trader" end
            if q.tradeRefused then return "SKIP", "they won't trade with you (" .. tostring(q.tradeRefused) .. ")" end
            local unit = Lf.cheapest(q.theirs)
            if unit == nil then return "SKIP", "nothing for sale" end
            local TT = J.TraderTrade
            local need = unit.value * (tonumber(q.markup) or 1)
            local ids, total = Lf.pay(ctx, need, function(item) return TT.worthTo(item, q.wants) end)
            if ids == nil then return "SKIP", "couldn't make up a payment: " .. tostring(total) end
            Lf.keepStanding(ctx, W.record(lead).factionId)
            local left0, trades0 = J.TraderStock.left(visit), tonumber(visit.trades) or 0
            local had = Lf.holding(ctx.player, unit.fullType)
            local ok, result = pcall(TT.execute, ctx.player, W.record(lead), visit, ids, { unit.id })
            if not ok then return "FAIL", "the trade failed: " .. tostring(result) end
            if not result.ok then return "FAIL", string.format("refused: %s (offered %.1f, they need %.1f)", tostring(result.why), tonumber(result.offer) or total, tonumber(result.need) or need) end
            local has = Lf.holding(ctx.player, unit.fullType)
            local left = J.TraderStock.left(visit)
            local detail = string.format("bought a %s for %d of yours (worth %.1f to them, asking %.1f x%.2f): goods %d -> %d, trades %d -> %d", tostring(unit.name),
                result.gave or 0, total, unit.value, tonumber(q.markup) or 1, left0, left, trades0, tonumber(visit.trades) or 0)
            pcall(J.Traders.visits.debug.purge, ctx.player)
            if has > had then Lf.drop(ctx, unit.fullType) end
            if left == left0 - 1 and (tonumber(visit.trades) or 0) == trades0 + 1 and has > had then return "PASS", detail end
            return "FAIL", detail
        end }

    steps[#steps + 1] = { id = "traders gone", needs = "traders", start = function(ctx)
        local V = J.Traders and J.Traders.visits
        if V then pcall(V.debug.purge, ctx.player) end
        return "INFO", "every test visit removed"
    end }
    return steps
end

F.station{ id = "trade", nameKey = "IGUI_ALJ_FullTest_Station_Trade", order = 58, part = 3, needs = { "base" }, minutes = 7, player = "visible",
    build = function() return tradeSteps() end }

-- ---------------------------------------------------------------- undo kinds (part 3, life)
F.undoKinds.supplies = function(e)
    local stores = J.Residents and J.Residents.stores
    if stores == nil or ModData == nil then return true, "no stores" end
    stores.data().supplies[e.baseId] = tonumber(e.value) or 0
    return true
end

F.undoKinds.storeKind = function(e, player)
    local B = J.BaseAreas
    if B == nil or B.base(e.baseId) == nil then return true, "base gone" end
    local ok, why = B.setStore(e.baseId, e.x, e.y, e.z or 0, e.store, false, B.who(player))
    return ok == true, why
end

F.undoKinds.loadout = function(e)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = reg and reg.read(e.uid)
    local res = record and J.Residents and J.Residents.residentOf(record)
    if res == nil then return true, "not a resident any more" end
    local ok = reg.update(e.uid, record.revision, function(r)
        r.memory.jimmyResident.loadout = type(e.value) == "string" and e.value or nil
    end) ~= nil
    return ok, ok and nil or "record busy", not ok
end

-- Spare rounds put on a resident's body for the faction window to count (the stores station): taken off again. Gone
-- from the screen, there's nothing to take off: A-Life saved what they had, and the test's rounds with it (a handful).
F.undoKinds.spareRounds = function(e)
    local add = tonumber(e.add) or 0
    if add <= 0 then return true end
    local _, data = J.call(W.shell(e.uid), "getModData")
    if type(data) ~= "table" then return true, "not on screen" end
    data[e.key] = math.max(0, (tonumber(data[e.key]) or 0) - add)
    return true
end

-- Items given to you for a test (and what came to you in trades): gone again, from your hands too.
F.undoKinds.playerItems = function(e, player)
    local _, inventory = J.call(player, "getInventory")
    if inventory == nil then return false, "no inventory" end
    for _, id in ipairs(e.ids or {}) do
        local ok, item = J.call(inventory, "getItemWithIDRecursiv", id)
        if not ok or item == nil then ok, item = J.call(inventory, "getItemWithID", id) end
        if ok and item ~= nil then
            J.call(player, "removeFromHands", item)
            local _, container = J.call(item, "getContainer")
            J.call(container or inventory, "Remove", item)
        end
    end
    return true
end

return Lf
