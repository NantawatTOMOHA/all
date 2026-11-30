-- Release check automation: a step's "Set it up" list run in order (RCA.runSetups: the helpers in
-- Services/ReleaseCheckSetups.lua, a slow one waited for), its "Run test" (RCA.runCheck), and "Run all automatic tests"
-- (RCA.runAll: every step RC.autoPlan lets run, its safe setups first, one after another).
-- A test (RCA.checks[id]) reads facts, then a verdict judges them:
--   ask     the server's facts it needs ("rc_*", server Services/ReleaseCheckServer.lua, asked through the self-test's
--           query: answered on the spot in single player)
--   gather  this machine's facts (RCA.gather: the NPC bodies it runs, your own body, the radio's last reply, options)
--   judge   RCA.judge[id](f, ctx) -> true (pass), false (fail), RC.NOT_SET_UP (what it needs isn't there: no verdict) or
--           nil (not yet), and what it saw (plain English, for the report). f = { s = { [question] = answer },
--           c = { [gather] = facts }, state = RCSu.state, hours }; ctx.elapsed, ctx.final (the last look, at the timeout:
--           the verdict must be given), ctx.samples (kept between looks), ctx.extendTo (a verdict may set it to look on
--           past the timeout, up to the test's longestMs).
-- A verdict's own fail after one of the step's setups couldn't stage its part (RCSu.unstaged) is NOT SET UP too
-- (RCA.settle): only a test whose setup did its part, or needed none, can fail. A hard fail (RCA.hard: the feature's part
-- isn't loaded, an error reading it), a verdict's error, a server error and no answer stay fails whatever the setups did.
-- It looks again every RCA.pollMs until a verdict or its timeout (RC.checks' timeoutMs). The verdicts are plain functions
-- on plain tables: the tests drive each with made-up facts.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseChecks"
require "ProjectALifeJimmy/Services/ReleaseCheckSetups"
require "ProjectALifeJimmy/Services/SelfTest"
local J = ProjectALifeJimmy

local RC, RCSu = J.ReleaseChecks, J.ReleaseCheckSetups

local RCA = J.ReleaseCheckAuto or {}
J.ReleaseCheckAuto = RCA

local NS = RC.NOT_SET_UP

-- A verdict's fail that no setup explains (what it tests isn't loaded, or reading it failed): RCA.settle leaves it a fail.
function RCA.hard(evidence) return false, evidence, true end

RCA.pollMs = 1000            -- a test looks again this often
RCA.answerGraceMs = 5000     -- a server answer still on its way at the timeout gets this long
RCA.settleMs = 3000          -- Run all: after a step's setups, this long before its test looks
RCA.nearTiles = 30           -- this machine's NPCs within this many tiles
RCA.newsHours = 1            -- an alarm's News line counts this long (game hours)
RCA.bedTiles = 1.5           -- lying this close to their bed's tile counts as in it
RCA.caffeineDrop = 10        -- tiredness down this much from the setup's counts as the caffeine working
RCA.followFar = 8            -- escort: a follower farther than this is falling behind ...
RCA.followFarShare = 0.2     -- ... in at most this share of the looks
RCA.followMoved = 20         -- ... while you walked at least this far
RCA.stallTiles = 2           -- a resident trader this close to the stall spot is at it
RCA.walkUpMs = 180000        -- door trader: after A-Life's visitors gave up loading, our walk-up party gets this long
RCA.approachTiles = 15       -- door trader: a party member this close to the base's grounds is coming up to the door
RCA.arriveMs = 120000        -- ... and a party still further out is watched this much longer (up to longestMs)
RCA.callTiles = 15           -- radio Come to me: a caller within this many tiles has arrived
RCA.lendTiles = 10           -- equip: someone within this many tiles
RCA.heardMs = 120000         -- radio status: a reply this recent counts
RCA.dayHours = { 7, 19 }     -- daytime for the stall and the night lights (A-Life's night kit lights 19-7)
RCA.sneakLooks = 3           -- at home: a stealth resident sneaking with nothing threatening this many looks running fails
RCA.edgeTiles = 3            -- base edge: a resident with nothing sending them out this far past the base's bounds ...
RCA.edgeLooks = 3            -- ... this many looks running fails (A-Life's own walks reach about 1.5 past them: R.boundsPad)
RCA.qmNear = 3               -- quartermaster: within this many tiles of the drop box nothing is sorted (Stores.lua's clearMargin)
RCA.lightLooks = 3           -- night lights: lit indoors or in bed this many looks running fails (NightLights acts once a second)
-- Options 0.7.1 added (the new_options step): sandbox names.
RCA.options071 = { "Residents_Flashlights", "AlifeFixes_NoZombiesInBase", "Residents_Beds", "Needs_Caffeine", "Residents_Talk",
    "AimCalm_Enabled" }

RCA.judge, RCA.gather = RCA.judge or {}, RCA.gather or {}

local function fmt(...) return string.format(...) end
local function names(list, max)
    local out = {}
    for i, v in ipairs(list) do
        if i > (max or 4) then out[#out + 1] = "..." break end
        out[#out + 1] = tostring(v)
    end
    return table.concat(out, ", ")
end
local function clock(hour)
    hour = tonumber(hour)
    if hour == nil then return "?" end
    return fmt("%02d:%02d", math.floor(hour), math.floor((hour - math.floor(hour)) * 60))
end
local function isDay(hour)
    hour = tonumber(hour)
    return hour ~= nil and hour >= RCA.dayHours[1] and hour < RCA.dayHours[2]
end

-- ---------------------------------------------------------------- verdicts (pure)
local V = RCA.judge

-- Every feature switched on is installed: none reports a missing hook or an error (here and on the server). Core tries a
-- missing hook again every game minute, so a problem fails only if it's still there at the end.
function V.features(f, ctx)
    local seen, bad, n = {}, {}, 0
    local function scan(status)
        for id, text in pairs(type(status) == "table" and status or {}) do
            if not seen[id] then seen[id] = true n = n + 1 end
            local t = tostring(text)
            if string.sub(t, 1, 7) == "missing" or string.sub(t, 1, 5) == "error" then bad[#bad + 1] = id .. ": " .. t end
        end
    end
    scan(f.s.rc_status and f.s.rc_status.status)
    scan(f.c.status)
    table.sort(bad)
    if #bad > 0 then
        local what = fmt("%d feature(s) not installed: %s", #bad, names(bad, 6))
        if ctx.final then return false, what end
        return nil, what
    end
    if n == 0 then return false, "no feature reported its install state" end
    return true, fmt("%d features on, every hook in place", n)
end

-- The nearest base you manage has grounds, a Main building and quarters (what From my house fills in).
function V.house_base(f)
    local s = f.s.rc_base or {}
    if type(s.base) ~= "table" then return NS, "no base you manage near you" end
    local r = s.base.roles or {}
    local missing = {}
    for _, role in ipairs({ "grounds", "main", "quarters" }) do if (r[role] or 0) == 0 then missing[#missing + 1] = role end end
    local what = fmt("base '%s': %d grounds, %d Main, %d quarters", tostring(s.base.name), r.grounds or 0, r.main or 0, r.quarters or 0)
    if #missing > 0 then return false, what .. " - no " .. table.concat(missing, ", ") end
    return true, what
end

-- A trader party at your nearest base is waiting at the door or inside, or coming up to it: one of them within
-- RCA.approachTiles of the base's grounds (A-Life's party walks from far off and only says "at the door" within a tile
-- and a half of its stand, which took longer than the test's look while the trader did come). A party still further
-- out keeps the test looking (RCA.arriveMs more, up to its longestMs).
function V.trader_visit(f, ctx)
    local s = f.s.rc_traders or {}
    if s.unavailable then return RCA.hard("the traders' server part isn't loaded") end
    local phases, far = {}, nil
    for _, v in ipairs(s.visits or {}) do
        local gap = tonumber(v.gap)
        phases[#phases + 1] = tostring(v.phase) .. (gap ~= nil and fmt(" (%.0f tiles out)", gap) or "")
        if v.phase == "waiting" or v.phase == "inside" then
            return true, fmt("%s (%s) %s%s", tostring(v.faction), tostring(v.archetype), tostring(v.phase), v.via == "alife" and ", at A-Life's door" or "")
        end
        if v.phase == "arriving" and gap ~= nil then
            if gap <= RCA.approachTiles then
                return true, fmt("%s (%s) coming up to the door, %.0f tiles from the base%s", tostring(v.faction), tostring(v.archetype), gap,
                    v.via == "alife" and " (A-Life's visit)" or "")
            end
            far = far == nil and gap or math.min(far, gap)
        end
    end
    if far ~= nil then
        ctx.extendTo = (f.now or 0) + RCA.arriveMs
        local detail = fmt("the visit is on its way, %.0f tiles from the base", far)
        if ctx.final then return false, detail end
        return nil, detail
    end
    local w = #phases == 0 and type(s.waiting) == "table" and s.waiting or nil
    if w ~= nil then
        local detail = fmt("A-Life visitors still loading (%s, asked %d times over %d s; ours walks up in %d s if it doesn't load)",
            tostring(w.why), tonumber(w.tries) or 0, tonumber(w.secs) or 0, tonumber(w.leftSecs) or 0)
        -- (looks on while the visit waits, and long enough for our walk-up after it: RC.checks' longestMs caps it)
        ctx.extendTo = (f.now or 0) + (tonumber(w.leftSecs) or 0) * 1000 + RCA.walkUpMs
        if ctx.final then return false, detail end
        return nil, detail
    end
    if s.hasBase == false then return NS, "no base of yours near you" end
    if ctx.final then return false, #phases > 0 and ("the visit is still " .. names(phases)) or "no trader visit at your nearest base" end
    return nil, #phases > 0 and ("visit " .. names(phases)) or "no visit yet"
end

-- The base alarm: raised for the people at home (memory.jimmyAlarmUntil ahead), a News line for it lately (wantKey),
-- and nobody it's raised for still lying asleep.
function RCA.alarmVerdict(f, ctx, wantKey)
    local s = f.s.rc_base or {}
    if type(s.base) ~= "table" then return NS, "no base you manage near you" end
    local alarmed, home, asleep = 0, 0, {}
    for _, r in ipairs(s.residents or {}) do
        if r.lifecycle == "active" and r.atBase then home = home + 1 end
        if r.alarmed then
            alarmed = alarmed + 1
            if r.pose == "asleep" then asleep[#asleep + 1] = r.name end
        end
    end
    local news = false
    for _, n in ipairs(s.news or {}) do
        if n.k == wantKey and (tonumber(s.hours) or 0) - (tonumber(n.h) or -99) <= RCA.newsHours then news = true end
    end
    local what = fmt("alarm up for %d of %d at home; News line: %s%s", alarmed, home, news and "yes" or "no",
        #asleep > 0 and ("; still lying asleep: " .. names(asleep)) or "")
    if alarmed > 0 and news and #asleep == 0 then return true, what end
    if ctx.final then return false, what end
    return nil, what
end
function V.alarm(f, ctx) return RCA.alarmVerdict(f, ctx, "IGUI_ALJ_News_Alarm") end
function V.radio_alarm(f, ctx) return RCA.alarmVerdict(f, ctx, "IGUI_ALJ_Radio_NewsAlarm") end

-- Sleep time: everyone in a sleep block who lies asleep lies on their own bed, and nobody's task says Asleep before they
-- lie down. The base alarm keeps everyone up by design: with it up for a sleeper and nobody lying down, the test waits,
-- and at the end it's NOT SET UP (the alarm is the setup's to clear: "calm"), not a fail of the beds. Each sleeper not
-- lying down is named with the day module's latest reason (sleepWhy: where this machine runs them).
function V.beds(f, ctx)
    local s = f.s.rc_base or {}
    if type(s.base) ~= "table" then return NS, "no base you manage near you" end
    local sleepers, lying, offBed, noBed, early, up, alarmed = 0, 0, {}, {}, {}, {}, {}
    for _, r in ipairs(s.residents or {}) do
        if r.lifecycle == "active" then
            if r.task == "IGUI_ALJ_Tasks_Sleeping" and r.pose ~= "asleep" then early[#early + 1] = r.name end
            if r.dayAct == "sleep" then
                sleepers = sleepers + 1
                if r.bed == nil then noBed[#noBed + 1] = r.name end
                if r.alarmed then alarmed[#alarmed + 1] = r.name end
                if r.pose ~= "asleep" then up[#up + 1] = tostring(r.name) .. (r.sleepWhy ~= nil and (" (" .. tostring(r.sleepWhy) .. ")") or "") end
                if r.pose == "asleep" then
                    lying = lying + 1
                    local b = r.bed
                    local onIt = b ~= nil and r.x ~= nil and math.sqrt((r.x - (b.x + 0.5)) ^ 2 + (r.y - (b.y + 0.5)) ^ 2) <= RCA.bedTiles + 0.5
                        and math.floor(tonumber(r.z) or 0) == math.floor(tonumber(b.z) or 0)
                    if b ~= nil and not onIt then offBed[#offBed + 1] = r.name end
                end
            end
        end
    end
    local what = fmt("%s: %d in their sleep time, %d lying asleep%s%s%s%s%s", clock(s.hour), sleepers, lying,
        #offBed > 0 and ("; asleep away from their bed: " .. names(offBed)) or "",
        #noBed > 0 and ("; no bed: " .. names(noBed)) or "",
        #early > 0 and ("; task says Asleep but not lying: " .. names(early)) or "",
        #alarmed > 0 and ("; the base alarm is up for " .. names(alarmed)) or "",
        #up > 0 and ("; not lying down: " .. table.concat(up, ", ")) or "")
    if #offBed > 0 then return false, what end
    if lying > 0 and #early == 0 then return true, what end
    if ctx.final then
        if lying == 0 and #alarmed > 0 then return NS, what .. " - nobody sleeps through the alarm" end
        return false, sleepers == 0 and (what .. " - nobody's sleep time has come") or what
    end
    return nil, what
end

-- Watched while you walk past: no resident near you turns on you.
function V.no_aim(f, ctx)
    local seen = ctx.samples
    seen.residents = seen.residents or {}
    for _, n in ipairs(f.c.shells or {}) do
        if n.resident then
            seen.residents[n.uid] = true
            if n.aimingAtMe then return false, n.name .. " turned on you (fighting with you as the target)" end
        end
    end
    local count = 0
    for _ in pairs(seen.residents) do count = count + 1 end
    if ctx.final then
        if count == 0 then return NS, "no resident near you while it watched" end
        return true, fmt("%d resident(s) near you for %d s: nobody turned on you", count, math.floor((ctx.elapsed or 0) / 1000))
    end
    return nil, fmt("%d resident(s) near you so far", count)
end

-- Watched in a fight: a guard on a post above the ground floor who has reached it never leaves its floor while strangers
-- are about.
function V.tower_guard(f, ctx)
    local s, near = f.s.rc_base or {}, f.s.rc_near or {}
    local sm = ctx.samples
    sm.up, sm.strangers = sm.up or {}, sm.strangers or 0
    local guards = 0
    for _, r in ipairs(s.residents or {}) do
        local t = r.target
        if r.hold and type(t) == "table" and (tonumber(t.z) or 0) > 0 and r.lifecycle == "active" then
            guards = guards + 1
            local onFloor = math.floor(tonumber(r.z) or 0) >= math.floor(tonumber(t.z) or 0)
            if onFloor then sm.up[r.uid] = r.name
            elseif sm.up[r.uid] and sm.strangers > 0 then
                return false, fmt("%s left the post's floor (%d) for floor %d with strangers about", tostring(r.name), math.floor(tonumber(t.z) or 0),
                    math.floor(tonumber(r.z) or 0))
            end
        end
    end
    local strangers = 0
    for _, n in ipairs(near.npcs or {}) do if not n.resident and not n.trader then strangers = strangers + 1 end end
    sm.strangers = math.max(sm.strangers, strangers)
    local upNames = {}
    for _, name in pairs(sm.up) do upNames[#upNames + 1] = name end
    table.sort(upNames)
    if ctx.final then
        if guards == 0 then return NS, "no resident pinned to a post above the ground floor" end
        if #upNames == 0 then return false, "the upstairs guard never reached the post's floor" end
        if sm.strangers == 0 then return false, "no strangers came near while it watched" end
        return true, fmt("%s held the upper floor with up to %d strangers about", names(upNames), sm.strangers)
    end
    return nil, fmt("%d upstairs guard(s), %d strangers near", guards, strangers)
end

-- Upper-post guards shooting down (Residents/TowerShot.lua): passes once this machine opened a line down for one (a
-- guard at a window or an open edge got their shot). Off where A-Life shoots between floors itself (1.5: its window rule or
-- FloorFire): no verdict, judge A-Life's own shots by eye.
-- At the end with none opened: a fail when lines were refused meanwhile (a guard tried and found no way out: see why),
-- else NOT SET UP (no upstairs guard tried a shot down while it watched).
function V.tower_shot(f, ctx)
    local t = f.c.tower_shot
    if type(t) ~= "table" or t.missing then return RCA.hard("the tower shot (Residents/TowerShot.lua) isn't loaded") end
    if t.mode == "alife" then
        return NS, "A-Life shoots between floors itself (" .. (t.rule == "floorFire" and "FloorFire" or "LineOfFire.windowOut")
            .. ", A-Life 1.5): the stopgap is off, judge the shots by eye"
    end
    local sm = ctx.samples
    if sm.opened == nil then sm.opened, sm.refused = tonumber(t.opened) or 0, tonumber(t.refused) or 0 end
    local opened = (tonumber(t.opened) or 0) - sm.opened
    local refused = (tonumber(t.refused) or 0) - sm.refused
    if opened > 0 then return true, fmt("%d line(s) down opened for upstairs guards (%d refused)", opened, refused) end
    if not ctx.final then return nil, fmt("waiting for a shot down (%d refused so far)", refused) end
    if t.mode ~= "on" then return RCA.hard("the tower shot's hook isn't in (A-Life's line of fire not loaded here?)") end
    if refused > 0 then return false, fmt("%d line(s) down refused, none opened (last: %s)", refused, tostring(t.lastWhy)) end
    return NS, "no upstairs guard tried a shot down while it watched: post one at a window and bring zombies 5+ tiles off below"
end

-- A follower's jog inside 8 tiles on A-Life 1.5 (Friendlies' F.dropCatchup): passes once this machine dropped A-Life's
-- catch-up walk for a run of ours (since 0.8.1 a run of yours: a walking leader's follower walks inside 10 tiles). On A-Life 1.4.6 (no followCatchup in its Movement) there is nothing to check: it says it
-- needs 1.5. At the end with none: NOT SET UP (nobody following ran inside 8 tiles while it watched).
function V.follow_jog15(f, ctx)
    local t = f.c.follow_jog15
    if type(t) ~= "table" or t.missing then return RCA.hard("Friendlies isn't loaded") end
    if t.has15 ~= true then return NS, "needs Project A-Life 1.5: this A-Life has no follow catch-up rule, so there's nothing to check" end
    local sm = ctx.samples
    if sm.dropped == nil then sm.dropped = tonumber(t.dropped) or 0 end
    local n = (tonumber(t.dropped) or 0) - sm.dropped
    if n > 0 then return true, fmt("A-Life's walk-inside-8-tiles catch-up dropped %d time(s) for a follower's run", n) end
    if not ctx.final then return nil, "waiting for a follower to run to you" end
    return NS, "nobody following you ran while it watched: run with someone following you"
end

-- The resident whose gun was emptied has rounds for it again: loaded, or as A-Life's spare rounds for its slot (where a
-- top-up from the stores puts them: Weapons.addReserve; A-Life loads the gun from them when it next needs to). Reading
-- the magazine alone failed a top-up that had worked.
function V.rearm(f, ctx)
    local dry = f.state.dry
    if type(dry) ~= "table" then return NS, "Set it up didn't empty a resident's gun" end
    local alarmed = false
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do if n.uid == dry.uid and n.alarmed then alarmed = true end end
    for _, n in ipairs(f.c.shells or {}) do
        if n.uid == dry.uid then
            local what = fmt("%s: %s in hand, %s rounds in it, %s spare%s", tostring(dry.name), tostring(n.hand or "nothing"), tostring(n.ammo or 0),
                tostring(n.reserve or 0), alarmed and " (the base alarm is up: no top-up during it)" or "")
            if n.ranged and ((tonumber(n.ammo) or 0) > 0 or (tonumber(n.reserve) or 0) > 0) then return true, what end
            if ctx.final then return false, what end
            return nil, what
        end
    end
    if ctx.final then return NS, tostring(dry.name) .. " isn't near you" end
    return nil, tostring(dry.name) .. " isn't near you"
end

-- The resident made tired is less tired after you gave them caffeine.
function V.caffeine(f, ctx)
    local tired = f.state.tired
    if type(tired) ~= "table" then return NS, "use Set it up first (it notes how tired they are)" end
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do
        if n.uid == tired.uid then
            local now = tonumber(n.fatigue)
            local what = fmt("%s: tiredness %s, was %d", tostring(tired.name), now and fmt("%.0f", now) or "?", tired.fatigue)
            if now ~= nil and now <= tired.fatigue - RCA.caffeineDrop then return true, what end
            if ctx.final then return false, what end
            return nil, what
        end
    end
    if ctx.final then return NS, tostring(tired.name) .. " isn't near you" end
    return nil, tostring(tired.name) .. " isn't near you"
end

-- Watched while you walk, run and stop: whoever follows you keeps up.
function V.escort(f, ctx)
    local sm, me = ctx.samples, f.c.me or {}
    sm.looks, sm.far, sm.moved, sm.followers, sm.maxGap = sm.looks or 0, sm.far or 0, sm.moved or 0, sm.followers or {}, sm.maxGap or 0
    if me.x ~= nil and sm.lastX ~= nil then sm.moved = sm.moved + math.sqrt((me.x - sm.lastX) ^ 2 + (me.y - sm.lastY) ^ 2) end
    sm.lastX, sm.lastY = me.x, me.y
    local nearest
    for _, n in ipairs(f.c.shells or {}) do
        if n.followsMe and n.x ~= nil and me.x ~= nil then
            sm.followers[n.uid] = n.name
            local gap = math.sqrt((n.x - me.x) ^ 2 + (n.y - me.y) ^ 2)
            if nearest == nil or gap < nearest then nearest = gap end
        end
    end
    if nearest ~= nil then
        sm.looks = sm.looks + 1
        if nearest > RCA.followFar then sm.far = sm.far + 1 end
        sm.maxGap = math.max(sm.maxGap, nearest)
    end
    local who = {}
    for _, name in pairs(sm.followers) do who[#who + 1] = name end
    table.sort(who)
    local what = fmt("%s; you walked %.0f tiles; behind by more than %d tiles in %d of %d looks (at most %.0f)",
        #who > 0 and ("following: " .. names(who)) or "nobody following you", sm.moved, RCA.followFar, sm.far, sm.looks, sm.maxGap)
    if not ctx.final then return nil, what end
    if #who == 0 then return NS, what end
    if sm.moved < RCA.followMoved then return NS, what .. " - walk further while it watches" end
    if sm.looks > 0 and sm.far / sm.looks > RCA.followFarShare then return false, what end
    return true, what
end

-- Everyone the base lists at home (active, no trip, no order of ours or A-Life's: a follower is with you) is at the base.
function V.lost(f)
    local s = f.s.rc_base or {}
    if type(s.base) ~= "table" then return NS, "no base you manage near you" end
    local here = type(f.c.orders) == "table" and f.c.orders or {}
    local home, away = 0, {}
    for _, r in ipairs(s.residents or {}) do
        if r.lifecycle == "active" and r.mission == nil and r.order == nil and r.alifeOrder == nil and here[r.uid] == nil then
            home = home + 1
            if not r.atBase then away[#away + 1] = fmt("%s at %s,%s", tostring(r.name), r.x and math.floor(r.x) or "?", r.y and math.floor(r.y) or "?") end
        end
    end
    if home == 0 then return NS, "nobody at home at '" .. tostring(s.base.name) .. "' (stored residents aren't on the map to check)" end
    if #away > 0 then return false, fmt("%d of %d at home aren't at the base: %s", #away, home, names(away)) end
    return true, fmt("all %d at home at '%s' are at the base", home, tostring(s.base.name))
end

-- Back at the base, every resident the base lists at home (as V.lost counts them) is inside it and on a floor of one of its
-- buildings or the ground, awake or still stored: one awake or stored outside it, or upstairs on a square in no building (a
-- roof), fails at once. Passes at the end of the watch with one seen awake at home.
function V.wake_home(f, ctx)
    local s = f.s.rc_base or {}
    if type(s.base) ~= "table" then return NS, "no base you manage near you" end
    local here = type(f.c.orders) == "table" and f.c.orders or {}
    local sm = ctx.samples
    sm.awake = sm.awake or {}
    local stored, bad = 0, {}
    for _, r in ipairs(s.residents or {}) do
        if r.mission == nil and r.order == nil and r.alifeOrder == nil and here[r.uid] == nil
                and (r.lifecycle == "active" or r.lifecycle == "dormant") then
            local where = fmt("%s,%s,%s", r.x and math.floor(r.x) or "?", r.y and math.floor(r.y) or "?", tostring(r.z or 0))
            local state = r.lifecycle == "active" and "awake" or "stored"
            if not r.atBase then bad[#bad + 1] = fmt("%s %s outside the base at %s", tostring(r.name), state, where)
            elseif r.roof then bad[#bad + 1] = fmt("%s %s on a roof at %s", tostring(r.name), state, where) end
            if r.lifecycle == "active" then sm.awake[r.uid] = tostring(r.name) else stored = stored + 1 end
        end
    end
    if #bad > 0 then return false, names(bad) end
    local woke = {}
    for _, name in pairs(sm.awake) do woke[#woke + 1] = name end
    table.sort(woke)
    local what = fmt("%d awake at home inside the base (%s), %d still stored at home", #woke, names(woke), stored)
    if not ctx.final then return nil, what end
    if #woke == 0 then return NS, what .. " - walk into the base while it watches" end
    return true, what
end

-- At night, no resident inside one of their base's buildings (on its floor), asleep or sitting has a flashlight on. A light
-- seen like that RCA.lightLooks looks running fails: Night lights acts once a second, so one who has just stepped
-- indoors may still carry it for a look.
function V.night_lights(f, ctx)
    local me = f.c.me or {}
    if isDay(me.hour) then return NS, "it's day (" .. clock(me.hour) .. "): use Set it up for night" end
    local sm = ctx.samples
    sm.watched, sm.lit = sm.watched or {}, sm.lit or {}
    local litNow = {}
    for _, n in ipairs(f.c.shells or {}) do
        if n.resident then
            sm.watched[n.uid] = true
            if n.flashlight and (n.indoors or n.resting ~= nil) then
                litNow[n.uid] = (sm.lit[n.uid] or 0) + 1
                if litNow[n.uid] >= RCA.lightLooks then
                    return false, fmt("%s has a flashlight on %s", tostring(n.name), n.indoors and "inside a base building" or ("while " .. tostring(n.resting)))
                end
            end
        end
    end
    sm.lit = litNow
    local count = 0
    for _ in pairs(sm.watched) do count = count + 1 end
    if not ctx.final then return nil, fmt("%d resident(s) watched", count) end
    if count == 0 then return NS, "no resident near you" end
    return true, fmt("%d resident(s) watched for %d s at %s: no light indoors or in bed", count, math.floor((ctx.elapsed or 0) / 1000), clock(me.hour))
end

-- An NPC from a Set name preset near you shows that name.
function V.creator_name(f, ctx)
    local want = f.state.creator
    local found, wrong = {}, {}
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do
        if n.creator ~= nil and (want == nil or n.creator == want.name) then
            -- A-Life's own name fields, not J.nameOf (which shows the preset's name whatever they hold)
            local shown = n.memoryName or n.personName
            if shown == n.creator and (n.personName == nil or n.personName == n.creator) then found[#found + 1] = shown
            else wrong[#wrong + 1] = fmt("%s (preset says %s)", tostring(n.personName ~= n.creator and n.personName or shown), n.creator) end
        end
    end
    if #wrong > 0 then return false, "shows another name: " .. names(wrong) end
    if #found > 0 then return true, "named as the preset: " .. names(found) end
    if ctx.final then
        if want == nil then return NS, "no NPC from a Set name preset near you, and no preset to spawn one from" end
        return false, "nobody near you from the preset '" .. tostring(want.name) .. "'"
    end
    return nil, "waiting for them to arrive"
end

-- Every option 0.7.1 added is in the world's sandbox settings.
function V.options(f)
    local vars = f.c.options or {}
    local missing, have = {}, {}
    for _, name in ipairs(RCA.options071) do
        if vars[name] == nil then missing[#missing + 1] = name else have[#have + 1] = name .. "=" .. tostring(vars[name]) end
    end
    if #missing > 0 then return false, "not in the sandbox settings: " .. names(missing, 6) end
    return true, "all six there: " .. names(have, 6)
end

-- Your base answered a radio call lately (the chatter's lines, and the people a status check lists).
function V.radio_status(f, ctx)
    local heard = f.c.radio
    if type(heard) == "table" and (f.now or 0) - (tonumber(heard.atMs) or -RCA.heardMs - 1) <= RCA.heardMs and (heard.lines or 0) > 0 then
        return true, fmt("%d line(s) of chatter, %d people listed", heard.lines, heard.people or 0)
    end
    if ctx.final then return false, "no reply heard over the radio in the last two minutes" end
    return nil, "no reply yet"
end

-- 0.8.1: someone with you rides in the vehicle you're in: an escort (Residents/EscortRide.lua) or an A-Life 1.5 companion
-- (A-Life's own boarding). One seated beside you passes.
local function rideVerdict(f, ctx, wanted, what)
    local near = {}
    for _, n in ipairs(f.c.shells or {}) do
        if wanted(n) then
            if n.inMyCar then return true, fmt("%s is seated in your vehicle", tostring(n.name)) end
            near[#near + 1] = n.name
        end
    end
    if not ctx.final then return nil, #near > 0 and fmt("%s near, not in your vehicle yet", names(near)) or fmt("no %s near yet", what) end
    if #near > 0 then return false, fmt("%s near but not in the vehicle you're in: %s", what, names(near)) end
    return false, fmt("no %s within %d tiles", what, RCA.nearTiles)
end
function V.escort_ride(f, ctx) return rideVerdict(f, ctx, function(n) return n.escortsMe == true end, "escort") end
function V.companion_ride(f, ctx) return rideVerdict(f, ctx, function(n) return n.companion == true end, "companion") end

-- Someone called over the radio has come and follows you.
function V.radio_come(f, ctx)
    local here, coming = {}, 0
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do
        if n.resident and type(n.order) == "table" and n.order.kind == "follow" and n.order.mine and n.order.source == "mission" then
            coming = coming + 1
            if (tonumber(n.dist) or 999) <= RCA.callTiles then here[#here + 1] = n.name end
        end
    end
    if #here > 0 then return true, "with you: " .. names(here) end
    if ctx.final then return false, fmt("nobody called has reached you (%d on the way within %d tiles)", coming, 40) end
    return nil, fmt("%d on the way", coming)
end

-- Who was seen carrying kit you lent ({ [uid] = name } in RCSu.state.lent), for the give-back test to check on.
local function noteLent(state, n)
    if type(state) ~= "table" or n.uid == nil then return end
    state.lent = type(state.lent) == "table" and state.lent or {}
    state.lent[n.uid] = tostring(n.name)
end

-- Someone near you carries kit you lent them.
function V.equip_lent(f)
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do
        if n.lentMine and #(n.lent or {}) > 0 and (tonumber(n.dist) or 999) <= RCA.lendTiles then
            noteLent(f.state, n)
            return true, fmt("%s has %d lent: %s", tostring(n.name), #n.lent, names(n.lent, 6))
        end
    end
    return false, "nobody within " .. RCA.lendTiles .. " tiles carries kit you lent"
end

-- Someone near you wears a protective piece (a bulletproof vest) and A-Life's armour counts it: protection against a
-- bullet on the upper torso above 0.
function V.vest_armor(f)
    local bodies = f.c.shells or {}
    if #bodies == 0 then return NS, "no NPC body near you runs on this machine" end
    local worn, none = {}, {}
    for _, n in ipairs(bodies) do
        local a = type(n.armor) == "table" and n.armor or { missing = true }
        if a.missing then return RCA.hard("A-Life's armour isn't loaded") end
        if a.piece ~= nil then worn[#worn + 1] = { n = n, a = a } else none[#none + 1] = n.name end
    end
    if #worn == 0 then return NS, "nobody near you wears a protective piece (" .. names(none) .. "): give a resident the vest through the Clothes row" end
    for _, w in ipairs(worn) do
        if w.a.enabled and w.a.value > 0 then
            return true, fmt("%s wears %s: %s bullet protection on the torso (%s)", tostring(w.n.name), w.a.piece, tostring(w.a.value), tostring(w.a.source))
        end
    end
    local w = worn[1]
    if not w.a.enabled then return NS, "A-Life's NPC armour option is off: switch it on and run it again" end
    return false, fmt("%s wears %s but A-Life's protection for their torso against a bullet is 0", tostring(w.n.name), w.a.piece)
end

-- Someone of yours on a trip, near you on the map (rc_near's party: their saved copy's name, and whether they knew you when
-- they left), has that name, and knows you if they did then. Waits while nobody on a trip is near.
function V.road_names(f, ctx)
    local good, wrong = {}, {}
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do
        local p = n.party
        if type(p) == "table" then
            if p.name == nil then wrong[#wrong + 1] = fmt("%s (no saved copy matched)", tostring(n.personName))
            elseif n.personName ~= p.name then wrong[#wrong + 1] = fmt("%s (left as %s)", tostring(n.personName), p.name)
            elseif p.known and not n.known then wrong[#wrong + 1] = fmt("%s (knew you when they left)", p.name)
            else good[#good + 1] = p.name end
        end
    end
    if #wrong > 0 then return false, "on the road as someone else: " .. names(wrong) end
    if #good > 0 then return true, "met on the road as themselves: " .. names(good) end
    if ctx.final then return NS, "nobody of yours on a trip near you" end
    return nil, "waiting for the party"
end

-- A stealth resident settled at home (HomeCalm's H.atHome, and SafeBase's no-threat answer, H.quiet) doesn't sneak: seen
-- sneaking like that RCA.sneakLooks looks running fails (the cached answer can lag the body by a second). Passes at the end
-- of the watch with one watched.
function V.home_calm(f, ctx)
    local sm = ctx.samples
    sm.watched, sm.sneaking, sm.searches = sm.watched or {}, sm.sneaking or {}, sm.searches or 0
    local now = {}
    for _, n in ipairs(f.c.shells or {}) do
        if n.resident and n.conduct == "stealth" and type(n.home) == "table" then
            if n.home.missing then return RCA.hard("at-home calm (Residents/HomeCalm.lua) isn't loaded") end
            if n.home.off then return NS, "Residents_HomeCalm is off: switch it on and run it again" end
            if n.home.at and n.home.quiet then
                sm.watched[n.uid] = tostring(n.name)
                if n.intent == "search" or n.intent == "investigate" then sm.searches = sm.searches + 1 end
                if n.sneaking then
                    now[n.uid] = (sm.sneaking[n.uid] or 0) + 1
                    if now[n.uid] >= RCA.sneakLooks then
                        return false, fmt("%s sneaks at home with nothing threatening them", tostring(n.name))
                    end
                end
            end
        end
    end
    sm.sneaking = now
    local list = {}
    for _, name in pairs(sm.watched) do list[#list + 1] = name end
    if not ctx.final then return nil, fmt("%d stealth resident(s) at home watched", #list) end
    if #list == 0 then return NS, "no stealth resident at home with nothing threatening them near you" end
    return true, fmt("watched %s for %d s: not sneaking at home (%d look(s) on a search or noise walk)", names(list),
        math.floor((ctx.elapsed or 0) / 1000), sm.searches)
end

-- Zombies at the fence: a resident with nothing sending them out (no order, mission or job: n.edge.free) seen more than
-- RCA.edgeTiles past their base's bounds RCA.edgeLooks looks running fails. Passes at the end once one of them was seen
-- fighting; with none, NOT SET UP.
function V.base_edge(f, ctx)
    local sm = ctx.samples
    sm.out, sm.fought, sm.watched = sm.out or {}, sm.fought or {}, sm.watched or {}
    local out = {}
    for _, n in ipairs(f.c.shells or {}) do
        local e = n.resident and type(n.edge) == "table" and n.edge or nil
        if e ~= nil and e.missing then return RCA.hard("the base edge (Residents/BaseEdge.lua) isn't loaded") end
        if e ~= nil and e.free then
            sm.watched[n.uid] = tostring(n.name)
            if e.fighting then sm.fought[n.uid] = tostring(n.name) end
            if (tonumber(e.out) or 0) > RCA.edgeTiles then
                out[n.uid] = (sm.out[n.uid] or 0) + 1
                if out[n.uid] >= RCA.edgeLooks then
                    return false, fmt("%s is %.0f tiles outside the base with nothing sending them out%s", tostring(n.name), e.out,
                        e.fighting and " (fighting)" or "")
                end
            end
        end
    end
    sm.out = out
    local fought, watched = {}, 0
    for _, name in pairs(sm.fought) do fought[#fought + 1] = name end
    for _ in pairs(sm.watched) do watched = watched + 1 end
    if not ctx.final then return nil, fmt("%d resident(s) at home watched, %d seen fighting", watched, #fought) end
    if #fought == 0 then return NS, fmt("no resident at home fought while it watched (%d watched): bring zombies to the fence", watched) end
    return true, fmt("%s fought for %d s and nobody at home went past the fence", names(fought), math.floor((ctx.elapsed or 0) / 1000))
end

-- Someone seen carrying kit you lent (the lend step's test, or this one while they still had it) is near you without it,
-- and nobody near you still carries any.
function V.equip_back(f, ctx)
    local still, back, lent = {}, {}, type(f.state) == "table" and type(f.state.lent) == "table" and f.state.lent or {}
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do
        if n.lentMine and #(n.lent or {}) > 0 then
            still[#still + 1] = fmt("%s (%s)", tostring(n.name), names(n.lent, 3))
            noteLent(f.state, n)
        elseif lent[n.uid] ~= nil then
            back[#back + 1] = tostring(n.name)
        end
    end
    if #still > 0 then
        if ctx.final then return false, "still lent: " .. names(still) end
        return nil, "still lent: " .. names(still)
    end
    if #back > 0 then return true, "given back: " .. names(back) end
    local who = {}
    for _, name in pairs(lent) do who[#who + 1] = name end
    table.sort(who)
    local what = #who == 0 and "no lent kit seen yet: run the test once while they still carry it (or the lend step's test)"
        or (names(who) .. " isn't near you")
    if ctx.final then return NS, what end
    return nil, what
end

local function repById(list)
    local out = {}
    for _, row in ipairs(type(list) == "table" and list or {}) do if row.id ~= nil then out[row.id] = row end end
    return out
end
local function n0(v) return tonumber(v) or 0 end

-- One reputation: every faction's standing is its three parts added up.
function V.onerep_parts(f)
    local s = f.s.rc_standing or {}
    if s.unavailable then return RCA.hard("the standing service isn't loaded") end
    if not s.oneRep then return NS, "one reputation is off (the option, or not A-Life 1.4)" end
    local rows, bad = {}, {}
    for _, row in ipairs(s.factions or {}) do
        local sum = n0(row.people) + n0(row.kept) + n0(row.rumor)
        rows[#rows + 1] = fmt("%s %+.0f = %+.0f people %+.0f remembered %+.0f rumours", tostring(row.id), n0(row.total), n0(row.people), n0(row.kept), n0(row.rumor))
        if row.people == nil or math.abs(sum - n0(row.total)) >= 0.5 then bad[#bad + 1] = tostring(row.id) end
    end
    if #rows == 0 then return NS, "no faction you have standing with" end
    if #bad > 0 then return false, "parts don't add up for " .. names(bad) .. ": " .. names(rows, 3) end
    return true, fmt("%d faction(s): %s", #rows, names(rows, 3))
end

-- The same reading after loading an older save (onerep_old_save: you load it, then Run test).
function V.onerep_carried(f, ctx) return V.onerep_parts(f, ctx) end

-- After hitting one of a faction's people: what its people think went down, what it remembers didn't move.
function V.onerep_hit(f, ctx)
    local before = f.state.rep
    if type(before) ~= "table" then return NS, "use Set it up first (it notes your standings)" end
    local was = repById(before.factions)
    local seen = {}
    for _, row in ipairs((f.s.rc_standing or {}).factions or {}) do
        local old = was[row.id]
        if old ~= nil then
            local dp, dk = n0(row.people) - n0(old.people), n0(row.kept) - n0(old.kept)
            if dp ~= 0 or dk ~= 0 then seen[#seen + 1] = fmt("%s people %+.1f, remembered %+.1f", tostring(row.id), dp, dk) end
            if dp <= -1 and math.abs(dk) < 0.5 then return true, fmt("%s: from people %+.1f, remembered unchanged", tostring(row.id), dp) end
        end
    end
    if ctx.final then return false, #seen > 0 and names(seen) or "no faction's standing changed" end
    return nil, #seen > 0 and names(seen) or "no change yet"
end

-- After the crew left (or a reload): no faction's standing moved, and what its people thought moved to what it remembers.
function V.onerep_kept(f)
    local before = f.state.rep
    if type(before) ~= "table" then return NS, "use Set it up first (it notes your standings)" end
    local now = repById((f.s.rc_standing or {}).factions)
    local moved, jumped = {}, {}
    for _, old in ipairs(before.factions or {}) do
        local row = now[old.id]
        if row ~= nil then
            if math.abs(n0(row.total) - n0(old.total)) > 1 then jumped[#jumped + 1] = fmt("%s %+.0f -> %+.0f", tostring(old.id), n0(old.total), n0(row.total)) end
            if n0(row.people) < n0(old.people) - 0.5 and n0(row.kept) > n0(old.kept) + 0.5 then
                moved[#moved + 1] = fmt("%s people %+.0f -> %+.0f, remembered %+.0f -> %+.0f", tostring(old.id), n0(old.people), n0(row.people), n0(old.kept), n0(row.kept))
            end
        end
    end
    if #jumped > 0 then return false, "standing changed: " .. names(jumped) end
    if #moved == 0 then return false, "no faction's people points moved to remembered (did the crew leave?)" end
    return true, "kept: " .. names(moved)
end

-- One reputation switched off: no breakdown anywhere.
function V.onerep_off(f)
    local s = f.s.rc_standing or {}
    if s.unavailable then return RCA.hard("the standing service isn't loaded") end
    if s.oneRep then return NS, "one reputation is still on: switch it off first" end
    for _, row in ipairs(s.factions or {}) do
        if row.people ~= nil then return false, tostring(row.id) .. " still has a from-people part" end
    end
    return true, fmt("off: %d faction(s), none split into parts", #(s.factions or {}))
end

local function traderShops(s)
    local out = {}
    for _, shop in ipairs(type(s) == "table" and s.shops or {}) do if shop.trader then out[#out + 1] = shop end end
    return out
end

-- A trader who agreed to stay is a resident trader with a shop of goods.
function V.rt_joined(f)
    local s = f.s.rc_traders or {}
    if s.unavailable then return RCA.hard("the traders' server part isn't loaded") end
    for _, shop in ipairs(traderShops(s)) do
        if shop.rows > 0 then return true, fmt("%s stays, with %d kinds of goods", tostring(shop.name), shop.rows) end
    end
    return false, "no resident trader with goods"
end

-- By day the resident trader stands at the stall.
function V.rt_stall(f, ctx)
    local s = f.s.rc_traders or {}
    if s.unavailable then return RCA.hard("the traders' server part isn't loaded") end
    local shops = traderShops(s)
    if #shops == 0 then return NS, "no resident trader (a visiting trader has to agree to stay: rt_stay, or Set it up)" end
    if not isDay((f.s.rc_base or {}).hour) and not isDay((f.c.me or {}).hour) then
        if ctx.final then return NS, "it isn't day: use Set it up" end
        return nil, "waiting for the day"
    end
    local gaps = {}
    for _, shop in ipairs(shops) do
        local gap = tonumber(shop.stallGap)
        gaps[#gaps + 1] = fmt("%s %s tiles", tostring(shop.name), gap and fmt("%.0f", gap) or "?")
        if gap ~= nil and gap <= RCA.stallTiles then return true, fmt("%s at the stall (%.1f tiles)", tostring(shop.name), gap) end
    end
    if ctx.final then return false, "from the stall: " .. names(gaps) end
    return nil, "from the stall: " .. names(gaps)
end

-- The base has credit with its resident trader.
function V.rt_credit(f)
    local shops = traderShops(f.s.rc_traders or {})
    if #shops == 0 then return NS, "no resident trader" end
    local seen = {}
    for _, shop in ipairs(shops) do
        seen[#seen + 1] = fmt("%s %.0f", tostring(shop.name), shop.credit)
        if shop.credit > 0 then return true, fmt("%s holds %.0f credit for the base", tostring(shop.name), shop.credit) end
    end
    return false, "no credit: " .. names(seen)
end

-- Visitors can stay switched off: no resident trader trades.
function V.rt_off(f)
    local s = f.s.rc_traders or {}
    if s.canStay or s.shopsOn then return NS, "Traders: visitors can stay is still on: switch it off first" end
    local still = traderShops(s)
    if #still > 0 then return false, "still a resident trader: " .. tostring(still[1].name) end
    return true, fmt("off: %d shop(s) kept, none trading", #(s.shops or {}))
end

-- Whoever you disarmed near you is still empty-handed.
function V.disarmed(f)
    local hands = {}
    for _, n in ipairs(f.c.shells or {}) do hands[n.uid] = n end
    local empty, armed = {}, {}
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do
        if n.disarmed then
            local body = hands[n.uid]
            if body ~= nil and body.hand ~= nil then armed[#armed + 1] = fmt("%s (%s)", tostring(n.name), tostring(body.hand))
            else empty[#empty + 1] = n.name end
        end
    end
    if #armed > 0 then return false, "holding a weapon again: " .. names(armed) end
    if #empty > 0 then return true, "still empty-handed: " .. names(empty) end
    return NS, "nobody near you is disarmed"
end

-- The wounded resident has been treated (more of their wounds dressed, stitched, splinted or cleaned than at the setup).
function V.medic_treated(f, ctx)
    local hurt = f.state.wounded
    if type(hurt) ~= "table" then return NS, "use Set it up first (it wounds a resident)" end
    local medics = {}
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do if n.specialty == "medic" then medics[#medics + 1] = n.name end end
    for _, n in ipairs((f.s.rc_near or {}).npcs or {}) do
        if n.uid == hurt.uid then
            local treated = 0
            for _, i in ipairs(n.injuries or {}) do if i.bandaged or i.stitched or i.splinted or i.disinfected then treated = treated + 1 end end
            local what = fmt("%s: %d of %d wound(s) treated (%d before); medic near: %s", tostring(hurt.name), treated, #(n.injuries or {}),
                hurt.treated or 0, #medics > 0 and names(medics) or "none")
            if treated > (hurt.treated or 0) then return true, what end
            -- (no medic near: nobody to do it, which is the setup's part, not the feature's)
            if ctx.final then
                if #medics > 0 then return false, what end
                return NS, what
            end
            return nil, what
        end
    end
    if ctx.final then return NS, tostring(hurt.name) .. " isn't near you" end
    return nil, tostring(hurt.name) .. " isn't near you"
end

-- Your own wounds have been treated: more parts bandaged or disinfected than at the setup (the medic cleans a scratch
-- first and bandages it a few seconds later; your body is the game's own on A-Life 1.4 too: its wounds are NPCs' only).
function V.medic_me(f, ctx)
    local hurt = f.state.hurt
    if type(hurt) ~= "table" then return NS, "use Set it up first (it scratches you)" end
    local me = f.c.me or {}
    local before = tonumber(hurt.treated) or tonumber(hurt.bandaged) or 0
    local now = tonumber(me.treated) or tonumber(me.bandaged) or 0
    local what = fmt("%d of your body parts treated, %d bandaged (%d treated before)", now, tonumber(me.bandaged) or 0, before)
    if now > before then return true, what end
    if ctx.final then return false, what end
    return nil, what
end

-- A-Life 1.5 leaves our people to us (Features/Ownership), read from what its routines left: every hook its routines
-- need is in, no resident has had a day trip of NpcPurpose's lately (on the server or single player, and on this client
-- for the residents it runs: on a dedicated server those are decided on their owner's client), no party squad of ours has
-- a gear record. On A-Life 1.4.6 there's nothing to check: NOT SET UP, needs 1.5.
function V.alife15_ours(f)
    local s, c = f.s.rc_ownership or {}, f.c.ownership or {}
    if s.unavailable then return RCA.hard("A-Life's registry or our ownership feature isn't here") end
    if (s.present or 0) == 0 then return NS, "needs A-Life 1.5: this A-Life has none of its Evolution, day trips or side jobs" end
    if #(s.missing or {}) > 0 then return false, "not hooked: " .. table.concat(s.missing, ", ") end
    local bad = {}
    if #(s.withTrip or {}) > 0 then bad[#bad + 1] = fmt("day trips on the %s: %s", tostring(s.side), names(s.withTrip)) end
    if #(c.withTrip or {}) > 0 then bad[#bad + 1] = fmt("day trips on this client: %s", names(c.withTrip)) end
    if #(s.squadsWithEvo or {}) > 0 then bad[#bad + 1] = "party squads with a gear record: " .. names(s.squadsWithEvo) end
    if #bad > 0 then return false, table.concat(bad, "; ") end
    local seen = fmt("%s: %d residents, %d party squads", tostring(s.side), s.residents or 0, s.squads or 0)
    if c.side == "client" then seen = seen .. fmt("; this client runs %d residents", c.run or 0) end
    if (s.residents or 0) == 0 and (s.squads or 0) == 0 then return NS, "no residents or parties to look at (" .. seen .. ")" end
    if s.side == "server" and c.side ~= "client" then seen = seen .. " (residents delegated to clients are read there)" end
    return true, seen .. "; none with a day trip or a gear record; " .. tostring(s.present) .. " hooks in"
end

-- Residents as A-Life 1.5's companions (Residents/CompanionAway.lua), read on the server (rc_companions). On A-Life 1.4.6
-- (no companions), or with its companions switched off, each says it needs them.
local needs15 = "needs A-Life 1.5 with its companions on: this A-Life has none, or they're switched off"

-- Someone who went out as a companion has their stance and post kept, and no post left on the record.
function V.companion_away(f)
    local s = f.s.rc_companions or {}
    if s.unavailable then return RCA.hard("A-Life's registry or our residents aren't here") end
    if not s.on then return NS, needs15 end
    local away = s.away or {}
    if #away == 0 then return NS, "none of your residents is anyone's companion yet" end
    local bad, seen = {}, {}
    for _, a in ipairs(away) do
        seen[#seen + 1] = fmt("%s (with %s)", tostring(a.name), tostring(a.owner))
        if not a.saved then bad[#bad + 1] = tostring(a.name) .. ": no stance or post kept" end
        if a.posted then bad[#bad + 1] = tostring(a.name) .. ": still has a post on the record" end
    end
    if #bad > 0 then return false, table.concat(bad, "; ") end
    return true, names(seen) .. ": stance and post kept, none left on the record"
end

-- The last one who came home from being a companion has their stance and post back and nothing of the companion left,
-- and nobody keeps a snapshot without being a companion (that's put right within a game minute: it waits).
function V.companion_home(f, ctx)
    local s = f.s.rc_companions or {}
    if s.unavailable then return RCA.hard("A-Life's registry or our residents aren't here") end
    if not s.on then return NS, needs15 end
    if #(s.stuck or {}) > 0 then
        local what = "not companions any more but not home yet: " .. names(s.stuck)
        if ctx ~= nil and ctx.final then return false, what end
        return nil, what
    end
    local home = s.home or {}
    local last = home[#home]
    if last == nil then return NS, "nobody has come home from being a companion yet" end
    local what = fmt("%s came home (%s): stance %s, post %s, %s", tostring(last.name), tostring(last.why), last.stance and "back" or "missing",
        last.post and "back" or "missing", last.back and "nothing of the companion left" or "still part companion")
    return last.stance and last.post and last.back, what
end

-- The last companion who moved in is a resident now, with nothing of A-Life's companion left.
function V.companion_moved_in(f)
    local s = f.s.rc_companions or {}
    if s.unavailable then return RCA.hard("A-Life's registry or our residents aren't here") end
    if not s.on then return NS, needs15 end
    local list = s.movedIn or {}
    local last = list[#list]
    if last == nil then return NS, "no companion has moved in yet" end
    local what = fmt("%s: %s, %s, %s", tostring(last.name), last.resident and "a resident" or "not a resident",
        last.companion and "still a companion" or "no longer a companion", last.kept and "A-Life still keeps them" or "nothing kept")
    return last.resident and not last.companion and not last.kept, what
end

-- No NPC still carries the old relay copy (memory.admin.jimmy).
function V.relay_admin(f)
    local s = f.s.rc_relay or {}
    if s.unavailable then return RCA.hard("A-Life's registry isn't here") end
    if (s.withCopy or 0) > 0 then return false, fmt("%d of %d records still have memory.admin.jimmy: %s", s.withCopy, s.records or 0, names(s.names or {})) end
    return true, fmt("%d records, none with memory.admin.jimmy", s.records or 0)
end

-- The Trade window with the nearest NPC who isn't yours greys what they won't trade, each with a reason.
function V.trade_blocked(f, ctx)
    local s = f.s.rc_trade or {}
    if s.unavailable then return RCA.hard("the trade's server part isn't loaded") end
    if s.error then return RCA.hard("error reading them: " .. tostring(s.error)) end
    if s.uid == nil or s.offScreen or s.blocked == nil then
        if ctx.final then return NS, s.uid and (tostring(s.name) .. " isn't on screen") or "no NPC who isn't yours within 8 tiles" end
        return nil, "waiting for someone to come near"
    end
    local rows, noWhy = {}, 0
    for _, b in ipairs(s.blocked) do
        rows[#rows + 1] = fmt("%s (%s)", tostring(b.name), tostring(b.why))
        if b.why == nil or b.why == "" then noWhy = noWhy + 1 end
    end
    if #rows == 0 then return false, fmt("%s: %d to trade, nothing greyed", tostring(s.name), s.items or 0) end
    if noWhy > 0 then return false, fmt("%d greyed row(s) without a reason", noWhy) end
    return true, fmt("%s: %d to trade, %d greyed: %s", tostring(s.name), s.items or 0, #rows, names(rows, 5))
end

-- Refugees (0.7.6). The reading is rc_refugees (the latest refugee visit at your base: open, or the last one closed) and
-- the standing against the snapshot Set it up took (RCSu.state.rep, "rep_snapshot"). A faction whose total moved by more
-- than a point counts as changed (the one reputation tests' tolerance).
local function standingMoved(before, factions)
    local now, moved = repById(factions), {}
    for _, old in ipairs(type(before) == "table" and before.factions or {}) do
        local row = now[old.id]
        if row ~= nil and math.abs(n0(row.total) - n0(old.total)) > 1 then
            moved[#moved + 1] = fmt("%s %+.0f -> %+.0f", tostring(old.id), n0(old.total), n0(row.total))
        end
    end
    return moved
end

-- The people of a refugee party who aren't where they should be: not residents, still carrying a trader's memory, or still
-- on a visit.
local function refugeesWrong(people)
    local bad = {}
    for _, p in ipairs(type(people) == "table" and people or {}) do
        if not p.resident then bad[#bad + 1] = tostring(p.name) .. " not a resident"
        elseif p.trader then bad[#bad + 1] = tostring(p.name) .. " still a trader"
        elseif p.visiting then bad[#bad + 1] = tostring(p.name) .. " still on a visit" end
    end
    return bad
end

-- A party at your base, no bigger than its free beds: it waits outside the grounds (or at A-Life's door) for you to answer.
function V.refugee_party(f, ctx)
    local s = f.s.rc_refugees or {}
    if not s.hasBase then return NS, "no base of yours near you" end
    if not s.enabled then return NS, "refugees are switched off in the sandbox options" end
    local free = tonumber(s.freeBeds)
    if free == nil then return NS, "the base's beds aren't counted yet" end
    local l = s.latest
    if l ~= nil and l.open then
        local n = tonumber(l.members) or 0
        if n >= 1 and n <= free then return true, fmt("a refugee party of %d (%s), %d free bed(s)", n, tostring(l.phase), free) end
        return false, fmt("a party of %d for %d free bed(s)", n, free)
    end
    if free < 1 then return NS, "no free bed at your base (the test base needs one)" end
    if ctx.final then return false, "no refugee visit at your base" end
    return nil, "no refugee visit yet"
end

-- Taken in: they're residents of the base, with no visit or trader left on them, and their faction's standing as it was.
function V.refugee_taken(f, ctx)
    local s = f.s.rc_refugees or {}
    if not s.hasBase then return NS, "no base of yours near you" end
    local l = s.latest
    if l == nil then return NS, "no refugee visit at your base (Set it up sends one)" end
    if l.open then
        if ctx.final then return false, "still waiting: take them in (talk: You can stay with us, or right-click them)" end
        return nil, "waiting for you to take them in (talk, or right-click)"
    end
    if l.reason ~= "joined" then return false, "the visit closed as " .. tostring(l.reason) .. ", not taken in" end
    local rep = f.state.rep
    if type(rep) ~= "table" then return NS, "use Set it up first (it notes your standings)" end
    local bad = refugeesWrong(l.people)
    if #bad > 0 then return false, names(bad) end
    local moved = standingMoved(rep, (f.s.rc_standing or {}).factions)
    if #moved > 0 then return false, "standing changed: " .. names(moved) end
    local who = {}
    for _, p in ipairs(l.people or {}) do who[#who + 1] = tostring(p.name) end
    return true, fmt("%d taken in (%s): residents, no visit or trader left on them, standing unchanged", #who, names(who))
end

-- The refugee steps' own visit: the one Set it up opened (RCSu.state.refugees.since, the world hours it ran at). An older
-- visit (the join step's, a cooldown's) is not this step's, so a send that was refused reads NOT SET UP, not that visit.
local function refugeeSince(f)
    local st = type(f.state) == "table" and f.state.refugees or nil
    return type(st) == "table" and tonumber(st.since) or nil
end

local function openedSince(l, since)
    return type(l) == "table" and tonumber(l.opened) ~= nil and tonumber(l.opened) >= since
end

-- Turned away: the visit closed as refused (or is leaving as refused), and standing is as it was.
function V.refugee_away(f, ctx)
    local s = f.s.rc_refugees or {}
    if not s.hasBase then return NS, "no base of yours near you" end
    local since = refugeeSince(f)
    if since == nil then return NS, "use Set it up first (it sends the party)" end
    local free = tonumber(s.freeBeds)
    if free == nil then return NS, "the base's beds aren't counted yet" end
    if free < 1 then return NS, "no free bed at your base (the test base needs one)" end
    local l = s.latest
    if not openedSince(l, since) then
        if ctx.final then return NS, "no refugee visit came from Set it up: the send was refused (a cooldown, a raid, another visit open)" end
        return nil, "waiting for Set it up's party to come"
    end
    local refused = (not l.open and l.reason == "refused") or (l.open and l.phase == "leaving" and l.leftReason == "refused")
    if not refused then
        if l.open then
            if ctx.final then return false, "still waiting: turn them away (talk: Sorry, we can't take anyone, or right-click them)" end
            return nil, "waiting for you to turn them away"
        end
        return false, "the visit closed as " .. tostring(l.reason) .. ", not refused"
    end
    local rep = f.state.rep
    if type(rep) ~= "table" then return NS, "use Set it up first (it notes your standings)" end
    local moved = standingMoved(rep, (f.s.rc_standing or {}).factions)
    if #moved > 0 then return false, "standing changed: " .. names(moved) end
    return true, "turned away: the visit closed as refused, standing unchanged"
end

-- At the door (A-Life 1.4, the base one of its houses): they come and wait at the door, and taking them in settles A-Life's
-- visit as jimmy_joined with them residents. A walk-up isn't this route: not set up.
function V.refugee_door(f, ctx)
    local s = f.s.rc_refugees or {}
    if not s.hasBase then return NS, "no base of yours near you" end
    local since = refugeeSince(f)
    if since == nil then return NS, "use Set it up first (it sends the party)" end
    local free = tonumber(s.freeBeds)
    if free == nil then return NS, "the base's beds aren't counted yet" end
    if free < 1 then return NS, "no free bed at your base (the test base needs one)" end
    local l = s.latest
    if not openedSince(l, since) then
        if ctx.final then return NS, "no refugee visit came from Set it up: the send was refused (a cooldown, a raid, another visit open)" end
        return nil, "waiting for Set it up's party to come"
    end
    if l.via ~= "alife" then return NS, "they walked up: this base isn't one of A-Life's houses (From my house, then Set it up)" end
    if l.open then
        if l.phase == "waiting" then
            if ctx.final then return false, "at the door, not taken in yet (talk through the door, or right-click them)" end
            return nil, "at the door: take them in"
        end
        if ctx.final then return false, "still on the way to the door (" .. tostring(l.phase) .. ")" end
        return nil, "on the way to the door (" .. tostring(l.phase) .. ")"
    end
    if l.reason ~= "joined" then return false, "turned away at the door (the visit closed as " .. tostring(l.reason) .. ")" end
    if l.settledAs ~= "jimmy_joined" then return false, "A-Life's visit wasn't settled as jimmy_joined (" .. tostring(l.settledAs) .. ")" end
    local bad = refugeesWrong(l.people)
    if #bad > 0 then return false, names(bad) end
    return true, fmt("taken in at the door: %d resident(s), A-Life's visit settled as jimmy_joined", #(l.people or {}))
end

-- The quartermaster (0.8.0), read off the drop box of your nearest base (rc_dropbox).
-- What was put in the drop box has gone into the stores of its kind: nothing a marked store would take is left in it.
function V.qm_sorted(f, ctx)
    local s = f.s.rc_dropbox or {}
    if not s.marked then return NS, "no drop box at your nearest base: use Set it up" end
    if (s.workers or 0) == 0 then return NS, "nobody works as the quartermaster: use Set it up" end
    if not s.loaded then
        if ctx.final then return NS, "the drop box isn't loaded" end
        return nil, "the drop box isn't loaded"
    end
    if (s.gap or 99) <= RCA.qmNear then
        if ctx.final then return NS, fmt("you stayed %d tiles from the drop box: nothing is sorted with you that close", s.gap) end
        return nil, "waiting for you to walk off (4 tiles or more from the drop box)"
    end
    local left = fmt("%d thing(s) in the drop box, %d of them for a store", s.items or 0, s.sortable or 0)
    if (s.sortable or 0) == 0 then return true, "sorted: " .. left end
    if ctx.final then return false, left end
    return nil, left
end

-- Watched while you stand at the drop box: what's in it for a store stays there.
function V.qm_kept(f, ctx)
    local s, sm = f.s.rc_dropbox or {}, ctx.samples
    if not s.marked then return NS, "no drop box at your nearest base: use Set it up" end
    if not s.loaded then
        if ctx.final then return NS, "the drop box isn't loaded" end
        return nil, "the drop box isn't loaded"
    end
    if (s.gap or 99) > RCA.qmNear then
        if ctx.final then return NS, "you weren't within 3 tiles of the drop box" end
        return nil, fmt("stand within 3 tiles of the drop box (%s tiles now)", tostring(s.gap or "?"))
    end
    sm.first = sm.first or s.sortable or 0
    sm.looks = (sm.looks or 0) + 1
    if sm.first == 0 then return NS, "nothing in the drop box for a store: use Set it up" end
    if (s.sortable or 0) < sm.first then
        return false, fmt("sorted while you stood %d tiles from it: %d of %d left", s.gap or 0, s.sortable or 0, sm.first)
    end
    if ctx.final then return true, fmt("all %d stayed while you stood by it (%d looks)", sm.first, sm.looks) end
    return nil, fmt("%d thing(s) for a store, still in the drop box", s.sortable or 0)
end

-- The rotten food went to the compost bin: none left in the drop box or the Food stores.
function V.qm_composted(f, ctx)
    local s = f.s.rc_dropbox or {}
    local bin = type(s.bin) == "table" and s.bin or {}
    if not bin.marked then return NS, "no compost bin: mark a composter at the base Store > Compost bin" end
    if not s.marked then return NS, "no drop box at your nearest base: use Set it up" end
    if (s.workers or 0) == 0 then return NS, "nobody works as the quartermaster: use Set it up" end
    if not bin.loaded then
        if ctx.final then return NS, "the compost bin isn't loaded" end
        return nil, "the compost bin isn't loaded"
    end
    local seen = fmt("%d rotten thing(s) left in the drop box and the Food stores; the bin holds %d%s", s.rotten or 0, bin.items or 0,
        bin.compost ~= nil and fmt(", compost %.0f", bin.compost) or "")
    if (s.rotten or 0) == 0 and ((bin.items or 0) > 0 or (tonumber(bin.compost) or 0) > 0) then return true, seen end
    if ctx.final then return false, seen end
    return nil, seen
end

-- Tools from the stores (0.8.0), read off your nearest base's residents (rc_base): someone at work holds a tool for that
-- job, taken out of a Tools store, and their work block shows that tool in their hand (the act's prop, which other players
-- see too). A worker holding their job's tool with a block showing another (or none) fails at the end; nobody holding one
-- is not set up (no tool job at work, no tool in a Tools store yet: a tick takes it out, so it keeps looking).
function V.work_tool(f, ctx)
    local s = f.s.rc_base or {}
    if s.base == nil then return NS, "no base near you" end
    local holding, wrong
    for _, r in ipairs(s.residents or {}) do
        if r.tool ~= nil and r.toolJob ~= nil and r.dayAct == "work" and r.dayJob == r.toolJob then
            if r.dayTool == r.tool then
                return true, fmt("%s works as %s holding %s, shown in their hand", tostring(r.name), tostring(r.dayJob), tostring(r.tool))
            end
            wrong = r
        elseif r.tool ~= nil then
            holding = r
        end
    end
    if wrong ~= nil then
        local seen = fmt("%s holds %s for %s, but their work act shows %s", tostring(wrong.name), tostring(wrong.tool), tostring(wrong.toolJob),
            tostring(wrong.dayTool or "no tool"))
        if ctx.final then return false, seen end
        return nil, seen
    end
    if holding ~= nil then
        local seen = fmt("%s holds %s for %s but has no work block of it", tostring(holding.name), tostring(holding.tool), tostring(holding.toolJob))
        if ctx.final then return NS, seen end
        return nil, seen
    end
    if ctx.final then return NS, "nobody at work holds a tool from a Tools store: use Set it up (a tool in a Tools store, a worker now)" end
    return nil, "waiting for a worker to take their tool out (the 10-minute job tick)"
end

-- A-Life 1.5 (0.8.0): its talk window, journal and right-click menu, read off this machine (G.alife15). Without the part
-- a test needs (A-Life 1.4.6) it's NOT SET UP: the step needs A-Life 1.5.
local function needs15(a, what) return NS, fmt("needs A-Life 1.5's %s (A-Life %s here): skip this step", what, tostring(a.version or "?")) end

-- The talk window's hooks are in: Esc back from the Trade window beside it (talk_grid), the Trade row's own words (hand_gifts).
-- It watches for that window to open (a.talk: RCA.tradeTab) and passes once Let's trade. is offered in one of its tabs
-- without A-Life's own swap row (FB_TRADE) beside it (that fails at once: ours replaces it).
-- At the end: offered by its show rule but in no tab fails (hidden, as A-Life's question pool did); never offered to
-- whoever you talked to, or no such window opened, is NOT SET UP.
function V.ui2_talk(f, ctx)
    local a = f.c.alife15 or {}
    if not a.ui2 then return needs15(a, "talk window") end
    if not a.grid then return NS, "Trade and Equip are both off: nothing of ours in the talk window" end
    if not a.escHook then return RCA.hard("A-Life 1.5's talk window is there, but Esc beside the Trade window isn't hooked (talk_grid)") end
    if a.trade and a.style and not a.styleHook then return RCA.hard("the Trade row's words aren't kept (TalkStyle.variant not hooked)") end
    if a.pool and not a.poolHook then return RCA.hard("A-Life's question pool is there, but our rows aren't put back in its tabs (talk_pool)") end
    if not a.trade then return NS, "Trade is off: no Let's trade. to look for" end
    local sm, t = ctx.samples, a.talk
    if type(t) == "table" and t.open then
        sm.opened = true
        if t.tab ~= nil and t.swap ~= nil then
            return false, fmt("Let's trade. is in its %s tab, but A-Life's Swap something with me is offered too (%s)", tostring(t.tab), tostring(t.swap))
        end
        if t.tab ~= nil then return true, fmt("Let's trade. is offered in its %s tab; Esc beside the Trade window and the row's words by eye", tostring(t.tab)) end
        if t.offered == true then sm.missed = true elseif t.offered == false then sm.notOffered = true end
    end
    if not ctx.final then return nil, "waiting for A-Life 1.5's talk window with someone you can trade with" end
    if sm.missed then return false, "Let's trade. is offered (its show rule says yes) but in none of the window's tabs" end
    if sm.notOffered then return NS, "Let's trade. wasn't offered to whoever you talked to (hostile, no faction, a visitor): talk to the neutral NPC" end
    return NS, "no A-Life 1.5 talk window opened while it watched: run the test, then talk to the neutral NPC"
end

-- A message of ours showed as the journal's card while it watched (a card keyed "jeem:" up in UI2Notify.stack) and has
-- its row in the Log (UI2Notify.history), counted from the first look. At the end: a new row with no card seen fails (in
-- the Log, but nothing on screen); no new row is NOT SET UP (no message of ours came while it watched).
function V.journal_notice(f, ctx)
    local a = f.c.alife15 or {}
    if not a.notice then return needs15(a, "journal") end
    local sm = ctx.samples
    if sm.rows == nil then sm.rows = tonumber(a.journal) or 0 end
    if (tonumber(a.cards) or 0) > 0 then sm.card = a.cardTitle or "?" end
    local rows = (tonumber(a.journal) or 0) - sm.rows
    if sm.card ~= nil and rows > 0 then return true, fmt("a card of ours showed (%s), %d new row(s) in the Log", tostring(sm.card), rows) end
    if not ctx.final then return nil, fmt("waiting for a message of ours (%d new row(s) so far)", rows) end
    if rows > 0 then return false, fmt("%d new row(s) of ours in the Log, but no card showed", rows) end
    return NS, "no message of ours came while it watched: run the test, then Set it up (or trade, call the medic)"
end

-- Where the last Trade / Medical Check entry went (Menu.lastPlaced): in A-Life's submenu after Talk, or after its entries
-- at the top while its right-click menu is off.
function V.menu_place(f)
    local a = f.c.alife15 or {}
    if not a.builder then return needs15(a, "right-click menu") end
    if a.placed == "alife_menu" then return true, "in A-Life's submenu, right after Talk" end
    if a.placed == "after_alife" then return true, "at the top of the menu, right after A-Life's entries (its right-click menu is off)" end
    if a.placed == "bottom" then return false, "at the bottom of the menu: no entry of A-Life's to go after" end
    return NS, "no Trade or Medical Check entry made yet: right-click near someone you can trade with or one of your people"
end

-- My people in A-Life 1.5's Journal (f.c.journal: G.journal): our tab listed and showing, and want (a section id, or nil
-- for any) the section shown with its panel in the journal, or People drawn in the Companions look. Not open on our tab,
-- or on another section: NOT SET UP (what to do). The tab not hooked in where the journal is: a hard fail.
function RCA.journalSection(f, want)
    local a = f.c.journal or {}
    if not a.journal then return needs15(a, "Journal") end
    if not a.featureOn then return NS, "Residents and Standing are both off: My people has no tab" end
    if not a.tabHook then return RCA.hard("A-Life 1.5's Journal is there, but our tab isn't hooked in (" .. tostring(a.tabStatus) .. ")") end
    if not a.uiOn then return NS, "A-Life's tabbed journal is off (its journalui_journal experiment): My people opens as its own window" end
    if not a.listed then return false, "the Journal's tabs don't list My people" end
    if not a.open or not a.onTab then return NS, "the Journal isn't open on My people: right-click > My people, then Run test" end
    if want ~= nil and a.section ~= want then
        return NS, fmt("My people shows %s: click its %s tab, then Run test", tostring(a.section), want)
    end
    if not a.held then return false, "the Journal is on My people but holds no panel of ours (did a report come?)" end
    if a.section == "people" and a.peopleView then return true, fmt("People is drawn in the Companions look (%d people on the rail)", tonumber(a.rail) or 0) end
    if not a.attached then return false, fmt("the %s section's panel isn't in the Journal", tostring(a.section)) end
    if a.panelShown ~= true then return false, fmt("the %s section's panel is in the Journal but hidden", tostring(a.section)) end
    return true, fmt("My people's %s section is in the Journal, %d x %d", tostring(a.section), tonumber(a.boxW) or 0, tonumber(a.boxH) or 0)
end

function V.journal_tab(f) return RCA.journalSection(f, nil) end
for _, id in ipairs({ "home", "people", "schedule", "bases", "missions", "reputation", "news" }) do
    V["journal_" .. id] = function(f) return RCA.journalSection(f, id) end
end

-- The Journal resizes, never under its minimum, and opened at the size kept for you (made to fit this screen).
function V.journal_size(f)
    local a = f.c.journal or {}
    if not a.journal then return needs15(a, "Journal") end
    if not a.sizeHook then return RCA.hard("A-Life 1.5's Journal is there, but its resize isn't hooked (" .. tostring(a.sizeStatus) .. ")") end
    if not a.open then return NS, "the Journal isn't open: open it, then Run test" end
    if not a.resizable then return false, "the Journal has no resize handles" end
    if a.w < a.minW or a.h < a.minH then return false, fmt("the Journal is %d x %d, under its minimum %d x %d", a.w, a.h, a.minW, a.minH) end
    if a.keptW == nil then return NS, "no size kept yet: drag the Journal's corner, close it, open it again, then Run test" end
    if a.keptW ~= a.w or a.keptH ~= a.h or a.keptX ~= a.x or a.keptY ~= a.y then
        return false, fmt("the Journal is %d x %d at %d,%d, but %d x %d at %d,%d was kept", a.w, a.h, a.x, a.y, a.keptW, a.keptH, a.keptX, a.keptY)
    end
    return true, fmt("the Journal opened at the kept %d x %d (its minimum %d x %d)", a.w, a.h, a.minW, a.minH)
end

-- A-Life 1.4.6: My people opened as its own window, and neither journal hook marked anything missing.
function V.journal_fallback(f)
    local a = f.c.journal or {}
    if a.journal then return NS, fmt("needs A-Life 1.4.6 (A-Life %s here): skip this step", tostring(a.version or "?")) end
    if a.tabStatus ~= nil or a.sizeStatus ~= nil then
        return false, fmt("the journal hooks left a status on 1.4.6: %s / %s", tostring(a.tabStatus), tostring(a.sizeStatus))
    end
    if not a.window then return NS, "My people isn't open: right-click > My people, then Run test" end
    return true, "My people opened as its own window; nothing marked missing"
end

-- ---------------------------------------------------------------- this machine's facts
local G = RCA.gather

-- A-Life 1.5's Journal, our tab in it, My people's panel and the journal's size (V.journal_*).
-- People's portrait (JournalPeople.syncPortrait): the person picked, standing near (their body loaded here), stands in the
-- header as a live model; a portrait of anyone else, or none for someone near, fails. Someone not near: NOT SET UP (pick
-- someone beside you). Without the 3D model class: NOT SET UP.
function V.journal_portrait(f)
    local ok, why = RCA.journalSection(f, "people")
    if ok ~= true then return ok, why end
    local a = f.c.journal or {}
    if not a.peopleView then return NS, "People shows the window's own panel in the Journal (an A-Life piece is missing): no header to check" end
    if a.has3D ~= true then return NS, "this game has no ISUI3DModel: the header shows a silhouette" end
    if a.pickedUid == nil then return NS, "nobody is picked on People: pick someone standing beside you, then Run test" end
    if a.portraitUid ~= nil and a.portraitUid ~= a.pickedUid then
        return false, fmt("the header shows someone else's body (%s, picked %s)", tostring(a.portraitUid), tostring(a.pickedUid))
    end
    if not a.near then
        if a.portraitUid ~= nil then return false, "the header shows a body for someone not near" end
        return NS, fmt("%s isn't near (no body here): the header shows a silhouette. Pick someone beside you, then Run test", tostring(a.pickedName or a.pickedUid))
    end
    if a.portraitUid == a.pickedUid and a.portraitShown then return true, fmt("%s stands in the header", tostring(a.pickedName or a.pickedUid)) end
    return false, fmt("%s is near, but the header shows no model of them", tostring(a.pickedName or a.pickedUid))
end

function G.journal()
    local A = type(ProjectALife) == "table" and ProjectALife or {}
    local M, ui = A.UI2Missions, A.JournalUi
    local JT, JS, W, Geo = J.JournalTab, J.JournalSize, J.FactionWindow, J.WindowGeom
    local journal = type(M) == "table" and type(M.Journal) == "table"
    local out = { version = J.alifeVersion(), journal = journal, featureOn = JT ~= nil and JT.featureOn(),
        tabHook = J.wrapped["residents_journal:ProjectALife.JournalUi.tabs"] ~= nil, tabStatus = J.status.residents_journal,
        sizeHook = J.wrapped["journal_size:ProjectALife.UI2Missions.Journal.update"] ~= nil, sizeStatus = J.status.journal_size }
    if journal and type(ui) == "table" and type(ui.on) == "function" then
        local okOn, on = pcall(ui.on)
        out.uiOn = okOn and on == true
        local okT, tabs = pcall(ui.tabs)
        for _, t in ipairs(okT and type(tabs) == "table" and tabs or {}) do
            if type(t) == "table" and JT ~= nil and t.id == JT.TAB then out.listed = true end
        end
    end
    local fw = W and W.window or nil
    local _, fwShown = J.call(fw, "isVisible")
    out.window = fw ~= nil and fw.jimmyEmbedded ~= true and fwShown == true
    local win = journal and M.journal or nil
    if type(win) ~= "table" or JT == nil or JS == nil or Geo == nil or W == nil then return out end
    local _, shown = J.call(win, "isVisible")
    out.open, out.onTab, out.resizable = shown == true, win.tab == JT.TAB, win.resizable == true
    local g = Geo.geometry(win) or { x = 0, y = 0, w = 0, h = 0 }
    out.x, out.y, out.w, out.h = g.x, g.y, g.w, g.h
    out.minW, out.minH = tonumber(win.minimumWidth) or 0, tonumber(win.minimumHeight) or 0
    local sw, sh = JS.screen()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local kept = Geo.restore(Geo.read(JS.geomId, player), out.minW, out.minH, sw, sh)
    if kept ~= nil then out.keptX, out.keptY, out.keptW, out.keptH = kept.x, kept.y, kept.w, kept.h end
    out.section, out.held = W.section, JT.holds(win)
    out.attached = out.held and W.window.jimmyAttached == win
    out.peopleView = W.section == "people" and J.JournalPeople.can()
    local model = J.JournalPeople.lastModel
    out.rail = type(model) == "table" and #(model.rail or {}) or 0
    out.has3D = type(ISUI3DModel) == "table"
    out.pickedUid = type(model) == "table" and model.uid or nil
    out.pickedName = type(model) == "table" and type(model.header) == "table" and model.header.name or nil
    out.near = out.pickedUid ~= nil and not (model.away) and type(W.findShell) == "function" and W.findShell(out.pickedUid) ~= nil
    local pic = J.JournalPeople.portrait
    out.portraitUid = type(pic) == "table" and pic.shell ~= nil and pic.uid or nil
    local _, picShown = J.call(type(pic) == "table" and pic.model or nil, "isVisible")
    out.portraitShown = picShown == true
    local panel = out.attached and W.sectionPanelOf(W.section) or nil
    local _, panelShown = J.call(panel, "isVisible")
    out.panelShown = panelShown == true
    out.boxW, out.boxH = W.w, W.h
    return out
end

function G.status()
    local out = {}
    for _, id in ipairs(J.featureOrder or {}) do
        if J.enabled(id) and J.status[id] ~= nil then out[id] = tostring(J.status[id]) end
    end
    return out
end

function G.options()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALifeJimmy or nil
    local out = {}
    for _, name in ipairs(RCA.options071) do if type(vars) == "table" then out[name] = vars[name] end end
    return out
end

function G.me(player)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    local _, z = J.call(player, "getZ")
    local bandaged, treated = RCSu.bandagedParts(player)
    return { x = tonumber(x), y = tonumber(y), z = tonumber(z), hour = J.timeOfDay(), bandaged = bandaged, treated = treated }
end

-- A-Life 1.5's follow catch-up on this machine: whether its Movement has the rule, and Friendlies' counts.
function G.follow_jog15()
    local movement = ProjectALife and ProjectALife.Movement
    local F = J.Friendlies
    local m = type(F) == "table" and type(F.metrics) == "table" and F.metrics or {}
    return { has15 = type(movement) == "table" and type(movement.followCatchup) == "table", dropped = m.catchupDropped or 0,
        ran = m.ran or 0, missing = type(F) ~= "table" or nil }
end

-- Residents this machine runs that NpcPurpose gave a day of its own lately (Features/Ownership O.purposeSeen): on an MP
-- client the residents the server delegated here, whose day is decided here. side "client" there, else "local".
function G.ownership()
    local O = J.Ownership
    local out = { side = (type(isClient) == "function" and isClient()) and "client" or "local", run = 0, withTrip = {} }
    if type(O) ~= "table" or out.side ~= "client" then return out end
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local now = J.nowMs()
    for _, uid in ipairs(J.aiUids()) do
        local record = reg and type(reg.peek) == "function" and reg.peek(uid) or (reg and type(reg.read) == "function" and reg.read(uid)) or nil
        if type(record) == "table" and type(J.jimmyField(record.memory, "jimmyResident")) == "table" then
            out.run = out.run + 1
            if O.purposeSeen(uid, now) and #out.withTrip < 5 then out.withTrip[#out.withTrip + 1] = J.nameOf(record, tostring(uid)) end
        end
    end
    return out
end

-- The tower shot's state on this machine (Residents/TowerShot.lua): its mode and its counts.
function G.tower_shot()
    local t = J.Residents and J.Residents.towerShot
    if type(t) ~= "table" then return { missing = true } end
    local m = type(t.metrics) == "table" and t.metrics or {}
    return { mode = t.mode(), rule = type(t.alifeRule) == "function" and t.alifeRule() or nil, opened = m.opened, refused = m.refused,
        lastWhy = t.lastWhy }
end

-- The talk window open on this machine if it is A-Life 1.5's own (isUI2): { open, offered (Let's trade.'s show rule for
-- them), tab (the tab it is offered in, or nil), swap (the tab A-Life's own swap row FB_TRADE is in, or nil) }, read through the window's own tabs and lists (its marks put back).
function RCA.tradeTab(win)
    local A = type(ProjectALife) == "table" and ProjectALife or {}
    local intents, talk2 = A.TalkIntents, A.UI2Talk
    local out = { open = true }
    -- (a window answering, asking, picking a gift or running a tree shows other rows, and a check A-Life puts on the row
    -- may lock or hide it: no reading of offered for this look, so a miss isn't counted)
    local checks = A.TalkChecks
    if win.pending ~= nil or win.askEmbed ~= nil or win.giftPicker ~= nil or win.treeRun ~= nil
            or (type(checks) == "table" and type(checks.options) == "table" and checks.options.ASK_TRADE ~= nil) then
        return out
    end
    local trade
    for _, c in ipairs(type(intents) == "table" and type(intents.choices) == "table" and intents.choices or {}) do
        if type(c) == "table" and c.id == "ASK_TRADE" then trade = c end
    end
    if trade == nil or type(intents.offered) ~= "function" or type(win.view) ~= "function" then return out end
    local okV, view = pcall(win.view, win)
    if okV and type(view) == "table" then
        view.topic = type(intents.groupOf) == "function" and intents.groupOf(trade) or trade.topic
        local okO, offered = pcall(intents.offered, trade, view)
        out.offered = okO and offered == true
    end
    if type(talk2) ~= "table" or type(talk2.groupsFor) ~= "function" or type(win.available) ~= "function" then return out end
    local marks = win.marks
    local okT, tabs = pcall(talk2.groupsFor, win)
    for _, tab in ipairs(okT and type(tabs) == "table" and tabs or {}) do
        local okA, list = pcall(win.available, win, tab.topic)
        for _, row in ipairs(okA and type(list) == "table" and list or {}) do
            if type(row) == "table" and row.id == "ASK_TRADE" and out.tab == nil then out.tab = tab.topic end
            if type(row) == "table" and row.id == "FB_TRADE" and out.swap == nil then out.swap = tab.topic end
        end
    end
    win.marks = marks
    return out
end

-- A-Life 1.5's parts and our hooks on them (V.ui2_talk, V.journal_notice, V.menu_place).
function G.alife15()
    local A = type(ProjectALife) == "table" and ProjectALife or {}
    local ui2 = type(A.UI2Talk) == "table" and A.UI2Talk.Window or nil
    local notify = type(A.UI2Notify) == "table" and A.UI2Notify or nil
    local rows = 0
    for _, row in ipairs(notify ~= nil and type(notify.history) == "table" and notify.history or {}) do
        if type(row) == "table" and string.sub(tostring(row.key or ""), 1, 5) == "jeem:" then rows = rows + 1 end
    end
    local cards, cardTitle = 0, nil
    for _, card in ipairs(notify ~= nil and type(notify.stack) == "table" and notify.stack or {}) do
        if type(card) == "table" and string.sub(tostring(card.key or ""), 1, 5) == "jeem:" then cards, cardTitle = cards + 1, card.title end
    end
    local builder = A.MenuBuilder
    local menu = type(A.TalkMenu) == "table" and A.TalkMenu.instance or nil
    local talk = nil
    if type(menu) == "table" and menu.isUI2 == true and J.has(menu, "isVisible") then
        local okS, shown = pcall(menu.isVisible, menu)
        if okS and shown == true then talk = RCA.tradeTab(menu) end
    end
    return { version = J.alifeVersion(), ui2 = type(ui2) == "table", grid = J.enabled("hand_gifts") or J.enabled("equip"),
        trade = J.enabled("hand_gifts"), escHook = J.wrapped["talk_grid:ProjectALife.UI2Talk.Window.onKeyRelease"] ~= nil,
        style = type(A.TalkStyle) == "table" and type(A.TalkStyle.variant) == "function",
        styleHook = J.wrapped["hand_gifts:ProjectALife.TalkStyle.variant"] ~= nil,
        notice = type(A.Notice) == "table" and type(A.Notice.line) == "function", journal = rows, cards = cards, cardTitle = cardTitle,
        builder = type(builder) == "table" and type(builder.rank) == "function", placed = J.Menu and J.Menu.lastPlaced or nil,
        pool = type(A.UI2TalkPool) == "table" and type(A.UI2TalkPool.on) == "function",
        poolHook = J.wrapped["talk_pool:ProjectALife.UI2Talk.Window.available"] ~= nil, talk = talk }
end

-- The A-Life orders this machine holds: { [uid] = kind }.
function G.orders()
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local out = {}
    for uid, order in pairs(decisions and type(decisions.orders) == "table" and decisions.orders or {}) do
        if type(order) == "table" then out[uid] = tostring(order.kind or "order") end
    end
    return out
end

-- Night lights' own reading of where a resident is: inside one of their base's buildings on its floor (QuietSleep's
-- inBuilding), and "asleep" or "sitting" (its asleep / seated).
function RCA.restingOf(sub)
    local Q = J.Residents and J.Residents.quietSleep or nil
    if Q == nil then return nil end
    if type(Q.seated) == "function" and Q.seated(sub.shell) then return "sitting" end
    if type(Q.asleep) == "function" then
        local ok, asleep = pcall(Q.asleep, sub.record, sub.shell)
        if ok and asleep then return "asleep" end
    end
    return nil
end
function RCA.indoorsOf(sub, x, y, z)
    local Q = J.Residents and J.Residents.quietSleep or nil
    local resident = J.Residents and J.Residents.residentOf(sub.record) or nil
    if Q == nil or type(Q.inBuilding) ~= "function" or resident == nil or tonumber(x) == nil then return false end
    return Q.inBuilding(resident.baseId, math.floor(x), math.floor(y), J.floorOf(z)) == true
end

function G.radio()
    local RM = J.RadioMenu
    return RM and RM.heard or nil
end

-- A resident's body at home: { at (HomeCalm's H.atHome), quiet (no threat: H.quiet) }, { off = true } with
-- Residents_HomeCalm off, { missing = true } when HomeCalm isn't loaded.
function RCA.homeOf(sub)
    local H = J.Residents and J.Residents.homeCalm or nil
    if H == nil or type(H.atHome) ~= "function" or type(H.quiet) ~= "function" then return { missing = true } end
    if not H.on() then return { off = true } end
    return { at = H.atHome(sub.record, sub.shell) == true, quiet = H.quiet(sub.record, sub.shell) == true }
end

-- A resident's body at the base edge: { free (no order, mission, job or muster point: SafeBase's C.belongs without the
-- distance), out
-- (tiles past their base's bounds, C.outsideBy), fighting (A-Life's decision state) }, or { missing = true } when the
-- base edge isn't loaded.
function RCA.edgeOf(sub, x, y, state)
    local R = J.Residents
    local C = R and R.calm or nil
    if R == nil or R.baseEdge == nil or C == nil or type(C.outsideBy) ~= "function" then return { missing = true } end
    local m = type(sub.record) == "table" and type(sub.record.memory) == "table" and sub.record.memory or {}
    local free = type(m.jimmyResident) == "table" and m.jimmyMission == nil and type(m.jimmyOrder) ~= "table" and m.jimmyJob == nil
        and R.alarmLead(sub.record) == nil   -- (a muster point lets them out)
    return { free = free, out = C.outsideBy(m, x, y), fighting = type(state) == "table" and state.kind == "combat" }
end

-- What A-Life's armour says about a body: { piece (the full type of a worn piece with bullet defense of its own, or nil),
-- value (ProjectALife.Armor.protection on the upper torso against a bullet), source ("engine" or "model"), enabled (its
-- NPC armour option) }, or { missing = true } when its Armor isn't loaded.
function RCA.armorOf(shell)
    local A = ProjectALife and ProjectALife.Armor
    if A == nil or type(A.protection) ~= "function" or type(A.items) ~= "function" then return { missing = true } end
    local piece
    local okItems, items = pcall(A.items, shell)
    for _, item in ipairs(okItems and type(items) == "table" and items or {}) do
        local _, defense = J.call(item, "getBulletDefense")
        if piece == nil and (tonumber(defense) or 0) > 0 then
            local _, full = J.call(item, "getFullType")
            piece = tostring(full)
        end
    end
    local okP, value, source = pcall(A.protection, shell, "Torso_Upper", "bullet")
    local okE, enabled = pcall(A.enabled)
    return { piece = piece, value = okP and tonumber(value) or 0, source = okP and source or nil, enabled = not okE or enabled ~= false }
end

-- The NPC bodies this machine runs near you: { uid, name, resident, x, y, z, hand, ranged, ammo, reserve (A-Life's spare
-- rounds for the hand's slot), flashlight, indoors, resting, aimingAtMe, followsMe, armor (RCA.armorOf) }.
-- Seated in that vehicle (the player's; false when they're on foot). Read as A-Life reads it (Residents/EscortRide.lua
-- ER.seatOf: a multiplayer client keeps the seat in A-Life's records, not on the body).
function RCA.inCar(shell, car)
    if car == nil then return false end
    local ER = J.EscortRide
    local theirs
    if type(ER) == "table" and type(ER.seatOf) == "function" then theirs = ER.seatOf(shell)
    else local _, v = J.call(shell, "getVehicle") theirs = v end
    return theirs ~= nil and theirs == car
end

-- On an Escort me mission with that player (their follow order, as this machine has it).
function RCA.escorts(memory, key)
    local o = J.jimmyField(memory, "jimmyOrder")
    return type(o) == "table" and o.kind == "follow" and o.source == "mission" and key ~= nil and o.player == key
end

function G.shells(player)
    local out = {}
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local states = decisions and type(decisions.states) == "table" and decisions.states or {}
    local orders = decisions and type(decisions.orders) == "table" and decisions.orders or {}
    local _, myCar = J.call(player, "getVehicle")
    local myKey = J.playerKey(player)
    for _, sub in ipairs(J.SelfTest.subjects(player, RCA.nearTiles)) do
        local m = type(sub.record.memory) == "table" and sub.record.memory or {}
        local _, x = J.call(sub.shell, "getX")
        local _, y = J.call(sub.shell, "getY")
        local _, z = J.call(sub.shell, "getZ")
        local _, item = J.call(sub.shell, "getPrimaryHandItem")
        local _, hand = J.call(item, "getFullType")
        local _, ammo = J.call(item, "getCurrentAmmoCount")
        local _, data = J.call(sub.shell, "getModData")
        local reserve = (type(data) == "table" and item ~= nil) and tonumber(data[J.reserveKey(data, item)]) or nil
        local st, order = states[sub.uid], orders[sub.uid]
        local resident = type(J.jimmyField(m, "jimmyResident")) == "table"
        local okI, indoors = pcall(RCA.indoorsOf, sub, x, y, z)
        local okR, resting = pcall(RCA.restingOf, sub)
        local okH, home = pcall(RCA.homeOf, sub)
        local okE, edge = pcall(RCA.edgeOf, sub, x, y, st)
        out[#out + 1] = { uid = sub.uid, name = J.nameOf(sub.record, sub.uid), resident = resident,
            x = tonumber(x), y = tonumber(y), z = tonumber(z), hand = (hand ~= "Base.BareHands") and hand or nil, ranged = RCSu.ranged(item),
            ammo = tonumber(ammo), reserve = reserve, flashlight = type(data) == "table" and data.ProjectALifeFlashlight == true,
            indoors = resident and okI and indoors == true, resting = resident and okR and resting or nil,
            aimingAtMe = type(st) == "table" and st.kind == "combat" and st.threat ~= nil and st.threat == player,
            followsMe = type(order) == "table" and order.kind == "follow" and order.player == player,
            armor = RCA.armorOf(sub.shell), conduct = type(data) == "table" and data.ProjectALifeConduct or nil,
            sneaking = type(data) == "table" and data.ProjectALifeSneakActive == true,
            intent = type(st) == "table" and st.intent or nil, home = okH and home or nil, edge = okE and edge or nil,
            inMyCar = RCA.inCar(sub.shell, myCar), escortsMe = RCA.escorts(m, myKey), companion = J.alifeCompanion(m) }
    end
    return out
end

-- ---------------------------------------------------------------- the tests: what each reads
RCA.checks = {
    features = { ask = { "rc_status" }, gather = { "status" } },
    house_base = { ask = { "rc_base" } },
    trader_visit = { ask = { "rc_traders" } },
    alarm = { ask = { "rc_base" } },
    radio_alarm = { ask = { "rc_base" } },
    beds = { ask = { "rc_base" } },
    no_aim = { gather = { "shells" } },
    tower_guard = { ask = { "rc_base", "rc_near" } },
    tower_shot = { gather = { "tower_shot" } },
    follow_jog15 = { gather = { "follow_jog15" } },
    rearm = { ask = { "rc_near" }, gather = { "shells" } },
    caffeine = { ask = { "rc_near" } },
    escort = { gather = { "me", "shells" } },
    lost = { ask = { "rc_base" }, gather = { "orders" } },
    night_lights = { gather = { "me", "shells" } },
    creator_name = { ask = { "rc_near" } },
    options = { gather = { "options" } },
    radio_status = { gather = { "radio" } },
    radio_come = { ask = { "rc_near" } },
    escort_ride = { gather = { "shells" } },
    companion_ride = { gather = { "shells" } },
    equip_lent = { ask = { "rc_near" } },
    equip_back = { ask = { "rc_near" } },
    vest_armor = { gather = { "shells" } },
    home_calm = { gather = { "shells" } },
    wake_home = { ask = { "rc_base" }, gather = { "orders" } },
    road_names = { ask = { "rc_near" } },
    base_edge = { gather = { "shells" } },
    onerep_parts = { ask = { "rc_standing" } },
    onerep_carried = { ask = { "rc_standing" } },
    onerep_hit = { ask = { "rc_standing" } },
    onerep_kept = { ask = { "rc_standing" } },
    onerep_off = { ask = { "rc_standing" } },
    rt_joined = { ask = { "rc_traders" } },
    rt_stall = { ask = { "rc_traders" }, gather = { "me" } },
    rt_credit = { ask = { "rc_traders" } },
    rt_off = { ask = { "rc_traders" } },
    disarmed = { ask = { "rc_near" }, gather = { "shells" } },
    medic_treated = { ask = { "rc_near" } },
    medic_me = { gather = { "me" } },
    relay_admin = { ask = { "rc_relay" } },
    alife15_ours = { ask = { "rc_ownership" }, gather = { "ownership" } },
    trade_blocked = { ask = { "rc_trade" } },
    refugee_party = { ask = { "rc_refugees" } },
    refugee_taken = { ask = { "rc_refugees", "rc_standing" } },
    refugee_away = { ask = { "rc_refugees", "rc_standing" } },
    refugee_door = { ask = { "rc_refugees" } },
    qm_sorted = { ask = { "rc_dropbox" } },
    qm_kept = { ask = { "rc_dropbox" } },
    qm_composted = { ask = { "rc_dropbox" } },
    work_tool = { ask = { "rc_base" } },
    ui2_talk = { gather = { "alife15" } },
    journal_notice = { gather = { "alife15" } },
    menu_place = { gather = { "alife15" } },
    journal_tab = { gather = { "journal" } },
    journal_home = { gather = { "journal" } },
    journal_people = { gather = { "journal" } },
    journal_schedule = { gather = { "journal" } },
    journal_bases = { gather = { "journal" } },
    journal_missions = { gather = { "journal" } },
    journal_reputation = { gather = { "journal" } },
    journal_news = { gather = { "journal" } },
    journal_size = { gather = { "journal" } },
    journal_fallback = { gather = { "journal" } },
    journal_portrait = { gather = { "journal" } },
}

-- 0.8.1: residents as A-Life 1.5's companions
RCA.checks.companion_away = { ask = { "rc_companions" } }
RCA.checks.companion_home = { ask = { "rc_companions" } }
RCA.checks.companion_moved_in = { ask = { "rc_companions" } }

-- ---------------------------------------------------------------- 0.8.1: playtest notes
-- The pantry's order (Residents/Stores.lua S.pantryFood), read off the server (rc_pantry): the four foods the setup tagged
-- come in RCA.pantryOrder (an apple half a day from stale, a new one, a stale one, a tin), however many of each there are.
RCA.pantryOrder = { "soon", "later", "stale", "keeps" }
RCA.checks.pantry_order = { ask = { "rc_pantry" } }
function V.pantry_order(f, ctx)
    local s = f.s.rc_pantry or {}
    if not s.base then return NS, "no base of yours near you: use Set it up" end
    if (tonumber(s.stores) or 0) == 0 then return NS, "your nearest base has no Food store: use Set it up" end
    local tags = type(s.tagged) == "table" and s.tagged or {}
    local seen = fmt("the pantry would take: %s (%d food in the Food stores)", #tags > 0 and table.concat(tags, ", ") or "none of the set-up food",
        tonumber(s.items) or 0)
    local place, got, last = {}, {}, 0
    for i, tag in ipairs(RCA.pantryOrder) do place[tag] = i end
    for _, tag in ipairs(tags) do
        local at = place[tag]
        if at ~= nil then
            if at < last then return false, seen end
            last, got[tag] = at, true
        end
    end
    for _, tag in ipairs(RCA.pantryOrder) do
        if not got[tag] then
            if ctx.final then return NS, seen .. ": Set it up puts the four foods in (the crew may have eaten some)" end
            return nil, seen
        end
    end
    return true, seen
end

-- Store roles on the loot window (BaseAreas/StoreLabels.lua), read off this machine's loot window while it watches: the
-- buttons whose container is a marked store, how many of them carry the role and the base's name, and the window's title
-- while a store is the container shown. { stores, labelled, names, selected, titleOk } or { missing = true }.
function G.store_label(player)
    local L = J.StoreLabels
    if type(L) ~= "table" or type(L.tileOf) ~= "function" then return { missing = true } end
    local _, num = J.call(player, "getPlayerNum")
    local okP, page = false, nil
    if type(getPlayerLoot) == "function" then okP, page = pcall(getPlayerLoot, tonumber(num) or 0) end
    local out = { stores = 0, labelled = 0, names = {} }
    if not okP or type(page) ~= "table" then return out end
    local shown = type(page.inventoryPane) == "table" and page.inventoryPane.inventory or nil
    for _, button in ipairs(type(page.backpacks) == "table" and page.backpacks or {}) do
        local x, y, z = L.tileOf(button.inventory)
        local st, base
        if x ~= nil then st, base = L.storeAt(x, y, z) end
        local role = st ~= nil and L.role(st.kinds) or nil
        if role ~= nil then
            local name = tostring(button.name or "")
            out.stores = out.stores + 1
            local labelled = string.find(name, role, 1, true) ~= nil and string.find(name, tostring(base.name or ""), 1, true) ~= nil
            if labelled then
                out.labelled = out.labelled + 1
                out.names[#out.names + 1] = name
            end
            if shown ~= nil and button.inventory == shown then
                out.selected = name
                out.titleOk = type(page.title) == "string" and string.find(page.title, role, 1, true) ~= nil
            end
        end
    end
    return out
end
RCA.checks.store_label = { gather = { "store_label" } }
function V.store_label(f, ctx)
    local t = f.c.store_label
    if type(t) ~= "table" or t.missing then return RCA.hard("the store labels (BaseAreas/StoreLabels.lua) aren't loaded") end
    local sm = ctx.samples
    sm.stores, sm.labelled = math.max(sm.stores or 0, tonumber(t.stores) or 0), math.max(sm.labelled or 0, tonumber(t.labelled) or 0)
    if t.selected ~= nil then sm.selected, sm.titleOk = t.selected, t.titleOk == true end
    if (tonumber(t.labelled) or 0) > 0 and t.labelled < t.stores then
        return false, fmt("%d of the %d stores in the loot window carry their role", t.labelled, t.stores)
    end
    if sm.selected ~= nil and sm.titleOk ~= true then return false, fmt("the window's title doesn't name the store shown (its button: %s)", sm.selected) end
    if sm.labelled > 0 and sm.selected ~= nil then return true, fmt("the loot window names %s, and its title the store shown", names(t.names)) end
    if not ctx.final then return nil, sm.labelled > 0 and "labelled: now click one of the stores in the loot window" or "waiting for you to open a store" end
    if sm.stores == 0 then return NS, "no marked store was in the loot window while it watched: open a store container" end
    if sm.labelled == 0 then return false, fmt("%d store(s) in the loot window, none labelled", sm.stores) end
    return NS, "the stores were labelled, but none was clicked to show its title"
end

-- Jewellery's worth (Services/GiftWorth.lua W.jewellery), read off real items made here: each of RCA.jewelleryTypes is kind
-- "valuables", plain < precious < gem, all worth something and less than a tin of beans; every trader type pays something
-- for the gem piece. { rows = { [tier] = { t, kind, standing } }, food, unpaid = { archetype } } or { missing = true }.
RCA.jewelleryTypes = { { "plain", "Base.Necklace_Crucifix" }, { "watch", "Base.WristWatch_Left_DigitalBlack" },
    { "precious", "Base.Necklace_Silver" }, { "gold", "Base.Ring_Left_RingFinger_Gold" }, { "gem", "Base.Necklace_GoldDiamond" } }
RCA.jewelleryFood = "Base.TinnedBeans"
function G.jewellery_worth()
    local W, Goods = J.GiftWorth, J.TraderGoods
    if type(W) ~= "table" or type(W.jewellery) ~= "function" or type(Goods) ~= "table" or type(instanceItem) ~= "function" then
        return { missing = true }
    end
    local out = { rows = {}, unpaid = {} }
    local function read(t)
        local ok, item = pcall(instanceItem, t)
        if not ok or item == nil then return nil end
        local kind, _, standing = W.worth(item)
        return { t = t, kind = kind, standing = tonumber(standing) or 0, item = item }
    end
    for _, row in ipairs(RCA.jewelleryTypes) do out.rows[row[1]] = read(row[2]) end
    local food = read(RCA.jewelleryFood)
    out.food = food and food.standing or nil
    local gem = out.rows.gem
    for _, id in ipairs(Goods.order) do
        if gem == nil or not (W.tradeValue(gem.item, Goods.wants(id)) > 0) then out.unpaid[#out.unpaid + 1] = id end
    end
    for _, r in pairs(out.rows) do r.item = nil end
    return out
end
RCA.checks.jewellery_worth = { gather = { "jewellery_worth" } }
function V.jewellery_worth(f)
    local t = f.c.jewellery_worth
    if type(t) ~= "table" or t.missing then return RCA.hard("GiftWorth's jewellery rule isn't loaded") end
    local rows, parts = type(t.rows) == "table" and t.rows or {}, {}
    for _, row in ipairs(RCA.jewelleryTypes) do
        local r = rows[row[1]]
        if r == nil then return false, fmt("%s couldn't be made (not in this game?)", row[2]) end
        parts[#parts + 1] = fmt("%s %s %.2f", (string.gsub(tostring(r.t), "^[^.]*%.", "")), tostring(r.kind), r.standing)
        if r.kind ~= "valuables" or not (r.standing > 0) then return false, fmt("%s isn't valued as jewellery: %s", r.t, table.concat(parts, "; ")) end
    end
    local seen = table.concat(parts, "; ") .. fmt("; a tin of beans %.2f", tonumber(t.food) or 0)
    if not (rows.plain.standing < rows.precious.standing and rows.precious.standing < rows.gem.standing) then return false, seen .. " (not plain < precious < gem)" end
    if t.food ~= nil and not (rows.gem.standing < t.food) then return false, seen .. " (a diamond necklace is worth a meal or more)" end
    if #(t.unpaid or {}) > 0 then return false, seen .. "; nothing paid by " .. names(t.unpaid) end
    return true, seen .. "; every trader type pays for it"
end

-- Followers match your gait (Friendlies F.paceFor, F.sneakFor), read on the machine running them: each follower of yours
-- whose pace was decided in the last RCA.gaitFreshMs, with your gait as it read it, the gap, our pace, A-Life's pace on the
-- body (ProjectALifePace) and whether it sneaks (ProjectALifeSneakActive). The verdict counts looks: while you walk they
-- mustn't run but to catch up, nor be more than RCA.gaitFarTiles behind while you walk on (drift: the catch-ups that follow it count as far
-- looks too), each in at most RCA.gaitBadShare of them; while you run they run, and while you sneak they sneak (A-Life's
-- stealth on), each in at least RCA.gaitGoodShare once seen RCA.gaitLooks times.
RCA.gaitFreshMs = 3000
RCA.gaitWalkLooks = 5
RCA.gaitLooks = 3
RCA.gaitBadShare = 0.2
RCA.gaitGoodShare = 0.6
RCA.gaitFarTiles = 6
function G.follow_gait(player)
    local F = J.Friendlies
    if type(F) ~= "table" or type(F.paced) ~= "table" or type(F.leaderOf) ~= "function" then return { missing = true } end
    local profile = ProjectALife and ProjectALife.SneakProfile
    local okS, stealth = false, nil
    if type(profile) == "table" and type(profile.enabled) == "function" then okS, stealth = pcall(profile.enabled) end
    local out = { rows = {}, stealth = not okS or stealth ~= false }
    local now, me = J.nowMs(), J.playerKey(player)
    for uid, r in pairs(F.paced) do
        local leader = F.leaderOf(uid)
        if type(r) == "table" and now - (tonumber(r.at) or 0) <= RCA.gaitFreshMs and leader ~= nil
                and (leader == player or (me ~= nil and J.playerKey(leader) == me)) then
            local _, data = J.call(J.shellOf(uid), "getModData")
            data = type(data) == "table" and data or {}
            out.rows[#out.rows + 1] = { uid = uid, gait = r.gait, gap = r.gap, decided = r.pace, catching = r.catching == true, moving = r.moving == true,
                asked = r.sneak == true, pace = data.ProjectALifePace, sneaking = data.ProjectALifeSneakActive == true }
        end
    end
    return out
end
RCA.checks.follow_gait = { gather = { "follow_gait" } }
function V.follow_gait(f, ctx)
    local t = f.c.follow_gait
    if type(t) ~= "table" or t.missing then return RCA.hard("Friendlies isn't loaded") end
    local sm = ctx.samples
    for _, k in ipairs({ "walk", "walkRan", "walkFar", "run", "runRan", "sneak", "sneakOn" }) do sm[k] = sm[k] or 0 end
    for _, r in ipairs(t.rows or {}) do
        local fast = r.pace == "run" or r.pace == "sprint"
        if r.gait == "walk" then
            sm.walk = sm.walk + 1
            if fast and not r.catching then sm.walkRan = sm.walkRan + 1 end
            if r.moving == true and (tonumber(r.gap) or 0) > RCA.gaitFarTiles then sm.walkFar = sm.walkFar + 1 end
        elseif r.gait == "run" or r.gait == "sprint" then
            sm.run = sm.run + 1
            if fast then sm.runRan = sm.runRan + 1 end
        elseif r.gait == "sneak" and r.decided == "walk" and t.stealth ~= false then
            sm.sneak = sm.sneak + 1
            if r.sneaking then sm.sneakOn = sm.sneakOn + 1 end
        end
    end
    local seen = fmt("you walking: they ran (not to catch up) in %d of %d looks, %d more than %d tiles behind; you running: they ran in %d of %d; you sneaking: they sneaked in %d of %d",
        sm.walkRan, sm.walk, sm.walkFar, RCA.gaitFarTiles, sm.runRan, sm.run, sm.sneakOn, sm.sneak)
    local walkBad = sm.walk > 0 and (sm.walkRan / sm.walk > RCA.gaitBadShare or sm.walkFar / sm.walk > RCA.gaitBadShare)
    local runBad = sm.run >= RCA.gaitLooks and sm.runRan / sm.run < RCA.gaitGoodShare
    local sneakBad = sm.sneak >= RCA.gaitLooks and sm.sneakOn / sm.sneak < RCA.gaitGoodShare
    if sm.walk >= RCA.gaitWalkLooks and sm.run >= RCA.gaitLooks and sm.sneak >= RCA.gaitLooks then
        if walkBad or runBad or sneakBad then return false, seen end
        return true, seen
    end
    if not ctx.final then return nil, seen end
    if sm.walk < RCA.gaitWalkLooks then return NS, seen .. ": walk with someone following you (and run, and sneak) while it watches" end
    if walkBad or runBad or sneakBad then return false, seen end
    return true, seen .. (sm.run < RCA.gaitLooks and " (no run seen)" or "") .. (sm.sneak < RCA.gaitLooks and " (no sneak seen)" or "")
end

-- Strangers kept out of bases (BaseAreas/Protection.lua), probed with made-up NPCs at the base you stand in: keep-out for a
-- stranger beside you, and for one who talks with you the way the game runs it (seen in the grounds, then a talk hold
-- with you that only the watch sees, as A-Life asks keep-out nothing meanwhile, then the hold cleared: they mustn't be
-- walked out for keep.engageGraceMs, and must be after it); on A-Life 1.5 a stranger's day-trip leg from 8 tiles
-- outside the base to where you stand and a resident's (NpcPurpose.startMove, through every wrap on it). The walk-up
-- offer is the server's (FollowBOffers runs there only): rc_base_offer asks its giver check with you as the player.
-- Nothing is spawned or walked: the probe's startMovement only notes that it was asked, and the counters the probes bump
-- are put back. { base, keepOut, manager, stranger, talker, talkerLater, alife15, hooks = { leg, poi }, legRefused,
-- residentLet } or { missing = true }.
RCA.probeOut = 8
RCA.probeTalkMs = 120000   -- the probe's talk: two minutes
function G.base_strangers(player)
    local P, B = J.BaseProtection, J.BaseAreas
    if type(P) ~= "table" or type(P.keepOutSpot) ~= "function" or type(P.watchOne) ~= "function" or type(B) ~= "table" then
        return { missing = true }
    end
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    px, py = tonumber(px), tonumber(py)
    local base = px and B.baseAt(px, py, 0) or nil
    local out = { base = base ~= nil, keepOut = J.enabled("base_protection") and J.opt("Base_KeepOut", true) == true }
    if base == nil or not out.keepOut then return out end
    local who = B.who(player)
    out.manager = B.canManage(base, who.key, who.faction, false)
    local function at(x, y) return { getX = function() return x end, getY = function() return y end, getZ = function() return 0 end } end
    local metrics = { trips = P.metrics.tripsRefused }
    local now, here = J.nowMs(), at(px, py)
    local stranger = { uid = "aljrc_keepout", memory = {} }
    local talker = { uid = "aljrc_keepout_talk", memory = {} }
    local function forget() for _, a in ipairs({ stranger, talker }) do P.insideSince[a.uid], P.engagedAt[a.uid], P.askedAt[a.uid] = nil, nil, nil end end
    forget()
    P.keepOutSpot(stranger, here, now)
    out.stranger = P.keepOutSpot(stranger, here, now + P.keep.lingerMs) ~= nil
    P.keepOutSpot(talker, here, now)
    local talkMs = RCA.probeTalkMs
    talker.memory.talkHoldPlayerKey, talker.memory.talkHoldUntilMs = who.key, now + talkMs + 4000
    P.watchOne(talker.uid, talker.memory, now + talkMs)
    talker.memory.talkHoldPlayerKey, talker.memory.talkHoldUntilMs = nil, nil
    local free = now + talkMs + 1
    out.talker = P.keepOutSpot(talker, here, free) == nil and P.keepOutSpot(talker, here, free + P.keep.lingerMs) == nil
    local after = now + talkMs + P.keep.engageGraceMs + 1
    P.keepOutSpot(talker, here, after)
    out.talkerLater = P.keepOutSpot(talker, here, after + P.keep.lingerMs) ~= nil
    forget()
    local purpose = ProjectALife and ProjectALife.NpcPurpose
    out.alife15 = type(purpose) == "table" and type(purpose.startMove) == "function"
    if out.alife15 then
        out.hooks = { leg = J.wrapped["base_protection:ProjectALife.NpcPurpose.startMove"] ~= nil,
            poi = J.wrapped["base_protection:ProjectALife.NpcPurpose.poiSearch"] ~= nil }
        local x1
        for _, a in ipairs(B.areasOf(base.id)) do x1 = math.min(x1 or a.x1, a.x1) end
        local from, asked = at((x1 or px) - RCA.probeOut, py), 0
        local context = { startMovement = function() asked = asked + 1 return { kind = "probe" } end }
        local target = { x = px, y = py, z = 0 }
        local okL, leg = pcall(purpose.startMove, { uid = "aljrc_trip", memory = {} }, from, context, target, "npclife_travel", {})
        out.legRefused = okL and leg == nil and asked == 0
        local okR, let = pcall(purpose.startMove, { uid = "aljrc_trip_home", memory = { jimmyResident = { baseId = base.id } } }, from,
            context, target, "npclife_travel", {})
        out.residentLet = okR and let ~= nil and asked == 1
    end
    P.metrics.tripsRefused = metrics.trips
    return out
end
RCA.checks.base_strangers = { ask = { "rc_base_offer" }, gather = { "base_strangers" } }
function V.base_strangers(f)
    local t = f.c.base_strangers
    local o = type(f.s) == "table" and f.s.rc_base_offer or nil
    if type(t) ~= "table" or t.missing then return RCA.hard("base protection (BaseAreas/Protection.lua) isn't loaded") end
    if not t.base then return NS, "you aren't standing in a base's grounds: use Set it up, or walk into your base" end
    if not t.keepOut then return NS, "base protection or Base_KeepOut is off in this world" end
    if t.manager == false then return NS, "the base you stand in isn't one of yours: stand in your own" end
    local parts = { fmt("keep-out: a stranger beside you %s; one who talked with you %s once the talk ended, %s after the grace",
        t.stranger and "is walked out" or "STAYS", t.talker and "stays" or "IS WALKED OUT AT ONCE", t.talkerLater and "goes" or "STILL STAYS") }
    local ok = t.stranger == true and t.talker == true and t.talkerLater == true
    if t.alife15 then
        local h = type(t.hooks) == "table" and t.hooks or {}
        parts[#parts + 1] = fmt("A-Life 1.5 hooks: day-trip legs %s, points of interest %s", h.leg and "in" or "MISSING", h.poi and "in" or "MISSING")
        parts[#parts + 1] = fmt("a stranger's day-trip leg to you %s, a resident's %s", t.legRefused and "refused" or "WALKED",
            t.residentLet and "walked" or "REFUSED")
        ok = ok and h.leg == true and h.poi == true and t.legRefused == true and t.residentLet == true
        if type(o) == "table" and o.offers then
            if not o.hooked then
                parts[#parts + 1] = "the server's walk-up offer check isn't hooked"
                ok = false
            elseif not o.inBase then
                parts[#parts + 1] = "the server didn't see you in a base"
                ok = false
            else
                parts[#parts + 1] = o.ok and "the server WOULD WALK a side-job giver UP to you" or fmt("the server walks no side-job giver up to you (%s)", tostring(o.why))
                ok = ok and o.ok ~= true and o.why == "jimmy_base"
            end
        end
    else
        parts[#parts + 1] = "A-Life 1.4.6: no day trips or walk-up offers to check"
    end
    return ok, table.concat(parts, "; ")
end
-- Saving a stranger from zombies, the aim (Aim calm's "rescue"): the neutral NPC the setup spawned, read on this machine
-- (single player: where A-Life's aim checks run). Whether you're aiming, the real zombies within Aim calm's reach of them
-- (Services/ZombieCrowd), Aim calm's answer for them, A-Life's AIMED_AT count (ThreatWatch.metrics.warned) and whether
-- they're hostile to you. { missing = true } without Aim calm or A-Life's ThreatWatch, { none = true } without the NPC.
function G.rescue_aim(player)
    local A, C = J.AimCalm, J.ZombieCrowd
    local watch, reg = ProjectALife and ProjectALife.ThreatWatch, ProjectALife and ProjectALife.ActorRegistry
    if type(A) ~= "table" or type(A.exempt) ~= "function" or type(C) ~= "table" or type(watch) ~= "table" or reg == nil then
        return { missing = true }
    end
    local n = RCSu.state.neutral
    local uid = type(n) == "table" and type(n.uids) == "table" and n.uids[1] or nil
    local record = uid ~= nil and reg.read(uid) or nil
    if record == nil then return { none = true } end
    local x, y, z = C.xyz(J.shellOf(uid))
    if x == nil then
        x, y = J.xy(record.worldPosition)
        z = x ~= nil and tonumber(record.worldPosition.z) or 0
    end
    local zombies = x ~= nil and (C.near(x, y, z, A.rescueTiles)) or 0
    local _, aiming = J.call(player, "isAiming")
    local relations = ProjectALife.Relations
    local okH, hostile = false, false
    if type(relations) == "table" and type(relations.hostileToPlayer) == "function" then okH, hostile = pcall(relations.hostileToPlayer, record, player) end
    local okW, why = pcall(A.exempt, record, player)
    local metrics = type(watch.metrics) == "table" and watch.metrics or {}
    return { aiming = aiming == true, zombies = zombies, why = okW and why or nil, warned = tonumber(metrics.warned) or 0,
        hostile = okH and hostile == true, dead = record.lifecycle == "dead" }
end
RCA.checks.rescue_aim = { gather = { "rescue_aim" } }
RCA.rescueLooks = 3   -- rescue aim: let off this many looks with no AIMED_AT passes
function V.rescue_aim(f, ctx)
    local t = f.c.rescue_aim
    if type(t) ~= "table" or t.missing then return RCA.hard("Aim calm or A-Life's ThreatWatch isn't loaded") end
    if t.none then return NS, "no neutral NPC from the setup here: use Set it up" end
    local sm = ctx.samples
    sm.aimed, sm.calm = sm.aimed or 0, sm.calm or 0
    sm.warned = sm.warned or t.warned
    if t.aiming and t.zombies > 0 and not t.dead then
        sm.aimed = sm.aimed + 1
        if t.why == "rescue" then sm.calm = sm.calm + 1 end
    end
    local barks = t.warned - sm.warned
    local seen = fmt("aiming with zombies on them in %d looks, let off as a rescue in %d; A-Life's AIMED_AT %d", sm.aimed, sm.calm, barks)
    if t.hostile then return false, seen .. "; they turned hostile to you" end
    if barks > 0 and sm.calm > 0 and sm.calm == sm.aimed then return false, seen .. " (warned off while let off)" end
    if sm.calm >= RCA.rescueLooks and barks == 0 then return true, seen end
    if not ctx.final then return nil, seen end
    if sm.aimed == 0 then return NS, seen .. ": aim a gun at the zombies on them while it watches" end
    if sm.calm == 0 then return false, seen .. ": your aim on the zombies on them was never let off" end
    if barks > 0 then return false, seen end
    return true, seen
end

-- Saving a stranger from zombies, a stray hit (Standing's rescue verdict): the server's last verdicts on your hits and
-- kills (rc_rescue). The first on the setup's neutral NPC since the test started decides: a rescue with nobody turned
-- passes, anything else fails with the rescue test's answer (why not: "crowd 0" zombies, "aim", "no zombie hit", ...).
RCA.checks.rescue_hit = { ask = { "rc_rescue" } }
RCA.rescueSlackMs = 3000   -- a verdict on a hit this long before the test started still counts (it's judged 1.5 s on)
function V.rescue_hit(f, ctx)
    local s = f.s.rc_rescue
    if type(s) ~= "table" or s.unavailable then return RCA.hard("Standing isn't loaded on the server") end
    local n = f.state.neutral
    local uid = type(n) == "table" and type(n.uids) == "table" and n.uids[1] or nil
    if uid == nil then return NS, "no neutral NPC from the setup: use Set it up" end
    local first
    for _, r in ipairs(s.rows or {}) do
        if first == nil and r.uid == uid and (tonumber(r.ago) or math.huge) <= (tonumber(ctx.elapsed) or 0) + RCA.rescueSlackMs then first = r end
    end
    if first == nil then
        if ctx.final then return NS, "no hit or kill of yours on them while it watched: shoot the zombies on them until a stray catches them" end
        return nil, "no hit on them yet"
    end
    local seen = fmt("your first %s on them: %s (%s)%s", first.deed == "kill" and "kill" or "hit", tostring(first.verdict),
        tostring(first.why or "?"), first.turned and ", their crew turned on you" or ", nobody turned")
    if first.verdict == "rescue" and not first.turned then return true, seen end
    return false, seen
end

-- ---------------------------------------------------------------- 0.8.2: bigger bases, more stores
-- Bases grow with their people (BaseAreas.sideLimit / areaLimit), read off the server (rc_base_growth): the largest side and
-- the areas the base's residents give it, against the options; and the base data's count of residents kept up with the
-- crew (base.headcount, written on the residents' minute tick: it may lag a minute behind a recruit).
RCA.checks.base_growth = { ask = { "rc_base_growth" } }
function V.base_growth(f, ctx)
    local s = f.s.rc_base_growth or {}
    if not s.base then return NS, "no base of yours near you: use Set it up" end
    if s.side == nil then return RCA.hard("BaseAreas.sideLimit isn't there (an older build on the server?)") end
    local n = tonumber(s.residents) or 0
    local every = tonumber(s.every) or 0
    local side = math.min(tonumber(s.cap) or 400, (tonumber(s.maxSide) or 80) + (tonumber(s.perResident) or 0) * n)
    local areas = (tonumber(s.baseAreas) or 6) + (every > 0 and math.floor(n / every) or 0)
    local seen = fmt("%d resident(s) on the base data (%s now): largest side %s (expected %d), areas %s (expected %d)", n,
        tostring(s.headcount), tostring(s.side), side, tostring(s.areas), areas)
    if tonumber(s.headcount) ~= nil and tonumber(s.headcount) ~= n then
        if ctx.final then return false, seen .. ": the base data's count never caught up" end
        return nil, seen
    end
    if n == 0 then return NS, seen .. ": nobody lives at your nearest base: use Set it up" end
    return s.side == side and s.areas == areas, seen
end

-- Stores with no limit per kind (StoreKinds K.limit) and several materials stores (rc_stores_many): with Base_StoresPerKind
-- at 0 no kind has a limit but the drop box and compost bin (one each), 64 store containers a base, the old weapons mirror
-- gone from the base record, and both materials stores of the setup marked and read.
RCA.checks.stores_many = { ask = { "rc_stores_many" } }
function V.stores_many(f, ctx)
    local s = f.s.rc_stores_many or {}
    if not s.base then return NS, "no base of yours near you: use Set it up" end
    local per = tonumber(s.perKind) or 0
    local seen = fmt("Base_StoresPerKind %d: Food limit %s, drop box %s, compost bin %s, %s in all; %d store(s), %d materials store(s), %d materials container(s) read; weapons mirror %s",
        per, tonumber(s.food) == -1 and "none" or tostring(s.food), tostring(s.dropbox), tostring(s.compost), tostring(s.maxTiles),
        tonumber(s.stores) or 0, tonumber(s.materials) or 0, tonumber(s.read) or 0, s.mirror and "STILL WRITTEN" or "gone")
    if (tonumber(s.materials) or 0) < 2 then return NS, seen .. ": use Set it up (a second materials store)" end
    local limits = s.dropbox == 1 and s.compost == 1 and s.maxTiles == 64 and s.mirror ~= true
        and ((per <= 0 and tonumber(s.food) == -1) or (per > 0 and tonumber(s.food) == math.min(50, per)))
    if not limits then return false, seen end
    if (tonumber(s.read) or 0) < 2 then
        if ctx.final then return NS, seen .. ": stand near both materials stores (one isn't loaded here)" end
        return nil, seen
    end
    return true, seen
end

-- ---------------------------------------------------------------- running them
-- One job at a time (RCA.active): a step's setups, or its test. Run all chains them (RCA.all).
local function finishJob(job, ...)
    if RCA.active == job then RCA.active = nil end
    job.finished = true
    if type(job.onDone) == "function" then
        local ok, err = pcall(job.onDone, job, ...)
        if not ok then J.log("release check: after " .. tostring(job.kind) .. " failed: " .. tostring(err)) end
    end
end

function RCA.busy() return RCA.active ~= nil or RCA.all ~= nil end

-- Run setups (ids, in order) for step. job.did gets { id, key, arg } for each, in order. onDone(job).
function RCA.runSetups(player, step, ids, onDone, now)
    if RCA.active ~= nil then return nil end
    local job = { kind = "setup", player = player, step = step, ids = ids or RC.setupIds(step), i = 0, did = {}, onDone = onDone }
    RCA.active = job
    RCA.advanceSetups(job, now or J.nowMs())
    return job
end

function RCA.advanceSetups(job, now)
    while RCA.active == job do
        local wait = job.wait
        if wait ~= nil then
            local okU, done = pcall(wait.untilFn)
            if okU and done then
                local okD, key, arg = pcall(wait.doneFn)
                job.did[#job.did + 1] = { id = job.ids[job.i], key = okD and key or "IGUI_ALJ_RelCheck_SetupFailed", arg = okD and arg or nil }
                job.wait = nil
            elseif not okU or now >= job.waitUntil then
                job.did[#job.did + 1] = { id = job.ids[job.i], key = "IGUI_ALJ_RelCheck_SetupTimedOut" }
                job.wait = nil
            else
                return
            end
        end
        job.i = job.i + 1
        local id = job.ids[job.i]
        if id == nil then return finishJob(job) end
        local def, fn = RC.setups[id], RCSu.fns[id]
        if def == nil or fn == nil then
            job.did[#job.did + 1] = { id = id, key = "IGUI_ALJ_RelCheck_SetupFailed" }
        elseif def.spOnly and J.isMultiplayer() then
            job.did[#job.did + 1] = { id = id, key = "IGUI_ALJ_RelCheck_DidSpOnly", arg = def.hint }
        else
            local ok, key, arg, w = pcall(fn, job.player, job)
            if not ok then
                J.log("release check: set up " .. tostring(id) .. " failed: " .. tostring(key))
                job.did[#job.did + 1] = { id = id, key = "IGUI_ALJ_RelCheck_SetupFailed" }
            elseif type(w) == "table" and type(w.untilFn) == "function" then
                job.wait, job.waitUntil = w, now + (tonumber(w.timeoutMs) or RCSu.askMs)
                if type(w.doneFn) ~= "function" then w.doneFn = function() return key, arg end end
            else
                job.did[#job.did + 1] = { id = id, key = key or "IGUI_ALJ_RelCheck_SetupFailed", arg = arg }
            end
        end
    end
end

-- A verdict's own fail after the step's setups: when one of them couldn't stage its part (did: { { id, key, arg } }) it is
-- NOT SET UP, with what that setup said. Returns pass, evidence. Only for a verdict's plain fail (RCA.pollCheck): never a
-- hard one, an error, a server error or no answer.
function RCA.settle(pass, evidence, did)
    if pass ~= false then return pass, evidence end
    local unstaged = {}
    for _, d in ipairs(type(did) == "table" and did or {}) do
        if RCSu.unstaged[d.key] then
            local okT, text = pcall(J.t, d.key, d.arg ~= nil and J.shown(d.arg) or nil)
            unstaged[#unstaged + 1] = tostring(d.id) .. ": " .. (okT and tostring(text) or tostring(d.key))
        end
    end
    if #unstaged == 0 then return pass, evidence end
    return NS, "set up didn't stage it (" .. table.concat(unstaged, "; ") .. "); seen: " .. tostring(evidence)
end

-- Run step's test. onDone(job, pass, evidence). did: what the step's setups did just before (Run all, or the window's Set
-- it up), for RCA.settle.
function RCA.runCheck(player, step, onDone, now, did)
    if RCA.active ~= nil then return nil end
    local id = step and step.check or nil
    local def, verdict = id and RCA.checks[id] or nil, id and RCA.judge[id] or nil
    if def == nil or verdict == nil then return nil end
    now = now or J.nowMs()
    if type(RCSu.repOf) == "function" then pcall(RCSu.repOf, player) end   -- (a standings snapshot from before a reload)
    local timeout = RC.timeoutOf(id)
    local longest = tonumber(RC.checks[id] and RC.checks[id].longestMs) or timeout
    local job = { kind = "check", player = player, step = step, id = id, def = def, verdict = verdict, startMs = now, nextMs = now,
        deadline = now + timeout, latest = now + math.max(timeout, longest), did = did,
        ctx = { player = player, samples = {}, timeoutMs = timeout, startH = J.worldHours() }, onDone = onDone }
    RCA.active = job
    RCA.pollCheck(job, now)
    return job
end

function RCA.pollCheck(job, now)
    if RCA.active ~= job or now < job.nextMs then return end
    local ctx, def = job.ctx, job.def
    if job.asked == nil then
        job.asked = {}
        for _, what in ipairs(def.ask or {}) do job.asked[what] = J.SelfTest.ask(ctx, what, {}) end
    end
    local answers, missing = {}, false
    for what, qid in pairs(job.asked) do
        local a = ctx.answers and ctx.answers[qid] or nil
        if a == nil then missing = true
        elseif a.error ~= nil then answers[what] = { error = a.error }
        else answers[what] = a.result or {} end
    end
    if missing then
        if now >= job.deadline + RCA.answerGraceMs then return RCA.finishCheck(job, false, "no answer from the server") end
        return
    end
    job.asked = nil
    job.nextMs = now + RCA.pollMs
    for what, a in pairs(answers) do
        if type(a) == "table" and a.error ~= nil then return RCA.finishCheck(job, false, "server error (" .. what .. "): " .. tostring(a.error)) end
    end
    local facts = { s = answers, c = {}, state = RCSu.state, now = now, hours = J.worldHours() }
    for _, name in ipairs(def.gather or {}) do
        local okG, got = pcall(RCA.gather[name], job.player, ctx)
        facts.c[name] = okG and got or nil
    end
    ctx.elapsed, ctx.final = now - job.startMs, now >= job.deadline
    ctx.extendTo = nil
    local ok, pass, evidence, hard = pcall(job.verdict, facts, ctx)
    if not ok then return RCA.finishCheck(job, false, "error: " .. tostring(pass)) end
    job.last = evidence
    -- (a verdict still waiting on something that says it's coming looks on, up to the test's longestMs)
    if pass ~= nil and ctx.final and tonumber(ctx.extendTo) ~= nil and now < math.min(job.latest, ctx.extendTo) then
        job.deadline = math.min(job.latest, ctx.extendTo)
        return
    end
    if pass ~= nil then return RCA.finishCheck(job, pass == NS and NS or pass == true, evidence, pass == false and hard ~= true) end
    if ctx.final then return RCA.finishCheck(job, false, evidence or "timed out", true) end
end

-- A test's end: a verdict's own fail (settle) settled against its setups, what runs after it (RCSu.after: a made-up
-- preset cleared away).
function RCA.finishCheck(job, pass, evidence, settle)
    if settle then pass, evidence = RCA.settle(pass, evidence, job.did) end
    local after = RCSu.after and RCSu.after[job.id] or nil
    if type(after) == "function" then
        local ok, err = pcall(after, job.player)
        if not ok then J.log("release check: after " .. tostring(job.id) .. " failed: " .. tostring(err)) end
    end
    return finishJob(job, pass, evidence)
end

-- Run all: for each step RC.autoPlan lets run, its setups, a moment, then its test; mark(step, pass, evidence) after each,
-- onDone(all) at the end. all.results = { { at, step, run, why, pass, evidence } } in order. allowWorld: the setups that
-- ask first run too (the window has asked). A step's "night" or "day" moves the clock; at the end (or on Stop) it goes
-- back to the hour Run all started at (RCA.clockSetups). skip(step): true leaves a step out (RC.autoPlan).
RCA.clockSetups = { night = true, day = true }
function RCA.runAll(player, steps, singlePlayer, mark, onDone, now, allowWorld, skip)
    if RCA.busy() then return nil end
    local plan = RC.autoPlan(steps, singlePlayer, allowWorld, skip)
    local all = { player = player, plan = plan, i = 0, results = {}, mark = mark, onDone = onDone, total = 0, startHour = J.timeOfDay() }
    for _, row in ipairs(plan) do if row.run then all.total = all.total + 1 end end
    RCA.all = all
    RCA.nextOfAll(all, now or J.nowMs())
    return all
end

function RCA.nextOfAll(all, now)
    while RCA.all == all do
        all.i = all.i + 1
        local row = all.plan[all.i]
        if row == nil then
            RCA.all = nil
            RCA.restoreClock(all)
            if type(all.onDone) == "function" then pcall(all.onDone, all) end
            return
        end
        if row.run then
            for _, id in ipairs(row.setups or {}) do if RCA.clockSetups[id] then all.clockMoved = true end end
        end
        local result = { at = row.at, step = row.step, run = row.run, why = row.why }
        all.results[#all.results + 1] = result
        if row.run then
            all.done = (all.done or 0) + 1
            all.current = result
            local function after(pass, evidence)
                result.pass, result.evidence = pass, evidence
                if type(all.mark) == "function" then pcall(all.mark, row.step, pass, evidence) end
            end
            local function test()
                all.settleUntil = nil
                local job = RCA.runCheck(all.player, row.step, function(_, pass, evidence)
                    after(pass, evidence)
                    if RCA.all == all then RCA.nextOfAll(all, J.nowMs()) end
                end, J.nowMs(), result.did)
                if job == nil and RCA.all == all and not result.finished then
                    result.finished = true
                    after(false, "no automatic test for " .. tostring(row.step.check))
                    RCA.nextOfAll(all, J.nowMs())
                end
            end
            if #row.setups > 0 then
                RCA.runSetups(all.player, row.step, row.setups, function(job)
                    result.did = job.did
                    all.settleUntil, all.pendingTest = J.nowMs() + RCA.settleMs, test
                end, now)
            else
                test()
            end
            return
        end
    end
end

-- The clock back where Run all found it, when one of its steps moved it. Returns whether it was sent.
function RCA.restoreClock(all)
    if type(all) ~= "table" or not all.clockMoved or tonumber(all.startHour) == nil then return false end
    all.clockMoved = nil
    local ok = pcall(RCSu.setClock, all.player, tonumber(all.startHour))
    return ok
end

-- Stop what's running: a test stops as it is (no mark), Run all after it (the clock back as it found it).
function RCA.stop()
    local job, all = RCA.active, RCA.all
    RCA.active, RCA.all = nil, nil
    if job ~= nil then job.stopped = true end
    if all ~= nil then RCA.restoreClock(all) end
    if type(RCSu.dropTempPreset) == "function" then pcall(RCSu.dropTempPreset) end
end

function RCA.tick(now)
    now = now or J.nowMs()
    local all = RCA.all
    if all ~= nil and RCA.active == nil and all.pendingTest ~= nil and now >= (all.settleUntil or 0) then
        local test = all.pendingTest
        all.pendingTest = nil
        test()
    end
    local job = RCA.active
    if job == nil then return end
    if job.kind == "setup" then RCA.advanceSetups(job, now) else RCA.pollCheck(job, now) end
end

if Events ~= nil and Events.OnTick and not RCA.hooked then
    RCA.hooked = true
    Events.OnTick.Add(function()
        if RCA.active == nil and RCA.all == nil then return end
        local ok, err = pcall(RCA.tick, J.nowMs())
        if not ok then
            J.log("release check: tick failed: " .. tostring(err))
            RCA.stop()
        end
    end)
end

return RCA
