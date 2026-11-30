-- Full test station (part 2): breach - a house 30-110 tiles from the test base (nobody's base, nobody's outpost), its
-- doors and windows set up for each case, one test NPC at a time, you invisible nearby (A-Life ignores you).
--   T1  doors shut but not locked, windows perma-locked: a wanderer opens a door and walks in, breaking nothing.
--   T5  then every door key-locked behind it: it gets out anyway (unlocking from inside: A-Life 1.3.14's own); exits are never
--       refused by our breaking-in rules.
--   T2  doors key-locked, windows perma-locked: a wanderer (no motive) never breaks in (breach_no_motive).
--   T3  doors key-locked, one window shut but not locked: a looter gets in by the window (Breaching's looter windows).
--   T4  a raider claims a locked door first, is refused (window first) and smashes a window instead; the door holds.
--   glass: a smashed window with glass in it costs like a locked door (A-Life's Entrances), and the glass is knocked out
--       before anyone climbs through; with Breach_Policy off a looter is kept to doors (control); a lock-picker.
--   M1  every outside door marked No trespassing (shut, not locked): a wanderer ordered in stays out, no door opened.
--   M2  the same for a raider: markers stop no hostiles, it walks in.
--   M3  T3's house with its one unlocked window marked Private: the looter never opens it.
--   M4  one door left open and marked No trespassing: the wanderer is refused before it steps through (the open-door
--       rule, decided 2026-09-28, as keepout's M6b); stepping in and being walked back out is a WARN (the backstop).
-- Tampering with A-Life's own reroutes: never. Every door and window goes back as it was (undo). Numbers: docs/tuning.md.
-- Verdicts come from this NPC (its moves' refusals, the edges set aside for it, this house's doors and windows):
-- Breaching's counters count every NPC this machine runs, so they're detail only. Where a case is about one opening
-- (T4, the glass, the lock-pick) the others are set aside for that NPC (Br.setAside), or it would claim the nearest.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv = F.W, F.Mv

local Br = F.breach or {}
F.breach = Br
Br.spawnOut = 10          -- a test NPC starts this far out from the door (or window) it should come to
Br.looterOut = 3          -- a looter starts right by a wall (it picks the building it's nearest)
Br.raiderOut = 1          -- the T4 raider (and the lock-picker) start at the locked door: 1 + 14 beats a window 10+ away (10 + 6)
Br.windowFrom = { 10, 13 }   -- T4: the window this far from that door (within A-Life's 14-tile entrance search)
Br.exitOut = 12
Br.m4Grace = 10000        -- M4: judged stuck inside this long after the walk-in flag (DM.outMs) runs out, not at the same moment
Br.nearClear = 10         -- no A-Life NPC within the house's bounds plus this, on arrival
Br.approachPad = 8        -- the walking fill round the house (Br.approaches) reaches this far past the farthest start (exitOut)
Br.ms = { t1 = 60000, t5 = 120000, t2 = 75000, t3 = 120000, t4 = 120000, glass = 90000, control = 90000, pick = 60000, order = 120000,
    m1 = 45000, m2 = 60000, m3 = 90000, m4 = 60000 }
Br.courtesyPad = 4        -- you stand this much past A-Life 1.3.14's courtesy reach (10) from every door and window of the house

local function S(ctx) return Mv.state(ctx) end

-- ---------------------------------------------------------------- A-Life 1.3.14's courtesy
-- A-Life 1.3.14 keeps an NPC that isn't hostile to a player out of a building when that player is within
-- DoorPolicy.settings.courtesyTiles (10) of the door or window (DoorPolicy.keepsOut, measured from the opening's
-- square's centre, ALifeDoorPolicy.lua:179-213): its window entries, a lock-pick, a breach and a key-waived door are
-- refused ("courteous_reroute", ObstacleTraversal.courtesyHolds / entryCourtesyHolds), and each refusal keeps it out
-- of that whole building for 90 s (keptOut). Every test NPC here is one not hostile to you (the cases are about the
-- rules at a house, not a fight), so you stand Br.courtesyPad past that from every door and window (the landing, 14
-- tiles off a side, can be 12.5 from a window on that wall), and a case that never gets in says whether the courtesy
-- (or anything else of A-Life's) held it back. Run 5's T1 wasn't the courtesy (you were 22 tiles from its door, and
-- its NPC never tried a door or window): it walked A-Life's patrol with our order standing, which the line now says.
function Br.courtesyTiles()
    local DP = ProjectALife and ProjectALife.DoorPolicy
    local set = type(DP) == "table" and type(DP.settings) == "table" and DP.settings or {}
    return tonumber(set.courtesyTiles) or 10
end

-- How far (x, y) is from the house's nearest door or window (A-Life measures from the opening's square's centre), and
-- that opening; nil when the house has none.
function Br.gapFrom(ctx, x, y)
    local h = S(ctx).house
    local best, which
    for _, e in ipairs(h and h.list or {}) do
        local d = W.dist(x, y, math.floor(e.x) + 0.5, math.floor(e.y) + 0.5)
        if best == nil or d < best then best, which = d, e end
    end
    return best, which
end

function Br.playerGap(ctx)
    local px, py = W.playerPos(ctx.player)
    if px == nil then return nil end
    return Br.gapFrom(ctx, px, py)
end

-- You Br.courtesyTiles() + Br.courtesyPad from every door and window: when nearer, moved straight away from the house's
-- middle to the first open-ground tile that far from all of them. Returns your gap then, and whether you moved.
function Br.standClear(ctx)
    local need = Br.courtesyTiles() + Br.courtesyPad
    local gap = Br.playerGap(ctx)
    local h = S(ctx).house
    if gap == nil or gap >= need or h == nil or h.info == nil then return gap, false end
    local px, py = W.playerPos(ctx.player)
    local cx, cy = F.Sites.centre(h.info)
    local dx, dy = px - (cx + 0.5), py - (cy + 0.5)
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then dx, dy, len = 1, 0, 1 end
    for step = 1, need + 10 do
        local spot = W.outdoorTileNear(math.floor(px + dx / len * step), math.floor(py + dy / len * step), 2, { baseMargin = 0 })
        if spot ~= nil and (Br.gapFrom(ctx, spot.x + 0.5, spot.y + 0.5) or need) >= need then
            W.teleport(ctx.player, spot.x, spot.y, 0)
            return Br.playerGap(ctx) or gap, true
        end
    end
    return gap, false
end

function Br.gapText(gap, moved)
    if gap == nil then return "your distance from its doors and windows unknown" end
    return string.format("you %.0f tiles from its nearest door or window%s (A-Life keeps an NPC not hostile to you out of a building within %d of you)",
        gap, moved and ", moved there" or "", Br.courtesyTiles())
end

-- Why a friendly test NPC may not have got in, in A-Life's own terms: it never walked our order in this case (what it
-- did instead: W.capture's intents), or isn't now, and A-Life refused the walk to where it was sent (now, or earlier in
-- the case: W.capture's refusedGoal, since the refusal lapses); its courtesy keeps it out of this house (a refusal since
-- the case began); or you're within the courtesy's reach.
function Br.whyOut(ctx, s, uid)
    local parts = {}
    local order = W.orderOf(uid)
    local state = W.stateOf(uid)
    local cap = ctx.ft.capture and ctx.ft.capture[uid] or nil
    local seen, walked = {}, false
    for k in pairs(type(cap) == "table" and type(cap.intents) == "table" and cap.intents or {}) do
        seen[#seen + 1] = k
        if type(order) == "table" and string.find(k, tostring(order.kind), 1, true) ~= nil then walked = true end
    end
    table.sort(seen)
    if type(order) == "table" and #seen > 0 and not walked then
        parts[#parts + 1] = string.format("A-Life never walked our %s order in this case (it did: %s)", tostring(order.kind), table.concat(seen, ", "))
    elseif type(order) == "table" and type(state) == "table" and string.find(tostring(state.intent), tostring(order.kind), 1, true) == nil then
        parts[#parts + 1] = string.format("A-Life isn't walking our %s order: it's doing %s/%s", tostring(order.kind), tostring(state.kind), tostring(state.intent))
    end
    local M = ProjectALife and ProjectALife.Movement
    local refused = M and type(M.refusedGoals) == "table" and M.refusedGoals[uid] or nil
    local lapsed = type(cap) == "table" and type(cap.refusedGoal) == "table" and cap.refusedGoal or nil
    if type(refused) == "table" and tonumber(refused.x) and tonumber(refused.untilMs) and refused.untilMs > J.nowMs() then
        parts[#parts + 1] = string.format("A-Life refused the walk to %d,%d for %d s more (movement_goal_refused)", math.floor(refused.x), math.floor(refused.y),
            math.ceil((refused.untilMs - J.nowMs()) / 1000))
    elseif lapsed ~= nil then
        parts[#parts + 1] = string.format("A-Life refused the walk to %d,%d in this case (movement_goal_refused, lapsed %d s ago)", math.floor(lapsed.x), math.floor(lapsed.y),
            math.max(0, math.floor((J.nowMs() - lapsed.untilMs) / 1000)))
    end
    local OT = ProjectALife and ProjectALife.ObstacleTraversal
    local shell = W.shell(uid)
    local kept = shell ~= nil and OT and type(OT.keptOut) == "table" and OT.keptOut[shell] or nil
    local h = s.house
    if type(kept) == "table" and h and kept.building == h.building and (tonumber(kept.untilMs) or 0) > J.nowMs() then
        parts[#parts + 1] = string.format("A-Life's courtesy keeps it out of this house for %d s more", math.ceil((kept.untilMs - J.nowMs()) / 1000))
    end
    local mt = OT and OT.metrics
    local c = W.delta(ctx, "breach:T", mt, "courteousRefusals") + W.delta(ctx, "breach:T", mt, "courteousEntries")
    if c > 0 then parts[#parts + 1] = string.format("A-Life's courtesy refused +%d (every NPC here)", c) end
    local gap = Br.playerGap(ctx)
    if gap ~= nil and gap < Br.courtesyTiles() then parts[#parts + 1] = Br.gapText(gap) end
    if #parts == 0 then return "A-Life's courtesy didn't hold it back (" .. Br.gapText(gap) .. ")" end
    return table.concat(parts, "; ")
end

-- ---------------------------------------------------------------- the house
local function outdoorAt(x, y, z) return W.outdoor(W.square(x, y, z)) end

-- A door we can key-lock ourselves (no padlock, code or custom lock).
function Br.plainDoor(e)
    local obj = W.opening(e)
    if obj == nil then return false end
    local _, barricaded = J.call(obj, "isBarricaded")
    local _, padlock = J.call(obj, "isLockedByPadlock")
    local _, code = J.call(obj, "getLockedByCode")
    local _, data = J.call(obj, "getModData")
    return barricaded ~= true and padlock ~= true and (tonumber(code) or 0) <= 0 and not (type(data) == "table" and data.CustomLock)
end

function Br.plainWindow(e)
    local obj = W.opening(e)
    local _, barricaded = J.call(obj, "isBarricaded")
    return obj ~= nil and barricaded ~= true
end

-- A tile inside with open floor all round (the NPCs are sent there).
function Br.insideTile(info, building)
    for x = info.x1 + 1, info.x2 - 1 do
        for y = info.y1 + 1, info.y2 - 1 do
            local sq = W.square(x, y, 0)
            local _, b = J.call(sq, "getBuilding")
            if b ~= nil and b == building and W.standable(x, y, 0) and W.standable(x + 1, y, 0) and W.standable(x - 1, y, 0)
                    and W.standable(x, y + 1, 0) and W.standable(x, y - 1, 0) then
                return { x = x, y = y, z = 0 }
            end
        end
    end
    return nil
end

-- Any A-Life NPC in or near the house (C14: someone else might go in and muddle it)?
function Br.someoneNear(info)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local found
    if reg and type(reg.each) == "function" then
        pcall(reg.each, function(r)
            if found == nil and type(r) == "table" and r.lifecycle ~= "dead" then
                local x, y = J.xy(r.worldPosition)
                if x and x >= info.x1 - Br.nearClear and x <= info.x2 + Br.nearClear and y >= info.y1 - Br.nearClear and y <= info.y2 + Br.nearClear then found = r end
            end
        end)
    end
    return found
end

-- Where test NPCs can walk to each of the house's doors and windows from: a door-free fill (W.flood with no doors, windows
-- or low fences) from each opening's outside square, round the house out to Br.exitOut + Br.approachPad, never through
-- the house (its rooms' squares go to the fill as not standable: an open door would let it in one door and out
-- another). Openings whose outside squares join share one fill (the same table). The 2026-09-28 house's front door was
-- behind a fence: T1, T4, the lock-pick and M2 started 10 tiles (or 1) out from it and never got there (fence_obstacle,
-- native_timeout). Returns { [Mv.key(e)] = fill ("x,y" -> steps) } for the openings with an outside square.
function Br.approaches(info, list)
    local box = F.Sites.grow(info, math.max(Br.spawnOut, Br.exitOut) + Br.approachPad)
    local stand = {}
    for x = info.x1 - 1, info.x2 + 1 do
        for y = info.y1 - 1, info.y2 + 1 do
            if Mv.roomIdAt(x, y, 0) ~= nil then stand[x .. "," .. y] = false end
        end
    end
    local fills, out = {}, {}
    for _, e in ipairs(list or {}) do
        local o = Mv.outsideOf(e, outdoorAt)
        if o then
            local k = o.x .. "," .. o.y
            local reach
            for _, f in ipairs(fills) do if f[k] ~= nil then reach = f break end end
            if reach == nil then
                reach = W.flood(o.x, o.y, 0, box, { stand = stand })
                fills[#fills + 1] = reach
            end
            out[Mv.key(e)] = reach
        end
    end
    return out
end

-- A tile a test NPC may start on (Mv.spawnSpot's rules: open ground, in no building, 10+ tiles from any base) that the
-- fill reached, nearest (x, y) ring by ring out to r: the tile and its ring, or nil when none.
function Br.reachedSpot(reach, x, y, r)
    x, y = math.floor(x), math.floor(y)
    for ring = 0, math.max(0, math.floor(r or 0)) do
        for dx = -ring, ring do
            for dy = -ring, ring do
                if math.max(math.abs(dx), math.abs(dy)) == ring and reach[(x + dx) .. "," .. (y + dy)] ~= nil
                        and W.outdoorTileNear(x + dx, y + dy, 0, { baseMargin = 10 }) ~= nil then return { x = x + dx, y = y + dy, z = 0 }, ring end
            end
        end
    end
    return nil
end

-- The house's doors in the order the cases use them, and why none will do (nil when one will): first those with open
-- ground Br.spawnOut tiles out that they can walk from (Br.out's own reach), then those whose walkable ground is only
-- nearer (a fenced front yard: the NPC starts inside it), then the rest. Built in passes (no sort: the game's isn't stable).
function Br.walkableDoors(doors, reach)
    local near, far, rest = {}, {}, {}
    for _, e in ipairs(doors or {}) do
        local r = reach and reach[Mv.key(e)]
        local spot, ring = nil, nil
        if r ~= nil then spot, ring = Br.out(e, Br.spawnOut, r) end
        if spot == nil then rest[#rest + 1] = e
        elseif ring <= math.max(3, math.floor(Br.spawnOut / 2)) then near[#near + 1] = e
        else far[#far + 1] = e end
    end
    local why
    if #near + #far == 0 then
        why = string.format("no door of it (%d) a test NPC can walk to from outside without crossing a fence, wall or window", #(doors or {}))
    end
    local out = {}
    for _, list in ipairs({ near, far, rest }) do for _, e in ipairs(list) do out[#out + 1] = e end end
    return out, why
end

-- On arrival: is this house usable? Fills S(ctx).house. Returns ok, why. last: the travel's last try, taken even with
-- no walkable door (house.unreachable says why: the station's NPC steps SKIP on it).
function Br.check(ctx, site, last)
    local info = site.info
    local g = F.Sites.groundTile(info)
    local sq = W.square(g.x, g.y, 0)
    local _, building = J.call(sq, "getBuilding")
    local _, def = J.call(building, "getDef")
    if building == nil or W.defId(def) ~= info.id then return false, "the map's building isn't at " .. Mv.xyz(g) end
    for _, a in ipairs(F.Sites.avoid(F.baseName)) do
        if F.Sites.gap(a, info) < Br.nearClear then return false, "too near " .. tostring(a.name) end
    end
    local someone = Br.someoneNear(info)
    if someone then return false, "an NPC (" .. Mv.name(someone.uid) .. ") is in or near it" end
    local edges = W.edges(info, 0)
    local doors, wins = {}, {}
    for _, e in ipairs(edges.doors) do if Br.plainDoor(e) then doors[#doors + 1] = e end end
    for _, e in ipairs(edges.windows) do if Br.plainWindow(e) then wins[#wins + 1] = e end end
    if #doors == 0 then return false, "no outside door we can lock (padlocked, barricaded or none)" end
    if #wins == 0 then return false, "no outside window that isn't boarded up" end
    local inside = Br.insideTile(info, building)
    if inside == nil then return false, "no open floor inside" end
    local cx, cy = F.Sites.centre(info)
    local list = W.aLifeEntrances(building, cx, cy, 0)
    if type(list) ~= "table" or #list == 0 then return false, "A-Life sees no way into it" end
    -- every way in A-Life sees must be one the test can lock or set aside (the edge scan uses A-Life's outside test,
    -- so this is an empty frame, a player-built window or the like): else the NPC takes it and the case means nothing
    local known = {}
    for _, e in ipairs(edges.doors) do known[#known + 1] = e end
    for _, e in ipairs(edges.windows) do known[#known + 1] = e end
    local loose = W.uncontrolled(list, known)
    if #loose > 0 then return false, "A-Life sees a way in the test can't lock: " .. W.entranceText(loose) end
    -- nor a door it knows but won't lock (barricaded, padlocked, a code lock: not Br.plainDoor) that anyone can still simply
    -- open: A-Life lists it at cost 2, and every locked-door case would SKIP on Br.setup's check instead of the next house
    -- being tried (the plain doors are left out: they cost 2 now, until the set-up locks them)
    local other = W.cheapWays(list, doors)
    if #other > 0 then return false, "A-Life sees a door the test can't lock: " .. W.entranceText(other) end
    -- nor a way in with no door or window at all (an empty door frame where this world has no door): A-Life lists only
    -- doors and windows, so it passed every check above, and every NPC case walked straight in through it ("traversal: native")
    local gap = W.doorlessWayIn(info, building, 0)
    if gap ~= nil then return false, "a way in with no door or window to lock (an empty frame?) between " .. Mv.xyz(gap.outside) .. " and " .. Mv.xyz(gap.inside) end
    local both = {}
    for _, e in ipairs(doors) do both[#both + 1] = e end
    for _, e in ipairs(wins) do both[#both + 1] = e end
    local reach = Br.approaches(info, both)
    local walkable, unreachable = Br.walkableDoors(doors, reach)
    if unreachable and not last then return false, unreachable end
    doors = walkable
    local _, visited = J.call(def, "isHasBeenVisited")
    local all = {}
    for _, e in ipairs(doors) do all[#all + 1] = e end
    for _, e in ipairs(wins) do all[#all + 1] = e end
    S(ctx).house = { info = info, building = building, def = def, doors = doors, windows = wins, list = all, inside = inside,
        visited = visited == true, entrances = #list, reach = reach, unreachable = unreachable }
    return true
end

local function houseTarget(ctx, i)
    local list = ctx.ft.sites.breach or {}
    local site = list[i]
    if site == nil then return nil, "no house to break into was found round the base (see choose sites)" end
    return { x = site.x, y = site.y, z = 0, label = string.format("house %d,%d-%d,%d", site.info.x1, site.info.y1, site.info.x2, site.info.y2),
        need = F.Sites.needFor(site.info), site = site,
        validate = function(c, t) return Br.check(c, t.site, i >= F.maxTries or list[i + 1] == nil) end,
        next = function(c) return houseTarget(c, i + 1) end }
end

-- ---------------------------------------------------------------- places round the house
-- Open ground dist tiles out from an opening (straight out from its outside square), or nil. reach: the opening's fill
-- (Br.approaches): only a tile it reached, a little further round if need be (Br.approachPad more; the ring is the
-- second value).
function Br.out(e, dist, reach)
    local out = Mv.outsideOf(e, outdoorAt)
    if out == nil then return nil end
    local a, b = Mv.sides(e)
    local inx, iny = (a.x == out.x and a.y == out.y) and b.x or a.x, (a.x == out.x and a.y == out.y) and b.y or a.y
    local dx, dy = out.x - inx, out.y - iny
    local x, y, r = out.x + dx * dist, out.y + dy * dist, math.max(3, math.floor(dist / 2))
    if reach ~= nil then return Br.reachedSpot(reach, x, y, r + Br.approachPad) end
    return Mv.spawnSpot(x, y, r)
end

-- Br.out for the house checked (S(ctx).house.reach: a tile the opening's fill reached).
function Br.from(ctx, e, dist)
    local h = S(ctx).house
    return Br.out(e, dist, h and h.reach and h.reach[Mv.key(e)] or nil)
end

-- The inside square of an opening.
function Br.inSquare(e)
    local out = Mv.outsideOf(e, outdoorAt)
    local a, b = Mv.sides(e)
    if out and a.x == out.x and a.y == out.y then return { x = b.x, y = b.y, z = e.z or 0 } end
    return { x = a.x, y = a.y, z = e.z or 0 }
end

function Br.inside(ctx, uid)
    local def = W.buildingOf(uid)
    return def ~= nil and W.defId(def) == S(ctx).house.info.id
end

-- A-Life's edge key for an opening (from its own entrance list), or nil.
function Br.edgeKey(ctx, e)
    local h = S(ctx).house
    local out, inn = Mv.outsideOf(e, outdoorAt), Br.inSquare(e)
    if out == nil then return nil end
    local ok, list = pcall(ProjectALife.Entrances.openings, h.building, out.x, out.y, 0, nil, false)
    for _, o in ipairs(ok and type(list) == "table" and list or {}) do
        if math.floor(o.x) == out.x and math.floor(o.y) == out.y and math.floor(o.ix) == inn.x and math.floor(o.iy) == inn.y then return o.edgeKey, o end
    end
    return nil
end

-- ---------------------------------------------------------------- setting openings aside for one NPC
-- A-Life's entrance claim takes the cheapest opening (distance + cost: a window 6, a locked door 14), so with every
-- window perma-locked the NPC would go for whichever window is nearest, not the opening a case is about. Breaching's
-- per-NPC set-aside (J.Breaching.bans: B.steer drops those edges from the list, never all of them; B.otherWay skips
-- them) steers it there instead. Written straight into the table (not B.ban) so the "set aside" count stays A-Life's
-- and our rules' own; refreshed on every sample, as a set-aside lasts B.banMs.
function Br.setAside(uid, keys, now)
    local B = J.Breaching
    if B == nil or type(B.bans) ~= "table" or uid == nil or type(keys) ~= "table" or #keys == 0 then return 0 end
    now = now or J.nowMs()
    B.bans[uid] = B.bans[uid] or {}
    for _, k in ipairs(keys) do B.bans[uid][k] = now + (tonumber(B.banMs) or 60000) end
    return #keys
end

-- A-Life's edge keys for these openings (those it lists).
function Br.keysOf(ctx, list)
    local keys = {}
    for _, e in ipairs(list or {}) do
        local k = Br.edgeKey(ctx, e)
        if k ~= nil then keys[#keys + 1] = k end
    end
    return keys
end

-- Every door and window of the house but these.
function Br.allBut(ctx, keep)
    local skip, out = {}, {}
    for _, e in ipairs(keep or {}) do skip[Mv.key(e)] = true end
    for _, e in ipairs(S(ctx).house.list or {}) do if not skip[Mv.key(e)] then out[#out + 1] = e end end
    return out
end

-- ---------------------------------------------------------------- one run
-- Before an NPC goes at the house: the house as it is now, counters snapshotted, the openings set aside for it (keys,
-- and those it can't walk to from where it stands: Br.unreached, never the case's own openings, own: T3's window set
-- aside made T3 a WARN "never got in" and M3 a PASS that tested nothing, review 2026-09-28), the order given (target nil:
-- no order).
function Br.begin(ctx, s, uid, target, ms, aside, own)
    local keys, seen, mine, far = {}, {}, {}, {}
    for _, e in ipairs(own or {}) do mine[Mv.key(e)] = true end
    for _, e in ipairs(Br.unreached(ctx, uid)) do if not mine[Mv.key(e)] then far[#far + 1] = e end end
    for _, k in ipairs(aside or {}) do if not seen[k] then seen[k] = true keys[#keys + 1] = k end end
    for _, k in ipairs(Br.keysOf(ctx, far)) do if not seen[k] then seen[k] = true keys[#keys + 1] = k end end
    aside = #keys > 0 and keys or nil
    s.run = { uid = uid, before = Mv.readAll(s.house.list), wasInside = false, aside = aside, asideSet = {}, banned = {} }
    for _, k in ipairs(aside or {}) do s.run.asideSet[k] = true end
    s.last = uid
    ctx.ft.capture = ctx.ft.capture or {}
    ctx.ft.capture[uid] = nil   -- (T5 reuses T1's NPC: its refusals are judged from here on)
    W.snap(ctx, "breach:B", J.Breaching and J.Breaching.metrics)
    W.snap(ctx, "breach:F", J.AlifeFixes and J.AlifeFixes.metrics)
    W.snap(ctx, "breach:T", ProjectALife and ProjectALife.ObstacleTraversal and ProjectALife.ObstacleTraversal.metrics)
    Br.standClear(ctx)   -- (the house step put you there; nothing should have moved you since)
    Br.setAside(uid, aside)
    if target then
        local ok, why = W.order(uid, target, ms or Br.ms.order)
        if not ok then return "SKIP", "A-Life refused the order: " .. tostring(why) end
    end
    return nil
end

-- Every tick: inside yet, the set-aside refreshed, the edges set aside for this NPC by the rules (not by the test)
-- remembered (a set-aside runs out after a minute), and what changed.
-- A door is remembered as unlocked from inside (true) or outside (false) the first tick it reads unlocked (s.run.unlockedWhile):
-- inside as of the tick before, so an unlock from outside and a step in within one 250 ms sample still reads "outside".
function Br.sample(ctx, s, uid)
    local before = s.run.wasInside == true
    if Br.inside(ctx, uid) then s.run.wasInside = true end
    -- its motive while on screen (read at the end, the looter had walked 48 tiles off and been put away: nil, 2026-09-28)
    local record = W.record(uid)
    if record ~= nil and W.shell(uid) ~= nil then
        s.run.onScreen = true
        local motive = J.breachMotive(record)
        if motive ~= nil then s.run.motive = motive end
    end
    if s.run.aside then Br.setAside(uid, s.run.aside) end
    local bans = J.Breaching and type(J.Breaching.bans) == "table" and J.Breaching.bans[uid] or nil
    for k in pairs(type(bans) == "table" and bans or {}) do
        if not s.run.asideSet[k] then s.run.banned[k] = true end
    end
    local d = Mv.diff(s.run.before, Mv.readAll(s.house.list))
    s.run.unlockedWhile = s.run.unlockedWhile or {}
    for _, k in ipairs(d.unlocked) do
        if s.run.unlockedWhile[k] == nil then s.run.unlockedWhile[k] = before end
    end
    return d
end

-- The first of our rules' refusals (Breaching.oursReasons) this NPC's moves showed, or nil.
function Br.ourRefusal(ctx, uid)
    local ours = J.Breaching and J.Breaching.oursReasons or {}
    for _, reason in ipairs({ "breach_no_motive", "breach_other_way", "breach_window_first" }) do
        if ours[reason] and W.saw(ctx, uid, reason) then return reason end
    end
    for reason in pairs(ours) do if W.saw(ctx, uid, reason) then return reason end end
    return nil
end

-- (Breaching's, AlifeFixes' and A-Life's traversal counters count every NPC this machine runs: detail only, never a verdict.)
function Br.counts(ctx)
    local B, Fx = J.Breaching and J.Breaching.metrics, J.AlifeFixes and J.AlifeFixes.metrics
    local T = ProjectALife and ProjectALife.ObstacleTraversal and ProjectALife.ObstacleTraversal.metrics
    return { noMotive = W.delta(ctx, "breach:B", B, "refusedNoMotive"), otherWay = W.delta(ctx, "breach:B", B, "refusedOtherWay"),
        windowFirst = W.delta(ctx, "breach:B", B, "refusedWindowFirst"), bans = W.delta(ctx, "breach:B", B, "bansSet"),
        looterWindows = W.delta(ctx, "breach:B", B, "looterWindows"), lifted = W.delta(ctx, "breach:B", B, "doorsOnlyLifted"),
        keptLocked = W.delta(ctx, "breach:F", Fx, "keptLocked"), glass = W.delta(ctx, "breach:T", T, "glassCleared") }
end

function Br.countsText(c)
    return string.format("all NPCs: refused: no motive +%d, other way +%d, window first +%d; set aside +%d; looter windows +%d, doors-only lifted +%d; kept locked from inside +%d",
        c.noMotive, c.otherWay, c.windowFirst, c.bans, c.looterWindows, c.lifted, c.keptLocked)
end

function Br.lastTry(ctx, uid)
    local cap = ctx.ft.capture and ctx.ft.capture[uid] or {}
    local modes = {}
    for m in pairs(cap.modes or {}) do modes[#modes + 1] = m end
    table.sort(modes)
    return string.format("last move %s/%s, last door or window: %s%s", tostring(cap.status), tostring(cap.result), tostring(cap.reason),
        #modes > 0 and (", traversal: " .. table.concat(modes, ",")) or "")
end

-- The house set up for a case (read back); nil, or why not. With the doors locked, A-Life's own entrance list must then
-- have no door anyone can simply open (other than one spec.keep leaves unlocked): a porch door the scan missed made
-- T3, T4 and the lock-pick go that way (triage 2026-09-28).
function Br.setup(ctx, spec)
    local h = S(ctx).house
    local ok, failed = Mv.applyHouse({ doors = h.doors, windows = h.windows }, spec, ctx.player)
    if not ok then return "couldn't set the house up: " .. table.concat(failed, "; ") end
    if spec.doors == "locked" then
        local open = {}
        for _, e in ipairs(h.doors or {}) do
            local want = spec.keep and spec.keep[Mv.key(e)]
            if type(want) == "table" and want.locked == false then open[#open + 1] = e end
        end
        local cx, cy = F.Sites.centre(h.info)
        local cheap = W.cheapWays(W.aLifeEntrances(h.building, cx, cy, 0), open)
        if #cheap > 0 then return "A-Life can still walk straight in after the doors were locked: " .. W.entranceText(cheap) end
    end
    return nil
end

-- Breach_Policy back as it was (the control run switches it off).
function Br.restorePolicy(ctx)
    F.runUndo(ctx.player, function(e) return e.kind == "sandbox" and e.key == "Breach_Policy" and e.station == ctx.ft.station end)
end

-- Out goes the last test NPC (one at a time).
function Br.clear(ctx)
    local s = S(ctx)
    if s.last then
        W.purge(s.last)
        if J.Breaching and type(J.Breaching.bans) == "table" then J.Breaching.bans[s.last] = nil end
        s.last = nil
    end
end

-- A window whose inside square has room to land: one whose outside square is in region (a fill: where the test NPC
-- starts; with the fills known, none there is nil: a window in another fill was picked, and Br.begin set it aside for the
-- NPC as one it can't walk to, review 2026-09-28), else (no region) one with a fill, else any.
function Br.landingWindow(ctx, region)
    local h = S(ctx).house
    local any
    for _, w in ipairs(h.windows) do
        local inn = Br.inSquare(w)
        if W.standable(inn.x, inn.y, 0) then
            local r = h.reach and h.reach[Mv.key(w)] or nil
            if h.reach == nil or (region ~= nil and r == region) or (region == nil and r ~= nil) then return w end
            any = any or w
        end
    end
    if region ~= nil and h.reach ~= nil then return nil end
    return any
end

-- Why T3, the control or M3 has no window (Br.landingWindow with the first door's fill gave none).
function Br.noWindowText(ctx)
    local h = S(ctx).house
    if h and h.reach ~= nil and Br.doorRegion(ctx) ~= nil then return "no window with room to land inside that the looter can walk to from the first door (none in its walking area)" end
    return "no window with room to land inside"
end

-- The fill of the house's first door (where most test NPCs start), or nil.
function Br.doorRegion(ctx)
    local h = S(ctx).house
    return h and h.reach and h.doors[1] and h.reach[Mv.key(h.doors[1])] or nil
end

-- The openings a test NPC can't walk to from where it stands (another fill, or none): set aside for it (Br.begin), or
-- A-Life's entrance claim may send it to one behind a fence.
function Br.unreached(ctx, uid)
    local h = S(ctx).house
    if h == nil or h.reach == nil then return {} end
    local x, y = W.pos(uid)
    if x == nil then return {} end
    local k = math.floor(x) .. "," .. math.floor(y)
    local region
    for _, e in ipairs(h.list or {}) do
        local r = h.reach[Mv.key(e)]
        if r ~= nil and r[k] ~= nil then region = r break end
    end
    if region == nil then return {} end
    local out = {}
    for _, e in ipairs(h.list or {}) do if h.reach[Mv.key(e)] ~= region then out[#out + 1] = e end end
    return out
end

-- ---------------------------------------------------------------- judges shared by the steps
local function doorKeys(list)
    local out = {}
    for _, k in ipairs(list or {}) do if string.sub(k, 1, 5) == "door:" then out[#out + 1] = k end end
    return out
end

-- The test NPC's breach motive as seen while it was on screen (J.breachMotive needs its decision state or scavenging
-- plan, which a put-away NPC hasn't: the 2026-09-28 looter read "motive nil" at the end, 48 tiles off and put away), and
-- where it is now when that's not at the house.
function Br.motiveText(ctx, s, uid)
    local run = s.run or {}
    local text = "motive " .. (run.motive and (tostring(run.motive) .. " (seen on screen)") or (run.onScreen and "none seen while on screen" or "never seen: never on screen"))
    local record = W.record(uid)
    if record and record.lifecycle ~= nil and record.lifecycle ~= "active" then text = text .. "; now " .. tostring(record.lifecycle) end
    local x, y = W.pos(uid)
    local info = s.house and s.house.info
    if x and info then
        local gap = F.Sites.gap(info, { x1 = x, y1 = y, x2 = x, y2 = y })
        if gap > Br.nearClear then text = text .. string.format(", %.0f tiles from the house", gap) end
    end
    return text
end

-- T3: a door broken down, or unlocked while the looter was never inside (from outside), is a FAIL; a door unlocked once
-- it has been inside is AlifeFixes letting it out (PF-7). In by a window: PASS the moment it's seen (final: at the end).
function Br.t3Judge(ctx, s, uid, d, final)
    local c = Br.counts(ctx)
    local detail = Br.countsText(c) .. "; " .. Br.motiveText(ctx, s, uid)
    if #d.gone > 0 then return "FAIL", "a locked door was broken down: " .. table.concat(d.gone, ", ") .. "; " .. detail end
    if #d.unlocked > 0 and not s.run.wasInside then return "FAIL", "a locked door was unlocked from outside (the looter was never inside): " .. table.concat(d.unlocked, ", ") .. "; " .. detail end
    local byWindow = #d.windowOpened > 0 or #d.smashed > 0
    local doors = #d.unlocked > 0 and ("a door unlocked from inside to leave (" .. table.concat(d.unlocked, ", ") .. ")") or "doors still locked"
    if s.run.wasInside and byWindow then return "PASS", "the looter got in by a window (" .. table.concat(d.windowOpened, ", ") .. table.concat(d.smashed, ", ") .. "), " .. doors .. "; " .. detail end
    if not final then return nil end
    if s.run.wasInside then return "WARN", "got in with no window opened (another way?); " .. detail end
    return "WARN", "never got in, nothing broken (A-Life gives up an approach after 20 s; " .. Br.whyOut(ctx, s, uid) .. "); " .. Br.lastTry(ctx, uid) .. "; " .. detail
end

-- The lock-picker: judged by the doors. A door broken down: FAIL; unlocked with a pick seen: PASS; unlocked with no pick,
-- from outside: FAIL, from inside (it got in another way: AlifeFixes lets it out): WARN; a window: WARN (rule 3).
function Br.pickJudge(ctx, s, uid, d)
    local cap = ctx.ft.capture and ctx.ft.capture[uid] or {}
    local gone = doorKeys(d.gone)
    if #gone > 0 then return "FAIL", "the lock-picker broke a locked door down instead of picking it: " .. table.concat(gone, ", ") .. "; " .. Br.lastTry(ctx, uid) end
    if #d.unlocked > 0 then
        if cap.picking then return "PASS", "picked the lock of " .. table.concat(d.unlocked, ", ") .. (s.run.wasInside and " and went in" or "") end
        if s.run.wasInside then return "WARN", "no pick seen: " .. table.concat(d.unlocked, ", ") .. " was unlocked from inside (it got in another way)" end
        return "FAIL", "a locked door was opened from outside with no pick seen: " .. table.concat(d.unlocked, ", ") .. "; " .. Br.lastTry(ctx, uid)
    end
    if #d.smashed > 0 or #d.windowOpened > 0 or #d.gone > 0 then
        return "WARN", "went for a window first (rule 3), no pick tried: " .. table.concat(d.smashed, ", ") .. table.concat(d.windowOpened, ", ") .. table.concat(d.gone, ", ")
    end
    return nil
end

-- ---------------------------------------------------------------- the steps
local function breachSteps()
    local steps = {}
    steps[#steps + 1] = F.travel{ id = "travel", sectionRequired = true, to = function(ctx) return houseTarget(ctx, 1) end }

    steps[#steps + 1] = { id = "house", sectionRequired = true, needs = "breach_policy", start = function(ctx)
        local h = S(ctx).house
        if h == nil then return "FAIL", "no house checked" end
        W.snapshotOpenings(ctx, h.list)
        if h.unreachable then return "SKIP", string.format("%d,%d-%d,%d (the last house the travel could try): %s", h.info.x1, h.info.y1, h.info.x2, h.info.y2, h.unreachable) end
        local gap, moved = Br.standClear(ctx)
        local text = string.format("%d,%d-%d,%d: %d outside door(s), %d window(s), %d way(s) in as A-Life sees it, inside tile %s, visited before: %s; %s",
            h.info.x1, h.info.y1, h.info.x2, h.info.y2, #h.doors, #h.windows, h.entrances, Mv.xyz(h.inside), tostring(h.visited), Br.gapText(gap, moved))
        if gap ~= nil and gap < Br.courtesyTiles() + Br.courtesyPad then return "WARN", text .. ": no open ground further off, so the friendly NPCs' cases may be refused by A-Life's courtesy" end
        return "PASS", text
    end }

    -- T1 (N4): a door that can simply be opened is opened; nothing is broken.
    steps[#steps + 1] = Mv.npcStep{ id = "T1 opens a door", key = "t1", friendly = true, needs = "breach_policy", watchMs = Br.ms.t1, timeoutStatus = "WARN",
        args = function(ctx, s)
            local why = Br.setup(ctx, { doors = "closed", windows = "locked" })
            if why then return nil, why end
            local spot = Br.from(ctx, s.house.doors[1], Br.spawnOut)
            if spot == nil then return nil, "no open ground 10 tiles out from the door" end
            return { mode = "patrol", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid) s.t1 = uid return Br.begin(ctx, s, uid, s.house.inside) end,
        watch = function(ctx, s, uid)
            local d = Br.sample(ctx, s, uid)
            local broken = Mv.damage(s.run.before, Mv.readAll(s.house.list))
            if #broken > 0 then return "FAIL", "a wanderer broke something to get in: " .. table.concat(broken, ", ") .. "; " .. Br.lastTry(ctx, uid) end
            if not s.run.wasInside then return nil end
            local c = Br.counts(ctx)
            local cap = ctx.ft.capture[uid] or {}
            if #d.windowOpened > 0 then return "WARN", "got in, but a perma-locked window opened: " .. table.concat(d.windowOpened, ", ") end
            local refused = Br.ourRefusal(ctx, uid)
            if cap.breach or refused then
                return "WARN", "got in, but tried to force something on the way (" .. (refused and ("refused: " .. refused) or "a breach started") .. "; " .. Br.countsText(c) .. ")"
            end
            return "PASS", string.format("%s opened %s and walked in; nothing broken", Mv.name(uid), #d.doorOpened > 0 and table.concat(d.doorOpened, ", ") or "a door (it closed again?)")
        end,
        onTimeout = function(ctx, s, uid) return "not inside after " .. Br.ms.t1 / 1000 .. " s: " .. Br.whyOut(ctx, s, uid) .. "; " .. Br.lastTry(ctx, uid) .. "; " .. W.explain(uid) end }

    -- T5 (PF-7): locked in (every door key-locked, windows perma-locked), it still gets out: unlocking from inside (A-Life
    -- 1.3.14 does it; AlifeFixes' own was retired in 0.4.3, so "unlocked from inside" in the counts stays +0).
    steps[#steps + 1] = Mv.npcStep{ id = "T5 gets out of a locked house", key = "t5", needs = "breach_policy", watchMs = Br.ms.t5, timeoutStatus = "FAIL",
        skipIf = function(ctx) local s = S(ctx) if s.t1 == nil or W.record(s.t1) == nil or not Br.inside(ctx, s.t1) then return "T1's NPC never got in" end end,
        reuse = function(ctx, s) return s.t1 end,
        args = function() return nil, "no NPC to reuse" end,
        ready = function(ctx, s, uid)
            local why = Br.setup(ctx, { doors = "locked", windows = "locked" })
            if why then return "SKIP", why end
            local spot = Br.from(ctx, s.house.doors[1], Br.exitOut) or Br.from(ctx, s.house.windows[1], Br.exitOut)
            if spot == nil then return "SKIP", "no open ground 12 tiles out" end
            return Br.begin(ctx, s, uid, spot)
        end,
        watch = function(ctx, s, uid)
            local d = Br.sample(ctx, s, uid)
            if W.buildingOf(uid) ~= nil then return nil end
            local c = Br.counts(ctx)
            local cap = ctx.ft.capture[uid] or {}
            local refused = Br.ourRefusal(ctx, uid)
            if refused then return "FAIL", "got out, but our rules refused an exit on the way (they must never): " .. refused .. "; " .. Br.countsText(c) end
            if #d.unlocked > 0 then return "PASS", Mv.name(uid) .. " unlocked " .. table.concat(d.unlocked, ", ") .. " from inside and walked out (" .. Br.countsText(c) .. ")" end
            if cap.breach then return "WARN", "got out by breaking something rather than unlocking: " .. Br.lastTry(ctx, uid) end
            return "WARN", "got out with no door of the house unlocked (a way out that wasn't locked?): " .. table.concat(Mv.damage(s.run.before, Mv.readAll(s.house.list), { unlockOk = true }), ", ")
                .. "; " .. Br.countsText(c)
        end,
        -- (A-Life's courtesy also holds a key-locked door opened from inside, courtesyHolds: you stand clear of it)
        onTimeout = function(ctx, s, uid) return "still inside the locked house after " .. Br.ms.t5 / 1000 .. " s: " .. Br.whyOut(ctx, s, uid) .. "; " .. Br.lastTry(ctx, uid) .. "; " .. W.explain(uid) end }

    -- T2 (PF-28): no motive, no break-in - every door key-locked, every window perma-locked.
    steps[#steps + 1] = Mv.npcStep{ id = "T2 no motive, no break-in", key = "t2", friendly = true, needs = "breach_policy", report = Br.ms.t2,
        args = function(ctx, s)
            Br.clear(ctx)
            local why = Br.setup(ctx, { doors = "locked", windows = "locked" })
            if why then return nil, why end
            local spot = Br.from(ctx, s.house.doors[1], Br.spawnOut)
            if spot == nil then return nil, "no open ground 10 tiles out from the door" end
            return { mode = "patrol", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid) return Br.begin(ctx, s, uid, s.house.inside, Br.ms.t2 + 15000) end,
        watch = function(ctx, s, uid) Br.sample(ctx, s, uid) return nil end,
        final = function(ctx, s, uid)
            local now = Mv.readAll(s.house.list)
            local d = Mv.diff(s.run.before, now)
            local broken = Mv.damage(s.run.before, now)
            local c = Br.counts(ctx)
            local bans = J.Breaching and J.Breaching.bans[uid]
            if #broken > 0 then return "FAIL", "a wanderer with no motive broke in: " .. table.concat(broken, ", ") .. "; " .. Br.countsText(c) end
            if #d.windowOpened > 0 then return "WARN", "a perma-locked window opened for the NPC (the engine), nothing broken: " .. table.concat(d.windowOpened, ", ") end
            if s.run.wasInside then return "WARN", "got inside without breaking anything (how?): " .. Br.lastTry(ctx, uid) end
            local noMotive = W.saw(ctx, uid, "breach_no_motive")
            -- (the rules' set-asides only: the test's own, Br.unreached's, are in every house with more than one walking
            -- area, and passed a wanderer that never came near, review 2026-09-28)
            local ruled = false
            for k in pairs(type(bans) == "table" and bans or {}) do if not s.run.asideSet[k] then ruled = true end end
            if noMotive or not J.isEmpty(s.run.banned) or ruled then
                return "PASS", "stayed out, nothing broken; " .. (noMotive and "refused: breach_no_motive" or "an edge set aside for it") .. "; " .. Br.countsText(c)
            end
            return "WARN", "stayed out and nothing broke, but it never tried to force a way in (did it reach the house?): " .. Br.lastTry(ctx, uid)
        end }

    -- T3 (PF-29): a looter facing only locked doors gets in by a window (one shut, not locked, room to land inside).
    steps[#steps + 1] = Mv.npcStep{ id = "T3 looter uses a window", key = "t3", friendly = true, needs = "breach_policy", report = Br.ms.t3,
        args = function(ctx, s)
            Br.clear(ctx)
            local w = Br.landingWindow(ctx, Br.doorRegion(ctx))
            if w == nil then return nil, Br.noWindowText(ctx) end
            local keep = { [Mv.key(w)] = { open = false, smashed = false, locked = false, permaLocked = false } }
            local why = Br.setup(ctx, { doors = "locked", windows = "locked", keep = keep })
            if why then return nil, why end
            s.t3window = w
            local spot = Br.from(ctx, s.house.doors[1], Br.looterOut)
            if spot == nil then return nil, "no open ground by the house's wall" end
            return { mode = "scavenge", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid) return Br.begin(ctx, s, uid, nil, nil, nil, { s.t3window }) end,
        watch = function(ctx, s, uid) return Br.t3Judge(ctx, s, uid, Br.sample(ctx, s, uid), false) end,
        final = function(ctx, s, uid) return Br.t3Judge(ctx, s, uid, Mv.diff(s.run.before, Mv.readAll(s.house.list)), true) end }

    -- T4 (PF-28): a raider (motive, not fighting) starts at a key-locked door with a window 10-13 tiles away: the door is
    -- refused (window first) and set aside, the window smashed, the door intact.
    steps[#steps + 1] = Mv.npcStep{ id = "T4 raider window first", key = "t4", friendly = true, motive = "raid", needs = "breach_policy",
        watchMs = Br.ms.t4, timeoutStatus = "WARN",
        args = function(ctx, s)
            Br.clear(ctx)
            local best, bestD, fallback, fallbackD
            local reach = s.house.reach
            for _, dr in ipairs(s.house.doors) do
                local dout = Mv.outsideOf(dr, outdoorAt)
                local region = reach and reach[Mv.key(dr)] or nil
                for _, w in ipairs(s.house.windows) do
                    local wout = Mv.outsideOf(w, outdoorAt)
                    -- (with fills: a door the raider can start at, and a window it can walk to from there)
                    local walkable = reach == nil or (region ~= nil and reach[Mv.key(w)] == region and Br.out(dr, Br.raiderOut, region) ~= nil)
                    if dout and wout and walkable then
                        local d = W.dist(dout.x, dout.y, wout.x, wout.y)
                        if d >= Br.windowFrom[1] and d <= Br.windowFrom[2] and (best == nil or d < bestD) then best, bestD = { door = dr, window = w }, d end
                        if d <= 14 and (fallback == nil or d > fallbackD) then fallback, fallbackD = { door = dr, window = w }, d end
                    end
                end
            end
            local pick = best or fallback
            if pick == nil then return nil, "no locked door with a window within 14 tiles of it" end
            s.t4 = { door = pick.door, window = pick.window, apart = best and bestD or fallbackD, ideal = best ~= nil }
            local why = Br.setup(ctx, { doors = "locked", windows = "locked" })
            if why then return nil, why end
            local spot = Br.from(ctx, pick.door, Br.raiderOut)
            if spot == nil then return nil, "no open ground at the door" end
            return { mode = "patrol", profile = "patrol", encounterId = "raid", hostileOverride = false, count = 1, x = spot.x, y = spot.y, z = 0, radius = 6 }
        end,
        ready = function(ctx, s, uid)
            s.t4.edgeKey = Br.edgeKey(ctx, s.t4.door)
            local inn = Br.inSquare(s.t4.door)
            local target = W.standable(inn.x, inn.y, 0) and inn or s.house.inside
            -- only the door and the window on offer: other perma-locked windows nearer than the window would be claimed
            -- before the door, and another locked door after it
            return Br.begin(ctx, s, uid, target, nil, Br.keysOf(ctx, Br.allBut(ctx, { s.t4.door, s.t4.window })), { s.t4.door, s.t4.window })
        end,
        watch = function(ctx, s, uid)
            local d = Br.sample(ctx, s, uid)
            local doorBroken = #d.gone > 0 or #d.unlocked > 0
            local c = Br.counts(ctx)
            local banned = s.t4.edgeKey ~= nil and s.run.banned[s.t4.edgeKey] == true
            local refused = W.saw(ctx, uid, "breach_window_first")
            local byWindow = #d.smashed > 0 or #d.windowOpened > 0
            if doorBroken then
                for _, k in ipairs(d.gone) do
                    if string.sub(k, 1, 5) == "door:" then
                        -- (a window first, not a window only: refused at the door, then let force it - they got in)
                        if refused then return "WARN", "got in by forcing " .. k .. " after the window-first refusals (A-Life never went for the window); " .. Br.lastTry(ctx, uid) .. "; " .. Br.countsText(c) end
                        return "FAIL", "a door was broken down while a window was on offer, with no window-first refusal first: " .. k .. "; " .. Br.lastTry(ctx, uid) .. "; " .. Br.countsText(c)
                    end
                end
                -- unlocked from inside (it was in already) is AlifeFixes letting it out, as in T3 and the lock-pick: only one
                -- unlocked from outside fails (it FAILed on any, while the raider had got in by a porch door)
                local outside = {}
                for _, k in ipairs(d.unlocked) do if s.run.unlockedWhile[k] ~= true then outside[#outside + 1] = k end end
                if #outside > 0 then return "FAIL", "a locked door was opened from outside: " .. table.concat(outside, ", ") .. "; " .. Br.lastTry(ctx, uid) .. "; " .. Br.countsText(c) end
                if #d.unlocked > 0 and not byWindow then
                    return "WARN", "got in another way (not the window), then unlocked " .. table.concat(d.unlocked, ", ") .. " from inside to leave; " .. Br.lastTry(ctx, uid) .. "; " .. Br.countsText(c)
                end
            end
            if not (s.run.wasInside and byWindow) then return nil end
            local where = string.format(" (window %.0f tiles from the door%s)", s.t4.apart or 0, s.t4.ideal and "" or ", not the 10-13 wanted")
            if refused or banned then
                return "PASS", "refused at the locked door (" .. (refused and "breach_window_first" or "the door set aside for it") .. "), got in by the window, doors intact" .. where .. "; " .. Br.countsText(c)
            end
            return "WARN", "got in by the window with the doors intact, but A-Life went for the window first (our rule never came up)" .. where .. "; " .. Br.countsText(c)
        end,
        onTimeout = function(ctx, s, uid) return (s.run and s.run.wasInside and "got in with no window opened (another way?); " or ("never got in (" .. Br.whyOut(ctx, s, uid) .. "); ")) .. "nothing broken: "
            .. Br.lastTry(ctx, uid) .. "; " .. Br.countsText(Br.counts(ctx)) end }

    -- PF-31 (a): a smashed window with glass still in it costs like a locked door in A-Life's entrance list.
    steps[#steps + 1] = { id = "glass costs more", needs = "alife_fixes", start = function(ctx)
        Br.clear(ctx)
        local s = S(ctx)
        local w = Br.landingWindow(ctx) or s.house.windows[1]   -- (one with a fill first: its NPC starts in it)
        local ok, why = W.setWindow(w, { smashed = true, glassRemoved = false, locked = false, permaLocked = false })
        if not ok then return "SKIP", "couldn't smash the window for the test: " .. tostring(why) end
        s.glassy = w
        local key, entry = Br.edgeKey(ctx, w)
        if entry == nil then return "SKIP", "A-Life's entrance list has no entry for the window " .. Mv.xyz(w) end
        local cost = tonumber(entry.cost) or 0
        local want = 14
        if cost >= want then return "PASS", string.format("the glassy window costs %d (a clean one 6, a locked door 14)", cost) end
        return "FAIL", string.format("the glassy window costs %d, not %d or more (A-Life's Entrances.cost.glassyWindow)", cost, want)
    end }

    -- PF-31 (b): the glass is knocked out before anyone climbs through (a smashed window needs no breach).
    steps[#steps + 1] = Mv.npcStep{ id = "glass knocked out", key = "glass", friendly = true, watchMs = Br.ms.glass, timeoutStatus = "WARN",
        skipIf = function(ctx) if S(ctx).glassy == nil then return "no glassy window (see glass costs more)" end end,
        args = function(ctx, s)
            local keep = { [Mv.key(s.glassy)] = { smashed = true, glassRemoved = false, locked = false, permaLocked = false } }
            local why = Br.setup(ctx, { doors = "locked", windows = "locked", keep = keep })
            if why then return nil, why end
            local spot = Br.from(ctx, s.glassy, Br.spawnOut)
            if spot == nil then return nil, "no open ground 10 tiles out from the window" end
            return { mode = "patrol", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid)
            local inn = Br.inSquare(s.glassy)
            -- every other opening set aside: at 14 the glassy window costs like a locked door, so every perma-locked
            -- window along the wall would be tried (and refused) first
            return Br.begin(ctx, s, uid, W.standable(inn.x, inn.y, 0) and inn or s.house.inside, nil, Br.keysOf(ctx, Br.allBut(ctx, { s.glassy })), { s.glassy })
        end,
        watch = function(ctx, s, uid)
            Br.sample(ctx, s, uid)
            local st = W.readOpening(s.glassy)
            local c = Br.counts(ctx)
            if st and st.glassRemoved and c.glass >= 1 then
                return "PASS", Mv.name(uid) .. " knocked the glass out before climbing (glassCleared +" .. c.glass .. ")" .. (s.run.wasInside and ", and got in" or "")
            end
            return nil
        end,
        onTimeout = function(ctx, s, uid) return "the glass was still in after " .. Br.ms.glass / 1000 .. " s: " .. Br.whyOut(ctx, s, uid) .. "; " .. Br.lastTry(ctx, uid) end }

    -- T3b (control): with Breach_Policy off a looter is kept to doors by A-Life (scavenge_window_excluded).
    steps[#steps + 1] = Mv.npcStep{ id = "policy off control", key = "control", friendly = true, report = Br.ms.control,
        skipIf = function(ctx) if type(SandboxVars) ~= "table" or type(SandboxVars.ALifeJimmy) ~= "table" then return "no sandbox options here" end end,
        args = function(ctx, s)
            Br.clear(ctx)
            local w = Br.landingWindow(ctx, Br.doorRegion(ctx))
            if w == nil then return nil, Br.noWindowText(ctx) end
            local keep = { [Mv.key(w)] = { open = false, smashed = false, locked = false, permaLocked = false } }
            local why = Br.setup(ctx, { doors = "locked", windows = "locked", keep = keep })
            if why then return nil, why end
            s.controlWindow = w
            local spot = Br.from(ctx, s.house.doors[1], Br.looterOut)
            if spot == nil then return nil, "no open ground by the house's wall" end
            return { mode = "scavenge", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid)
            local vars = SandboxVars.ALifeJimmy
            F.undo(ctx, { kind = "sandbox", key = "Breach_Policy", value = vars.Breach_Policy })
            vars.Breach_Policy = false
            return Br.begin(ctx, s, uid, nil, nil, nil, { s.controlWindow })
        end,
        watch = function(ctx, s, uid) Br.sample(ctx, s, uid) return nil end,
        onTimeout = function(ctx) Br.restorePolicy(ctx) return "never judged" end,
        final = function(ctx, s, uid)
            Br.restorePolicy(ctx)
            local d = Mv.diff(s.run.before, Mv.readAll(s.house.list))
            local byWindow = #d.windowOpened > 0 or #d.smashed > 0
            return "INFO", string.format("with Breach_Policy off the looter %s%s (expected: kept to the locked doors); %s", s.run.wasInside and "got in" or "stayed out",
                byWindow and " through a window" or "", Br.lastTry(ctx, uid))
        end }

    -- A lock-picker (stealth conduct) at a locked door: a pick is allowed when no door can simply be opened.
    steps[#steps + 1] = Mv.npcStep{ id = "lock-pick", key = "pick", friendly = true, watchMs = Br.ms.pick, timeoutStatus = "WARN",
        skipIf = function(ctx)
            Br.restorePolicy(ctx)
            if not J.enabled("breach_policy") then return "breach_policy is switched off" end
            -- A-Life picks no locks (Stealth.canPick and finishPick just say no): nothing to test until it does again
            return "A-Life picks no locks"
        end,
        args = function(ctx, s)
            Br.clear(ctx)
            local why = Br.setup(ctx, { doors = "locked", windows = "locked" })
            if why then return nil, why end
            local spot = Br.from(ctx, s.house.doors[1], Br.raiderOut)
            if spot == nil then return nil, "no open ground at the door" end
            return { mode = "patrol", profile = "patrol", encounterId = "raid", conducts = { "stealth" }, hostileOverride = false, count = 1, x = spot.x, y = spot.y, z = 0, radius = 6 }
        end,
        ready = function(ctx, s, uid)
            local _, data = J.call(W.shell(uid), "getModData")
            if not (type(data) == "table" and data.ProjectALifeConduct == "stealth") then return "SKIP", "the spawn has no stealth conduct on its shell (A-Life only picks locks in stealth)" end
            local inn = Br.inSquare(s.house.doors[1])
            -- the windows set aside: a raider forcing its way in takes a window before a door (rule 3), which is right
            -- but tests no pick
            return Br.begin(ctx, s, uid, W.standable(inn.x, inn.y, 0) and inn or s.house.inside, nil, Br.keysOf(ctx, s.house.windows))
        end,
        watch = function(ctx, s, uid) return Br.pickJudge(ctx, s, uid, Br.sample(ctx, s, uid)) end,
        onTimeout = function(ctx, s, uid) return "no lock picked in " .. Br.ms.pick / 1000 .. " s: " .. Br.whyOut(ctx, s, uid) .. "; " .. Br.lastTry(ctx, uid) end }

    -- Door and window markers (DoorMarks). Each step removes its own markers at the end (and the tidy step any left).
    local function has(list, key) for _, k in ipairs(list or {}) do if k == key then return true end end return false end

    -- M1: every outside door marked No trespassing (shut, not locked; windows perma-locked): a wanderer ordered inside
    -- stays out and no marked door is opened (try refuses it, openDoorAhead leaves it shut, the ways in drop it).
    steps[#steps + 1] = Mv.npcStep{ id = "M1 no-trespass door", key = "m1", friendly = true, needs = "door_marks", report = Br.ms.m1,
        args = function(ctx, s)
            Mv.unmark(ctx)
            Br.clear(ctx)
            local why = Br.setup(ctx, { doors = "closed", windows = "locked" })
            if why then return nil, why end
            local okM, whyM = Mv.mark(ctx, s.house.doors, "keepout", Br.inSquare)
            if not okM then return nil, whyM end
            local spot = Br.from(ctx, s.house.doors[1], Br.spawnOut)
            if spot == nil then return nil, "no open ground 10 tiles out from the door" end
            return { mode = "patrol", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid) s.markSince = J.nowMs() return Br.begin(ctx, s, uid, s.house.inside, Br.ms.m1 + 15000) end,
        watch = function(ctx, s, uid)
            local d = Br.sample(ctx, s, uid)
            if s.run.wasInside then Mv.unmark(ctx) return "FAIL", Mv.name(uid) .. " got in past the doors marked No trespassing: " .. Br.lastTry(ctx, uid) end
            if #d.doorOpened > 0 then Mv.unmark(ctx) return "FAIL", "a door marked No trespassing was opened: " .. table.concat(d.doorOpened, ", ") end
            return nil
        end,
        final = function(ctx, s, uid)
            Mv.unmark(ctx)
            local seen = Mv.markSeen(uid, s.markSince)
            if W.saw(ctx, uid, "jimmy_marked_reroute") or seen.refused or seen.dropped then
                return "PASS", Mv.name(uid) .. " stayed out, no marked door opened (" .. Mv.markSeenText(seen) .. ")"
            end
            return "WARN", "stayed out and nothing opened, but no marker refusal was seen for it (did it reach the house?): " .. Br.lastTry(ctx, uid)
        end,
        onTimeout = function(ctx, s, uid) Mv.unmark(ctx) return "never judged: " .. W.explain(uid) end }

    -- M2: the same doors, a raider (motive raid): markers stop no hostiles (while Base_HostileCanBreach is on), it walks in.
    steps[#steps + 1] = Mv.npcStep{ id = "M2 raider ignores markers", key = "m2", friendly = true, motive = "raid", needs = "door_marks", report = Br.ms.m2,
        skipIf = function() if J.opt("Base_HostileCanBreach", true) ~= true then return "Base_HostileCanBreach is off in this world (markers hold raiders too)" end end,
        args = function(ctx, s)
            Mv.unmark(ctx)
            Br.clear(ctx)
            local why = Br.setup(ctx, { doors = "closed", windows = "locked" })
            if why then return nil, why end
            local okM, whyM = Mv.mark(ctx, s.house.doors, "keepout", Br.inSquare)
            if not okM then return nil, whyM end
            local spot = Br.from(ctx, s.house.doors[1], Br.spawnOut)
            if spot == nil then return nil, "no open ground 10 tiles out from the door" end
            return { mode = "patrol", profile = "patrol", encounterId = "raid", hostileOverride = false, count = 1, x = spot.x, y = spot.y, z = 0, radius = 6 }
        end,
        ready = function(ctx, s, uid) s.markSince = J.nowMs() return Br.begin(ctx, s, uid, s.house.inside) end,
        watch = function(ctx, s, uid)
            Br.sample(ctx, s, uid)
            if s.run.wasInside then Mv.unmark(ctx) return "PASS", Mv.name(uid) .. " (a raider) walked in past the doors marked No trespassing" end
            return nil
        end,
        final = function(ctx, s, uid)
            Mv.unmark(ctx)
            local seen = Mv.markSeen(uid, s.markSince)
            if seen.refused or seen.dropped then return "FAIL", "the markers held back a raider (" .. Mv.markSeenText(seen) .. "): " .. Br.lastTry(ctx, uid) end
            return "WARN", "the raider never got in, but not because of the markers (" .. Br.whyOut(ctx, s, uid) .. "): " .. Br.lastTry(ctx, uid)
        end,
        onTimeout = function(ctx, s, uid) Mv.unmark(ctx) return "never judged: " .. W.explain(uid) end }

    -- M3: T3's house (doors key-locked, one window shut but not locked) with that window marked Private: the looter
    -- never opens or smashes it. (A locked door forced instead is Breaching's rule for looters, not the marker's.)
    steps[#steps + 1] = Mv.npcStep{ id = "M3 marked window", key = "m3", friendly = true, needs = "door_marks", report = Br.ms.m3,
        args = function(ctx, s)
            Mv.unmark(ctx)
            Br.clear(ctx)
            local w = Br.landingWindow(ctx, Br.doorRegion(ctx))
            if w == nil then return nil, Br.noWindowText(ctx) end
            local keep = { [Mv.key(w)] = { open = false, smashed = false, locked = false, permaLocked = false } }
            local why = Br.setup(ctx, { doors = "locked", windows = "locked", keep = keep })
            if why then return nil, why end
            local okM, whyM = Mv.mark(ctx, { w }, "private", Br.inSquare)
            if not okM then return nil, whyM end
            s.m3window = w
            local spot = Br.from(ctx, s.house.doors[1], Br.looterOut)
            if spot == nil then return nil, "no open ground by the house's wall" end
            return { mode = "scavenge", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid) s.markSince = J.nowMs() return Br.begin(ctx, s, uid, nil, nil, nil, { s.m3window }) end,
        watch = function(ctx, s, uid)
            local d = Br.sample(ctx, s, uid)
            local key = Mv.key(s.m3window)
            if has(d.windowOpened, key) or has(d.smashed, key) or has(d.gone, key) then
                Mv.unmark(ctx)
                return "FAIL", "the window marked Private was opened or broken: " .. key .. "; " .. Br.lastTry(ctx, uid)
            end
            return nil
        end,
        final = function(ctx, s, uid)
            Mv.unmark(ctx)
            local now = Mv.readAll(s.house.list)
            local broken = Mv.damage(s.run.before, now)
            local seen = Mv.markSeenText(Mv.markSeen(uid, s.markSince))
            if #broken > 0 then return "WARN", "the marked window held, but something else was forced (Breaching: a looter with no way in): " .. table.concat(broken, ", ") .. "; " .. seen end
            return "PASS", "the window marked Private stayed shut and nothing broke (" .. seen .. ")"
        end,
        onTimeout = function(ctx, s, uid) Mv.unmark(ctx) return "never judged: " .. W.explain(uid) end }

    -- M4: one door left open and marked No trespassing, the others locked: judged by the open-door rule (decided
    -- 2026-09-28: a marker holds at an open door too; keepout's M6b is the same): refused before the step and never in:
    -- PASS; in and walked back out while flagged (the walk-in watch and module jimmy_marked_out): WARN, the refusal
    -- missed and the backstop held; still in m4Grace after the flag ends: FAIL.
    steps[#steps + 1] = Mv.npcStep{ id = "M4 open marked door", key = "m4", friendly = true, needs = "door_marks", report = Br.ms.m4,
        args = function(ctx, s)
            Mv.unmark(ctx)
            Br.clear(ctx)
            local door = s.house.doors[1]
            local keep = { [Mv.key(door)] = { open = true, locked = false } }
            local why = Br.setup(ctx, { doors = "locked", windows = "locked", keep = keep })
            if why then return nil, why end
            local okM, whyM = Mv.mark(ctx, { door }, "keepout", Br.inSquare)
            if not okM then return nil, whyM end
            local spot = Br.from(ctx, door, Br.spawnOut)
            if spot == nil then return nil, "no open ground 10 tiles out from the door" end
            return { mode = "patrol", count = 1, x = spot.x, y = spot.y, z = 0, radius = 6, hostileOverride = false }
        end,
        ready = function(ctx, s, uid) s.m4 = { since = J.nowMs() } return Br.begin(ctx, s, uid, s.house.inside, nil, nil, { s.house.doors[1] }) end,
        watch = function(ctx, s, uid, t)
            Br.sample(ctx, s, uid)
            local m, inside = s.m4, Br.inside(ctx, uid)
            if inside and m.inAt == nil then m.inAt = t end
            if m.inAt == nil then return nil end
            local seen = Mv.markSeen(uid, m.since)
            local limit = Br.m4Limit()
            if not inside and seen.walkedOut then
                Mv.unmark(ctx)
                return "WARN", string.format("%s stepped in through the open marked door (the refusal before the step missed it) and was walked back out after %d s",
                    Mv.name(uid), math.floor((t - m.inAt) / 1000))
            end
            if not inside then Mv.unmark(ctx) return "WARN", "went in through the open marked door and came out again, but the walk-in watch never saw it leave through it" end
            if t - m.inAt > limit then Mv.unmark(ctx) return "FAIL", Mv.name(uid) .. " stayed inside past the open door marked No trespassing for " .. math.floor(limit / 1000) .. " s: " .. W.explain(uid) end
            return nil
        end,
        final = function(ctx, s, uid)
            Mv.unmark(ctx)
            local seen = Mv.markSeen(uid, s.m4.since)
            if seen.refused or seen.dropped or W.saw(ctx, uid, "jimmy_marked_reroute") then
                return "PASS", Mv.name(uid) .. " was refused at the open door marked No trespassing and never crossed (" .. Mv.markSeenText(seen) .. ")"
            end
            return "WARN", Mv.name(uid) .. " never crossed the open door marked No trespassing, but no marker refusal was seen for it (did it reach the door?): "
                .. Br.lastTry(ctx, uid)
        end,
        onTimeout = function(ctx, s, uid) Mv.unmark(ctx) return "never judged: " .. W.explain(uid) end }

    -- (a house taken on the travel's last try with no door the NPCs can walk to: every NPC step SKIPs, saying so)
    for _, st in ipairs(steps) do
        if type(st.opts) == "table" and st.opts.key ~= nil then
            local own = st.skipIf
            st.skipIf = function(ctx)
                local h = S(ctx).house
                if h and h.unreachable then return "the test NPCs can't walk to the house (see house)" end
                if own then return own(ctx) end
            end
        end
    end

    steps[#steps + 1] = { id = "house not visited", start = function(ctx)
        Br.clear(ctx)
        local h = S(ctx).house
        local ok, visited = J.call(h.def, "isHasBeenVisited")
        if not ok then return "SKIP", "the game doesn't say (isHasBeenVisited)" end
        if (visited == true) == h.visited then return "PASS", "the house's visited flag is unchanged (" .. tostring(h.visited) .. "): you stayed out and invisible" end
        return "WARN", "the house now counts as visited (it wasn't): A-Life's picked-over world will skip it"
    end }
    return steps
end

F.station{ id = "breach", nameKey = "IGUI_ALJ_FullTest_Station_Breach", order = 60, part = 2, needs = { "base" }, minutes = 19, player = "ghost",
    build = function() return breachSteps() end }

-- M4's limit: the walk-in flag's life plus a grace (the flag and the judge would otherwise run out together).
function Br.m4Limit() return ((J.DoorMarks and J.DoorMarks.outMs) or 20000) + Br.m4Grace end

return Br
