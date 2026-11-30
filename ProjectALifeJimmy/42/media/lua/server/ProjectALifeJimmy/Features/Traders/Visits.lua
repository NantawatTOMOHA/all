-- Traders (server): the visits. Now and then (Traders_Chance percent a game hour, 7:00-17:00, from day Traders_MinDay)
-- a base with one of its managers online within 40 tiles gets a party of Traders_PartySize (a trader, the rest
-- guards) from a peaceable faction that everyone around rates neutral or better. They're made as stored (dormant)
-- A-Life records up to 40 tiles out, on the side facing that manager, where A-Life can bring them on (V.canArrive: in
-- single player that's well inside the loaded area); A-Life brings them on screen out of sight, and our module
-- (Traders.lua) walks them to spots 4 tiles outside the grounds. There they wait Traders_StayHours, then walk
-- out 55 tiles and are taken off the map once nobody is within 45 tiles (25 after 3 h).
-- The visit here is the truth and the NPCs stand in for it: every game minute each record is checked against it (a
-- lost one is made again with the same uid, a dead one never), and records of a visit that's gone are swept away.
-- Stock is a list (Services/TraderStock), sold through the Trade window (HandGifts/TraderTrade.lua).
-- Attack, hold up or kill one of them and the rest run for it; that base gets no visits for Traders_BanDays.
-- Refugee visits (kind "refugees", Features/Traders/Refugees.lua) run through the same engine with no stock: one of them
-- asks each manager in range to take them in (V.ask), they leave when Refugees_StayHours runs out, and harm to them bans
-- the base from refugee visits only (refugeesBannedUntil).
-- Everything here runs on the server (or in single player).
-- A-Life 1.4 sends traders of its own to a player's door (its safehouse events, event "trader"). One trader at a time:
-- ours don't set out for a base within 10 tiles of a house where one of its trader visits is under way (V.alifeTrader),
-- and its trader row stays shut for a house where one of ours is (the SafehouseDirector.rowOpen wrap).
-- On A-Life 1.4, with the base one of its houses (BaseAreas/Houses.lua), ours come to the door as its visitors instead of
-- all of the walking above: VisitsDoor.lua (V.alifeRoute, V.startAlife, V.stepAlife). The choosing here stays ours.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Services/TraderGoods"
require "ProjectALifeJimmy/Services/TraderStock"
require "ProjectALifeJimmy/Features/Traders/Traders"
local J = ProjectALifeJimmy
local T, S, Goods = J.Traders, J.TraderStock, J.TraderGoods

local V = {
    C = { waitOutside = 4, arriveFrom = 40, arriveTo = 12, arriveStep = 2, edgePad = 2, exitsBeyond = { 55, 62, 70, 50 }, arriveRadius = 6, clearOfPlayers = 45, lateClear = 25,
        leaveTimeoutHours = 3, arriveTimeoutHours = 6, settleHours = 1.5, warnHours = 0.5, soldOutLeaveHours = 0.25,
        tradeDelayHours = 1 / 6, maxDelayHours = 0.5, maxConcurrent = 2, maxPerDay = 2, managerNear = 40, standingRadius = 150,
        arriveHours = { 7, 17 }, minPlayerGap = 32, maxPlayerGap = 58, baseGap = 10, waitGap = 3, hailRadius = 12,
        hailEveryMs = 300000, recreateMax = 3, deathDrop = 0.5, spreads = { 0, 2, -2, 4, -4, 6 }, reaimStep = 4, reaimSide = 40, reaimMarginDeg = 5,
        reaimTellMs = 300000, reaimNudgeMs = 3000, alifeMargin = 10,
        alifeGraceHours = 0.1, alifeWaitMs = 300000 },
    blocs = { civilian = true, family = true, worker = true, rescue = true },
    labelRank = { neutral = 1, friendly = 2, allied = 3 },
    dirs = { { "E", 1, 0 }, { "SE", 1, 1 }, { "S", 0, 1 }, { "SW", -1, 1 }, { "W", -1, 0 }, { "NW", -1, -1 }, { "N", 0, -1 }, { "NE", 1, -1 } },
    lastWhy = {},
    metrics = { started = 0, arrived = 0, traded = 0, left = 0, recreated = 0, killed = 0, fled = 0, swept = 0, noFaction = 0, noSpot = 0, reaimed = 0 },
}
T.visits = V
T.server = V.metrics
-- A-Life 1.4's door row for refugees (ours: VisitsDoor.lua registers it, weight 0, and only our rowOpen wrap opens it)
V.refugeeRowId = "jimmy_refugees"

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 8 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

local function opt(name, default) return J.opt("Traders_" .. name, default) end
local function num(name, default) return tonumber(opt(name, default)) or default end

-- ---------------------------------------------------------------- world facts
function V.hourOfDay()
    local ok, hour = pcall(function() return getGameTime():getHour() end)
    return ok and tonumber(hour) or 12
end

function V.worldDay(hours) return math.floor((hours or J.worldHours()) / 24) end

-- The living players online: { { player, x, y, key } }.
function V.players()
    local out = {}
    local function add(p)
        local _, dead = J.call(p, "isDead")
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if p ~= nil and dead ~= true and tonumber(x) and tonumber(y) then
            out[#out + 1] = { player = p, x = tonumber(x), y = tonumber(y), key = J.playerKey(p) }
        end
    end
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do add(online:get(i)) end
    if #out == 0 and type(getSpecificPlayer) == "function" then add(getSpecificPlayer(0)) end
    return out
end

local function nearest(x, y, players)
    local best = math.huge
    for _, p in ipairs(players) do best = math.min(best, math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)) end
    return best
end
V.nearest = nearest

-- Where an NPC really is: its shell (on screen here), else the record.
function V.livePosition(record)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[record.uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    if shell ~= nil then
        local _, x = J.call(shell, "getX")
        local _, y = J.call(shell, "getY")
        if tonumber(x) and tonumber(y) then return tonumber(x), tonumber(y) end
    end
    return J.xy(record.worldPosition)
end

-- The box round all of a base's areas, and how far (x, y) is outside it (0 or less: inside).
function V.box(baseId)
    local b
    for _, a in ipairs(B().areasOf(baseId)) do
        if b == nil then b = { x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2 }
        else b.x1, b.y1, b.x2, b.y2 = math.min(b.x1, a.x1), math.min(b.y1, a.y1), math.max(b.x2, a.x2), math.max(b.y2, a.y2) end
    end
    return b
end

function V.gap(box, x, y) return math.max(box.x1 - x, x - box.x2, box.y1 - y, y - box.y2) end

-- A room at (x, y) on the ground floor by the map index, which answers for unloaded places too (nil: none, or no index).
function V.roomAt(x, y)
    if type(getWorld) ~= "function" then return nil end
    local okWorld, world = pcall(getWorld)
    local _, grid = J.call(okWorld and world or nil, "getMetaGrid")
    local ok, room = J.call(grid, "getRoomAt", math.floor(x), math.floor(y), 0)
    return ok and room or nil
end

-- Can they stand there? Free, dry, outdoors and in nobody's base. Not loaded: nil (fine as far as we know), unless the
-- map index has a room there (false): an unloaded arrival point inside a house counted as open (the 2026-09-28 full test).
function V.openTile(x, y)
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", x, y, 0)
    if square == nil then
        if V.roomAt(x, y) ~= nil or B().contains(x, y, 1) then return false end
        return nil
    end
    local _, free = J.call(square, "isFree", false)
    local _, building = J.call(square, "getBuilding")
    return free == true and building == nil and not J.isWater(square) and not B().contains(x, y, 1)
end

-- The online players who run this base (they hear about visits). Admin rights don't count here.
function V.managers(base, players)
    local out = {}
    for _, p in ipairs(players) do
        local who = B().who(p.player)
        if B().canManage(base, who.key, who.faction, false) then out[#out + 1] = p end
    end
    return out
end

-- Does this player key run the base? (the one who hurt a trader: is it their base that gets the ban?)
function V.runsBase(base, key, players)
    if type(base) ~= "table" or key == nil then return false end
    if base.createdBy == key or (base.ownerKind == "player" and base.owner == key) then return true end
    for _, p in ipairs(players or V.players()) do
        if p.key == key then
            local who = B().who(p.player)
            return B().canManage(base, who.key, who.faction, false)
        end
    end
    return false
end

function V.factionName(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    return ok and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or tostring(factionId)
end

local function itemExists(fullType)
    local manager = ScriptManager and ScriptManager.instance
    if manager == nil and type(getScriptManager) == "function" then manager = getScriptManager() end
    if manager == nil then return true end   -- (offline tests)
    local ok, item = pcall(function() return manager:getItem(fullType) end)
    return ok and item ~= nil
end
V.itemExists = itemExists

-- ---------------------------------------------------------------- who comes
-- The standing labels that count: base creator and owner, and everyone online within standingRadius of the base.
function V.keysFor(base, box, players)
    local keys = {}
    if base.createdBy then keys[base.createdBy] = true end
    if base.ownerKind == "player" and base.owner then keys[base.owner] = true end
    for _, p in ipairs(players) do
        if p.key and V.gap(box, p.x, p.y) <= V.C.standingRadius then keys[p.key] = true end
    end
    return keys
end

-- The worst label these keys give a faction (nil: someone won't trade with it, or it's someone's own).
function V.worstLabel(factionId, keys, default)
    local standing = J.StandingService
    local worst
    for key in pairs(keys) do
        if standing and standing.isOwn(key, factionId) then return nil end
        local label = standing and standing.labelFor(key, factionId) or default
        local rank = V.labelRank[tostring(label)]
        if rank == nil then return nil end
        if worst == nil or rank < V.labelRank[worst] then worst = label end
    end
    return worst or default
end

local function seedNumber(text) return math.floor(J.hash01(text) * 2147483000) + 1 end

-- A faction to send, the stock type and the people: { factionId, bloc, archetype, profiles } or nil, why.
-- fit (optional): fit(faction, bloc) -> false leaves a faction out (an A-Life 1.4 door visit: its trader row's blocs and tiers).
function V.pickFaction(base, keys, seed, party, memory, fit, kind)
    local catalog = ProjectALife and ProjectALife.Catalog
    local rules = ProjectALife and ProjectALife.FactionSpawnRules
    local debug = ProjectALife and ProjectALife.DebugService
    if catalog == nil or rules == nil or debug == nil or type(debug.hostileProfileIds) ~= "function" then return nil, "unavailable" end
    local current = catalog.current
    if current == nil and type(catalog.load) == "function" then
        local ok, loaded = pcall(catalog.load)
        current = ok and loaded or nil
    end
    local day = V.worldDay()
    local candidates = {}
    for _, f in ipairs(type(current) == "table" and type(current.factionOrder) == "table" and current.factionOrder or {}) do
        local spawn = type(f.spawn) == "table" and f.spawn or {}
        local relations = type(f.relations) == "table" and f.relations or {}
        local okBloc, bloc = pcall(rules.blocOf, f)
        local default = relations.player or "neutral"
        local inWindow = (tonumber(spawn.firstDay) == nil or day >= tonumber(spawn.firstDay))
            and (tonumber(spawn.lastDay) == nil or tonumber(spawn.lastDay) <= 0 or day <= tonumber(spawn.lastDay))
        -- (refugees never take a visitor-only faction: A-Life's visitors are retired when their visit settles)
        local visitorOnly = kind == "refugees" and type(rules.visitorOnly) == "function" and rules.visitorOnly(f) == true
        if spawn.peaceable == true and spawn.enabled ~= false and okBloc and V.blocs[tostring(bloc)] and inWindow and not visitorOnly
                and V.labelRank[tostring(default)] ~= nil and f.id ~= nil and (fit == nil or fit(f, tostring(bloc)) == true) then
            local label = V.worstLabel(f.id, keys, default)
            if label ~= nil then
                candidates[#candidates + 1] = { faction = f, bloc = tostring(bloc), rank = V.labelRank[label],
                    roll = J.hash01(seed .. ":f:" .. tostring(f.id)) - (f.id == memory.lastFaction and 1 or 0) }
            end
        end
    end
    if #candidates == 0 then return nil, "no_faction" end
    -- Traders go best standing first; refugees (not a trader) are picked by the hash alone, so they aren't mostly allies.
    local byStanding = Goods.isTrader(kind)
    table.sort(candidates, function(a, b)
        if byStanding and a.rank ~= b.rank then return a.rank > b.rank end
        return a.roll > b.roll
    end)
    for _, c in ipairs(candidates) do
        local ok, profiles = pcall(debug.hostileProfileIds, party, seedNumber(seed .. ":p:" .. tostring(c.faction.id)), c.faction.id, true)
        if ok and type(profiles) == "table" and #profiles > 0 then
            local guns = opt("Guns", true) ~= false
            return { factionId = c.faction.id, bloc = c.bloc, profiles = profiles,
                archetype = Goods.isTrader(kind) and Goods.pickArchetype(c.bloc, seed, memory.lastArchetype, guns) or nil }
        end
    end
    return nil, "no_people"
end

-- ---------------------------------------------------------------- where they stand
-- A spot k tiles beyond the box in direction d: the middle of that side (or the corner) pushed straight out, so it's
-- at least k outside every area of the base, L-shapes included. Returns x, y and the sideways step for spreading out.
function V.spotOut(box, d, k)
    local cx, cy = math.floor((box.x1 + box.x2) / 2), math.floor((box.y1 + box.y2) / 2)
    local bx = d[2] > 0 and box.x2 or d[2] < 0 and box.x1 or cx
    local by = d[3] > 0 and box.y2 or d[3] < 0 and box.y1 or cy
    return bx + d[2] * k, by + d[3] * k, -d[3], d[2]
end

-- The exit line's point (55 tiles out, else further, never nearer than the 45-tile removal radius allows) where every
-- member's exit (spread like their waiting spots) is clear of other bases and open ground when loaded; nil if none.
function V.exitOut(box, d, spots, px, py)
    for _, k in ipairs(V.C.exitsBeyond) do
        local ex, ey = V.spotOut(box, d, k)
        local ok = true
        for _, spot in ipairs(spots) do
            local x, y = ex + px * spot.s, ey + py * spot.s
            if B().contains(x, y, V.C.baseGap) or V.openTile(x, y) == false then ok = false end
        end
        if ok then return ex, ey end
    end
    return nil
end

-- Could A-Life bring someone stored at (x, y) on screen, out of sight? 32+ tiles from every player (A-Life's own
-- arrival keep-out, Population.arrivalDistance 30, if that's more; a dedicated server has no line of sight or window),
-- and in single player edgePad more than Population.edgeRespawn inside the loaded window (A-Life holds a stored NPC
-- nearer its edge: 40 tiles past the grounds was 46 from a player in them, past the 34-43 that allows, and every visit
-- in the 2026-09-28 full test was a no-show). Returns yes, why not ("close" / "window_edge" / "in_view"), and for
-- "window_edge" how far in the point is. The window is the one the players' chunk maps are catching up to (J.windowLag).
-- lookers (V.lookers(), optional): also not where a player is looking (V.inView; "in_view"). Placement leaves that out:
-- players turn, and V.reaim moves anyone stored in view each game minute.
function V.canArrive(x, y, players, now, lookers)
    local population = ProjectALife and ProjectALife.Population
    local keepOut = type(population) == "table" and tonumber(population.arrivalDistance) or nil
    if nearest(x, y, players) < math.max(V.C.minPlayerGap, keepOut or 0) then return false, "close" end
    local clear, edge = J.clearOfWindowEdge(x, y, now, V.C.edgePad)
    if not clear then return false, "window_edge", edge end
    if lookers ~= nil and V.inView(x, y, lookers) then return false, "in_view" end
    return true
end

-- Every reason A-Life can't bring someone stored at (x, y) on (V.canArrive stops at the first): a list, empty when none.
function V.holds(x, y, players, now, lookers)
    local out = {}
    local population = ProjectALife and ProjectALife.Population
    local keepOut = type(population) == "table" and tonumber(population.arrivalDistance) or nil
    if nearest(x, y, players) < math.max(V.C.minPlayerGap, keepOut or 0) then out[#out + 1] = "close" end
    if not J.clearOfWindowEdge(x, y, now, V.C.edgePad) then out[#out + 1] = "window_edge" end
    if lookers ~= nil and V.inView(x, y, lookers) then out[#out + 1] = "in_view" end
    return out
end

-- The players and the way each faces, as A-Life's spawn checks see them (SpawnPolicy.playerPoints: { x, y, fx, fy }).
function V.lookers()
    local policy = ProjectALife and ProjectALife.SpawnPolicy
    if type(policy) ~= "table" or type(policy.playerPoints) ~= "function" then return {} end
    local ok, points = pcall(policy.playerPoints)
    return ok and type(points) == "table" and points or {}
end

-- Is a player looking at (x, y)? A-Life never brings a stored NPC on there: every spawn square with a keep-out must be
-- outside each player's view cone (SpawnPolicy.keepOutSight: within keepOutCone, 60 tiles, and keepOutHalfCos, 60
-- degrees, of where they face; walls don't count) and, in single player, out of the game's own line of sight
-- (Population.inPlayerView). R.wakeCheck asks the same for residents. A trader stored 50 tiles out on the side you're
-- looking at waits until you turn. widenDeg (optional): the cone that many degrees wider each way.
function V.inView(x, y, lookers, widenDeg)
    local alife = ProjectALife
    local policy, ring, population = alife and alife.SpawnPolicy, alife and alife.KeepOut, alife and alife.Population
    if type(policy) == "table" and policy.keepOutSight ~= false and type(ring) == "table" and type(ring.spotAllowed) == "function" then
        local cone = tonumber(policy.keepOutCone) or 60
        if cone > 0 then
            local halfCos = tonumber(policy.keepOutHalfCos) or 0.5
            if (tonumber(widenDeg) or 0) > 0 then halfCos = math.cos(math.min(math.pi, math.acos(math.max(-1, math.min(1, halfCos))) + math.rad(widenDeg))) end
            local ok, clear = pcall(ring.spotAllowed, x, y, lookers or V.lookers(), 0, cone, halfCos)
            if ok and clear ~= true then return true end
        end
    end
    if type(population) == "table" and type(population.inPlayerView) == "function" and not (type(isServer) == "function" and isServer()) then
        local ok, seen = pcall(population.inPlayerView, { x = x, y = y, z = 0 })
        if ok and seen == true then return true end
    end
    return false
end

-- What kept each arrival point of a side: { key, words }, in the order the checks run.
V.placementWords = { { "blocked", "on a building, water or someone's base" }, { "base", "within 10 tiles of a base" },
    { "far", "over 58 tiles from every player" }, { "close", "under 32 tiles from a player" },
    { "window_edge", "too near the loaded area's edge" } }

-- One side's refusal in words: "E: arrival points 40-12 out: 8 under 32 tiles from a player, 7 too near the loaded
-- area's edge (5-17 tiles in, 22 needed)" (the 20:00 run's flee visit).
local function sideText(side, tally)
    if tally.why then return side .. ": " .. tally.why end
    local parts = {}
    for _, w in ipairs(V.placementWords) do
        local n = tally[w[1]] or 0
        if n > 0 then
            local extra = ""
            if w[1] == "window_edge" and tally.edgeMin ~= nil then
                local P = ProjectALife and ProjectALife.Population
                extra = string.format(" (%d-%d tiles in, %d needed)", tally.edgeMin, tally.edgeMax,
                    (tonumber(P and P.edgeRespawn) or 20) + V.C.edgePad)
            end
            parts[#parts + 1] = n .. " " .. w[2] .. extra
        end
    end
    return string.format("%s: arrival points %d-%d out: %s", side, V.C.arriveFrom, V.C.arriveTo, table.concat(parts, ", "))
end

-- Where a visit's people arrive, wait and leave from: { side, arrive, wait, exit, spots = { { wait, exit, arrive } } } or
-- nil and why, side by side (sideText). Directions are tried nearest the manager first; on each, arrival points from
-- arriveFrom (40) tiles out in to arriveTo (12), the first open one A-Life can bring them on at (V.canArrive, for every
-- member's point) within 58 of a player.
function V.placement(base, box, players, party, towards, only)
    local cx, cy = (box.x1 + box.x2) / 2, (box.y1 + box.y2) / 2
    local order = {}
    local aim = towards and math.atan2(towards.y - cy, towards.x - cx) or 0
    for i, d in ipairs(V.dirs) do
        local diff = math.abs(math.atan2(d[3], d[2]) - aim)
        if diff > math.pi then diff = 2 * math.pi - diff end
        order[#order + 1] = { d = d, diff = diff, i = i }
    end
    table.sort(order, function(a, b) if a.diff ~= b.diff then return a.diff < b.diff end return a.i < b.i end)
    local refused = {}
    for _, o in ipairs(order) do
        local d = o.d
        if only == nil or only == d[1] then
            local tally = {}
            local wx, wy, px, py = V.spotOut(box, d, V.C.waitOutside)
            local spots = {}
            for _, s in ipairs(V.C.spreads) do
                if #spots >= party then break end
                local x, y = wx + px * s, wy + py * s
                if V.openTile(x, y) ~= false and not B().contains(x, y, V.C.waitGap) and V.gap(box, x, y) >= V.C.waitGap then
                    spots[#spots + 1] = { s = s, wait = { x = x, y = y, z = 0 } }
                end
            end
            local ex, ey
            if #spots > 0 then ex, ey = V.exitOut(box, d, spots, px, py) else tally.why = "no open waiting spot outside the grounds" end
            if ex == nil and tally.why == nil then tally.why = "no way out 50-70 tiles off, clear of other bases" end
            if ex ~= nil then
                for k = V.C.arriveFrom, V.C.arriveTo, -V.C.arriveStep do
                    local ax, ay = V.spotOut(box, d, k)
                    local why
                    if V.openTile(ax, ay) == false then why = "blocked"
                    elseif B().contains(ax, ay, V.C.baseGap) then why = "base"
                    elseif nearest(ax, ay, players) > V.C.maxPlayerGap and only == nil then why = "far" end
                    for _, spot in ipairs(spots) do   -- (the shared spots below reuse spots[1]'s point)
                        if why == nil then
                            local fine, whyNot, edge = V.canArrive(ax + px * spot.s, ay + py * spot.s, players)
                            if not fine then
                                why = whyNot
                                if tonumber(edge) then
                                    tally.edgeMin = math.min(tally.edgeMin or math.huge, tonumber(edge))
                                    tally.edgeMax = math.max(tally.edgeMax or -math.huge, tonumber(edge))
                                end
                            end
                        end
                    end
                    if why ~= nil then tally[why] = (tally[why] or 0) + 1 end
                    local ok = why == nil
                    if ok then
                        while #spots < party do spots[#spots + 1] = { s = spots[1].s, wait = copy(spots[1].wait) } end   -- (share a spot)
                        for _, spot in ipairs(spots) do
                            spot.arrive = { x = ax + px * spot.s, y = ay + py * spot.s, z = 0 }
                            spot.exit = { x = ex + px * spot.s, y = ey + py * spot.s, z = 0 }
                        end
                        return { side = d[1], arrive = { x = ax, y = ay, z = 0 }, wait = copy(spots[1].wait), exit = { x = ex, y = ey, z = 0 }, spots = spots }
                    end
                end
            end
            refused[#refused + 1] = sideText(d[1], tally)
        end
    end
    return nil, #refused > 0 and table.concat(refused, "; ") or ("no side " .. tostring(only))
end

-- ---------------------------------------------------------------- the records
-- What each record carries (read by the module on the machine running them, relayed in MP).
function V.infoFor(visit, member)
    return { visit = visit.id, kind = visit.kind or "trader", role = member.role, phase = visit.phase, waitAt = copy(member.waitAt),
        exitAt = copy(member.exitAt), archetype = visit.archetype, untilHours = visit.untilHours, baseId = visit.baseId }
end

local function sameSpot(a, b) return type(a) == "table" and type(b) == "table" and a.x == b.x and a.y == b.y end

local function sameInfo(a, b)
    return type(a) == "table" and type(b) == "table" and a.visit == b.visit and a.kind == b.kind and a.role == b.role and a.phase == b.phase
        and sameSpot(a.waitAt, b.waitAt) and sameSpot(a.exitAt, b.exitAt) and a.archetype == b.archetype and a.untilHours == b.untilHours
        and a.baseId == b.baseId
end

local function stampMemory(memory, visit, member)
    memory.jimmyTrader = V.infoFor(visit, member)
    memory.groupId = "jimmy_trader:" .. visit.id
    memory.jimmyPersistent = true
    memory.moduleOverrides = type(memory.moduleOverrides) == "table" and memory.moduleOverrides or {}
    for key, value in pairs(T.switches()) do memory.moduleOverrides[key] = value end
end

-- Make (or make again) one of them, stored, at the arrival point. Returns the record or nil.
function V.create(visit, member)
    local reg = actors()
    if reg == nil or type(reg.create) ~= "function" then return nil end
    member.attempt = (tonumber(member.attempt) or 0) + 1
    local memory = {}
    stampMemory(memory, visit, member)
    local spec = { uid = member.uid, operationId = "jimmy:trader:" .. member.uid .. ":" .. member.attempt,
        fingerprint = "jimmy:trader:" .. member.uid, profileId = member.profileId, factionId = visit.factionId,
        worldPosition = { x = member.arriveAt.x + 0.5, y = member.arriveAt.y + 0.5, z = 0 }, activity = "idle", intent = "trader_walk",
        memory = memory }
    local ok, record = pcall(J.createActor, spec)   -- (a lost one made again goes on from the generation A-Life remembers)
    return ok and type(record) == "table" and record or nil
end

-- Bring a record in line with its visit (only when something differs; a revision clash tries again next minute).
function V.sync(visit, member, record)
    local memory = type(record.memory) == "table" and record.memory or {}
    if sameInfo(memory.jimmyTrader, V.infoFor(visit, member)) and memory.groupId == "jimmy_trader:" .. visit.id then return false end
    local reg = actors()
    local ok, done = pcall(reg.update, record.uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        stampMemory(r.memory, visit, member)
    end)
    return ok and done ~= nil
end

-- Off the map, unseen: an on-screen one is stored first (never with a player within 45 tiles, 25 once they're 3 h
-- late), a stored one is removed. force: now, seen or not (admins). Returns true once it's gone.
function V.depart(visit, member, record, players, hours, force)
    local reg = actors()
    if record == nil then member.gone = true return true end
    if record.lifecycle == "active" then
        if not force then
            local x, y = V.livePosition(record)
            if x == nil then return false end
            local late = hours - (tonumber(visit.leftHours) or hours) >= V.C.leaveTimeoutHours
            if nearest(x, y, players) < (late and V.C.lateClear or V.C.clearOfPlayers) then return false end
        end
        local spawn = ProjectALife and ProjectALife.SpawnService
        if spawn == nil or type(spawn.dehydrate) ~= "function" or not pcall(spawn.dehydrate, record.uid, "jimmy_trader") then return false end
        record = reg.read(record.uid)
        if record == nil then member.gone = true return true end
    end
    if record.lifecycle ~= "dormant" then return false end
    local ok, removed = pcall(reg.remove, record.uid, record.revision, "jimmy_trader")
    if ok and removed then member.gone = true return true end
    return false
end

-- ---------------------------------------------------------------- telling people
local function baseName(visit)
    local base = B().base(visit.baseId)
    return base and tostring(base.name or base.id) or tostring(visit.baseId)
end

local function clockText(hours)
    local h = math.floor(hours + 0.5) % 24
    return string.format("%02d:00", h)
end

function V.tell(visit, players, key, ...)
    local base = B().base(visit.baseId)
    if base == nil then return 0 end
    local n = 0
    for _, p in ipairs(V.managers(base, players)) do J.notice(p.player, key, ...) n = n + 1 end
    return n
end

-- Managers who haven't heard they're here (just arrived, or came online since) get the notice once.
function V.announce(visit, players)
    local base = B().base(visit.baseId)
    if base == nil then return 0 end
    visit.told = type(visit.told) == "table" and visit.told or {}
    local n = 0
    local left = math.max(0, (tonumber(visit.untilHours) or 0) - J.worldHours())
    for _, p in ipairs(V.managers(base, players)) do
        local key = tostring(p.key)
        if not visit.told[key] then
            visit.told[key] = true
            if Goods.isTrader(visit.kind) then
                J.notice(p.player, "IGUI_ALJ_Traders_Arrived", visit.faction, "IGUI_ALJ_Traders_Archetype_" .. tostring(visit.archetype),
                    "IGUI_ALJ_Traders_Dir_" .. tostring(visit.side), baseName(visit), clockText(V.hourOfDay() + left))
            else
                J.notice(p.player, "IGUI_ALJ_Refugees_Arrived", baseName(visit))
            end
            n = n + 1
        end
    end
    return n
end

local function shellOf(uid)
    local talk = ProjectALife and ProjectALife.Talk
    if talk and type(talk.shellFor) == "function" then
        local ok, shell = pcall(talk.shellFor, uid)
        if ok and shell ~= nil then return shell end
    end
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end
V.shellOf = shellOf

-- Refugees ask to be let in: one of them calls out to each manager who comes within talking range, once per manager per
-- visit. The line is by party size (Ask_1, Ask_2, Ask_3 and up); nobody else is asked.
function V.ask(visit, players, now, spot)
    local base = B().base(visit.baseId)
    spot = spot or visit.wait   -- (a door party: the spokesperson's place; a walk-up: its waiting spot)
    if base == nil or spot == nil then return false end
    visit.asked = type(visit.asked) == "table" and visit.asked or {}
    local near = {}
    for _, p in ipairs(V.managers(base, players)) do
        if not visit.asked[tostring(p.key)] and (p.x - spot.x) ^ 2 + (p.y - spot.y) ^ 2 <= V.C.hailRadius ^ 2 then
            near[#near + 1] = p
        end
    end
    if #near == 0 then return false end
    local speech = ProjectALife and ProjectALife.Speech
    local speaker
    for _, member in ipairs(visit.members) do
        if not member.dead and not member.gone and speaker == nil then speaker = shellOf(member.uid) end
    end
    local size = math.min(3, #visit.members)
    local lines = J.lines("IGUI_ALJ_Refugees_Ask_" .. tostring(size))
    if speaker == nil or not (speech and type(speech.say) == "function") or #lines == 0 then return false end
    local text = lines[math.floor(J.hash01(visit.id .. ":ask:" .. tostring(near[1].key)) * #lines) + 1]
    local said = pcall(speech.say, speaker, text, { earshot = 15 })
    if said then for _, p in ipairs(near) do visit.asked[tostring(p.key)] = true end end
    return said
end

-- A trader calls out when someone comes close (every few minutes at most).
function V.hail(visit, players, now)
    if not Goods.isTrader(visit.kind) then return V.ask(visit, players, now) end
    if now - (tonumber(visit.hailedMs) or -math.huge) < V.C.hailEveryMs then return false end
    local near = false
    for _, p in ipairs(players) do
        if (p.x - visit.wait.x) ^ 2 + (p.y - visit.wait.y) ^ 2 <= V.C.hailRadius ^ 2 then near = true end
    end
    if not near then return false end
    local speech = ProjectALife and ProjectALife.Speech
    for _, member in ipairs(visit.members) do
        if member.role == "trader" and not member.dead and not member.gone then
            local shell = shellOf(member.uid)
            local lines = J.lines("IGUI_ALJ_Traders_Hail")
            if shell ~= nil and speech and type(speech.say) == "function" and #lines > 0 then
                visit.hailedMs = now
                local text = lines[math.floor(J.hash01(visit.id .. ":" .. now) * #lines) + 1]
                return pcall(speech.say, shell, text, { earshot = 15 })
            end
        end
    end
    return false
end

-- ---------------------------------------------------------------- starting one
-- Why this base can't have a visit now (nil: it can). players: V.players(); force skips the when-and-how-often rules.
-- (kind: "trader" by default. The day cap, the number at once, A-Life's trader at the house and the cooldown are the
-- traders' own: a refugees' visit neither uses them up nor waits on them.)
function V.refusal(base, box, players, hours, force, party, kind)
    local data = S.data()
    local trader = Goods.isTrader(kind)
    local open = 0
    for _, visit in pairs(data.visits) do
        if S.isOpen(visit) then
            if Goods.isTrader(visit.kind) then open = open + 1 end
            if visit.baseId == base.id then return "visiting" end
        end
    end
    if box == nil then return "no_areas" end
    if trader and not J.enabled("hand_gifts") then return "no_trading" end
    if force then return nil end
    if trader and V.alifeTrader(box) then return "alife_trader" end
    if trader and open >= V.C.maxConcurrent then return "busy" end
    -- (the hours and the first day are the traders' own; refugees have theirs in Refugees.lua)
    local day = V.worldDay(hours)
    if trader and day < num("MinDay", 3) then return "too_early" end
    local hour = V.hourOfDay()
    if trader and (hour < V.C.arriveHours[1] or hour >= V.C.arriveHours[2]) then return "night" end
    if trader and data.day.n == day and (tonumber(data.day.count) or 0) >= V.C.maxPerDay then return "day_cap" end
    local memory = S.base(base.id)
    if trader and hours < (tonumber(memory.cooldownUntil) or 0) then return "cooldown" end
    if trader and hours < (tonumber(memory.bannedUntil) or 0) then return "banned" end
    local raid = type(base.lastRaid) == "table" and tonumber(base.lastRaid.hours) or nil
    if raid ~= nil and hours - raid < 24 then return "raided" end
    local near = false
    for _, p in ipairs(V.managers(base, players)) do
        if V.gap(box, p.x, p.y) <= V.C.managerNear then near = true end
    end
    if not near then return "nobody_home" end
    local population = ProjectALife and ProjectALife.Population
    local settings = ProjectALife and ProjectALife.Settings and ProjectALife.Settings.current
    if population and type(population.capacityUsed) == "function" then
        local ok, used = pcall(population.capacityUsed, false)
        local cap = settings and tonumber(settings.maximumHostileActors) or 32
        local size = math.max(1, math.min(4, math.floor(tonumber(party) or num("PartySize", 2))))
        if ok and tonumber(used) and tonumber(used) + size > cap then return "crowded" end
    end
    return nil
end

-- A-Life 1.4: one of its own trader visits (a house's pending "trader" event, not yet settled) under way at a house
-- within alifeMargin tiles of this box.
function V.alifeTrader(box)
    if box == nil then return false end
    for _, house in ipairs(J.alifeHousesNear(box.x1, box.y1, box.x2, box.y2, V.C.alifeMargin)) do
        for _, pending in ipairs(type(house.pending) == "table" and house.pending or {}) do
            if type(pending) == "table" and pending.event == "trader" and pending.resolved ~= true then return true end
        end
    end
    return false
end

-- A-Life 1.4: a visit of its own under way beside this box, of any kind: an unsettled pending event at a house within
-- alifeMargin tiles, or a visit hold on that house (its director's visitHold). Refugees wait for it; the traders keep
-- to their own trader rows (V.alifeTrader).
function V.alifeBusy(box)
    if box == nil then return false end
    local d = ProjectALife and ProjectALife.SafehouseDirector
    local now = J.worldHours()
    if type(d) == "table" and type(d.hours) == "function" then
        local ok, h = pcall(d.hours)
        if ok and tonumber(h) then now = tonumber(h) end
    end
    local hasPending = type(d) == "table" and type(d.hasPending) == "function"
    for _, house in ipairs(J.alifeHousesNear(box.x1, box.y1, box.x2, box.y2, V.C.alifeMargin)) do
        if hasPending then
            -- (A-Life's own answer, as VisitsDoor.lua asks it; the row scan below is only for when it isn't there)
            local ok, busy = pcall(d.hasPending, house)
            if ok and busy ~= nil then return true end
        else
            for _, pending in ipairs(type(house.pending) == "table" and house.pending or {}) do
                if type(pending) == "table" and pending.resolved ~= true then return true end
            end
        end
        if type(d) == "table" and type(d.visitHold) == "function" then
            local ok, held = pcall(d.visitHold, house, now)
            if ok and held == true then return true end
        end
    end
    return false
end

-- One of our visits under way to a base within alifeMargin tiles of this A-Life 1.4 house.
function V.oursAt(house)
    if type(house) ~= "table" then return false end
    local hx1, hy1, hx2, hy2 = tonumber(house.x1), tonumber(house.y1), tonumber(house.x2), tonumber(house.y2)
    if not (hx1 and hy1 and hx2 and hy2) then return false end
    local m = V.C.alifeMargin
    for _, visit in pairs(S.data().visits) do
        local box = S.isOpen(visit) and V.box(visit.baseId) or nil
        if box and box.x1 <= hx2 + m and box.x2 >= hx1 - m and box.y1 <= hy2 + m and box.y2 >= hy1 - m then return true end
    end
    return false
end

-- Plan and make a visit to this base. opts: { force, archetype, party, side, requester (the admin who sent it), walkUp (not
-- to A-Life's door) }. Returns the visit or nil, why (and for "no_spot" what kept each side, logged too: the 20:00 full
-- test's two no_spot visits said nothing more).
function V.start(base, hours, players, opts)
    opts = opts or {}
    local box = V.box(base.id)
    local kind = opts.kind or "trader"
    local party = math.max(1, math.min(4, math.floor(tonumber(opts.party) or num("PartySize", 2))))
    local why = V.refusal(base, box, players, hours, opts.force, party, kind)
    if why then return nil, why end
    -- (A-Life 1.4's door visits are for traders only: its trader row)
    -- (refugees walk up on any door refusal; traders only on a crowd or a cast that can't work)
    local route = not opts.walkUp and type(V.alifeRoute) == "function" and V.alifeRoute(base, kind) or nil
    if route then
        local visit, whyAlife, more = V.startAlife(base, hours, players, opts, route)
        if visit ~= nil then V.waiting[base.id] = nil end
        local walkUp = kind == "refugees" or whyAlife == "alife_density" or whyAlife == "alife_no_cast"
        if visit ~= nil or not walkUp then return visit, whyAlife, more end
    end
    local data = S.data()
    -- (a refugee visit keeps no trader memory: its faction isn't rotated with the traders')
    local memory = Goods.isTrader(kind) and S.base(base.id) or {}
    data.seq = data.seq + 1
    local id = "t" .. data.seq
    local seed = "trader:" .. tostring(base.id) .. ":" .. id .. ":" .. math.floor(hours)
    local towards
    for _, p in ipairs(V.managers(base, players)) do
        if towards == nil or V.gap(box, p.x, p.y) < V.gap(box, towards.x, towards.y) then towards = p end
    end
    towards = towards or players[1]
    local place, whyNoSpot = V.placement(base, box, players, party, towards, opts.side)
    if place == nil then
        V.metrics.noSpot = V.metrics.noSpot + 1
        V.lastNoSpot = whyNoSpot
        J.log(string.format("traders: no spot for a visit to %s (party of %d%s): %s", tostring(base.id), party,
            opts.side and (", " .. tostring(opts.side) .. " side only") or "", tostring(whyNoSpot)))
        return nil, "no_spot", whyNoSpot
    end
    local who, whyNot = V.pickFaction(base, V.keysFor(base, box, players), seed, party, memory, nil, kind)
    if who == nil then
        if whyNot == "no_faction" then V.metrics.noFaction = V.metrics.noFaction + 1 end
        return nil, whyNot
    end
    local trader = Goods.isTrader(kind)
    local archetype = trader and ((opts.archetype and Goods.archetypes[opts.archetype]) and opts.archetype or who.archetype) or nil
    local visit = { id = id, baseId = base.id, kind = kind, factionId = who.factionId, faction = V.factionName(who.factionId),
        archetype = archetype, seed = seed, phase = "arriving", createdHours = hours, side = place.side, arrive = place.arrive,
        wait = place.wait, exit = place.exit, members = {}, sold = 0, bought = 0, trades = 0, told = {} }
    for i = 1, party do
        local spot = place.spots[i]
        visit.members[i] = { uid = "jimmy_tv_" .. id .. "_" .. i, profileId = who.profiles[((i - 1) % #who.profiles) + 1],
            role = i == 1 and "trader" or "guard", waitAt = spot.wait, exitAt = spot.exit, arriveAt = spot.arrive, recreated = 0 }
    end
    visit.stock = trader and Goods.roll(archetype, seed, { guns = opt("Guns", true) ~= false, members = party, exists = itemExists }) or {}
    local made = 0
    for _, member in ipairs(visit.members) do
        if V.create(visit, member) then made = made + 1 else member.gone = true end
    end
    if made == 0 then return nil, "create_failed" end
    data.visits[id] = visit
    V.counted(memory, who.factionId, archetype, hours, kind)
    if trader then V.tell(visit, players, "IGUI_ALJ_Traders_OnTheWay", visit.faction, "IGUI_ALJ_Traders_Archetype_" .. archetype, baseName(visit)) end
    J.log(string.format("traders: %s from %s (%s, %s) heading for %s, %s side, %d people, %d kinds of goods",
        id, tostring(who.factionId), tostring(who.bloc), tostring(archetype), tostring(base.id), place.side, made, #visit.stock))
    J.emit("traderComing", { baseId = base.id, visitId = id, faction = visit.faction, archetype = archetype })
    if V.waiting then V.waiting[base.id] = nil end
    return visit
end

-- A visit set out: today's count, and who came last.
function V.counted(memory, factionId, archetype, hours, kind)
    if not Goods.isTrader(kind) then return end
    local data = S.data()
    local day = V.worldDay(hours)
    if data.day.n ~= day then data.day = { n = day, count = 0 } end
    data.day.count = data.day.count + 1
    memory.lastFaction, memory.lastArchetype, memory.lastHours = factionId, archetype, hours
    V.metrics.started = V.metrics.started + 1
end

-- Once per game hour per base: roll for a visit.
function V.director(hours)
    if not J.enabled("traders") then return 0 end
    local players = V.players()
    if #players == 0 then return 0 end
    local hour = math.floor(hours)
    local chance = math.max(0, math.min(100, num("Chance", 3))) / 100
    local started = 0
    for id, base in pairs(B().data().bases) do
        local memory = S.base(id)
        if memory.rolledHour ~= hour then
            memory.rolledHour = hour
            local why = V.refusal(base, V.box(id), players, hours, false)
            if why == nil and J.hash01("trader:" .. tostring(id) .. ":" .. hour) >= chance then why = "roll" end
            if why == nil then
                local visit
                visit, why = V.start(base, hours, players, {})
                if visit then started = started + 1 end
            end
            V.lastWhy[id] = why
        end
    end
    return started
end

-- ---------------------------------------------------------------- running one
local function alive(member) return not member.dead and not member.gone end

function V.setPhase(visit, phase, hours, reason)
    if visit.phase == phase then return end
    visit.phase = phase
    if phase == "leaving" or phase == "fled" then visit.leftHours, visit.leftReason = hours, reason end
end

function V.close(visit, hours, reason)
    if visit.phase == "closed" then return end
    visit.phase, visit.closedHours, visit.closedReason = "closed", hours, reason
    local memory = S.base(visit.baseId)
    if Goods.isTrader(visit.kind) then
        -- (a visit that never came, V.uncount, starts no cooldown)
        if visit.uncounted ~= true then
            memory.cooldownUntil = math.max(tonumber(memory.cooldownUntil) or 0, hours + num("CooldownHours", 48))
        end
    else
        local cooldown = tonumber(J.opt("Refugees_CooldownHours", 48)) or 48
        memory.refugeesCooldownUntil = math.max(tonumber(memory.refugeesCooldownUntil) or 0, hours + cooldown)
    end
    S.remember(visit)
    S.data().visits[visit.id] = nil
    V.metrics.left = V.metrics.left + 1
    if Goods.isTrader(visit.kind) then
        J.emit("traderLeft", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, sold = visit.sold or 0,
            bought = visit.bought or 0, reason = reason })
    else
        J.emit("refugeesLeft", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, reason = reason })
    end
    J.log(string.format("traders: %s closed (%s): %d trades, sold %d, bought %d", visit.id, tostring(reason), visit.trades or 0, visit.sold or 0, visit.bought or 0))
end

-- The base that did it gets no visits for a while; the party runs.
function V.flee(visit, hours, players, key, why, theirs)
    local base = B().base(visit.baseId)
    local trader = Goods.isTrader(visit.kind)
    if theirs or (key ~= nil and V.runsBase(base, key, players)) then
        local memory = S.base(visit.baseId)
        local stamp = trader and "bannedUntil" or "refugeesBannedUntil"
        memory[stamp] = math.max(tonumber(memory[stamp]) or 0, hours + 24 * num("BanDays", 14))
    end
    if visit.phase == "fled" then return end
    V.setPhase(visit, "fled", hours, why)
    if visit.via == "alife" and type(V.endAlife) == "function" then pcall(V.endAlife, visit, "cancelled") end
    V.metrics.fled = V.metrics.fled + 1
    if trader then
        V.tell(visit, players, "IGUI_ALJ_Traders_Fled", visit.faction, baseName(visit))
        J.emit("traderFled", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, key = key })
    else
        V.tell(visit, players, "IGUI_ALJ_Refugees_Fled", visit.faction, baseName(visit))
        J.emit("refugeesFled", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, kind = visit.kind, key = key })
    end
end

-- One of them fell: part of what they carried lands where they fell, the rest is lost.
function V.died(visit, index, x, y, z)
    local member = visit.members[index]
    if member == nil or member.dead then return {} end
    member.dead = true
    V.metrics.killed = V.metrics.killed + 1
    local dropped = S.dropShare(visit, index, V.C.deathDrop)
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0), math.floor(tonumber(z) or 0))
    local placed = 0
    if square ~= nil and x ~= nil then
        for _, d in ipairs(dropped) do
            for _ = 1, d.n do if J.call(square, "AddWorldInventoryItem", d.fullType, 0.5, 0.5, 0) then placed = placed + 1 end end
        end
    end
    if Goods.isTrader(visit.kind) then
        J.emit("traderKilled", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, uid = member.uid })
    end
    J.log(string.format("traders: %s of %s died; dropped %d item(s)%s", tostring(member.uid), visit.id, placed,
        (square == nil and #dropped > 0) and " (square not loaded: lost)" or ""))
    return dropped
end

-- Has one of them reached the waiting spot? (near it, or already standing there, as their module reports)
local function arrived(visit, record, member)
    if record.lifecycle ~= "active" then return false end
    if record.intent == "trader_wait" then return true end   -- (not trader_serve: that's stopping for someone on the way)
    local x, y = V.livePosition(record)
    return x ~= nil and (x - member.waitAt.x) ^ 2 + (y - member.waitAt.y) ^ 2 <= V.C.arriveRadius ^ 2
end

-- Slow getting there: whoever's out front stops where they are, if that's outside the grounds and nobody else's.
local function settle(visit, box, records)
    for i, member in ipairs(visit.members) do
        local record = records[i]
        if record and record.lifecycle == "active" and alive(member) then
            local x, y = V.livePosition(record)
            if x ~= nil and box ~= nil and V.gap(box, x, y) >= V.C.waitGap and not B().contains(x, y, V.C.waitGap) then
                local fx, fy = math.floor(x), math.floor(y)
                for j, m in ipairs(visit.members) do m.waitAt = { x = fx + (j - i), y = fy, z = 0 } end
                visit.wait = { x = fx, y = fy, z = 0 }
                return true
            end
        end
    end
    return false
end

-- Stored on the way in where A-Life can't bring them on (a player moved, or is looking that way, or A-Life moved them
-- there and lost them): moved to the nearest point on their way in (arrival point to waiting spot) where it can, never
-- within baseGap of a base. Nowhere on it (looked at the whole way in: the cone is 120 degrees wide; or the part inside
-- the loaded area's edge margin all in view), a point beside it (reaimStep apart, out to reaimSide either side) within
-- maxPlayerGap of a player, so they walk in from out of sight. Every point must first clear the edge (V.canArrive: 32
-- tiles, then the window), then be reaimMarginDeg clear of the cone's edge, so a small turn doesn't put them back in
-- view. The beside search used to run only for a stored point in view: one at the window's edge (checked first) whose
-- in-margin part of the way was all in view stayed put for good (the 20:00 full test's trade visit). "close" alone (you
-- stand near their way in): no beside search, they come on once you step back; with another hold as well, stepping back
-- wouldn't be enough (you'd have to look away too, or the edge stays near), so they're moved beside.
-- Moved: A-Life's next try is brought forward to its next pass (it doubled its wait after each try it couldn't place
-- them, up to 60 s), unless it's due within reaimNudgeMs anyway.
-- Returns true when moved (their arrival point too, for a record made again); nowhere will do: logged now and then, with
-- a player within maxPlayerGap (further off, the point is outside the loaded area, waiting for you to come near).
function V.reaim(member, record, players, now)
    if record.lifecycle ~= "dormant" or type(member.arriveAt) ~= "table" or type(member.waitAt) ~= "table" then return false end
    local x, y = J.xy(record.worldPosition)
    if x == nil then return false end
    local lookers = V.lookers()
    local holds = V.holds(x, y, players, now, lookers)
    if #holds == 0 then return false end
    local why = table.concat(holds, ", ")
    local a, w = member.arriveAt, member.waitAt
    local len = math.sqrt((w.x - a.x) ^ 2 + (w.y - a.y) ^ 2)
    if len < 1 then return false end
    local best, bestD
    local function try(tx, ty, beside)
        if B().contains(tx, ty, V.C.baseGap) or V.openTile(tx, ty) == false then return end
        if beside and nearest(tx + 0.5, ty + 0.5, players) > V.C.maxPlayerGap then return end   -- (past A-Life's spawn distance)
        if not V.canArrive(tx + 0.5, ty + 0.5, players, now) or V.inView(tx + 0.5, ty + 0.5, lookers, V.C.reaimMarginDeg) then return end
        local d = (tx + 0.5 - x) ^ 2 + (ty + 0.5 - y) ^ 2
        if bestD == nil or d < bestD then best, bestD = { x = tx, y = ty, z = 0 }, d end
    end
    for i = 0, math.floor(len) do
        try(math.floor(a.x + (w.x - a.x) * i / len), math.floor(a.y + (w.y - a.y) * i / len))
    end
    local where = "on their way in"
    if best == nil and why ~= "close" then   -- (not for "close" alone: they come on once you step back)
        local sx, sy = -(w.y - a.y) / len, (w.x - a.x) / len
        for i = 0, math.floor(len), V.C.reaimStep do
            local lx, ly = a.x + (w.x - a.x) * i / len, a.y + (w.y - a.y) * i / len
            for s = V.C.reaimStep, V.C.reaimSide, V.C.reaimStep do
                try(math.floor(lx + sx * s), math.floor(ly + sy * s), true)
                try(math.floor(lx - sx * s), math.floor(ly - sy * s), true)
            end
        end
        where = "beside their way in, out of sight"
    end
    if best == nil then
        local at = J.nowMs()
        if nearest(x, y, players) <= V.C.maxPlayerGap and at - (tonumber(member.reaimToldMs) or -math.huge) >= V.C.reaimTellMs then
            member.reaimToldMs = at
            J.log(string.format("traders: %s stored where A-Life can't bring them on (%d,%d: %s), and nowhere %s their way in "
                .. "clears %d tiles from everyone, the loaded area's edge and every view; tried again each game minute",
                tostring(record.uid), math.floor(x), math.floor(y), why, why == "close" and "on" or "on or beside", V.C.minPlayerGap))
        end
        return false
    end
    local ok, done = pcall(actors().update, record.uid, record.revision, function(r)
        r.worldPosition = { x = best.x + 0.5, y = best.y + 0.5, z = 0 }
    end)
    if not ok or done == nil then return false end
    member.arriveAt = best
    V.metrics.reaimed = V.metrics.reaimed + 1
    local P, t, sooner = ProjectALife and ProjectALife.Population, tonumber(now) or J.nowMs(), ""
    local retry = type(P) == "table" and type(P.retryAtMs) == "table" and tonumber(P.retryAtMs[record.uid]) or nil
    if retry ~= nil and retry - t > V.C.reaimNudgeMs then
        P.retryAtMs[record.uid] = t
        sooner = string.format("; A-Life's next try was %d s off: brought forward", math.ceil((retry - t) / 1000))
    end
    J.log(string.format("traders: %s stored where A-Life can't bring them on (%d,%d: %s); moved to %d,%d %s%s",
        tostring(record.uid), math.floor(x), math.floor(y), tostring(why), best.x, best.y, where, sooner))
    return true
end

-- Nobody left: all gone home, lost, or dead.
function V.finish(visit, hours, players)
    local killed = 0
    for _, member in ipairs(visit.members) do if member.dead then killed = killed + 1 end end
    local reason = (visit.phase == "leaving" or visit.phase == "fled") and visit.leftReason or "lost"
    if killed == #visit.members then   -- (only when every one of them died: "all dead")
        reason = "killed"
        V.tell(visit, players, "IGUI_ALJ_Traders_AllDead", visit.faction, baseName(visit))
    end
    V.close(visit, hours, reason or "left")
end

-- How long a visit waits by the base: the traders' stay, or the refugees' own (Refugees_StayHours).
local function stayHours(visit)
    if Goods.isTrader(visit.kind) then return math.max(1, num("StayHours", 6)) end
    return math.max(1, tonumber(J.opt("Refugees_StayHours", 6)) or 6)
end

function V.step(visit, hours, players, now)
    local reg = actors()
    local base = B().base(visit.baseId)
    local box = base and V.box(visit.baseId) or nil
    local records, living, lost = {}, 0, 0
    for i, member in ipairs(visit.members) do
        if alive(member) then
            local record = reg.read(member.uid)
            if record == nil then
                -- Lost (A-Life dropped it at a save, its 8 h stored-record limit, a Creator edit): made again with the
                -- same uid while they're still coming or waiting, unless they were last seen on screen near a player
                -- (that could be a death we never heard about).
                if (visit.phase == "arriving" or visit.phase == "waiting") and (tonumber(member.recreated) or 0) < V.C.recreateMax
                        and not member.seenNear then
                    member.recreated = (tonumber(member.recreated) or 0) + 1
                    record = V.create(visit, member)
                    if record then V.metrics.recreated = V.metrics.recreated + 1 else member.gone = true lost = lost + 1 end
                else
                    member.gone = true
                    lost = lost + 1
                end
            elseif record.lifecycle == "dead" then
                local x, y = J.xy(record.worldPosition)
                V.died(visit, i, x, y, type(record.worldPosition) == "table" and record.worldPosition.z or 0)
                record = nil
            else
                local x, y = V.livePosition(record)
                member.seenNear = record.lifecycle == "active" and x ~= nil and nearest(x, y, players) < V.C.clearOfPlayers or nil
                local m = type(record.memory) == "table" and record.memory or {}
                if visit.phase ~= "fled" and type(m.hostileToPlayerKeys) == "table" then   -- provoked (a refused hold-up, a fight)
                    for key, on in pairs(m.hostileToPlayerKeys) do
                        if on == true and visit.phase ~= "fled" then V.flee(visit, hours, players, key, "provoked") end
                    end
                end
                if m.jimmySurrender ~= nil and visit.phase ~= "fled" then
                    local by = type(m.jimmySurrender) == "table" and m.jimmySurrender.by or nil
                    V.flee(visit, hours, players, by, "held_up")
                end
            end
            records[i] = record
            if alive(member) then living = living + 1 end
        end
    end
    if living == 0 then return V.finish(visit, hours, players) end
    -- Switched off, or the base is gone: they head off. Refugees answer to their own option and Residents (they're
    -- taken in, not traded with); traders to the traders' switch and hand gifts.
    if visit.phase == "arriving" or visit.phase == "waiting" then
        local off
        if visit.kind == "refugees" then off = not (J.enabled("refugees") and J.enabled("residents"))
        else off = not J.enabled("traders") or not J.enabled("hand_gifts") end
        local why = (off and "off") or (base == nil and "base_gone") or nil
        if why then V.setPhase(visit, "leaving", hours, why) end
    end
    if visit.phase == "arriving" then
        local here = false
        for i, member in ipairs(visit.members) do
            if records[i] and alive(member) and arrived(visit, records[i], member) then here = true end
        end
        for i, member in ipairs(visit.members) do
            if not here and records[i] and alive(member) and V.reaim(member, records[i], players, now) then records[i] = reg.read(member.uid) or records[i] end
        end
        local waited = hours - (tonumber(visit.createdHours) or hours)
        if not here and waited >= V.C.settleHours then here = settle(visit, box, records) end
        if here then
            V.setPhase(visit, "waiting", hours)
            visit.arrivedHours = hours
            visit.untilHours = hours + stayHours(visit)
            V.metrics.arrived = V.metrics.arrived + 1
            if Goods.isTrader(visit.kind) then
                J.emit("traderArrived", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, side = visit.side,
                    archetype = visit.archetype, kind = visit.kind })
            else
                J.emit("refugeesArrived", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, baseName = baseName(visit) })
            end
        elseif waited >= V.C.arriveTimeoutHours then
            V.setPhase(visit, "leaving", hours, "no_show")
        end
    end
    if visit.phase == "waiting" then
        V.announce(visit, players)
        pcall(V.hail, visit, players, now)
        local untilHours = tonumber(visit.untilHours) or hours
        if Goods.isTrader(visit.kind) and not visit.warned and hours >= untilHours - V.C.warnHours then
            visit.warned = true
            V.tell(visit, players, "IGUI_ALJ_Traders_Packing", visit.faction, baseName(visit))
        end
        local busy = Goods.isTrader(visit.kind) and hours - (tonumber(visit.lastTradeHours) or -math.huge) < V.C.tradeDelayHours
        -- (a visit with no stock to sell, a refugees' one, doesn't pack up for being sold out)
        if Goods.isTrader(visit.kind) and S.left(visit) <= 0 then visit.soldOutHours = visit.soldOutHours or hours else visit.soldOutHours = nil end
        if visit.soldOutHours and hours - visit.soldOutHours >= V.C.soldOutLeaveHours then
            V.setPhase(visit, "leaving", hours, "sold_out")
        elseif hours >= untilHours and not (busy and hours < untilHours + V.C.maxDelayHours) then
            V.setPhase(visit, "leaving", hours, "time")
        end
    end
    for i, member in ipairs(visit.members) do
        if records[i] and alive(member) then
            if visit.phase == "leaving" or visit.phase == "fled" then
                V.sync(visit, member, records[i])
                V.depart(visit, member, reg.read(member.uid), players, hours)
            else
                V.sync(visit, member, records[i])
            end
        end
    end
    for _, member in ipairs(visit.members) do if alive(member) then return end end
    V.finish(visit, hours, players)
end

function V.tick(hours)
    local players = V.players()
    local now = J.nowMs()
    local ids = {}
    for id in pairs(S.data().visits) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local visit = S.data().visits[id]
        if visit ~= nil and visit.phase == "closed" then S.data().visits[id] = nil
        elseif visit ~= nil then
            local ok, err = pcall(visit.via == "alife" and V.stepAlife or V.step, visit, hours, players, now)
            if not ok then J.log("traders: visit " .. tostring(id) .. " failed: " .. tostring(err)) end
        end
    end
    if type(V.retryWaiting) == "function" then
        local ok, err = pcall(V.retryWaiting, hours, players)
        if not ok then J.log("traders: retrying a waiting visit failed: " .. tostring(err)) end
    end
end

-- Records that say they're traders but belong to no open visit (ModData lost, a visit closed while one was on
-- screen): taken off the map once nobody's near.
function V.sweep(hours)
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    local players = V.players()
    local orphans = {}
    pcall(reg.each, function(record)
        local info = type(record.memory) == "table" and record.memory.jimmyTrader or nil
        if type(info) == "table" and info.alife ~= true and record.lifecycle ~= "dead" then   -- (A-Life's visitors are its own)
            local visit, member = S.visitOf(record.uid)
            if visit == nil or member == nil or member.gone then orphans[#orphans + 1] = record.uid end
        end
    end)
    local n = 0
    for _, uid in ipairs(orphans) do
        local ghost = { phase = "leaving", leftHours = hours }
        if V.depart(ghost, {}, reg.read(uid), players, hours) then n = n + 1 end
    end
    V.metrics.swept = V.metrics.swept + n
    return n
end

-- ---------------------------------------------------------------- what happens to them
J.on("actorDied", function(e)
    if not J.isAuthority() or type(e) ~= "table" or type(e.actor) ~= "table" then return end
    local visit, _, index = S.visitOf(e.actor.uid)
    if visit == nil then return end
    -- Where the body is: the shell, else the record. (e.x / e.y are where the KILLER stood: A-Life's attribution.)
    local _, x = J.call(e.shell, "getX")
    local _, y = J.call(e.shell, "getY")
    local _, z = J.call(e.shell, "getZ")
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if x == nil or y == nil then
        local reg = actors()
        local fresh = reg and reg.read(e.actor.uid) or e.actor
        local p = type(fresh.worldPosition) == "table" and fresh.worldPosition or e.actor.worldPosition
        x, y = J.xy(p)
        z = type(p) == "table" and tonumber(p.z) or 0
    end
    V.died(visit, index, x, y, z or 0)
    local hours, players = J.worldHours(), V.players()
    if e.kind == "player" then V.flee(visit, hours, players, e.key, "member_killed")
    elseif e.kind == "actor" and e.key ~= nil then   -- one of the base's own residents did it: the base is shunned too
        local reg = actors()
        local killer = reg and reg.read(e.key)
        local resident = killer and type(killer.memory) == "table" and killer.memory.jimmyResident or nil
        if type(resident) == "table" and resident.baseId == visit.baseId then V.flee(visit, hours, players, nil, "member_killed", true) end
    end
end)

J.on("npcHarmed", function(e)
    if not J.isAuthority() or type(e) ~= "table" then return end
    if e.verdict ~= "deliberate" and e.verdict ~= "reckless" then return end
    local visit = S.visitOf(e.uid)
    if visit then V.flee(visit, J.worldHours(), V.players(), e.key, "attacked") end
end)

J.on("siege", function(e)
    if not J.isAuthority() or type(e) ~= "table" then return end
    for _, visit in pairs(S.data().visits) do
        local base = B().base(visit.baseId)
        if S.isOpen(visit) and base and base.siteId ~= nil and base.siteId == e.siteId
                and (visit.phase == "arriving" or visit.phase == "waiting" or visit.phase == "inside") then
            if visit.via == "alife" then
                visit.stopReason = visit.stopReason or "raid"
                pcall(V.endAlife, visit, "cancelled")
            else
                V.setPhase(visit, "leaving", J.worldHours(), "raid")
            end
        end
    end
end)

-- A trade was made (HandGifts/TraderTrade.lua). Who traded with a visit is kept on it (tradedBy: player key -> trades):
-- asking a trader to stay (Residents/TraderShop.lua) wants a trade first where A-Life has no opinion of you to go by.
J.on("traderTraded", function(e)
    if type(e) ~= "table" or e.resident == true then return end   -- (a resident trader's shop isn't a visit)
    V.metrics.traded = V.metrics.traded + 1
    local visit = e.visitId ~= nil and S.visit(e.visitId) or nil
    if visit ~= nil and e.key ~= nil then
        visit.tradedBy = type(visit.tradedBy) == "table" and visit.tradedBy or {}
        visit.tradedBy[e.key] = (tonumber(visit.tradedBy[e.key]) or 0) + 1
    end
end)

-- One of a party agreed to live at the base (Residents/TraderShop.lua): they're no longer the visit's (never made
-- again, synced, walked off or swept), and with no trader left the rest pack up and go.
-- Refugees answered (Residents/RefugeeJoin.lua, which emits these and then checks the visit has moved on): taken in, the
-- members they name are no longer the visit's and the visit closes "joined" (the refugee cooldown only); turned away, the
-- visit leaves by the normal path and closes "refused".
local function refugeeVisit(e)
    if not J.isAuthority() or type(e) ~= "table" then return nil end
    local visit = S.data().visits[e.visitId]
    if visit == nil or visit.kind ~= "refugees" or not S.isOpen(visit) then return nil end
    return visit
end

J.on("refugeesJoined", function(e)
    local visit = refugeeVisit(e)
    if visit == nil then return end
    for _, m in ipairs(visit.members) do
        for _, uid in ipairs(type(e.uids) == "table" and e.uids or {}) do
            if m.uid == uid then m.stayed, m.gone = true, true end
        end
    end
    -- A door visit: A-Life's visit is settled by us, without retiring the new residents (VisitsDoor.lua, V.alifeJoined)
    if visit.via == "alife" and type(V.alifeJoined) == "function" then
        -- (set before the settle: its wrap closes our visit into the history, which keeps settledAs only as it is then)
        visit.settledAs = "jimmy_joined"
        local ok, settled = pcall(V.alifeJoined, visit, e)
        if not ok then J.log("refugees: settling " .. tostring(visit.id) .. " at A-Life's door failed: " .. tostring(settled)) end
        if not ok or settled ~= true then visit.settledAs = nil end
    end
    V.close(visit, J.worldHours(), "joined")
end)

J.on("refugeesTurnedAway", function(e)
    local visit = refugeeVisit(e)
    if visit == nil then return end
    V.setPhase(visit, "leaving", J.worldHours(), "refused")
end)

V.metrics.stayed = 0
J.on("traderStays", function(e)
    if not J.isAuthority() or type(e) ~= "table" then return end
    local visit, member = S.visitOf(e.uid)
    if visit == nil or member == nil then return end
    member.stayed, member.gone = true, true
    V.metrics.stayed = V.metrics.stayed + 1
    local trader = false
    for _, m in ipairs(visit.members) do if m.role == "trader" and alive(m) then trader = true end end
    if not trader and (visit.phase == "arriving" or visit.phase == "waiting") then V.setPhase(visit, "leaving", J.worldHours(), "stayed") end
    J.log(string.format("traders: %s of %s stays at %s%s", tostring(e.uid), tostring(visit.id), tostring(visit.baseId),
        trader and "" or "; the rest head off"))
end)

-- Waiting traders put away by A-Life (nobody near enough for a while) come back beside their spot like a guard at a post
-- (12 tiles from players), not like new arrivals (30: they couldn't come back while anyone stood at the stall).
J.addInstaller("traders_visits", function()
    if not J.isAuthority() then return end
    J.wrap("traders_visits", "ProjectALife.Population", "stationed", function(original)
        return function(actor, ...)
            local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
            local info = memory and memory.jimmyTrader
            if type(info) == "table" and info.phase == "waiting" and info.alife ~= true then return true end
            return original(actor, ...)
        end
    end)
    -- A-Life 1.4's trader row stays shut while one of our visits is at that house (only 1.4 has it). Asked for one of our
    -- own door visits (V.forOurs, VisitsDoor.lua), it answers as if its own trader visits were on: its sandbox
    -- Safehouse_TraderVisits is for its traders, not ours, and 1.4.2's Visitors_Persons (persons) gate doesn't apply to them.
    local director = ProjectALife and ProjectALife.SafehouseDirector
    if type(director) == "table" and type(director.rowOpen) == "function" then
        J.wrap("traders_visits", "ProjectALife.SafehouseDirector", "rowOpen", function(original)
            return function(house, row, ...)
                if type(row) == "table" and row.id == "trader" and V.forOurs then
                    local d = ProjectALife.SafehouseDirector
                    local settings = type(d) == "table" and type(d.settings) == "table" and d.settings or nil
                    local was = settings and settings.traderVisits
                    if settings then settings.traderVisits = true end
                    -- (1.4.2: every "visit" row also needs its Visitors_Persons option; ours don't use its persons)
                    local persons = type(d) == "table" and d.personsOn or nil
                    if type(persons) == "function" then d.personsOn = function() return true end end
                    local ok, open, why = pcall(original, house, row, ...)
                    if type(persons) == "function" then d.personsOn = persons end
                    if settings then settings.traderVisits = was end
                    if not ok then J.log("traders: rowOpen failed: " .. tostring(open)) return false, "jimmy_error" end
                    return open, why
                end
                -- Our refugee row (weight 0: A-Life never rolls it, and its rowOpen says "weight 0" first): asked as open
                -- for our own visit only, with the weight read as 1 for that one call.
                if type(row) == "table" and row.id == V.refugeeRowId and V.forOurs then
                    local d = ProjectALife.SafehouseDirector
                    local persons = type(d) == "table" and d.personsOn or nil
                    local weight = row.weight
                    row.weight = 1
                    if type(persons) == "function" then d.personsOn = function() return true end end
                    local ok, open, why = pcall(original, house, row, ...)
                    if type(persons) == "function" then d.personsOn = persons end
                    row.weight = weight
                    if not ok then J.log("traders: refugee rowOpen failed: " .. tostring(open)) return false, "jimmy_error" end
                    return open, why
                end
                if type(row) == "table" and row.id == "trader" and J.enabled("traders") then
                    local ok, ours = pcall(V.oursAt, house)
                    if ok and ours then return false, "jimmy trader visiting" end
                end
                return original(house, row, ...)
            end
        end)
    end
end)

-- ---------------------------------------------------------------- admins
local function say(player, key, ...) J.notice(player, key, ...) end

local function nearestBase(player)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    px, py = tonumber(px), tonumber(py)
    local best, bestGap
    for id, base in pairs(B().data().bases) do
        local box = V.box(id)
        if box and px then
            local g = math.max(0, V.gap(box, px, py))
            if bestGap == nil or g < bestGap then best, bestGap = base, g end
        end
    end
    return best
end
V.nearestBase = nearestBase

local function forEachOpen(fn)
    local ids = {}
    for id in pairs(S.data().visits) do ids[#ids + 1] = id end
    table.sort(ids)
    local n = 0
    for _, id in ipairs(ids) do
        local visit = S.data().visits[id]
        if S.isOpen(visit) then fn(visit) n = n + 1 end
    end
    return n
end

V.debug = {
    now = function(player, args)
        local base = nearestBase(player)
        if base == nil then return say(player, "IGUI_ALJ_Traders_NoBase") end
        local visit, why = V.start(base, J.worldHours(), V.players(), { force = true, archetype = type(args) == "table" and args.archetype or nil,
            party = type(args) == "table" and args.party or nil, requester = player })
        if why == "alife_loading" then return say(player, "IGUI_ALJ_Traders_AlifeLoading", tostring(base.name or base.id)) end
        if visit == nil then return say(player, "IGUI_ALJ_Traders_Refused", "IGUI_ALJ_Traders_Why_" .. tostring(why)) end
        if visit.via == "alife" then
            return say(player, "IGUI_ALJ_Traders_SentDoor", visit.faction, "IGUI_ALJ_Traders_Archetype_" .. visit.archetype, tostring(base.name or base.id))
        end
        say(player, "IGUI_ALJ_Traders_Sent", visit.faction, "IGUI_ALJ_Traders_Archetype_" .. visit.archetype, tostring(base.name or base.id),
            "IGUI_ALJ_Traders_Dir_" .. visit.side)
    end,
    leave = function(player)
        local hours = J.worldHours()
        local n = forEachOpen(function(visit)
            if visit.via == "alife" then pcall(V.endAlife, visit, "cancelled")
            elseif visit.phase ~= "fled" then V.setPhase(visit, "leaving", hours, "admin") end
        end)
        say(player, "IGUI_ALJ_Traders_AdminLeave", n)
    end,
    purge = function(player)
        local hours, players, reg = J.worldHours(), V.players(), actors()
        local n = forEachOpen(function(visit)
            if visit.via == "alife" then pcall(V.endAlife, visit, "cancelled", true) end
            for _, member in ipairs(visit.via ~= "alife" and visit.members or {}) do
                if alive(member) then V.depart(visit, member, reg.read(member.uid), players, hours, true) end
            end
            V.close(visit, hours, "admin")
        end)
        say(player, "IGUI_ALJ_Traders_AdminPurge", n, V.sweep(hours))
    end,
    restock = function(player)
        local n = forEachOpen(function(visit)
            if not Goods.isTrader(visit.kind) then return end
            local party = #visit.members
            visit.stock = Goods.roll(visit.archetype, visit.seed .. ":restock:" .. math.floor(J.worldHours()),
                { guns = opt("Guns", true) ~= false, members = party, exists = itemExists })
            visit.soldOutHours = nil
        end)
        say(player, "IGUI_ALJ_Traders_AdminRestock", n)
    end,
    dump = function(player)
        local data = S.data()
        J.log("traders: dump: " .. tostring(forEachOpen(function() end)) .. " open visit(s)")
        forEachOpen(function(visit)
            local living = 0
            for _, member in ipairs(visit.members) do if alive(member) then living = living + 1 end end
            local wait = type(visit.wait) == "table" and string.format("%d,%d", visit.wait.x, visit.wait.y)
                or ("door of " .. tostring(visit.houseKey) .. " (" .. tostring(visit.pendingId) .. ")")
            J.log(string.format("traders:   %s base=%s faction=%s %s phase=%s people=%d/%d stock=%d units in %d rows wait=%s until=%.2f",
                visit.id, tostring(visit.baseId), tostring(visit.factionId), tostring(visit.archetype), tostring(visit.phase), living,
                #visit.members, S.left(visit), #(visit.stock or {}), wait, tonumber(visit.untilHours) or -1))
        end)
        for id, memory in pairs(data.bases) do
            J.log(string.format("traders:   base %s cooldown=%.1f banned=%.1f last=%s why=%s", tostring(id), tonumber(memory.cooldownUntil) or 0,
                tonumber(memory.bannedUntil) or 0, tostring(memory.lastFaction), tostring(V.lastWhy[id])))
        end
        for _, h in ipairs(data.history) do
            J.log(string.format("traders:   closed %s base=%s %s sold=%d bought=%d (%s)", tostring(h.id), tostring(h.baseId), tostring(h.archetype),
                h.sold or 0, h.bought or 0, tostring(h.reason)))
        end
        say(player, "IGUI_ALJ_Traders_AdminDump")
    end,
}

for name, fn in pairs(V.debug) do
    J.command("traders_" .. name, function(player, args)
        if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
        fn(player, args)
    end)
end

-- The status window (admins): each visit, and why the nearest bases had none lately.
function T.status(ctx)
    local lines = { J.t("IGUI_ALJ_Traders_Status", J.enabled("traders") and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "Traders_Enabled"),
        V.metrics.started, V.metrics.arrived, V.metrics.traded, V.metrics.killed, V.metrics.recreated) }
    local hours = J.worldHours()
    forEachOpen(function(visit)
        local living = 0
        for _, member in ipairs(visit.members) do if alive(member) then living = living + 1 end end
        local left = visit.untilHours and math.max(0, visit.untilHours - hours) or nil
        local phase = J.t("IGUI_ALJ_Traders_Phase_" .. tostring(visit.phase))
        local hoursLeft = left and string.format("%.1f", left) or "-"
        if Goods.isTrader(visit.kind) then
            lines[#lines + 1] = J.t("IGUI_ALJ_Traders_StatusVisit", baseName(visit), tostring(visit.faction),
                J.t("IGUI_ALJ_Traders_Archetype_" .. tostring(visit.archetype)), phase, living, #visit.members, S.left(visit), hoursLeft)
        else
            lines[#lines + 1] = J.t("IGUI_ALJ_Traders_StatusVisitNoKind", baseName(visit), tostring(visit.faction),
                phase, living, #visit.members, hoursLeft)
        end
    end)
    for id, why in pairs(V.lastWhy) do
        local base = B().base(id)
        if base and why then lines[#lines + 1] = J.t("IGUI_ALJ_Traders_StatusWhy", tostring(base.name or id), J.t("IGUI_ALJ_Traders_Why_" .. tostring(why))) end
    end
    -- the bans: the traders' and the refugees' own, each on its own line while it runs
    for id, memory in pairs(S.data().bases) do
        local base = B().base(id)
        local name = base and tostring(base.name or id) or tostring(id)
        local traders, refugees = (tonumber(memory.bannedUntil) or 0) - hours, (tonumber(memory.refugeesBannedUntil) or 0) - hours
        if traders > 0 then lines[#lines + 1] = J.t("IGUI_ALJ_Traders_StatusBan", name, string.format("%.0f", traders)) end
        if refugees > 0 then lines[#lines + 1] = J.t("IGUI_ALJ_Traders_StatusRefugeeBan", name, string.format("%.0f", refugees)) end
    end
    return { title = J.t("IGUI_ALJ_Traders_Title"), adminOnly = true, order = 78, lines = lines }
end

if Events ~= nil then
    if Events.EveryOneMinute then
        Events.EveryOneMinute.Add(function()
            if not J.isAuthority() or ModData == nil then return end
            local ok, err = pcall(V.tick, J.worldHours())
            if not ok then J.log("traders tick failed: " .. tostring(err)) end
        end)
    end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function()
            if not J.isAuthority() or ModData == nil then return end
            local hours = J.worldHours()
            local ok, err = pcall(V.director, hours)
            if not ok then J.log("traders director failed: " .. tostring(err)) end
            ok, err = pcall(V.sweep, hours)
            if not ok then J.log("traders sweep failed: " .. tostring(err)) end
        end)
    end
end

return V
