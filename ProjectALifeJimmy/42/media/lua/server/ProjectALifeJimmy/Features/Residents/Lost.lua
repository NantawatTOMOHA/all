-- Lost residents: someone the base's list still shows at home, with nobody there to see.
--   A resident at home (no mission, no follow or wait order) of a base with its site is "lost" while either
--     * stored (dormant) inside their base's wake box (R.wakeBox) and not waking at home, or
--     * awake by A-Life's record (lifecycle "active") with no body bound to them (Watchdog.bindings) on this machine,
--   and a player of the base (R.isMember) is within L.near tiles of the base's areas: the one time they should be there.
--   Lost for L.waitMs in a row (stored and only kept from waking by a player's sight or a blocked square: L.storedAfterMs;
--   otherwise L.afterMs, and again L.afterMs after a try that couldn't move them), they're brought home (L.bringHome): a body-less record is stored first (L.putAway), then
--   the record is moved to the nearest spot inside the base
--   A-Life's in-place search accepts (their own spot, the quarters, the posts, each area's middle; base protection off),
--   preferring one waking at home would allow now (R.wakeSpot: out of every player's sight), and A-Life's next try is
--   brought forward. After L.forceAfter tries with no such spot (a player who never leaves the base), or straight away
--   from the faction page's "Bring them home", the wake at home is forced for L.forceMs: the keep-out, view cone and
--   same-building checks are skipped, but never within L.forceClose tiles of a player.
--   Every step is logged with the reason they weren't there (R.heldText), so a report can be read from the log.
-- Why: a resident stored where waking at home can never say yes (a blocked tile beside a fence or window, a player who
-- stays in the house or in view, a spawn A-Life remembers) stayed an invisible record until a restart, and some not even
-- then; the People window kept showing them at a spot where there was nobody (2026-10, 0.7.0: "one person left,
-- mourning; nothing at his position").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local L = { afterMs = 5 * 60 * 1000, storedAfterMs = 30000, near = 40, search = 3, forceAfter = 2, forceMs = 3 * 60 * 1000, forceClose = 4,
    since = {}, tries = {}, forced = {}, noted = {}, lastState = {},
    metrics = { noticed = 0, brought = 0, forced = 0, putAway = 0, failed = 0, asked = 0 } }
R.lost = L

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function B() return J.BaseAreas end

-- How long a resident stays lost before they're brought home, by L.stateOf: a stored one A-Life would wake but for a
-- player's sight or a blocked square (R.wakeCheck's why in R.wake.seen or R.wake.holdFor) only waits for that player to
-- look away, so they're placed out of sight after L.storedAfterMs. Everyone else waits L.afterMs: an awake record with
-- no body, past A-Life's own recoveries (Watchdog grace, rebuilt bodies, its back-off), and a stored one A-Life holds
-- for its own reasons (its NPC limit, a hand-over), which a move wouldn't end.
function L.waitMs(state, record, nowMs)
    if state ~= "stored" then return L.afterMs end
    local ok, yes, why = pcall(R.wakeCheck, record, nowMs)
    if ok and not yes and (R.wake.seen[why] or R.wake.holdFor[why]) then return L.storedAfterMs end
    return L.afterMs
end

-- "30 s" or "5 min", for the log.
local function waitText(ms)
    if ms < 60000 then return math.floor(ms / 1000) .. " s" end
    return math.floor(ms / 60000) .. " min"
end

-- Is the wake at home for uid being forced now (L.bringHome)? The table entry or nil.
function L.forcing(uid, nowMs)
    local f = uid ~= nil and L.forced[uid] or nil
    if f == nil then return nil end
    if (nowMs or J.nowMs()) > f.untilMs then L.forced[uid] = nil return nil end
    return f
end

