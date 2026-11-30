-- Full test station (part 3): rest. Resting near NPCs (Features/RestNearNpcs/), at open ground with one friendly NPC
-- beside you: the game counts them as a zombie and the look round says calm; the Sleep option the game greyed out works
-- again; you fall asleep on the ground (woken at once), and stay asleep when an action's last act put you to sleep (the
-- way a walk to a bed does); fast-forward holds for 3 s doing nothing (our invisible action) and while busy (the action
-- you're doing, hooked), and a zombie in view drops it; search mode stays on; panic at more friendly faces is put back
-- (god mode off from the step's start to its end: the game raises no panic in god mode), also for one who walks up
-- from 14 tiles off; the jump-scare timer is held while your friend stands behind you out of sight, and armed again
-- when they've gone; a follower backs off while you rest; a zombie in view and a hostile NPC each still refuse sleep.
-- The game stands a seated player up for an NPC on the next tile (Java: no fix here), so nothing sits in this station.
-- The framework is Services/FullTest.lua; shared helpers FullTestMoves.lua. Every number is in docs/tuning.md ("Full test").

require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISTimedActionQueue"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
require "ProjectALifeJimmy/Services/FullTestPeople"
require "ProjectALifeJimmy/Features/RestNearNpcs/Client"
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv = F.W, F.Mv
local Pe = F.people

local Rs = F.rest or {}
F.rest = Rs
Rs.friendFrom = 4        -- the friend spawns this far from you ...
Rs.friendNear = 2        -- ... and is sent to a spot this far from you
Rs.beside = 3.5          -- beside you: within this (the game's "very close" is 3 tiles)
Rs.comeMs = 40000
Rs.wakeMs = 10000        -- woken at once: awake again within this
Rs.dozeTicks = 10        -- the stand-in action that ends in sleep lasts this long (game ticks)
Rs.dozeMs = 10000        -- ... and you must be asleep within this of starting it
Rs.sleepHoldMs = 2000    -- ... and still asleep this long after
Rs.speedMs = 3000        -- fast-forward is watched this long
Rs.speedRatio = 10       -- ... and the clock must run at least this many times normal (speed 3 is 20x)
Rs.dropMs = 3000         -- a zombie in view must drop the speed within this
Rs.searchSettleMs = 5000 -- search mode is tried once a fresh look says calm, within this (the last step's zombie gone)
Rs.zombieNear = 3
Rs.sleepZombie = 5
Rs.hostileFar = 10
Rs.busyTicks = 100000    -- the stand-in action's length (game ticks: it never ends on its own in the step)
Rs.crowd = 2             -- more friendly faces for the panic step
Rs.crowdFrom = 6
Rs.panicMs = 8000
Rs.settleMs = 500        -- god mode off this long before the extra faces are spawned (panic then starts from 0)
Rs.roomMs = 30000
Rs.roomHoldMs = 5000
Rs.farFrom = 14          -- the face from afar spawns this far from you (the game counts nobody past 7) ...
Rs.farNear = 3           -- ... and is sent to a spot this far from you
Rs.farReach = 4.5        -- ... arrived: within this (A-Life ends a walk up to 0.8 short)
Rs.farMs = 40000
Rs.scareBehind = 5.2     -- the jump-scare step sends your friend this far behind you (they stop up to 0.8 short) ...
Rs.scareSeen = 3.6       -- ... unseen there: past this (the game notices anybody within 3.5 tiles, seen or not)
Rs.scareAway = 12        -- ... then this far off
Rs.scareWaitMs = 25000   -- each walk may take this long
Rs.scareCapMs = 2000     -- armed: our hold must show within this
Rs.scareHoldMs = 3000    -- ... and stand this long

local function R() return J.RestNearNpcs end
local function S(ctx) return Mv.state(ctx) end

local function noFriend(ctx)
    local s = S(ctx)
    if s.friend == nil or W.shell(s.friend) == nil then return "no friendly NPC on screen" end
    local d = Pe.dist(s.friend, ctx)
    if d == nil or d > Rs.beside + 2 then return "your friend isn't beside you any more" end
    return nil
end

local function playerNum(player)
    local _, n = J.call(player, "getPlayerNum")
    return tonumber(n) or 0
end

local function asleep(player)
    local _, yes = J.call(player, "isAsleep")
    return yes == true
end

-- A tile dist tiles from you the way you're facing (east when that can't be read).
function Rs.ahead(player, dist)
    local px, py = W.playerPos(player)
    local _, dir = J.call(player, "getForwardDirection")
    local _, dx = J.call(dir, "getX")
    local _, dy = J.call(dir, "getY")
    dx, dy = tonumber(dx) or 1, tonumber(dy) or 0
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then dx, dy, len = 1, 0, 1 end
    return math.floor(px + dx / len * dist), math.floor(py + dy / len * dist)
end

-- Try to sleep on the ground the way the game's confirm box does. true when you fell asleep (woken again at once).
function Rs.trySleep(ctx)
    local player = ctx.player
    J.call(player, "setVariable", "ExerciseStarted", false)
    J.call(player, "setVariable", "ExerciseEnded", true)
    F.undo(ctx, { kind = "speed", value = F.getSpeed() })   -- (asleep the game runs at speed 3; waking puts it back to 1)
    local ok, err = pcall(ISWorldObjectContextMenu.onSleepWalkToComplete, playerNum(player), nil)
    -- (a sleep let through waits for the next OnTick; the steps run from OnTick, so now is that point in the frame)
    local client = R().client
    if ok and client ~= nil and type(client.runPending) == "function" then ok, err = pcall(client.runPending) end
    local slept = asleep(player)
    if slept then J.call(player, "forceAwake") end
    return slept, (not ok) and tostring(err) or nil
end

-- How fast the game clock ran over a stretch, in times normal (began: { hours, ms }).
function Rs.ratio(began, hours, now, minuteMs)
    local realMs = now - began.ms
    if realMs <= 0 or (tonumber(minuteMs) or 0) <= 0 then return 0 end
    return ((hours - began.hours) * 60) * minuteMs / realMs
end

local function setSpeed3()
    if not F.setSpeed(3) then return false end
    local ok, gt = pcall(getGameTime)
    J.call(ok and gt or nil, "setMultiplier", 20)   -- (as the game's own key does: speed 3 is 20x)
    return F.getSpeed() == 3
end

local function ourAction(player)
    local queue = ISTimedActionQueue.queues[player]
    local first = type(queue) == "table" and queue.queue[1] or nil
    return first, first and tostring(first.Type) or "none"
end

-- A stand-in for "busy with something" (reading a book needs light and a book): an action that does nothing for a long time.
-- ticks, onDone: a short one whose last act is onDone() (as a walk to a bed ends in the game's sleep function).
ISALJFullTestBusy = ISBaseTimedAction:derive("ISALJFullTestBusy")
function ISALJFullTestBusy:isValid() return true end
function ISALJFullTestBusy:perform()
    ISBaseTimedAction.perform(self)
    if type(self.onDone) == "function" then self.onDone() end
end
function ISALJFullTestBusy:new(character, ticks, onDone)
    local o = ISBaseTimedAction.new(self, character)
    o.maxTime, o.useProgressBar = ticks or Rs.busyTicks, false
    o.stopOnWalk, o.stopOnRun, o.stopOnAim = true, true, true
    o.onDone = onDone
    return o
end

-- What a step leaves on the player when it is stopped half-way: put back by the tidy step.
F.singleKinds.resting, F.singleKinds.awake = true, true
F.undoKinds.resting = function(e, player)
    J.call(player, "setIsResting", false)
    return true
end
F.undoKinds.awake = function(e, player)
    if asleep(player) then J.call(player, "forceAwake") end
    return true
end

-- Watch the speed for Rs.speedMs: PASS when it's still 3 and the clock ran fast. what: for the detail.
local function speedWatch(id, what, begin, wantType)
    return { id = id, needs = "rest_near_npcs", timeoutMs = Rs.speedMs + 10000, skipIf = noFriend,
        start = function(ctx)
            local s = S(ctx)
            F.undo(ctx, { kind = "speed", value = F.getSpeed() })
            local why = begin and begin(ctx, s) or nil
            if why ~= nil then return "SKIP", why end
            if not setSpeed3() then return "SKIP", "couldn't set the game speed" end
            s.speed = { ms = J.nowMs(), hours = J.worldHours(), kept = R().metrics.speedKept }
        end,
        check = function(ctx)
            local s = S(ctx)
            local now = J.nowMs()
            if now - s.speed.ms < Rs.speedMs then return nil end
            local speed, first, kind = F.getSpeed(), ourAction(ctx.player)
            local ratio = Rs.ratio(s.speed, J.worldHours(), now, ctx.ft.minuteMs)
            local kept = R().metrics.speedKept - s.speed.kept
            F.setSpeed(1)
            if first ~= nil and first.Type == "ISALJFullTestBusy" then pcall(ISTimedActionQueue.clear, ctx.player) end
            local detail = string.format("%s for %.0f s: speed %s, the clock ran %.0fx, put back %d times, your action: %s; %s", what, Rs.speedMs / 1000,
                tostring(speed), ratio, kept, kind, R().describe(ctx.player))
            if speed ~= 3 then return "FAIL", "the speed dropped - " .. detail end
            if wantType ~= nil and kind ~= wantType then return "WARN", "kept, but not through " .. wantType .. " - " .. detail end
            if kept == 0 then return "WARN", "the game never dropped the speed (your friend out of view?) - " .. detail end
            if ratio < Rs.speedRatio then return "WARN", "speed 3 held but the clock ran slowly - " .. detail end
            return "PASS", detail
        end,
        onTimeout = function(ctx) F.setSpeed(1) return "never judged" end }
end

local function restSteps()
    local steps = {}
    steps[#steps + 1] = Pe.toField("travel field")

    steps[#steps + 1] = Mv.npcStep{ id = "friend", key = "restfriend", friendly = "you", needs = "rest_near_npcs", watchMs = Rs.comeMs, timeoutStatus = "WARN",
        args = function(ctx) return Pe.near(ctx, Rs.friendFrom, { mode = "guard", count = 1, radius = 2, hostileOverride = false }) end,
        ready = function(ctx, s, uid)
            local px, py = W.playerPos(ctx.player)
            local spot = W.outdoorTileNear(math.floor(px) + Rs.friendNear, math.floor(py), 1, { allowBase = true }) or { x = math.floor(px) + Rs.friendNear, y = math.floor(py) }
            local ok, why = W.order(uid, { x = spot.x, y = spot.y, z = 0 }, 15 * 60000)
            if not ok then return "SKIP", "couldn't send them to you: " .. tostring(why) end
            s.friendSpot = { x = spot.x, y = spot.y, z = 0 }
        end,
        watch = function(ctx, s, uid)
            local d = Pe.dist(uid, ctx)
            if d ~= nil and d <= Rs.beside then
                s.friend = uid
                return "PASS", string.format("%s stands %.1f tiles from you", Mv.name(uid), d)
            end
        end,
        onTimeout = function(ctx, s, uid) return string.format("%s didn't come beside you (%.1f tiles off): %s", Mv.name(uid), Pe.dist(uid, ctx) or -1, W.explain(uid)) end }

    -- What the whole feature rests on: the game counts the friend as a zombie, our look says calm, and the calm window
    -- really makes the game's getters read 0 for Lua on this build.
    steps[#steps + 1] = { id = "counted as a zombie", needs = "rest_near_npcs", skipIf = noFriend, start = function(ctx)
        local r, s = R(), S(ctx)
        local text, v = r.describe(ctx.player)
        local visible, close = r.counters(ctx.player)
        if not r.client.windowReady(ctx.player) then
            return "FAIL", "the calm window can't be opened on this build (the Stats class's method table isn't there): sleep and foraging keep the game's rules - " .. text
        end
        if not r.raised(ctx.player) then return "WARN", "the game isn't counting " .. Mv.name(s.friend) .. " (out of view?): nothing to fix here - " .. text end
        if not v.calm then return "FAIL", "the look round says " .. text end
        local inside = r.calmly(ctx.player, function()
            local a, b, c = r.counters(ctx.player)
            return a + b + c
        end)
        local after = r.counters(ctx.player)
        if inside ~= 0 or after ~= visible then return "FAIL", string.format("the calm window read %s inside (should be 0) and %s after (should be %d)", tostring(inside), tostring(after), visible) end
        return "PASS", string.format("%s; in the calm window the game's getters read 0, and %d again after", text, visible)
    end }

    -- The Sleep on Ground option is built in Java and corrected afterwards. Before the sleep steps: having just slept
    -- is its own refusal. (God mode zeroes tiredness each update, and the option is only offered when very tired.)
    steps[#steps + 1] = { id = "sleep option", needs = "rest_near_npcs", skipIf = noFriend, start = function(ctx)
        local r, player = R(), ctx.player
        local _, stats = J.call(player, "getStats")
        local _, sq = J.call(player, "getCurrentSquare")
        local _, floor = J.call(sq, "getFloor")
        if stats == nil or floor == nil or ISWorldObjectContextMenu == nil or CharacterStat == nil then return "SKIP", "no ground to click on here" end
        if not r.raised(player) then return "SKIP", "the game isn't counting your friend right now (the option would work anyway)" end
        J.call(stats, "set", CharacterStat.FATIGUE, 0.95)
        local fixed = r.metrics.menus
        local ok, context = pcall(ISWorldObjectContextMenu.createMenu, playerNum(player), { floor }, 200, 200, false)
        if not ok then return "SKIP", "the game's menu failed: " .. tostring(context) end
        if type(context) ~= "table" then return "SKIP", "the game built no menu here" end
        local names, found = {}, nil
        for _, key in ipairs(r.client.sleepKeys) do names[J.t(key)] = true end
        for i = 1, (tonumber(context.numOptions) or 1) - 1 do
            local option = context.options[i]
            if type(option) == "table" and names[option.name] then found = option end
        end
        local tip = found and type(found.toolTip) == "table" and tostring(found.toolTip.description) or "no tooltip"
        local refused = found ~= nil and found.notAvailable == true
        J.call(context, "closeAll")
        if found == nil then return "SKIP", "the ground menu had no Sleep option (the game offers it only when very tired)" end
        if refused and string.find(tip, J.t("IGUI_Sleep_NotSafe"), 1, true) ~= nil then return "FAIL", "still refused as not safe: " .. r.describe(player) end
        if refused then return "SKIP", "refused for another reason, which is the game's to decide: " .. tip end
        if r.metrics.menus == fixed then return "WARN", "the option worked without our fix (the game didn't write 'not safe')" end
        return "PASS", "'" .. tostring(found.name) .. "' works with a friendly NPC beside you (the game had greyed it out as not safe)"
    end }

    steps[#steps + 1] = { id = "sleep beside a friend", needs = "rest_near_npcs", timeoutMs = Rs.wakeMs, timeoutStatus = "WARN", skipIf = noFriend,
        start = function(ctx)
            local r = R()
            if not r.raised(ctx.player) then return "SKIP", "the game isn't counting your friend right now (it would let you sleep anyway)" end
            local slept, err = Rs.trySleep(ctx)
            if err then return "FAIL", "error: " .. err end
            if not slept then return "FAIL", "the game refused: " .. r.describe(ctx.player) end
        end,
        check = function(ctx)
            if not asleep(ctx.player) then return "PASS", "fell asleep on the ground with " .. Mv.name(S(ctx).friend) .. " beside you (woken at once)" end
        end,
        onTimeout = function() return "fell asleep, but didn't wake again in 10 s" end }

    -- The usual way to bed is a walk whose last act is the game's sleep function, run inside the player's own update:
    -- the one point in a frame where falling asleep with a "zombie" very close wakes you at once in a panic (Java's
    -- SleepingEvent reads the count itself). A short stand-in action ends the same way.
    steps[#steps + 1] = { id = "sleep after an action", needs = "rest_near_npcs", timeoutMs = Rs.dozeMs + Rs.sleepHoldMs + 5000, timeoutStatus = "WARN", skipIf = noFriend,
        start = function(ctx)
            local r, player = R(), ctx.player
            local _, close = r.counters(player)
            local _, stats = J.call(player, "getStats")
            if stats == nil or CharacterStat == nil or ISWorldObjectContextMenu == nil then return "SKIP", "no stats to read here" end
            if close <= 0 then return "SKIP", "your friend isn't within 3 tiles in view (nothing would wake you)" end
            local _, panic = J.call(stats, "get", CharacterStat.PANIC)
            J.call(player, "setVariable", "ExerciseStarted", false)
            J.call(player, "setVariable", "ExerciseEnded", true)
            F.undo(ctx, { kind = "speed", value = F.getSpeed() })
            F.undo(ctx, { kind = "awake" })
            pcall(ISTimedActionQueue.clear, player)
            local num = playerNum(player)
            ISTimedActionQueue.add(ISALJFullTestBusy:new(player, Rs.dozeTicks, function() ISWorldObjectContextMenu.onSleepWalkToComplete(num, nil) end))
            local first = ourAction(player)
            if first == nil or first.Type ~= "ISALJFullTestBusy" then return "SKIP", "couldn't start the stand-in action" end
            S(ctx).doze = { panic = tonumber(panic) or 0, close = close }
        end,
        check = function(ctx)
            local player, d = ctx.player, S(ctx).doze
            local now = J.nowMs()
            if d.sleptAt == nil then
                if asleep(player) then d.sleptAt = now end
                return nil
            end
            local still = asleep(player)
            if still and now - d.sleptAt < Rs.sleepHoldMs then return nil end
            local _, stats = J.call(player, "getStats")
            local _, panic = J.call(stats, "get", CharacterStat.PANIC)
            if still then J.call(player, "forceAwake") end
            local detail = string.format("an action's last act put you to sleep with %s beside you (%d very close): panic %.0f before, %.0f after",
                Mv.name(S(ctx).friend), d.close, d.panic, tonumber(panic) or 0)
            if not still then
                return "FAIL", string.format("woken %.1f s after falling asleep (the game's sleeping event counted your friend as a zombie by the bed) - %s", (now - d.sleptAt) / 1000, detail)
            end
            return "PASS", string.format("still asleep %d s later (then woken) - %s", Rs.sleepHoldMs / 1000, detail)
        end,
        onTimeout = function(ctx)
            local player = ctx.player
            if asleep(player) then J.call(player, "forceAwake") end
            local first = ourAction(player)
            if first ~= nil and first.Type == "ISALJFullTestBusy" then pcall(ISTimedActionQueue.clear, player) end
            return "never fell asleep after the action: " .. R().describe(player)
        end }

    -- Fast-forward doing nothing: our invisible action carries it.
    steps[#steps + 1] = speedWatch("fast-forward idle", "doing nothing beside a friendly NPC", nil, "ISALJStayCalm")
    -- ... and busy: the action you're doing is hooked.
    steps[#steps + 1] = speedWatch("fast-forward busy", "busy with an action beside a friendly NPC", function(ctx)
        pcall(ISTimedActionQueue.clear, ctx.player)
        ISTimedActionQueue.add(ISALJFullTestBusy:new(ctx.player))
        local first = ourAction(ctx.player)
        if first == nil or first.Type ~= "ISALJFullTestBusy" then return "couldn't start the stand-in action" end
    end, "ISALJFullTestBusy")

    steps[#steps + 1] = { id = "zombie drops the speed", needs = "rest_near_npcs", zombies = true, timeoutMs = Rs.dropMs, timeoutStatus = "WARN",
        skipIf = function(ctx) if ctx.ft.noZombies then return "no zombies can be made in this world" end return noFriend(ctx) end,
        start = function(ctx)
            local s = S(ctx)
            F.undo(ctx, { kind = "speed", value = F.getSpeed() })
            if not setSpeed3() then return "SKIP", "couldn't set the game speed" end
            local x, y = Rs.ahead(ctx.player, Rs.zombieNear)
            local list = W.testZombies(ctx, x, y, 0, 1)
            if #list == 0 then F.setSpeed(1) return "SKIP", "no zombie could be made" end
            s.zombie = list[1]
        end,
        check = function(ctx)
            if F.getSpeed() == 1 then
                local s = S(ctx)
                J.call(s.zombie, "removeFromWorld")
                J.call(s.zombie, "removeFromSquare")
                return "PASS", "a zombie " .. Rs.zombieNear .. " tiles in front of you dropped fast-forward, friendly NPC or not"
            end
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            local _, alpha = J.call(s.zombie, "getTargetAlpha", playerNum(ctx.player))
            local text = R().describe(ctx.player)
            F.setSpeed(1)
            J.call(s.zombie, "removeFromWorld")
            J.call(s.zombie, "removeFromSquare")
            return string.format("still speed 3 after %d s with a zombie %d tiles off (in view: %s): %s", Rs.dropMs / 1000, Rs.zombieNear, tostring(alpha), text)
        end }

    -- The zombie step removes its zombie in the tick this step starts, and for a frame the game's counters and its last
    -- look round (the spotted list R.scanQuick reads) still hold it, after you; the kept verdict holds it for R.cacheMs.
    -- So search mode is tried only once a fresh look says calm (from the next tick on): anything else tests the zombie.
    local function searchManager(player)
        local manager = ISSearchManager ~= nil and type(ISSearchManager.players) == "table" and ISSearchManager.players[player] or nil
        if manager == nil or type(manager.toggleSearchMode) ~= "function" then return nil end
        return manager
    end
    steps[#steps + 1] = { id = "search mode stays on", needs = "rest_near_npcs", skipIf = noFriend, timeoutMs = Rs.searchSettleMs, start = function(ctx)
        if searchManager(ctx.player) == nil then return "SKIP", "no search manager for you here" end
        return nil
    end, check = function(ctx)
        local r, player = R(), ctx.player
        local manager = searchManager(player)
        if manager == nil then return "SKIP", "no search manager for you here" end
        if not r.verdict(player, true).calm then return nil end
        local _, close = r.counters(player)
        if close <= 0 then return "SKIP", "your friend isn't within 3 tiles in view (the game wouldn't switch search mode off anyway)" end
        local ok, err = pcall(manager.toggleSearchMode, manager, true)
        local on = manager.isSearchMode == true
        pcall(manager.toggleSearchMode, manager, false)
        if not ok then return "SKIP", "the game's search mode failed: " .. tostring(err) end
        if not on then return "FAIL", "search mode switched itself off: " .. r.describe(player) end
        return "PASS", "search mode came on and stayed on with a friendly NPC " .. close .. " very close"
    end, onTimeout = function(ctx)
        return "never calm in " .. Rs.searchSettleMs / 1000 .. " s, search mode not tried: " .. R().describe(ctx.player)
    end }

    -- Panic: the game raises it for each "zombie" that comes into view, never in god mode: off from here to the step's
    -- end (the field was cleared and no test zombie is left; every way out of the step puts god mode back). In god mode
    -- the game doesn't keep its own "in view last time" count either, so it is brought up to date first: else switching
    -- god mode off raises panic for the friend already in view, which no new sighting explains (nothing puts it back,
    -- and the step would fail). The extra faces are spawned Rs.settleMs later, with panic at 0 again.
    steps[#steps + 1] = { id = "panic at friendly faces", needs = "rest_near_npcs", timeoutMs = Mv.spawnMs + Rs.panicMs + Rs.settleMs + 5000, timeoutStatus = "WARN", skipIf = noFriend,
        start = function(ctx)
            local s = S(ctx)
            local args, why = Pe.near(ctx, Rs.crowdFrom, { mode = "guard", count = Rs.crowd, radius = 2, hostileOverride = false })
            if args == nil then return "SKIP", tostring(why) end
            local _, stats = J.call(ctx.player, "getStats")
            if stats == nil or CharacterStat == nil or MoodleType == nil then return "SKIP", "no stats to read here" end
            local _, body = J.call(ctx.player, "getBodyDamage")
            J.call(body, "setOldNumZombiesVisible", (R().counters(ctx.player)))
            J.call(stats, "set", CharacterStat.PANIC, 0)
            J.call(ctx.player, "setGodMod", false, true)
            s.panic = { put = R().metrics.panic, top = 0, level = 0, args = args }
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local p = s.panic
            local _, stats = J.call(ctx.player, "getStats")
            if p.spawnedAt == nil then
                if elapsed < Rs.settleMs then return nil end
                J.call(stats, "set", CharacterStat.PANIC, 0)
                local ok, whyS = W.spawn(ctx, "restcrowd", p.args)
                if not ok then
                    F.playerMode(ctx.player, "visible")
                    return "SKIP", "couldn't spawn more friendly NPCs: " .. tostring(whyS)
                end
                p.spawnedAt, p.put = elapsed, R().metrics.panic
                return nil
            end
            local _, panic = J.call(stats, "get", CharacterStat.PANIC)
            local _, moodles = J.call(ctx.player, "getMoodles")
            local _, level = J.call(moodles, "getMoodleLevel", MoodleType.PANIC)
            p.top, p.level = math.max(p.top, tonumber(panic) or 0), math.max(p.level, tonumber(level) or 0)
            if p.uids == nil then
                local uids, why = W.spawned(ctx, "restcrowd", Rs.crowd)
                if uids == nil then
                    if why or elapsed - p.spawnedAt > Mv.spawnMs then
                        F.playerMode(ctx.player, "visible")
                        return "SKIP", "the extra friendly NPCs never turned up: " .. tostring(why)
                    end
                    return nil
                end
                p.uids, p.at = uids, elapsed
                return nil
            end
            if elapsed - p.at < Rs.panicMs then return nil end
            F.playerMode(ctx.player, "visible")
            for _, uid in ipairs(p.uids) do W.purge(uid) end
            local put = R().metrics.panic - p.put
            local detail = string.format("%d more friendly NPCs came into view: panic peaked at %.0f (moodle level %d), put back %d times", #p.uids, p.top, p.level, put)
            if p.level >= 1 then return "FAIL", "panicked (which refuses sleep) - " .. detail .. "; " .. R().describe(ctx.player) end
            if put == 0 then return "WARN", "the game raised no panic for them, so nothing was put back - " .. detail end
            return "PASS", detail
        end,
        onTimeout = function(ctx)
            F.playerMode(ctx.player, "visible")
            for _, uid in ipairs(S(ctx).panic and S(ctx).panic.uids or {}) do W.purge(uid) end
            return "never judged"
        end }

    -- A friendly face from afar (a player, 2026-10-01: allied NPCs must never cause panic): spawned Rs.farFrom tiles off
    -- and sent to walk up to you. The game counts nobody past 7 tiles, so nothing rises until they cross that; the rise
    -- there is put back. God mode off as in the step above.
    steps[#steps + 1] = { id = "panic at a face from afar", needs = "rest_near_npcs", timeoutMs = Mv.spawnMs + Rs.farMs + Rs.settleMs + 5000, timeoutStatus = "WARN", skipIf = noFriend,
        start = function(ctx)
            local s = S(ctx)
            local args, why = Pe.near(ctx, Rs.farFrom, { mode = "guard", count = 1, radius = 2, hostileOverride = false })
            if args == nil then return "SKIP", tostring(why) end
            local _, stats = J.call(ctx.player, "getStats")
            if stats == nil or CharacterStat == nil or MoodleType == nil then return "SKIP", "no stats to read here" end
            local _, body = J.call(ctx.player, "getBodyDamage")
            J.call(body, "setOldNumZombiesVisible", (R().counters(ctx.player)))
            J.call(stats, "set", CharacterStat.PANIC, 0)
            J.call(ctx.player, "setGodMod", false, true)
            s.far = { put = R().metrics.panic, top = 0, level = 0, args = args }
        end,
        check = function(ctx, elapsed)
            local p = S(ctx).far
            local _, stats = J.call(ctx.player, "getStats")
            if p.spawnedAt == nil then
                if elapsed < Rs.settleMs then return nil end
                J.call(stats, "set", CharacterStat.PANIC, 0)
                local ok, whyS = W.spawn(ctx, "restfar", p.args)
                if not ok then
                    F.playerMode(ctx.player, "visible")
                    return "SKIP", "couldn't spawn a friendly NPC " .. Rs.farFrom .. " tiles off: " .. tostring(whyS)
                end
                p.spawnedAt, p.put = elapsed, R().metrics.panic
                return nil
            end
            local _, panic = J.call(stats, "get", CharacterStat.PANIC)
            local _, moodles = J.call(ctx.player, "getMoodles")
            local _, level = J.call(moodles, "getMoodleLevel", MoodleType.PANIC)
            p.top, p.level = math.max(p.top, tonumber(panic) or 0), math.max(p.level, tonumber(level) or 0)
            if p.uid == nil then
                local uids, why = W.spawned(ctx, "restfar", 1)
                if uids == nil then
                    if why or elapsed - p.spawnedAt > Mv.spawnMs then
                        F.playerMode(ctx.player, "visible")
                        return "SKIP", "the friendly NPC never turned up: " .. tostring(why)
                    end
                    return nil
                end
                local uid = uids[1]
                local x, y = W.pos(uid)
                local px, py = W.playerPos(ctx.player)
                local d = x ~= nil and px ~= nil and W.dist(x, y, px, py) or 0
                if d < 0.01 then
                    F.playerMode(ctx.player, "visible")
                    W.purge(uid)
                    return "SKIP", "couldn't tell where they are"
                end
                -- (a spot Rs.farNear tiles from you on their side, and you turned to face them: they walk up in view)
                local ok, whyO = W.order(uid, { x = px + (x - px) / d * Rs.farNear, y = py + (y - py) / d * Rs.farNear, z = 0 }, 5 * 60000)
                if not ok then
                    F.playerMode(ctx.player, "visible")
                    W.purge(uid)
                    return "SKIP", "couldn't send them to you: " .. tostring(whyO)
                end
                J.call(ctx.player, "faceLocation", x, y)
                p.uid, p.at, p.from, p.nearest = uid, elapsed, d, d
                return nil
            end
            local d = Pe.dist(p.uid, ctx)
            if d ~= nil and d < p.nearest then p.nearest = d end
            local arrived = p.nearest <= Rs.farReach
            if not arrived and elapsed - p.at < Rs.farMs then return nil end
            local name, why = Mv.name(p.uid), W.explain(p.uid)
            F.playerMode(ctx.player, "visible")
            W.purge(p.uid)
            local put = R().metrics.panic - p.put
            local detail = string.format("%s walked up from %.0f tiles off to %.1f: panic peaked at %.0f (moodle level %d), put back %d times", name, p.from, p.nearest, p.top, p.level, put)
            if p.level >= 1 then return "FAIL", "panicked - " .. detail .. "; " .. R().describeSightings(ctx.player) end
            if not arrived then return "WARN", "they never came within " .. Rs.farReach .. " tiles - " .. detail .. ": " .. tostring(why) end
            if put == 0 then return "WARN", "the game raised no panic as they came up (never in view within 7 tiles?), so nothing was put back - " .. detail end
            return "PASS", detail
        end,
        onTimeout = function(ctx)
            F.playerMode(ctx.player, "visible")
            local p = S(ctx).far
            if p and p.uid then W.purge(p.uid) end
            return "never judged"
        end }

    -- The jump-scare sound: the game plays it when a "zombie" is suddenly in view within 3 tiles and its timer
    -- (IsoPlayer.timeSinceLastStab) is at 600. Anybody in view zeroes that timer, so our hold only shows with your
    -- friend near but unseen: you are turned away and they are sent behind you (past the 3.5 tiles within which the
    -- game notices anybody). The timer is then armed by hand: it must be held under 600 while they stand there, and be
    -- back at 600 once they have walked off. Nothing is spawned; your friend is sent back beside you after.
    steps[#steps + 1] = { id = "no jump-scare", needs = "rest_near_npcs", timeoutMs = 3 * Rs.scareWaitMs + Rs.scareCapMs + Rs.scareHoldMs + 10000, timeoutStatus = "WARN", skipIf = noFriend,
        start = function(ctx)
            local s, player = S(ctx), ctx.player
            local client = R().client
            if not J.has(player, "getTimeSinceLastStab") or not J.has(player, "setTimeSinceLastStab") then
                return "FAIL", "the game's jump-scare timer (IsoPlayer.get/setTimeSinceLastStab) isn't on this build: nothing can be held"
            end
            local x, y = W.pos(s.friend)
            local px, py = W.playerPos(player)
            local d = x ~= nil and px ~= nil and W.dist(x, y, px, py) or 0
            if d < 0.01 then return "SKIP", "couldn't tell where your friend is" end
            local ux, uy = (x - px) / d, (y - py) / d
            local ok, why = W.order(s.friend, { x = px + ux * Rs.scareBehind, y = py + uy * Rs.scareBehind, z = 0 }, 5 * 60000)
            if not ok then return "SKIP", "couldn't send your friend behind you: " .. tostring(why) end
            J.call(player, "faceLocation", px - ux * 10, py - uy * 10)
            s.scare = { phase = "walk", at = 0, ux = ux, uy = uy, px = px, py = py, held = R().metrics.scares, client = client }
        end,
        check = function(ctx, elapsed)
            local s, player = S(ctx), ctx.player
            local p = s.scare
            local C = p.client
            local d = Pe.dist(s.friend, ctx) or -1
            local visible, close = R().counters(player)
            local _, t = J.call(player, "getTimeSinceLastStab")
            t = tonumber(t) or -1
            local mine = C.scare[player]
            local function back(status, detail)
                W.order(s.friend, s.friendSpot, 5 * 60000)
                J.call(player, "faceLocation", p.px + p.ux * 10, p.py + p.uy * 10)
                p.phase, p.at, p.status, p.detail = "back", elapsed, status, detail
                return nil
            end
            if p.phase == "walk" then
                if d > Rs.scareSeen and d < C.scareTiles and visible == 0 and close == 0 then
                    J.call(player, "setTimeSinceLastStab", C.scareArmed)
                    p.phase, p.at, p.behind = "armed", elapsed, d
                elseif elapsed - p.at > Rs.scareWaitMs then
                    return back("WARN", string.format("your friend never stood behind you unseen (%.1f tiles off, the game has %d in view): anybody in view zeroes the timer, so our hold can't be shown here; %s",
                        d, visible, C.describeScare(player)))
                end
                return nil
            end
            if p.phase == "armed" then
                if mine ~= nil and mine.capped == true then
                    p.phase, p.at, p.low = "held", elapsed, t
                elseif elapsed - p.at > Rs.scareCapMs then
                    local hold = C.scareLook(player, J.nowMs())
                    return back(hold and "FAIL" or "WARN", string.format("armed (600) with %s %.1f tiles behind you unseen, and the timer wasn't held (%s): %s; %s",
                        Mv.name(s.friend), d, hold and "the look round says it should be" or "somebody who isn't a harmless NPC is within " .. C.scareThreatTiles .. " tiles, or your friend isn't within " .. C.scareTiles,
                        C.describeScare(player), R().describe(player)))
                end
                return nil
            end
            if p.phase == "held" then
                if mine == nil or mine.capped ~= true then
                    if visible > 0 or t < C.scareHold then
                        return back("WARN", string.format("your friend came into view %.1f s into the hold (the game zeroes the timer itself then): held at %.0f until then", (elapsed - p.at) / 1000, p.low))
                    end
                    return back("FAIL", string.format("the hold ended %.1f s in with %s still %.1f tiles behind you: %s", (elapsed - p.at) / 1000, Mv.name(s.friend), d, C.describeScare(player)))
                end
                if elapsed - p.at < Rs.scareHoldMs then return nil end
                local ok, why = W.order(s.friend, { x = p.px + p.ux * Rs.scareAway, y = p.py + p.uy * Rs.scareAway, z = 0 }, 5 * 60000)
                if not ok then return back("WARN", "held, but couldn't send your friend off to see the timer armed again: " .. tostring(why)) end
                p.phase, p.at = "leave", elapsed
                return nil
            end
            if p.phase == "leave" then
                local detail = string.format("armed by hand with %s %.1f tiles behind you unseen: held at %.0f for %d s (held back %d time(s))", Mv.name(s.friend), p.behind, p.low,
                    Rs.scareHoldMs / 1000, R().metrics.scares - p.held)
                if (mine == nil or mine.capped ~= true) and t >= C.scareArmed then
                    return back("PASS", string.format("%s; armed again (%.0f) once they were %.1f tiles off", detail, t, d))
                end
                if (mine == nil or mine.capped ~= true) and (visible > 0 or t < C.scareHold) then
                    return back("WARN", detail .. "; then they came into view walking off (the game zeroes the timer itself), so the hand-back couldn't be shown")
                end
                if elapsed - p.at > Rs.scareWaitMs then
                    return back(d > C.scareTiles + 1 and "FAIL" or "WARN", string.format("%s; but %.1f tiles off the timer reads %.0f, not 600: %s", detail, d, t, C.describeScare(player)))
                end
                return nil
            end
            -- back: your friend beside you again (the steps after need them there)
            if (d >= 0 and d <= Rs.beside) or elapsed - p.at > Rs.scareWaitMs then return p.status, p.detail end
            return nil
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            W.order(s.friend, s.friendSpot, 5 * 60000)
            return "never judged (" .. tostring(s.scare and s.scare.phase) .. "): " .. R().client.describeScare(ctx.player)
        end }

    -- A follower gives a resting player room. Nothing is sat on here: the game's resting flag is set as its Rest action
    -- sets it, and the friend is told to follow you (A-Life's own order: it would stand 1.8 tiles off).
    steps[#steps + 1] = { id = "follower gives room", needs = "rest_near_npcs", timeoutMs = Rs.roomMs, timeoutStatus = "WARN", skipIf = noFriend,
        start = function(ctx)
            local s = S(ctx)
            local decisions = ProjectALife and ProjectALife.DecisionLoop
            local record = W.record(s.friend)
            if decisions == nil or type(decisions.setOrder) ~= "function" or record == nil then return "SKIP", "A-Life's orders aren't here" end
            if ctx.player.setIsResting == nil then return "SKIP", "the game's resting flag isn't here" end
            s.room = { made = R().metrics.room }
            F.undo(ctx, { kind = "resting" })   -- (a Stop or an error skips this step's own clean-up: the tidy step clears the flag)
            J.call(ctx.player, "setIsResting", true)
            local ok, done, why = pcall(decisions.setOrder, s.friend, record.generation,
                { kind = "follow", player = ctx.player, untilMs = J.nowMs() + Rs.roomMs + 30000, source = "player", quiet = true })
            if not (ok and done == true) then
                J.call(ctx.player, "setIsResting", false)
                return "SKIP", "couldn't order them to follow you: " .. tostring(ok and why or done)
            end
        end,
        check = function(ctx)
            local s = S(ctx)
            local x, y = W.pos(s.friend)
            local px, py, pz = W.playerPos(ctx.player)
            if x == nil or px == nil then return nil end
            local clear = not J.inPersonalSpace(x, y, pz or 0, ctx.player)
            local now = J.nowMs()
            if not clear then s.room.since = nil return nil end
            s.room.since = s.room.since or now
            if now - s.room.since < Rs.roomHoldMs then return nil end
            J.call(ctx.player, "setIsResting", false)
            W.order(s.friend, s.friendSpot, 5 * 60000)
            local made = R().metrics.room - s.room.made
            local detail = string.format("%s kept %.1f tiles off for %d s while you rested (our answer used %d times)", Mv.name(s.friend), W.dist(x, y, px, py), Rs.roomHoldMs / 1000, made)
            if made == 0 then return "WARN", "they stood clear, but our follow answer was never asked - " .. detail end
            return "PASS", detail
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            J.call(ctx.player, "setIsResting", false)
            W.order(s.friend, s.friendSpot, 5 * 60000)
            return string.format("%s was still %.1f tiles from you after %d s (our answer used %d times): %s", Mv.name(s.friend), Pe.dist(s.friend, ctx) or -1, Rs.roomMs / 1000,
                R().metrics.room - s.room.made, W.explain(s.friend))
        end }

    -- What must still stop you: a zombie in view, and a hostile NPC.
    steps[#steps + 1] = { id = "zombie refuses sleep", needs = "rest_near_npcs", zombies = true, timeoutMs = 15000, timeoutStatus = "WARN",
        skipIf = function(ctx) if ctx.ft.noZombies then return "no zombies can be made in this world" end return noFriend(ctx) end,
        start = function(ctx)
            local s = S(ctx)
            local x, y = Rs.ahead(ctx.player, Rs.sleepZombie)
            local list = W.testZombies(ctx, x, y, 0, 1)
            if #list == 0 then return "SKIP", "no zombie could be made" end
            s.sleepZombie = list[1]
        end,
        check = function(ctx)
            local s = S(ctx)
            local _, alpha = J.call(s.sleepZombie, "getTargetAlpha", playerNum(ctx.player))
            if (tonumber(alpha) or 0) <= 0 then return nil end   -- (not in view yet)
            local slept, err = Rs.trySleep(ctx)
            J.call(s.sleepZombie, "removeFromWorld")
            J.call(s.sleepZombie, "removeFromSquare")
            if err then return "FAIL", "error: " .. err end
            if slept then return "FAIL", "fell asleep with a zombie in view " .. Rs.sleepZombie .. " tiles off" end
            return "PASS", "refused with a zombie in view " .. Rs.sleepZombie .. " tiles off, friendly NPC or not"
        end,
        onTimeout = function(ctx)
            local s = S(ctx)
            J.call(s.sleepZombie, "removeFromWorld")
            J.call(s.sleepZombie, "removeFromSquare")
            return "the zombie never came into view"
        end }

    steps[#steps + 1] = Mv.npcStep{ id = "hostile refuses sleep", key = "restraider", needs = "rest_near_npcs", watchMs = 20000, timeoutStatus = "WARN", purge = true,
        skipIf = noFriend,
        args = function(ctx) return Pe.near(ctx, Rs.hostileFar, { mode = "hunt", count = 1, radius = 2, hostileOverride = "hostile" }) end,
        watch = function(ctx, s, uid)
            local r = R()
            local text, v = r.describe(ctx.player)
            if v.calm then return nil end   -- (not counted hostile yet)
            if not r.raised(ctx.player) then return nil end
            local slept, err = Rs.trySleep(ctx)
            if err then return "FAIL", "error: " .. err end
            if slept then return "FAIL", "fell asleep with " .. Mv.name(uid) .. " (hostile) about: " .. text end
            return "PASS", string.format("refused with %s (hostile) %.0f tiles off: %s", Mv.name(uid), Pe.dist(uid, ctx) or -1, text)
        end,
        onTimeout = function(ctx, s, uid) return "the look round never counted " .. Mv.name(uid) .. " as hostile: " .. R().describe(ctx.player) end }
    return steps
end

F.station{ id = "rest", nameKey = "IGUI_ALJ_FullTest_Station_Rest", order = 77, part = 3, minutes = 7, player = "visible",
    build = function() return restSteps() end }

return Rs
