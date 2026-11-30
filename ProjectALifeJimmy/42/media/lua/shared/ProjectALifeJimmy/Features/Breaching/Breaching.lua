-- Breaching: who may force their way through a door or window, and which way.
-- A-Life lets any NPC whose walk stalls at a closed opening break it: a wanderer smashes a window it can't open,
-- chops a barricade, breaks a locked door. Meanwhile its looters may only use doors, so a house whose doors are
-- locked is either broken into the slow way or given up on. The rules here (the user's, 2026-09-27):
--   1. A door that can simply be opened is opened (A-Life does that already, and ranks it first when choosing a
--      way in: open door, closed door, window, locked door).
--   2. Forcing anything - smashing a window, breaking a door, dismantling a barricade, picking a lock - only when
--      looting or raiding (J.breachMotive), and only when there's no other way in: with a door they can open,
--      they use it.
--   3. When forcing, a window before a door (a window is 3 swings, a door dozens). Looters may use windows when a
--      building has no door they can open.
-- How (all on the machine running the NPC's AI; public A-Life functions only):
--   ObstacleTraversal.try        wrapped to know the NPC and the edge while it decides (ctx), to give our refusal
--                                its own reason, and to set that edge aside for that NPC for banMs
--   ObstacleTraversal.breachInRange  the first public check every breach start makes: refused per the rules
--                                (the move then ends: the NPC picks another way in or somewhere else to go)
--   Stealth.canPick              lock picking, likewise
--   Entrances.openings           the list A-Life chooses a way in from: edges set aside for this NPC dropped (never
--                                all of them), and for looters facing only locked doors, the windows added
--   Movement.begin               a looter heading into a building we opened windows for may use them
-- Only breaking IN is held to these rules: getting out of a building, or through a door inside one, is anyone's to
-- force (an NPC locked in used to loop at the door). In a fight (or A-Life's door-stack), a motive is enough: combat
-- doesn't re-plan through entrances, so "use the window" there made raiders give up and walk off (review, 0.4.1).
-- "Another way" means a door with no barricade they can open, or a window with no barricade and room to land inside
-- (A-Life's own landing test), found by looking at the actual door/window on each entrance, not its price.
-- Residents at their own base keep their own rules (keys, doors, their own open windows: BaseAreas/Protection).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local B = { banMs = 60000, windowsMs = 60000, cacheMs = 2000, ctx = setmetatable({}, { __mode = "k" }), bans = {},
    windowsFor = setmetatable({}, { __mode = "k" }), otherCache = {}, cacheWrites = 0,
    metrics = { refusedNoMotive = 0, refusedOtherWay = 0, refusedWindowFirst = 0, bansSet = 0, looterWindows = 0, doorsOnlyLifted = 0,
        doorAfterWindow = 0 } }
J.Breaching = B

-- A window first, not a window only: someone refused at the same door this many times, or for this long since the first
-- time, may force it. Setting the door aside steers A-Life's choice of a way in, but not a walk to a spot inside (an
-- order, a hunt): 42.21's own pathfinder never reads per-NPC set-asides, so it sent the raider back to the same door -
-- the Full test's T4 raider was refused 70 times and never got in ("raiders / hostiles should try and break in", the
-- user, 2026-09-29).
B.windowFirstTries, B.windowFirstMs, B.windowTries = 3, 15000, {}   -- uid -> edgeKey -> { n, firstMs }

local function enabled() return J.enabled("breach_policy") end

local function actorOf(shell)
    local policy = ProjectALife and ProjectALife.DoorPolicy
    if shell == nil or policy == nil or type(policy.actorOf) ~= "function" then return nil end
    local ok, actor = pcall(policy.actorOf, shell)
    return ok and type(actor) == "table" and actor or nil
end
B.actorOf = actorOf

local function costs()
    local entrances = ProjectALife and ProjectALife.Entrances
    local c = entrances and type(entrances.cost) == "table" and entrances.cost or {}
    return tonumber(c.closedDoor) or 2, tonumber(c.window) or 6
end

local function building(square)
    local _, b = J.call(square, "getBuilding")
    return b
end

local function residentAt(actor, x, y)
    local resident = type(actor) == "table" and type(actor.memory) == "table" and actor.memory.jimmyResident or nil
    if type(resident) ~= "table" or J.BaseAreas == nil or tonumber(x) == nil then return false end
    local base = J.BaseAreas.baseAt(x, y, 2)
    return base ~= nil and base.id == resident.baseId
end

local function residentAtHome(actor, shell)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    return residentAt(actor, x, y)
end

-- In a fight or A-Life's door-stack: a motive is enough (combat doesn't re-plan through entrances).
local function fighting(actor)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and actor and decisions.states[actor.uid] or nil
    if type(state) ~= "table" then return false end
    local intent = tostring(state.intent or "")
    return state.kind == "combat" or string.find(intent, "breach", 1, true) ~= nil or string.find(intent, "stack", 1, true) ~= nil
        or string.find(intent, "cqb", 1, true) ~= nil
end

-- What's on an entrance's edge, looked at directly: { kind = "door" | "window", object, barricaded, usable }, or nil.
-- A door is usable when it isn't barricaded; a window when it isn't barricaded and there's room to land inside.
local function square(x, y, z)
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    return sq
end
function B.edgeInfo(e)
    if type(e) ~= "table" or tonumber(e.ix) == nil or tonumber(e.x) == nil then return nil end
    local out, inside = square(e.x, e.y, e.z), square(e.ix, e.iy, e.z)
    if out == nil or inside == nil then return nil end
    local function flag(o, m) local _, v = J.call(o, m) return v == true end
    local _, door = J.call(out, "getDoorTo", inside)
    if door == nil then local _, d = J.call(inside, "getDoorTo", out) door = d end
    if door ~= nil then
        local barricaded = flag(door, "isBarricaded")
        return { kind = "door", object = door, barricaded = barricaded, usable = not barricaded }
    end
    local _, window = J.call(out, "getWindowTo", inside)
    if window == nil then local _, w = J.call(inside, "getWindowTo", out) window = w end
    if window == nil then local _, f = J.call(out, "getWindowFrameTo", inside) window = f end
    if window == nil then local _, f = J.call(inside, "getWindowFrameTo", out) window = f end
    if window == nil then return nil end
    local barricaded = flag(window, "isBarricaded")
    local landing
    local traversal = ProjectALife and ProjectALife.ObstacleTraversal
    if traversal and type(traversal.landingRefusal) == "function" then
        local ok, why = pcall(traversal.landingRefusal, inside)
        landing = ok and why or nil
    end
    local blocked = landing == "climb_landing_blocked_reroute" or landing == "climb_landing_drop_reroute"
    return { kind = "window", object = window, barricaded = barricaded, usable = not barricaded and not blocked }
end

-- ---------------------------------------------------------------- per-NPC set-aside edges
function B.ban(uid, edgeKey, now)
    if uid == nil or edgeKey == nil then return end
    B.bans[uid] = B.bans[uid] or {}
    B.bans[uid][edgeKey] = (now or J.nowMs()) + B.banMs
    B.metrics.bansSet = B.metrics.bansSet + 1
end

function B.banned(uid, edgeKey, now)
    local mine = uid and B.bans[uid]
    local untilMs = mine and edgeKey and mine[edgeKey]
    if untilMs == nil then return false end
    if (now or J.nowMs()) >= untilMs then
        mine[edgeKey] = nil
        if J.isEmpty(mine) then B.bans[uid] = nil end
        return false
    end
    return true
end

-- ---------------------------------------------------------------- the rules
-- Another way in than this edge? Returns "other_way" (a door they can open), "window_first" (forcing a door while
-- a window is on offer), or nil. Only when entering a building; exits and inside doors are theirs to force.
function B.otherWay(ctx, forcingDoor, now)
    local target = building(ctx.next)
    if target == nil or building(ctx.square) == target then return nil end
    local entrances = ProjectALife and ProjectALife.Entrances
    if entrances == nil or type(entrances.openings) ~= "function" then return nil end
    local cacheKey = tostring(ctx.actor and ctx.actor.uid) .. "|" .. tostring(ctx.edgeKey)
    local hit = B.otherCache[cacheKey]
    if hit and now < hit.untilMs then return hit.answer or nil end
    local _, x = J.call(ctx.square, "getX")
    local _, y = J.call(ctx.square, "getY")
    local _, z = J.call(ctx.square, "getZ")
    local ok, list = pcall(entrances.openings, target, x, y, z, ctx.actor, ctx.doorsOnly)
    -- A-Life 1.3.14 sets aside, per NPC, a way in it failed (a climb timed out, a window it was refused at:
    -- ObstacleTraversal.openingFailed) and drops those from the list it chooses from (Entrances.claim calls dropFailed
    -- after openings, ALifeEntrances.lua 205-222, 289). Without the same here we refused a breach for a way it will
    -- never take. (On a copy: the list is A-Life's or a wrap's.)
    if ok and type(list) == "table" and type(entrances.dropFailed) == "function" and ctx.shell ~= nil then
        local copy = {}
        for i, e in ipairs(list) do copy[i] = e end
        local okD, kept = pcall(entrances.dropFailed, copy, ctx.shell)
        if okD and type(kept) == "table" then list = kept end
    end
    local closedDoor = costs()
    local answer = false
    local uid = ctx.actor and ctx.actor.uid
    for _, e in ipairs(ok and type(list) == "table" and list or {}) do
        local cost = tonumber(e.cost)
        if e.edgeKey ~= nil and e.edgeKey ~= ctx.edgeKey and cost ~= nil and not B.banned(uid, e.edgeKey, now) then
            local info = B.edgeInfo(e)
            if info and info.kind == "door" and info.usable and cost <= closedDoor then answer = "other_way" break end
            if forcingDoor and info and info.kind == "window" and info.usable then answer = "window_first" end
        end
    end
    B.remember(cacheKey, answer, now)
    return answer or nil
end

function B.remember(cacheKey, answer, now)
    B.otherCache[cacheKey] = { answer = answer, untilMs = now + B.cacheMs }
    B.cacheWrites = B.cacheWrites + 1
    if B.cacheWrites >= 200 then   -- sweep expired entries now and then
        B.cacheWrites = 0
        for k, v in pairs(B.otherCache) do if now >= v.untilMs then B.otherCache[k] = nil end end
    end
end

-- Is this breach allowed? true, or false and the reason we give. picking: a lock pick (quiet, breaks nothing:
-- only the "a door they can open" rule applies, never "a window first").
function B.mayForce(ctx, object, now, picking)
    if ctx.actor == nil or residentAtHome(ctx.actor, ctx.shell) then return true end
    local into = building(ctx.next)
    if into == nil or building(ctx.square) == into then return true end   -- getting out, or through an inside door
    if J.breachMotive(ctx.actor) == nil then
        B.metrics.refusedNoMotive = B.metrics.refusedNoMotive + 1
        return false, "breach_no_motive"
    end
    if fighting(ctx.actor) then return true end
    local forcingDoor = not picking and not J.isa(object, "IsoWindow")
    if not picking and J.isa(object, "IsoBarricade") then   -- a barricade on a door or on a window?
        local _, door = J.call(ctx.square, "getDoorTo", ctx.next)
        forcingDoor = door ~= nil
    end
    local other = B.otherWay(ctx, forcingDoor, now)
    if other == "other_way" then B.metrics.refusedOtherWay = B.metrics.refusedOtherWay + 1 return false, "breach_other_way" end
    if other == "window_first" then
        if B.windowFirstSpent(ctx.actor and ctx.actor.uid, ctx.edgeKey, now) then
            B.metrics.doorAfterWindow = B.metrics.doorAfterWindow + 1
            return true
        end
        B.metrics.refusedWindowFirst = B.metrics.refusedWindowFirst + 1
        return false, "breach_window_first"
    end
    return true
end

-- Count a window-first refusal at this door; true once it's been refused windowFirstTries times, or windowFirstMs since
-- the first (the count starts again banMs after it began).
function B.windowFirstSpent(uid, edgeKey, now)
    if uid == nil or edgeKey == nil then return false end
    local mine = B.windowTries[uid]
    if mine == nil then mine = {} B.windowTries[uid] = mine end
    local t = mine[edgeKey]
    if t == nil or now - t.firstMs > B.banMs then t = { n = 0, firstMs = now } mine[edgeKey] = t end
    t.n = t.n + 1
    return t.n > B.windowFirstTries or now - t.firstMs >= B.windowFirstMs
end

-- The edge try is about to decide on (as try works it out: the square they're on and the next one toward target).
function B.context(shell, target, doorsOnly)
    local traversal = ProjectALife and ProjectALife.ObstacleTraversal
    if traversal == nil or type(traversal.crossingDirection) ~= "function" or type(target) ~= "table" then return nil end
    local okD, direction = pcall(traversal.crossingDirection, shell, target)
    local _, square = J.call(shell, "getSquare")
    if not okD or direction == nil or square == nil then return nil end
    local _, nextSquare = J.call(square, "getAdjacentSquare", direction)
    if nextSquare == nil then return nil end
    local edgeKey = type(traversal.edgeKey) == "function" and select(2, pcall(traversal.edgeKey, square, nextSquare)) or nil
    return { shell = shell, actor = actorOf(shell), square = square, next = nextSquare, edgeKey = edgeKey, doorsOnly = doorsOnly == true }
end

-- Refusals that should send this NPC another way next time (ours, and A-Life's own "not this way" answers).
B.banReasons = { breach_no_motive = true, breach_other_way = true, breach_window_first = true, own_outpost_reroute = true,
    window_barricaded_reroute = true, door_locked_reroute = true, climb_landing_blocked_reroute = true,
    climb_landing_drop_reroute = true, breach_retry_cooldown = true }
B.oursReasons = { breach_no_motive = true, breach_other_way = true, breach_window_first = true }

J.feature{
    id = "breach_policy", option = "Breach_Policy", default = true,
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        local m = B.metrics
        return { breach_refused_no_motive = delta("breach_refused_no_motive", m.refusedNoMotive),
            breach_refused_other_way = delta("breach_refused_other_way", m.refusedOtherWay),
            breach_refused_window_first = delta("breach_refused_window_first", m.refusedWindowFirst),
            breach_looter_windows = delta("breach_looter_windows", m.looterWindows),
            breach_door_after_window = delta("breach_door_after_window", m.doorAfterWindow) }
    end,
    install = function()
        J.wrap("breach_policy", "ProjectALife.ObstacleTraversal", "try", function(original)
            return function(shell, target, doorsOnly, ...)
                if not enabled() or shell == nil then return original(shell, target, doorsOnly, ...) end
                local okC, ctx = pcall(B.context, shell, target, doorsOnly)
                if not okC or ctx == nil then return original(shell, target, doorsOnly, ...) end
                B.ctx[shell] = ctx
                local ok, crossed, reason = pcall(original, shell, target, doorsOnly, ...)
                B.ctx[shell] = nil
                if not ok then return false, "traversal_exception" end
                if crossed ~= true then
                    if ctx.refused and (reason == "breach_out_of_range" or reason == nil) then reason = ctx.refused end
                    if B.banReasons[reason] and ctx.actor then B.ban(ctx.actor.uid, ctx.edgeKey, J.nowMs()) end
                    if B.oursReasons[reason] then   -- let A-Life's combat detours know too (refusalAnswer reads it)
                        local traversal = ProjectALife.ObstacleTraversal
                        if type(traversal.noteRefusal) == "function" then pcall(traversal.noteRefusal, shell, "ban", ctx.edgeKey, J.nowMs(), false) end
                    end
                end
                return crossed, reason
            end
        end)
        J.wrap("breach_policy", "ProjectALife.ObstacleTraversal", "breachInRange", function(original)
            return function(shell, object, ...)
                local r = original(shell, object, ...)
                local ctx = shell and B.ctx[shell] or nil
                if r ~= true or ctx == nil or not enabled() then return r end
                local ok, may, why = pcall(B.mayForce, ctx, object, J.nowMs())
                if ok and may == false then ctx.refused = why return false end
                return r
            end
        end)
        J.wrap("breach_policy", "ProjectALife.Stealth", "canPick", function(original)
            return function(shell, ...)
                local r = original(shell, ...)
                local ctx = shell and B.ctx[shell] or nil
                if r ~= true or ctx == nil or not enabled() then return r end
                local ok, may, why = pcall(B.mayForce, ctx, nil, J.nowMs(), true)
                if ok and may == false then ctx.refused = why return false end
                return r
            end
        end)
        J.wrap("breach_policy", "ProjectALife.Entrances", "openings", function(original)
            return function(bld, x, y, z, actor, doorsOnly, ...)
                local list = original(bld, x, y, z, actor, doorsOnly, ...)
                if not enabled() or type(actor) ~= "table" or type(list) ~= "table" then return list end
                local ok, out = pcall(B.steer, original, list, bld, x, y, z, actor, doorsOnly, ...)
                return ok and out or list
            end
        end)
        J.wrap("breach_policy", "ProjectALife.Movement", "begin", function(original)
            return function(actor, shell, target, options, ...)
                if enabled() and type(options) == "table" and options.doorsOnly == true and type(target) == "table" then
                    pcall(B.liftDoorsOnly, actor, target, options, shell)
                end
                return original(actor, shell, target, options, ...)
            end
        end)
    end,
}

-- The entrance list for this NPC: set-aside edges dropped (never all), and for a looter facing only doors they
-- can't open, the building's windows added (A-Life ranks a window before a locked door).
function B.steer(original, list, bld, x, y, z, actor, doorsOnly, ...)
    local m = type(actor.memory) == "table" and actor.memory or {}
    if residentAt(actor, x, y) then return list end   -- residents at home: their own rules
    local now = J.nowMs()
    local out = {}
    for _, e in ipairs(list) do
        if not (e.edgeKey ~= nil and B.banned(actor.uid, e.edgeKey, now)) then out[#out + 1] = e end
    end
    if #out == 0 then out = list end
    if (doorsOnly == true or m.lootPhase ~= nil) and J.breachMotive(actor) == "loot" then
        local closedDoor = costs()
        local openable = false
        for _, e in ipairs(out) do
            if tonumber(e.cost) and tonumber(e.cost) <= closedDoor then
                local info = B.edgeInfo(e)
                if info == nil or info.usable then openable = true break end
            end
        end
        if not openable then
            local stripped = { uid = actor.uid, generation = actor.generation, factionId = actor.factionId, memory = { outpostId = m.outpostId } }
            local okW, all = pcall(original, bld, x, y, z, stripped, false, ...)
            local added = 0
            for _, e in ipairs(okW and type(all) == "table" and all or {}) do
                local info = B.edgeInfo(e)
                if info and info.kind == "window" and info.usable and not B.banned(actor.uid, e.edgeKey, now) then
                    e.jimmyWindow = true
                    out[#out + 1] = e
                    added = added + 1
                end
            end
            if added > 0 then
                if bld ~= nil then B.windowsFor[bld] = now + B.windowsMs end
                B.metrics.looterWindows = B.metrics.looterWindows + 1
            end
        end
    end
    return out
end

-- A looter heading into a building we offered windows for: let the move use them (A-Life keeps looters to doors).
function B.liftDoorsOnly(actor, target, options, shell)
    if J.breachMotive(actor) ~= "loot" then return false end
    local now = J.nowMs()
    local into = building(square(target.x, target.y, target.z))
    local _, here = J.call(shell, "getCurrentSquare")
    if here == nil then local _, sq = J.call(shell, "getSquare") here = sq end
    local from = building(here)
    -- into a building we offered windows for, or out of one (they may have climbed in: the way out is a window too)
    local ok = (into ~= nil and now < (B.windowsFor[into] or 0)) or (from ~= nil and now < (B.windowsFor[from] or 0))
    if not ok then return false end
    options.doorsOnly = false
    B.metrics.doorsOnlyLifted = B.metrics.doorsOnlyLifted + 1
    return true
end

return B