-- The body A-Life has bound to them on this machine (single player, a server), alive and in the world, or nil.
function L.boundShell(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    if shell == nil then return nil end
    local _, dead = J.call(shell, "isDead")
    local okSq, square = J.call(shell, "getCurrentSquare")
    if dead == true or (okSq and square == nil) then return nil end
    return shell
end

-- Their base, when they're at home (not on a mission, no follow or wait order) at a base with its site; else nil.
function L.homeBase(record)
    local resident = R.residentOf(record)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if resident == nil or m == nil or m.jimmyMission ~= nil or type(m.jimmyOrder) == "table" then return nil end
    if J.alifeCompanion(m) then return nil end   -- (with a player as A-Life's companion: not lost, and brought home their own way)
    local base = B().base(resident.baseId)
    if base == nil or base.siteId == nil then return nil end
    return base
end

-- Why they count as lost: "stored" (dormant inside their base's box), "no_body" (active with no body here), or nil.
function L.stateOf(record, base)
    if type(record) ~= "table" or base == nil then return nil end
    if record.lifecycle == "dormant" then
        local x, y = J.xy(record.worldPosition)
        if x ~= nil and R.inWakeBox(base, x, y) then return "stored" end
        return nil   -- (outside it A-Life's own spawn, the off-screen arrival and the approach bring them)
    end
    if record.lifecycle == "active" and L.boundShell(record.uid) == nil then return "no_body" end
    return nil
end

-- Players of the base within L.near tiles of its areas: { { x, y } }.
function L.basePlayers(base)
    local b = R.bounds(base.id)
    local out = {}
    if b == nil then return out end
    for _, p in ipairs(R.playerObjects()) do
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        x, y = tonumber(x), tonumber(y)
        if x ~= nil and y ~= nil then
            local dx = math.max(b.x1 - x, 0, x - (b.x2 + 1))
            local dy = math.max(b.y1 - y, 0, y - (b.y2 + 1))
            local okM, member = pcall(R.isMember, base.id, p)
            if dx * dx + dy * dy <= L.near * L.near and okM and member == true then out[#out + 1] = { x = x, y = y } end
        end
    end
    return out
end

-- Every player's position (anyone at all can see someone appear), { { x, y } }.
local function everyone()
    local out = {}
    for _, p in ipairs(R.playerObjects()) do
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) and tonumber(y) then out[#out + 1] = { x = tonumber(x), y = tonumber(y) } end
    end
    return out
end

local function nearest(points, x, y)
    local best = math.huge
    for _, p in ipairs(points) do best = math.min(best, math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)) end
    return best
end

local function inside(b, x, y) return b ~= nil and x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2 end

-- The places to try, nearest to their own first: their spot (target, post, home) when it's inside the base's areas, the
-- quarters' middle, the posts, each area's middle. { { x, y, z } }, tiles, no repeats.
function L.candidates(record, base)
    local b = R.bounds(base.id)
    local m = type(record.memory) == "table" and record.memory or {}
    local out, seen = {}, {}
    local function add(x, y, z)
        x, y = tonumber(x), tonumber(y)
        if x == nil or y == nil then return end
        x, y, z = math.floor(x), math.floor(y), J.floorOf(z)
        local key = x .. "," .. y .. "," .. z
        if seen[key] or not inside(b, x, y) then return end
        seen[key] = true
        out[#out + 1] = { x = x, y = y, z = z }
    end
    for _, s in ipairs({ m.jimmyTarget, m.garrisonPost, m.home }) do
        if type(s) == "table" then add(s.x, s.y, s.z) end
    end
    local hx, hy = R.home(base.id)
    if hx ~= nil then add(hx, hy, 0) end
    for _, p in ipairs(base.posts or {}) do add(p.x, p.y, p.z) end
    for _, a in ipairs(B().areasOf(base.id)) do add((a.x1 + a.x2) / 2, (a.y1 + a.y2) / 2, a.z) end
    return out
end

-- Where to bring them: { x, y, z } (a tile centre A-Life's in-place search takes), and whether waking at home would
-- allow it now (nobody could see). Out of sight first (their own spot before the others); else, for the faction page's
-- order, the nearest to their own spot no player is within L.forceClose of, and for the automatic one the furthest from
-- every player. nil, why ("no_home_spot": no candidate has a free square; "stand_back": the order's spots all have a player
-- within L.forceClose) otherwise.
function L.homeSpot(record, base, nowMs, manual)
    local SP = ProjectALife and ProjectALife.SpawnPolicy
    if type(SP) ~= "table" or type(SP.find) ~= "function" then return nil, "unavailable" end
    local points = everyone()
    local fallback, fallbackD, free
    for _, c in ipairs(L.candidates(record, base)) do
        local okF, spot = pcall(SP.find, { x = c.x + 0.5, y = c.y + 0.5, z = c.z },
            { allowProtected = true, adminPlaced = true, searchRadius = L.search, playerKeepOut = 0 })
        if okF and type(spot) == "table" and tonumber(spot.x) and tonumber(spot.y) then
            free = true
            local at = { x = math.floor(spot.x) + 0.5, y = math.floor(spot.y) + 0.5, z = J.floorOf(spot.z or c.z) }
            local probe = { uid = record.uid, lifecycle = "dormant", generation = record.generation, memory = record.memory, worldPosition = at }
            local okW, yes = pcall(R.wakeSpot, probe, nowMs)
            if okW and yes == true then return at, true end
            local d = nearest(points, at.x, at.y)
            if manual then
                if fallback == nil and d >= L.forceClose + R.wake.search then fallback, fallbackD = at, d end
            elseif fallback == nil or d > fallbackD then
                fallback, fallbackD = at, d
            end
        end
    end
    if fallback == nil then return nil, free and "stand_back" or "no_home_spot" end
    return fallback, false
end

-- A body-less "active" record stored. With a binding left (its body gone or dead) A-Life's own SpawnService.dehydrate does it
-- from the binding's last position; with none, dehydrate refuses ("active_shell_not_found") and nothing in A-Life looks at
-- the record again until a restart, so it's stored where the record says, the way A-Life's Diagnostics.repair does it
-- (ActorRegistry.makeDormant). The record read again, or nil, why.
function L.putAway(record, why)
    local alife = ProjectALife
    local watchdog = alife and alife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[record.uid] or nil
    local ok, err
    if binding ~= nil then
        local service = alife and alife.SpawnService
        if type(service) ~= "table" or type(service.dehydrate) ~= "function" then return nil, "no_dehydrate" end
        ok, err = pcall(service.dehydrate, record.uid, why)
    else
        local reg = actors()
        if type(reg) ~= "table" or type(reg.makeDormant) ~= "function" or J.xy(record.worldPosition) == nil then return nil, "no_make_dormant" end
        ok, err = pcall(reg.makeDormant, record.uid, record.revision, record.generation, record.worldPosition)
    end
    local again = actors() and actors().read(record.uid) or nil
    if not ok or type(again) ~= "table" or again.lifecycle ~= "dormant" then
        return nil, ok and ("still " .. tostring(again and again.lifecycle)) or tostring(err)
    end
    L.metrics.putAway = L.metrics.putAway + 1
    return again
end

-- Bring them home now: put away if they have no body, moved to L.homeSpot, A-Life's next try brought forward, and the wake
-- forced when nobody could miss them anyway (manual) or after L.forceAfter tries. how: "auto", "held" (held stored at home
-- too long while a player could see, Server.lua R.keptHold: forced, the automatic spot) or the player who asked.
-- Returns true, the spot, forced; or nil, why.
function L.bringHome(record, base, nowMs, how)
    nowMs = nowMs or J.nowMs()
    local longHeld = how == "held"
    local manual = how ~= "auto" and not longHeld
    local name = J.nameOf(record, record.uid)
    local before = L.stateOf(record, base)
    local okH, held = pcall(R.heldText, record, nowMs)
    local reason = before == "no_body" and "A-Life has them awake but there is no body" or (okH and tostring(held) or "?")
    if before == "no_body" then
        local again, why = L.putAway(record, "jimmy_lost")
        if again == nil then
            L.metrics.failed = L.metrics.failed + 1
            J.log(string.format("residents: %s (%s) is lost (%s) and couldn't be put away: %s", name, tostring(record.uid), reason, tostring(why)))
            return nil, "busy"
        end
        record = again
    end
    if record.lifecycle ~= "dormant" then return nil, "not_lost" end
    local spot, unseen = L.homeSpot(record, base, nowMs, manual)
    if spot == nil then
        L.metrics.failed = L.metrics.failed + 1
        J.log(string.format("residents: %s (%s) is lost (%s); can't bring them home to base %s yet: %s", name, tostring(record.uid), reason,
            tostring(base.id), unseen == "stand_back" and "a player is right by every spot" or "no free spot inside it"))
        return nil, unseen
    end
    L.tries[record.uid] = (L.tries[record.uid] or 0) + 1
    local force = manual or longHeld or (not unseen and L.tries[record.uid] >= L.forceAfter)
    local want = J.spawnRemembered(record) and J.spawnedGeneration(record.uid) or nil   -- (A-Life refuses a spawn name it made)
    local done = actors().update(record.uid, record.revision, function(r)
        if r.lifecycle ~= "dormant" then return end
        r.worldPosition = { x = spot.x, y = spot.y, z = spot.z }
        if want ~= nil and want > (tonumber(r.generation) or 0) then r.generation = want end
    end)
    if done == nil then
        L.metrics.failed = L.metrics.failed + 1
        return nil, "busy"
    end
    local P = ProjectALife and ProjectALife.Population
    if type(P) == "table" and type(P.retryAtMs) == "table" then P.retryAtMs[record.uid] = nowMs end
    if force then
        L.forced[record.uid] = { untilMs = nowMs + L.forceMs, how = manual and "asked" or "auto" }
        L.metrics.forced = L.metrics.forced + 1
    end
    L.metrics.brought = L.metrics.brought + 1
    J.log(string.format("residents: %s (%s) brought home (%s, try %d): was %s; now stored at %d,%d,%d in base %s%s%s", name, tostring(record.uid),
        manual and ("asked by " .. tostring(how)) or (longHeld and ("held at home " .. math.floor(R.wake.holdMaxMs / 60000) .. "+ min")
            or "lost " .. waitText(nowMs - (L.since[record.uid] or nowMs)) .. "+ with a player at the base"),
        L.tries[record.uid], reason, math.floor(spot.x), math.floor(spot.y), J.floorOf(spot.z), tostring(base.id),
        unseen and " (out of sight)" or (force and " (wake forced: someone may see them arrive)" or " (waits until nobody is looking)"),
        want ~= nil and (", generation " .. want) or ""))
    return true, spot, force
end

-- Once a game minute (authority): each resident at home of each base with its site. Returns how many were brought home.
function L.tick(nowMs)
    nowMs = nowMs or J.nowMs()
    local n = 0
    for _, base in pairs(B().data().bases) do
        if base.siteId ~= nil then
            local players = nil
            for _, record in ipairs(R.residents(base.id)) do
                local uid = record.uid
                local state = L.homeBase(record) == base and L.stateOf(record, base) or nil
                if state ~= nil then players = players or L.basePlayers(base) end
                if state ~= L.lastState[uid] then L.since[uid], L.noted[uid] = nil, nil end   -- (a new state, a new wait)
                L.lastState[uid] = state
                if state == nil or #players == 0 then
                    L.since[uid], L.noted[uid] = nil, nil
                    if state == nil then L.tries[uid] = nil end
                else
                    L.since[uid] = L.since[uid] or nowMs
                    local wait = L.waitMs(state, record, nowMs)
                    if not L.noted[uid] then
                        L.noted[uid] = true
                        L.metrics.noticed = L.metrics.noticed + 1
                        local okH, held = pcall(R.heldText, record, nowMs)
                        J.log(string.format("residents: %s (%s) isn't at base %s though a player is (%s); brought home in %s unless they come",
                            J.nameOf(record, uid), tostring(uid), tostring(base.id),
                            state == "no_body" and "A-Life has them awake but there is no body" or (okH and tostring(held) or "?"),
                            waitText(wait)))
                    end
                    if nowMs - L.since[uid] >= wait then
                        local ok, yes = pcall(L.bringHome, record, base, nowMs, "auto")
                        -- (the next try, if this one doesn't do it, a wait later; L.afterMs after one that moved nobody)
                        L.since[uid] = ok and yes == true and nowMs or nowMs + L.afterMs - wait
                        if ok and yes == true then n = n + 1 end
                    end
                end
            end
        end
    end
    for uid in pairs(L.lastState) do if L.since[uid] == nil and L.tries[uid] == nil then L.lastState[uid] = nil end end
    for uid, f in pairs(L.forced) do if nowMs > f.untilMs then L.forced[uid] = nil end end
    return n
end

-- The faction page's "Bring them home" ({ op = "bringHome", uid }): a manager of their base (or an admin). Returns true, or
-- nil, why (a R.explain key).
function L.ask(player, uid)
    if not J.enabled("residents") then return nil, "off" end
    local reg = actors()
    local record = reg and reg.read(uid) or nil
    local resident = R.residentOf(record)
    local base = resident and B().base(resident.baseId) or nil
    if base == nil then return nil, "not_resident" end
    local who = B().who(player)
    if not B().canManage(base, who.key, who.faction, who.admin) then return nil, "not_yours" end
    if L.homeBase(record) ~= base then return nil, "busy" end
    L.metrics.asked = L.metrics.asked + 1
    local state = L.stateOf(record, base)
    if state == nil and record.lifecycle == "dormant" then state = "stored" end   -- (stored outside the box: brought in too)
    if state == nil then return nil, "not_lost" end
    L.since[uid] = nil
    return L.bringHome(record, base, J.nowMs(), tostring(who.key))
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() then return end
        local ok, err = pcall(L.tick, J.nowMs())
        if not ok then J.log("residents: the lost-resident check failed: " .. tostring(err)) end
    end)
end

return L
