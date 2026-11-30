-- v0.1 #5: what base areas do to NPCs.
--   * No spawns: our rectangles join SpawnPolicy.playerBases(), which every
--     A-Life spawner consults (+8 tiles, +45 for outposts).
--   * No breaking in: every breach (doors, barricades, windows) first asks
--     ObstacleTraversal.ownSiteObject; answering true makes the NPC reroute.
--     Lock-picking asks Stealth.canPick. Hostile NPCs fighting a player, and
--     raiders, may still breach when Base_HostileCanBreach is on.
--   * Residents have the keys: a locked door of their own base in front of them is unlocked
--     with a key (Protection.keyAhead, with the unlock sound) before A-Life reaches it, and a
--     door to the outside is locked again once it's shut. A latched window of their own base
--     they're held at they open from the inside (Protection.latchAhead), never from outside; it's
--     shut and latched again behind them. Before, only NPCs in stealth mode could pick, so residents were refused at
--     every locked door and kept rerouting; then they knelt 4.5 s to pick every lock. A-Life 1.3.14's courtesy (keep
--     out of a player's base) never holds them back at home, nor keeps them out of their own house (Protection.homeObject).
--   * No wandering in: a spot an NPC picks to walk to (roaming, patrolling, scavenging: Programs.destination)
--     inside a base's grounds is moved just outside them, unless they're hunting someone, may force their way in
--     (raiders, people fighting a player) or live there. Nothing stopped them simply walking across open grounds.
--   * Keep out (Base_KeepOut): anyone who lingers in a base's grounds without belonging there (6 s) is walked
--     back out (module jimmy_keep_out), and their travel plan dropped so they pick somewhere else. Not residents,
--     anyone on a player's orders, captives, raiders or people fighting a player, anyone mid-fight, or anyone
--     with one of the base's people close by who is busy with them (talking, trading, on their A-Life follow or hold
--     order; for the people our features run, being close by is enough). On A-Life 1.4 not its safehouse visitors
--     either (J.visitorOf: at the door, or let in), nor their walk to the door. On A-Life 1.5 the walk out also ends
--     the day trip that brought them (Protection.endPurpose).
--   * No day trips in (A-Life 1.5): NpcPurpose's legs into a base are refused and its points of interest in one left
--     out (Protection.tripRefused), and its walk-up side-job offer isn't made to a player at a base (offerRefused).
--   * No holing up (A-Life 1.4): its night shelter never picks a base's building and its night camp is never made in or
--     by a base; one anchored in a base already is ended (Protection.endHolds), or its stance walked them back after
--     every walk out.
--   * A-Life 1.4's home privacy (DoorPolicy.homeRefusal: player safehouses and homes it sees lived in) and its
--     flagged-base rule (DoorPolicy.baseEntryRefused, from Traversal.baseEntryKeptOut) refuse an NPC that isn't invited
--     (DoorPolicy.invitedAt) the way in, plan a path there and walk one already inside back out; a resident is always
--     invited at their own base (Protection.invitedHome), travelling or not, or they'd be refused at their own door or
--     thrown out of their own house.
--   * No scavenging: every scavenge plan is committed in Scavenging.start; a
--     plan whose target is inside a base area is cancelled (with its move).
--     targetAt / findVehicleTarget are filtered too (ScavengeRun calls them).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
local J = ProjectALifeJimmy
local BaseAreas = J.BaseAreas

local Protection = { relockMs = 600000, relocks = {}, metrics = { breachesRefused = 0, picksRefused = 0, scavengesRefused = 0, residentUnlocks = 0 } }
J.BaseProtection = Protection

local function enabled()
    return J.enabled("base_protection")
end

local function objectXY(object)
    if object == nil then return nil end
    local ok, square = J.call(object, "getSquare")
    if ok and square ~= nil then object = square end -- else it's a square already
    local okX, x = J.call(object, "getX")
    local okY, y = J.call(object, "getY")
    if okX and okY then return x, y end
    return nil
end

-- Raid members, and NPCs fighting a player right now, may force entry.
-- "Right now" comes from the decision loop's live state on the machine running
-- this NPC's AI (kind "combat", threatKind "player"); memory.combatTargetKind
-- is written when a fight starts and never cleared, so it can be days stale.
local function actorOf(shell)
    local policy = ProjectALife.DoorPolicy
    if shell == nil or policy == nil or type(policy.actorOf) ~= "function" then return nil end
    local ok, actor = pcall(policy.actorOf, shell)
    return ok and actor or nil
end

function Protection.mayForce(shell)
    if J.opt("Base_HostileCanBreach", true) ~= true then return false end
    local actor = actorOf(shell)
    local memory = actor and actor.memory
    if type(memory) ~= "table" then return false end
    -- raiders (raid parties, assaults, manhunts: J.breachMotive; A-Life overwrites a spawn's memory.encounter, so the
    -- old encounter check missed them) and anyone fighting a player
    return J.breachMotive(actor) == "raid"
end




-- (x, y) moved just outside the base whose grounds it's in (the box around all that base's areas), or nil if it
-- isn't in one.
Protection.keepOut = 3
function Protection.pushOut(x, y)
    local base = BaseAreas.baseAt(x, y, 2)
    if base == nil then return nil end
    local x1, y1, x2, y2
    for _, a in ipairs(BaseAreas.areasOf(base.id)) do
        x1, y1 = math.min(x1 or a.x1, a.x1), math.min(y1 or a.y1, a.y1)
        x2, y2 = math.max(x2 or a.x2, a.x2), math.max(y2 or a.y2, a.y2)
    end
    if x1 == nil then return nil end
    local m = Protection.keepOut
    local left, right, top, bottom = x - x1, x2 - x, y - y1, y2 - y
    local nearest = math.min(left, right, top, bottom)
    if nearest == left then return x1 - m, y, base end
    if nearest == right then return x2 + m, y, base end
    if nearest == top then return x, y1 - m, base end
    return x, y2 + m, base
end

-- A tile to send someone out to near (x, y): the nearest one within standReach they can stand on, 2 or more tiles clear
-- of every base (the straight push out could land on a wall, a tree or water, and A-Life's walk there failed). Not right
-- by the fence: A-Life ends a walk 0.8 short, which on the tile next to the grounds is back on their edge row, and
-- keep-out sent them to the same spot again, for good. The point itself if none.
Protection.standReach, Protection.standClear = 3, 2
function Protection.standOutside(x, y)
    return J.nearestStandable(x, y, 0, Protection.standReach, function(cx, cy) return BaseAreas.baseAt(cx, cy, Protection.standClear) == nil end)
        or { x = x, y = y, z = 0 }
end

-- ---------------------------------------------------------------- keep out
Protection.keep = { lingerMs = 6000, visitRadius = 5, leaveMs = 15000 }
Protection.insideSince, Protection.dropLeg = {}, {}

local function playersNear(x, y, radius)
    local out, seen = {}, {}
    local function consider(p)
        if p == nil or seen[p] then return end
        seen[p] = true
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        if tonumber(px) and (px - x) ^ 2 + (py - y) ^ 2 <= radius * radius then out[#out + 1] = p end
    end
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(online, "size")
    for i = 0, (okSize and size or 0) - 1 do consider(online:get(i)) end
    for i = 0, 3 do consider(type(getSpecificPlayer) == "function" and getSpecificPlayer(i) or nil) end
    return out
end

-- Is this NPC busy with this player? In a conversation with them (A-Life's talk hold: memory.talkHoldPlayerKey until
-- talkHoldUntilMs, which covers trading and inviting from the talk window), or on an A-Life follow or hold order of theirs
-- (memory.orderedTo: its talk orders, a walk-up offer), or was, less than keep.engageGraceMs ago (a Trade window opened on
-- its own, a pause between questions). Both are fields A-Life mirrors to the machine running the NPC. keys: a key, or a
-- set of them (A-Life's key for the player and their username, which differ where A-Life has no Reputation loaded). now:
-- real ms, A-Life's clock.
-- A-Life runs no module while a talk hold lasts (DecisionLoop's talkHoldGate) or one of its orders holds them (its order
-- branch), and ends a conversation by clearing the hold at once (Talk.session's close, endSession): keep-out never sees
-- the hold itself. So it's watched from outside the decision loop (Protection.watchEngaged, every keep.watchMs) for
-- everyone keep-out has seen in a base lately (Protection.askedAt): a live hold or order stamps engagedAt with that
-- player's key, and restarts their linger clock, so nobody is walked out the moment a talk or an order ends.
Protection.keep.engageGraceMs = 30000
Protection.keep.orderKinds = { follow = true, hold = true }
Protection.keep.watchMs, Protection.keep.askedTtlMs = 1000, 300000
Protection.engagedAt, Protection.askedAt = {}, {}
local function keyed(keys, key)
    if key == nil then return false end
    if type(keys) == "table" then return keys[key] == true end
    return keys == key
end

-- A live talk hold or follow / hold order on this memory: stamped (engagedAt) with that player's key. Returns whether.
function Protection.noteEngaged(uid, memory, now)
    if uid == nil or type(memory) ~= "table" then return false end
    local by = nil
    if memory.talkHoldPlayerKey ~= nil and (tonumber(memory.talkHoldUntilMs) or 0) > now then by = memory.talkHoldPlayerKey end
    local order = J.alifeOrderOf(memory, now)
    if type(order) == "table" and order.playerKey ~= nil and Protection.keep.orderKinds[order.kind] then by = order.playerKey end
    if by == nil then return false end
    Protection.engagedAt[uid] = { key = by, atMs = now }
    return true
end

-- One NPC's record as the watch reads it: engaged now, their linger clock starts again once they're free.
function Protection.watchOne(uid, memory, now)
    if not Protection.noteEngaged(uid, memory, now) then return false end
    Protection.insideSince[uid] = nil
    return true
end

-- The watch: everyone keep-out asked about in a base within keep.askedTtlMs, read from A-Life's record on this machine.
-- Returns how many were engaged.
function Protection.watchEngaged(now)
    if J.isEmpty(Protection.askedAt) then return 0 end
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local read = reg and (type(reg.peek) == "function" and reg.peek or reg.read) or nil
    local gone, n = {}, 0
    for uid, at in pairs(Protection.askedAt) do
        if now - at > Protection.keep.askedTtlMs then
            gone[#gone + 1] = uid
        elseif type(read) == "function" then
            local ok, record = pcall(read, uid)
            if ok and type(record) == "table" and Protection.watchOne(uid, record.memory, now) then n = n + 1 end
        end
    end
    for _, uid in ipairs(gone) do Protection.askedAt[uid], Protection.engagedAt[uid] = nil, nil end
    return n
end

function Protection.engagedWith(actor, keys, now)
    if type(actor) ~= "table" or actor.uid == nil or keys == nil then return false end
    Protection.noteEngaged(actor.uid, actor.memory, now)
    local mark = Protection.engagedAt[actor.uid]
    if type(mark) ~= "table" then return false end
    if now - mark.atMs >= Protection.keep.engageGraceMs then Protection.engagedAt[actor.uid] = nil return false end
    return keyed(keys, mark.key)
end

-- Where to walk this NPC out to (a spot outside the grounds), or nil to leave them be.
function Protection.keepOutSpot(actor, shell, now)
    if not enabled() or J.opt("Base_KeepOut", true) ~= true or type(actor) ~= "table" then return nil end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if not tonumber(x) then return nil end
    local base = BaseAreas.baseAt(x, y, 0)
    if base == nil then Protection.insideSince[actor.uid], Protection.askedAt[actor.uid] = nil, nil return nil end
    Protection.askedAt[actor.uid] = now
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local resident = memory.jimmyResident
    local decisions = ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[actor.uid] or nil
    local exempt = (type(resident) == "table" and resident.baseId == base.id) or type(memory.jimmyOrder) == "table"
        or type(memory.jimmySurrender) == "table" or (type(state) == "table" and state.kind == "combat") or Protection.mayForce(shell)
        or J.visitorOf(memory) ~= nil   -- (A-Life 1.4: at a player's door, or let in by one)
        or J.alifeCompanion(memory)   -- (A-Life 1.5: with a player as their companion, as on our follow order)
    if not exempt then
        -- one of the base's people close by: for the people our features run (a trader or refugee of ours at the base, a
        -- mission party) that's enough; anyone else must be engaged with them (Protection.engagedWith), not just near
        local ours = J.oursToRun(actor) ~= nil
        for _, p in ipairs(playersNear(x, y, Protection.keep.visitRadius)) do
            local who = BaseAreas.who(p)
            if who and BaseAreas.canManage(base, who.key, who.faction, false)
                    and (ours or Protection.engagedWith(actor, { [who.key] = true, [J.username(p) or who.key] = true }, now)) then
                exempt = true
                break
            end
        end
    end
    if exempt then Protection.insideSince[actor.uid] = nil return nil end
    local since = Protection.insideSince[actor.uid]
    if since == nil then Protection.insideSince[actor.uid] = now return nil end
    if now - since < Protection.keep.lingerMs then return nil end
    local nx, ny = x, y
    for _ = 1, 3 do
        local ax, ay = Protection.pushOut(nx, ny)
        if ax == nil then break end
        nx, ny = ax, ay
    end
    return Protection.standOutside(nx, ny)
end

Protection.keepModule = "jimmy_keep_out"
function Protection.registerKeepOutModule()
    -- priority 7: ahead of our other routines; like every module it only runs when they're not facing a threat
    return J.registerModule({ id = Protection.keepModule, kind = "upkeep", priority = 7, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_KeepOut"), summary = J.t("IGUI_ALJ_Module_KeepOutHelp"),
        evaluate = function(actor, shell, context)
            local now = (context and context.now) or J.nowMs()
            local ok, spot = pcall(Protection.keepOutSpot, actor, shell, now)
            if not ok or spot == nil or context == nil or type(context.startMovement) ~= "function" then return nil end
            local okM, moving = pcall(context.startMovement, actor, shell, spot, "leave_base", { timeoutMs = Protection.keep.leaveMs })
            if not okM or moving == nil then return nil end
            pcall(Protection.endPurpose, actor, now)   -- (A-Life 1.5: the day trip that brought them, or its next leg brings them back)
            if Protection.dropLeg[actor.uid] == nil then
                Protection.metrics.keptOut = (Protection.metrics.keptOut or 0) + 1
                Protection.dropLeg[actor.uid] = true   -- after this think (A-Life holds their record now)
            end
            return moving
        end })
end

-- Their old travel plan (A-Life's roam leg) would bring them straight back in: drop it so they pick anew.
function Protection.dropLegs()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.updateTransient) ~= "function" then Protection.dropLeg = {} return end
    for uid in pairs(Protection.dropLeg) do
        local record = actors.read(uid)
        if record and type(record.memory) == "table" and record.memory.travelLeg ~= nil then
            actors.updateTransient(uid, record.revision, function(r) if type(r.memory) == "table" then r.memory.travelLeg = nil end end)
        end
    end
    Protection.dropLeg = {}
end

-- ---------------------------------------------------------------- night shelters and camps (A-Life 1.4)
-- A-Life 1.4's idle life holes a squad up for the night in a building near them (ModuleIdleLife.pickBuilding; it boards
-- the windows and sets stance "shelter" anchored inside, until dawn or its fortify task's end) or camps them outdoors 3-6
-- tiles off (makeCamp, stance "camp"). It refuses only BaseHeat anchors, vanilla safehouses and a building a player is
-- in, never our bases. A crew sheltering in a base's building was walked out by keep-out and walked straight back by its
-- stance (the anchor is inside), and A-Life's own "get out" / "clear out" talk orders lasted their 30 s the same way: a
-- crew that wouldn't leave. So a base's buildings are refused for a shelter and a camp within campReach of a base, and a
-- shelter or camp anchored in a base already (made before, or by another way in) is ended the way A-Life ends it at dawn
-- (Protection.endHolds, on the server: stance is a field it mirrors to the machine running the NPC).
Protection.campReach = 6

-- The base one of whose areas this building's outline (BuildingDef, far edge one past its last tile) overlaps, or nil.
function Protection.buildingBase(building)
    if building == nil then return nil end
    local _, def = J.call(building, "getDef")
    local _, x1 = J.call(def, "getX")
    local _, y1 = J.call(def, "getY")
    local _, x2 = J.call(def, "getX2")
    local _, y2 = J.call(def, "getY2")
    x1, y1, x2, y2 = tonumber(x1), tonumber(y1), tonumber(x2), tonumber(y2)
    if not (x1 and y1 and x2 and y2) then return nil end
    for _, a in ipairs(BaseAreas.list()) do
        if a.x1 <= x2 and a.x2 >= x1 and a.y1 <= y2 and a.y2 >= y1 then return BaseAreas.base(a.baseId) end
    end
    return nil
end

local function residentAt(memory, base)
    local resident = type(memory) == "table" and memory.jimmyResident or nil
    return base ~= nil and type(resident) == "table" and resident.baseId == base.id
end

-- Would this squad's camp (3 to campReach tiles from where they stand) be in or by a base they don't live in?
function Protection.campRefused(actor, shell)
    local x, y = objectXY(shell)
    if x == nil then return false end
    local base = BaseAreas.baseAt(x, y, Protection.campReach)
    return base ~= nil and not residentAt(type(actor) == "table" and actor.memory or nil, base)
end

-- The base a stranger's A-Life shelter or night camp is anchored in, or nil. Not that base's residents, nor A-Life's
-- visitors and guests (J.visitorOf).
function Protection.heldInBase(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil or record.lifecycle == "dead" then return nil end
    local shelter = memory.stance == "shelter" and memory.shelterManagedByLife == true
    local camp = memory.stance == "camp" and memory.nightCamp == true
    if not (shelter or camp) then return nil end
    local x, y = J.xy(memory.stanceAnchor)
    local base = x and BaseAreas.baseAt(x, y, 0) or nil
    if base == nil or residentAt(memory, base) or J.visitorOf(memory) ~= nil then return nil end
    return base
end

-- End every stranger's shelter or camp anchored in a base (the server and single player). A shelter's fields are
-- cleared as A-Life clears them when it's over (Campfires.applyShelter "leave"), a camp is broken with A-Life's own
-- breakCamp (its squad and its fire). Returns how many were ended.
function Protection.endHolds()
    if not enabled() or J.opt("Base_KeepOut", true) ~= true or not J.isAuthority() then return 0 end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" or type(actors.read) ~= "function" or type(actors.update) ~= "function" then return 0 end
    local found = {}
    pcall(actors.each, function(r) if Protection.heldInBase(r) then found[#found + 1] = r.uid end end)
    local life, n = ProjectALife.ModuleIdleLife, 0
    for _, uid in ipairs(found) do
        local record = actors.read(uid)   -- (afresh: breaking one camp ends its squad's)
        local base = Protection.heldInBase(record)
        if base ~= nil then
            local kind, done = record.memory.stance, false
            if kind == "camp" then
                done = type(life) == "table" and type(life.breakCamp) == "function" and pcall(life.breakCamp, record)
            else
                done = actors.update(uid, record.revision, function(r)
                    local m = r.memory
                    m.stance = ""
                    m.stanceAnchor, m.stancePost, m.stancePhase = nil, nil, nil
                    m.stanceAwareness, m.shelterBuildingId, m.shelterUntilHours = nil, nil, nil
                    m.shelterManagedByLife = nil
                end) ~= nil
            end
            if done then
                n = n + 1
                J.log(string.format("base protection: ended %s's %s in base %s", J.nameOf(record, tostring(uid)), kind, tostring(base.id)))
            end
        end
    end
    Protection.metrics.holdsEnded = (Protection.metrics.holdsEnded or 0) + n
    return n
end

-- ---------------------------------------------------------------- day trips and walk-up offers (A-Life 1.5)
-- A-Life 1.5's NpcPurpose gives a squad a shared day (DecisionLoop asks it before Programs.destination, so the walk-in
-- wrap below never sees it): a trip to a point of interest 35-110 tiles off in straight 5-10 tile legs
-- (Purpose.startMove), a rest, a guard post. It has no player-base check, so whole squads walked through a base's grounds,
-- and keep-out's walk out was undone by the next leg back in. Now a leg that ends in a base (+trip.margin) or crosses its
-- grounds is refused: Purpose.startMove answers nil, which A-Life's trip step takes as "no path" and ends the trip (its
-- 30 s back-off on trips for that squad). Points of interest in a base (+trip.margin) are left out of its search
-- (Purpose.poiSearch), so a trip isn't aimed there again. Its walk-up side-job offer (FollowBOffers) walks a giver to the
-- player, wherever they are: not to a player inside a base the giver doesn't live in.
Protection.trip = { margin = 2 }

-- May this NPC go into this base on a trip of A-Life's? Its residents, A-Life's visitors and guests, A-Life companions,
-- the people our features run (J.oursToRun) and anyone who may force their way in (raiders, people fighting a player).
function Protection.welcomeIn(actor, shell, base)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or {}
    if residentAt(memory, base) or J.visitorOf(memory) ~= nil or J.alifeCompanion(memory) then return true end
    return J.oursToRun(actor) ~= nil or Protection.mayForce(shell)
end

-- Does the straight line (ax, ay)-(bx, by) pass over this area's tiles (x1 .. x2 + 1, y1 .. y2 + 1: a position on tile x2
-- is inside it)? Liang-Barsky clipping: true when some stretch of the line of positive length is inside.
local function clip(p, q, t0, t1)
    if p == 0 then
        if q < 0 then return nil end
        return t0, t1
    end
    local r = q / p
    if p < 0 then
        if r > t1 then return nil end
        if r > t0 then t0 = r end
    else
        if r < t0 then return nil end
        if r < t1 then t1 = r end
    end
    return t0, t1
end
function Protection.crosses(area, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local t0, t1 = clip(-dx, ax - area.x1, 0, 1)
    if t0 ~= nil then t0, t1 = clip(dx, area.x2 + 1 - ax, t0, t1) end
    if t0 ~= nil then t0, t1 = clip(-dy, ay - area.y1, t0, t1) end
    if t0 ~= nil then t0, t1 = clip(dy, area.y2 + 1 - ay, t0, t1) end
    return t0 ~= nil and t0 < t1
end

-- The first base the straight line from (ax, ay) to (bx, by) crosses the grounds of, but the one with id skipId and any
-- welcome(base) says yes to; nil if none.
function Protection.lineBase(ax, ay, bx, by, skipId, welcome)
    for _, area in ipairs(BaseAreas.list()) do
        if area.baseId ~= skipId and Protection.crosses(area, ax, ay, bx, by) then
            local base = BaseAreas.base(area.baseId)
            if base ~= nil and (welcome == nil or not welcome(base)) then return base end
        end
    end
    return nil
end

-- The base a walk from shell to target would take this NPC into, or nil: the target within trip.margin of a base, or
-- the straight line there crossing one's grounds. The grounds they stand in don't count for the line, so walking out
-- across them isn't refused; a leg that ends inside a base or within trip.margin of one is, theirs included (a stranger
-- inside is keep-out's to walk out). Passing by a fence is fine.
function Protection.tripRefused(actor, shell, target)
    if not enabled() or type(target) ~= "table" then return nil end
    local tx, ty = tonumber(target.x), tonumber(target.y)
    if tx == nil or ty == nil then return nil end
    local base = BaseAreas.baseAt(tx, ty, Protection.trip.margin)
    if base ~= nil and not Protection.welcomeIn(actor, shell, base) then return base end
    local _, fx = J.call(shell, "getX")
    local _, fy = J.call(shell, "getY")
    fx, fy = tonumber(fx), tonumber(fy)
    if fx == nil or fy == nil then return nil end
    local from = BaseAreas.baseAt(fx, fy, 0)
    return Protection.lineBase(fx, fy, tx, ty, from and from.id, function(b) return Protection.welcomeIn(actor, shell, b) end)
end

-- Purpose.startMove(actor, shell, context, target, intent, options): A-Life 1.5.0 ALifeNpcPurpose.lua 376-379.
function Protection.tripMoveWrap(original)
    return function(actor, shell, context, target, ...)
        local ok, base = pcall(Protection.tripRefused, actor, shell, target)
        if ok and base ~= nil then
            Protection.metrics.tripsRefused = (Protection.metrics.tripsRefused or 0) + 1
            return nil
        end
        return original(actor, shell, context, target, ...)
    end
end

-- Purpose.poiSearch(here, radius, wanted, now) -> rows { x, y, name, category }: ALifeNpcPurposeKinds.lua 23-43. Rows in a
-- base (+trip.margin), or whose straight line from here crosses a base's grounds (the one here is in aside), are left out:
-- the trip's legs follow that line, would be refused on the way, and a refused trip isn't marked visited, so the same
-- goal came up again after every back-off. Only strangers take trips (NpcPurpose.free: no residents, companions or people
-- of ours; raiders are on their raid), so the rows are filtered for everyone. The list is A-Life's cached one: a copy is
-- returned, never the cache changed.
local function poiBlocked(row, hx, hy, skipId)
    local x, y = tonumber(row.x), tonumber(row.y)
    if x == nil or y == nil then return false end
    if BaseAreas.contains(x, y, Protection.trip.margin) then return true end
    return hx ~= nil and Protection.lineBase(hx, hy, x, y, skipId) ~= nil
end
function Protection.poiWrap(original)
    return function(here, radius, wanted, now, ...)
        local rows = original(here, radius, wanted, now, ...)
        if not enabled() or type(rows) ~= "table" then return rows end
        local hx, hy = type(here) == "table" and tonumber(here.x) or nil, type(here) == "table" and tonumber(here.y) or nil
        if hy == nil then hx = nil end
        local from = hx and BaseAreas.baseAt(hx, hy, 0) or nil
        local out, dropped = {}, 0
        for i = 1, #rows do
            local row = rows[i]
            if type(row) == "table" and poiBlocked(row, hx, hy, from and from.id) then
                dropped = dropped + 1
            else
                out[#out + 1] = row
            end
        end
        if dropped == 0 then return rows end
        Protection.metrics.poisDropped = (Protection.metrics.poisDropped or 0) + dropped
        return out
    end
end

-- The base the player stands in (within trip.margin) that this side-job giver doesn't live in, or nil. A-Life's visitors
-- and guests at that base may still come up.
function Protection.offerRefused(record, player)
    if not enabled() or player == nil then return nil end
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    if tonumber(px) == nil or tonumber(py) == nil then return nil end
    local base = BaseAreas.baseAt(px, py, Protection.trip.margin)
    if base == nil then return nil end
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    if residentAt(memory, base) or J.visitorOf(memory) ~= nil then return nil end
    return base
end

-- FollowBOffers.giverOk(record, shell, player) -> ok, why: A-Life 1.5.0 ALifeFollowBOffers.lua 72-87 (findGiver asks it of
-- every NPC near the player before a giver is walked up).
function Protection.offerGiverWrap(original)
    return function(record, shell, player, ...)
        local ok, base = pcall(Protection.offerRefused, record, player)
        if ok and base ~= nil then
            Protection.metrics.offersRefused = (Protection.metrics.offersRefused or 0) + 1
            return false, "jimmy_base"
        end
        return original(record, shell, player, ...)
    end
end

-- Keep-out walking someone out ends the A-Life 1.5 day that brought them (their squad's shared purpose, and their own leg
-- of it), the way A-Life ends one that fails: Purpose.finish with a reason of ours, which also holds that kind back for its
-- squad a while (failBackoffMs). Both tables live where the NPC's AI runs, as keep-out does. Returns whether one ended.
function Protection.endPurpose(actor, now)
    local purpose = ProjectALife and ProjectALife.NpcPurpose
    if type(purpose) ~= "table" or type(actor) ~= "table" or actor.uid == nil then return false end
    local rec = type(purpose.actors) == "table" and purpose.actors[actor.uid] or nil
    if type(rec) == "table" then rec.subTarget = nil end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local key = (type(rec) == "table" and rec.key) or (type(memory.groupId) == "string" and memory.groupId) or actor.uid
    local shared = type(purpose.shared) == "table" and purpose.shared[key] or nil
    if type(shared) ~= "table" or type(shared.purpose) ~= "table" then return false end
    for _ = 1, 3 do   -- (a rest on the way hands back the trip it paused: that ends too)
        local current = shared.purpose
        if type(current) ~= "table" then break end
        if type(purpose.finish) ~= "function" or not pcall(purpose.finish, actor, shared, current, now, "jimmy_base") then shared.purpose = nil end
        if shared.purpose == current then shared.purpose = nil end
    end
    Protection.metrics.purposesEnded = (Protection.metrics.purposesEnded or 0) + 1
    return true
end

-- The A-Life 1.5 hooks, each only where its function exists (on 1.4.6 none does: nothing is marked missing).
function Protection.install15()
    local function has(path) return type(J.resolve(path)) == "function" end
    if has("ProjectALife.NpcPurpose.startMove") then J.wrap("base_protection", "ProjectALife.NpcPurpose", "startMove", Protection.tripMoveWrap) end
    if has("ProjectALife.NpcPurpose.poiSearch") then J.wrap("base_protection", "ProjectALife.NpcPurpose", "poiSearch", Protection.poiWrap) end
    if has("ProjectALife.FollowBOffers.giverOk") then
        J.wrap("base_protection", "ProjectALife.FollowBOffers", "giverOk", Protection.offerGiverWrap)
    end
end

-- A resident of the base this shell stands in (within margin), or nil.
function Protection.residentHere(shell, margin)
    local x, y = objectXY(shell)
    if x == nil then return false end
    local actor = actorOf(shell)
    local resident = actor and type(actor.memory) == "table" and actor.memory.jimmyResident or nil
    local base = BaseAreas.baseAt(x, y, margin or 2)
    return type(resident) == "table" and base ~= nil and resident.baseId == base.id
end

-- A-Life 1.4: is this actor a resident of a base whose areas (within homeMargin) cover (x, y)? Then they're invited
-- in (the DoorPolicy.invitedAt wrap); A-Life's own answer for everyone else. Read from jimmyResident alone, not the
-- garrison bounds A-Life knows, which are lifted while a resident travels.
function Protection.invitedHome(actor, x, y)
    local resident = type(actor) == "table" and type(actor.memory) == "table" and actor.memory.jimmyResident or nil
    if type(resident) ~= "table" or resident.baseId == nil or tonumber(x) == nil or tonumber(y) == nil then return false end
    local base = BaseAreas.baseAt(x, y, Protection.homeMargin)
    return base ~= nil and base.id == resident.baseId
end

-- ---------------------------------------------------------------- A-Life's courtesy, at home
-- A-Life 1.3.14 keeps a non-hostile NPC out of a player's base or away from anything within 10 tiles of a player
-- (ObstacleTraversal.breachAllowed -> DoorPolicy.keepsOut): it refuses their way into a building by a window
-- (entryCourtesyHolds, OT:320-329), a lock pick (OT:2170-2173) and a locked door (lockedDoor, OT:2939), and each refusal
-- keeps them out of that whole building for 90 s (Traversal.keptOut, renewed by every refusal), every door included.
-- Residents are friendly to their base's people (Residents' playerStance), and our areas reach A-Life as ownerless
-- bases (anyone's), so a resident was locked out of their own house: in by their own open window, refused, kept out,
-- every door refused, 3 replans, the walk failed and the goal refused for 60 s (review of A-Life 1.3.14). A resident
-- at home (within homeMargin of their base's areas) is never held back by courtesy from their own base's doors and
-- windows (within 1 tile of its areas, as keyAhead), nor kept out of one of its buildings.
Protection.homeMargin = 2

local function residentOf(shell)
    local actor = actorOf(shell)
    local resident = actor and type(actor.memory) == "table" and actor.memory.jimmyResident or nil
    return type(resident) == "table" and resident.baseId ~= nil and resident or nil
end

-- A resident at home (their own base's areas + homeMargin) at a door or window of that base.
function Protection.homeObject(shell, object)
    if object == nil or not Protection.residentHere(shell, Protection.homeMargin) then return false end
    local resident = residentOf(shell)
    local x, y = objectXY(object)
    local base = resident and x and BaseAreas.baseAt(x, y, 1) or nil
    if base == nil or base.id ~= resident.baseId then return false end
    -- a window only when their route planned it (J.windowPassed): refused, A-Life 1.3.14 goes round it by a door
    if Protection.isWindow(object) then return Protection.windowPassed(shell, object) end
    return true
end

-- A window, an empty frame or a player-built window.
function Protection.isWindow(object)
    if J.isa(object, "IsoWindow") or J.isa(object, "IsoWindowFrame") then return true end
    if J.isa(object, "IsoThumpable") then
        local _, w = J.call(object, "isWindow")
        return w == true
    end
    return false
end

-- Did this resident's door-first route plan to take this window (no door will do)?
function Protection.windowPassed(shell, object)
    local actor = actorOf(shell)
    local key = Protection.doorEdge(object)
    return actor ~= nil and key ~= nil and J.windowPassed(actor.uid, key)
end

-- Is this building (an IsoBuilding) one of this resident's base's: its outline (BuildingDef) overlapping one of their
-- base's areas? (The outline's far edge may be one past its last tile: a building touching an area counts.)
function Protection.homeBuilding(shell, building)
    local resident = building ~= nil and residentOf(shell) or nil
    if resident == nil then return false end
    local _, def = J.call(building, "getDef")
    local _, x1 = J.call(def, "getX")
    local _, y1 = J.call(def, "getY")
    local _, x2 = J.call(def, "getX2")
    local _, y2 = J.call(def, "getY2")
    x1, y1, x2, y2 = tonumber(x1), tonumber(y1), tonumber(x2), tonumber(y2)
    if not (x1 and y1 and x2 and y2) then return false end
    for _, a in ipairs(BaseAreas.areasOf(resident.baseId)) do
        if a.x1 <= x2 and a.x2 >= x1 and a.y1 <= y2 and a.y2 >= y1 then return true end
    end
    return false
end

-- A-Life's keep-out of this shell names one of their own base's buildings: dropped (read afresh: A-Life's configure
-- replaces the table). true when it was.
function Protection.dropHomeKeepOut(shell)
    local t = ProjectALife and ProjectALife.ObstacleTraversal
    local kept = t and type(t.keptOut) == "table" and shell ~= nil and t.keptOut[shell] or nil
    if type(kept) ~= "table" or not Protection.homeBuilding(shell, kept.building) then return false end
    t.keptOut[shell] = nil
    return true
end

-- A window a resident may go through at their own base without breaking anything (J.harmlessWindow: an empty frame,
-- or an unbarricaded window that is open, broken, or closed but not locked). Refusing every window (the own-site rule)
-- left residents the pathfinder had routed through one waiting beside it (a room whose way out was a window).
-- (Core's, shared with Residents' route, which takes one only when no door will do.)
local function isa(object, class) return J.isa(object, class) end
function Protection.harmlessWindow(object) return J.harmlessWindow(object) end

-- (A refused window used to be blocked in the resident's own map knowledge, setKnownBlockedEdgeN/W, so the re-plan
-- would go round by a door. It never did anything: 42.21's native pathfinder, the default, never reads those edges.
-- Residents' Mover now plans their walks at the base through doors itself.)

-- Residents have the keys: a locked door of their own base right in front of them is unlocked before A-Life gets to
-- it, so A-Life opens it the ordinary way. Otherwise A-Life picks the lock (canPick lets residents), which plays its
-- bandaging kneel for 4.5 s at every locked door (2026-09-28 full test: "Watched them kneel down like they were
-- putting on shoes to open the doors"). A door to the outside locks again once shut (relockTick), as a picked one did;
-- an inside door stays unlocked. The door A-Life
-- would face, found the way try and openDoorAhead find it (A-Life 1.3.14, OT:2139 and :606): the shut door they've
-- bumped into (getCollidedObject), else the one to the square ahead in their crossing direction
-- (Traversal.crossingDirection). Only the second was looked at, so a door bumped at a frame corner was missed and they
-- knelt to pick it, or since 1.3.14 were refused at it (lockedDoor) and kept out of the house.
function Protection.collidedDoor(shell)
    local _, object = J.call(shell, "getCollidedObject")
    if object == nil then return nil end
    if not J.isa(object, "IsoDoor") then
        local _, isDoor = J.call(object, "isDoor")
        if not (J.isa(object, "IsoThumpable") and isDoor == true) then return nil end
    end
    local _, open = J.call(object, "IsOpen")
    return open ~= true and object or nil
end

function Protection.keyAhead(shell, target)
    if not enabled() or shell == nil or type(target) ~= "table" then return false end
    local actor = actorOf(shell)
    local resident = actor and type(actor.memory) == "table" and actor.memory.jimmyResident or nil
    if type(resident) ~= "table" then return false end
    local t = ProjectALife and ProjectALife.ObstacleTraversal
    if t == nil or type(t.crossingDirection) ~= "function" then return false end
    local okD, dir = pcall(t.crossingDirection, shell, target)
    if not okD or dir == nil then return false end
    local _, square = J.call(shell, "getSquare")
    local _, nextSquare = J.call(square, "getAdjacentSquare", dir)
    if square == nil or nextSquare == nil then return false end
    local door = Protection.collidedDoor(shell)
    if door ~= nil then   -- (its own two squares, for inside or outside)
        local _, a = J.call(door, "getSquare")
        local _, b = J.call(door, "getOppositeSquare")
        square, nextSquare = a, b
    else
        local _, ahead = J.call(square, "getDoorTo", nextSquare)
        door = ahead
    end
    if door == nil then return false end
    local x, y = objectXY(door)
    local base = x and BaseAreas.baseAt(x, y, 1) or nil
    if base == nil or base.id ~= resident.baseId then return false end   -- (their own base's doors only)
    local _, byKey = J.call(door, "isLockedByKey")
    local _, locked = J.call(door, "isLocked")
    if byKey ~= true and locked ~= true then return false end
    if byKey == true then J.call(door, "setLockedByKey", false) end
    if locked == true and not J.call(door, "setIsLocked", false) then J.call(door, "setLocked", false) end
    Protection.metrics.residentUnlocks = Protection.metrics.residentUnlocks + 1
    Protection.metrics.keyUnlocks = (Protection.metrics.keyUnlocks or 0) + 1
    -- A door to the outside locks again once shut; an inside door (a room on both sides) stays unlocked: relocking it
    -- only meant a key at every pass (the user saw them kneel at "all doors, including interior doors").
    local _, roomA = J.call(square, "getRoom")
    local _, roomB = J.call(nextSquare, "getRoom")
    if roomA == nil or roomB == nil then
        Protection.relocks[#Protection.relocks + 1] = { door = door, byKey = byKey == true, locked = locked == true,
            untilMs = J.nowMs() + Protection.relockMs }
    end
    local _, prefix = J.call(door, "getSoundPrefix")
    local _, emitter = J.call(shell, "getEmitter")
    if emitter ~= nil and type(prefix) == "string" and prefix ~= "" then J.call(emitter, "playSound", prefix .. "Unlock") end
    return true
end

-- Residents open a latched window of their own base from the inside, as anyone in the house could: a latch has no key
-- and opens from the inside only. A locked window isn't harmless (J.harmlessWindow), so A-Life's own-site rule refused it,
-- and a resident whose way the native planner took through it, or who was fighting a zombie just outside the wall, stood
-- at it (2026-09-28 full test: own-site refusals over and over at the west windows 7395,6016 and 7395,6013; the zombie on
-- you just outside the west wall still alive after 60 s, the nearest resident at the window inside). Unlatched it is
-- harmless, so the own-site wrap lets them open it and climb through. The window ahead in their crossing direction (as
-- keyAhead) with where they're going past it (A-Life opens any unlatched window in that direction, beside their way or
-- not: only one they must go through), their own base's, locked but not perma-locked, not barricaded, shut and whole,
-- and they stand on the room side (their square in a room: never from outside, a porch included); nothing is broken.
-- Only one they're held at: from try (they stalled there; never a doorsOnly try, which refuses any window anyway), and
-- from openWindowAhead (every tick of every walk) only when they've walked into it (pressed: collided on that side), so
-- a latched window they pass on a walk out of the base isn't opened in passing. It's shut and latched again behind them
-- (relockTick): A-Life never shuts a window. Not within latchGraceMs: A-Life's try can stop short of opening it (a
-- zombie in reach, a lockout) and the next try would only unlatch it again. A window a door marker keeps them from is
-- left alone.
Protection.latchGraceMs = 5000
function Protection.latchAhead(shell, target, pressed)
    if not enabled() or shell == nil or type(target) ~= "table" then return false end
    local sx, sy = objectXY(shell)
    if sx == nil or BaseAreas.baseAt(sx, sy, 2) == nil then return false end   -- (cheap first: A-Life asks every tick)
    local t = ProjectALife and ProjectALife.ObstacleTraversal
    if t == nil or type(t.crossingDirection) ~= "function" then return false end
    local okD, dir = pcall(t.crossingDirection, shell, target)
    if not okD or dir == nil then return false end
    local _, square = J.call(shell, "getSquare")
    local _, nextSquare = J.call(square, "getAdjacentSquare", dir)
    if square == nil or nextSquare == nil then return false end
    local _, window = J.call(square, "getWindowTo", nextSquare)
    if window == nil then return false end
    local _, hx = J.call(square, "getX")
    local _, hy = J.call(square, "getY")
    local _, nx = J.call(nextSquare, "getX")
    local _, ny = J.call(nextSquare, "getY")
    local tx, ty = tonumber(target.x), tonumber(target.y)
    if not (tonumber(hx) and tonumber(hy) and tonumber(nx) and tonumber(ny) and tx and ty) then return false end
    if not ((nx > hx and tx >= nx) or (nx < hx and tx < hx) or (ny > hy and ty >= ny) or (ny < hy and ty < hy)) then
        return false   -- (where they're going is on this side of it)
    end
    if pressed then   -- (walked into it: collided on that side)
        local side = (nx > hx and "E") or (nx < hx and "W") or (ny > hy and "S") or "N"
        local _, hit = J.call(shell, "isCollided" .. side)
        if hit ~= true then return false end
    end
    local function flag(method) local _, v = J.call(window, method) return v == true end
    if not flag("isLocked") or flag("isPermaLocked") or flag("isBarricaded") or flag("IsOpen") or flag("isSmashed") then return false end
    if not Protection.windowPassed(shell, window) then return false end   -- (only a window their route takes: else round by a door)
    local _, room = J.call(square, "getRoom")
    if room == nil then return false end   -- (outside: a latch opens from the inside only)
    local actor = actorOf(shell)
    local resident = actor and type(actor.memory) == "table" and actor.memory.jimmyResident or nil
    if type(resident) ~= "table" then return false end
    local x, y = objectXY(window)
    local base = x and BaseAreas.baseAt(x, y, 1) or nil
    if base == nil or base.id ~= resident.baseId then return false end   -- (their own base's windows only)
    local DM = J.DoorMarks
    if type(DM) == "table" and type(DM.refusesObject) == "function" then
        local okM, refused = pcall(DM.refusesObject, shell, window)
        if okM and refused == true then return false end
    end
    if not J.call(window, "setIsLocked", false) then return false end
    J.call(window, "sync")   -- (IsoObject.sync: the lock travels with the window's state in MP, as ToggleWindow sends it)
    Protection.metrics.windowUnlatches = (Protection.metrics.windowUnlatches or 0) + 1
    local now = J.nowMs()
    Protection.relocks[#Protection.relocks + 1] = { door = window, window = true, locked = true, squares = { square, nextSquare }, by = shell,
        graceUntilMs = now + Protection.latchGraceMs, untilMs = now + Protection.relockMs }
    return true
end

-- May a window they unlatched be shut now: nothing on either of its squares (someone climbing, or just through), and
-- no player within windowShutPlayerReach (2, as DoorMarks' shut behind: running for it, or it'd shut in their face).
Protection.windowShutPlayerReach = 2
local function windowClear(entry)
    for _, sq in ipairs(entry.squares or {}) do
        local okM, movers = J.call(sq, "getMovingObjects")
        local _, size = J.call(movers, "size")
        if not okM or (tonumber(size) or 0) > 0 then return false end
    end
    local x, y = objectXY(entry.door)
    return x ~= nil and #playersNear(x + 0.5, y + 0.5, Protection.windowShutPlayerReach) == 0
end

-- Lock doors residents unlocked again once they're shut. A window they unlatched: shut behind them and latched once
-- it's clear (A-Life never shuts one: climbed through, it stood open to zombies for good), or latched when someone else
-- shut it; not before latchGraceMs, and not one broken since (nothing to latch). Open and never clear for relockMs: left.
function Protection.relockTick(now)
    local keep = {}
    for _, entry in ipairs(Protection.relocks) do
        local _, open = J.call(entry.door, "IsOpen")
        local _, smashed = J.call(entry.door, "isSmashed")
        local _, barred = J.call(entry.door, "isBarricaded")
        if entry.window and smashed == true then   -- (dropped)
        elseif entry.graceUntilMs ~= nil and now < entry.graceUntilMs then
            keep[#keep + 1] = entry
        elseif entry.window and open == true and barred ~= true and windowClear(entry) then
            J.call(entry.door, "ToggleWindow", entry.by)   -- (shuts it, by the one who opened it, as A-Life opens one; it syncs itself)
            local _, still = J.call(entry.door, "IsOpen")
            if still == false then
                J.call(entry.door, "setIsLocked", true)
                J.call(entry.door, "sync")
                Protection.metrics.windowsShut = (Protection.metrics.windowsShut or 0) + 1
            elseif now < entry.untilMs then
                keep[#keep + 1] = entry
            end
        elseif open == false then
            if entry.byKey then J.call(entry.door, "setLockedByKey", true) end
            if entry.locked then
                if not J.call(entry.door, "setIsLocked", true) then J.call(entry.door, "setLocked", true) end
            end
            if entry.window then J.call(entry.door, "sync") end
        elseif now < entry.untilMs then
            keep[#keep + 1] = entry
        end
    end
    Protection.relocks = keep
end

-- ---------------------------------------------------------------- shut behind them
-- Residents shut the doors of their base behind them (2026-09-29: "they dont close doors at all"; A-Life opens doors and
-- never shuts one, so every door they went through stood open, the outside ones too). A single door of a base that an
-- NPC opened on this machine (A-Life's openDoor ends in settleLeaf: Protection.noteOpened) is shut shutDelayMs after a
-- resident of that base went through it, or idleShutMs after it was opened when nobody went through (A-Life opens a
-- door that's just in the way it's heading, and may turn off: the fourth Full test, "Door is not closing though"),
-- once nothing obstructs it and the doorway is clear (J.doorwayBusy: nothing in its two tiles (shutReach 0: a guard
-- posted beside the door held it open for good), no player within shutPlayerReach (1: the tester watching from 2 tiles
-- never saw one shut)); each crossing renews it, and one left open or blocked for openedMs is left. Windows the same
-- (Protection.noteWindowOpened, from the openWindowAhead / try wraps: a window of the base A-Life opened for an NPC; "And
-- they opened windows and left them open"), shut with ToggleWindow by the NPC who opened or last went through it; a
-- latched one they unlatched keeps latchAhead's shut-and-latch (whichever shuts it first, relockTick latches it). Never a door a player opened or left open (only NPC openings are noted), never a double or
-- garage door (their leaves move and are remade as they swing: left as they are). An outside door that was locked when
-- they reached it then locks again (relockTick); nothing else is ever locked. Runs where the NPC's AI runs (single
-- player: the game; MP: the owning client, whose toggle syncs through the server, as A-Life's own opening does); a
-- dedicated server runs no NPC AI and notes nothing. Sandbox Base_ShutDoors.
Protection.shutDelayMs, Protection.openedMs, Protection.shutReach, Protection.shutPlayerReach = 1500, 60000, 0, 1
Protection.idleShutMs = 5000
Protection.opened = {}     -- "x,y,z,N|W" -> { x, y, z, north, baseId, atMs, closeAtMs }
Protection.lastTile = {}   -- uid -> { x, y, z }: residents' tiles, for the crossings

local function shutting() return enabled() and J.opt("Base_ShutDoors", true) == true end
local function dedicated() return type(isServer) == "function" and isServer() == true end

-- A plain door: not a leaf of a double door or a garage door.
function Protection.singleDoor(door)
    if IsoDoor == nil then return true end
    local double, garage = -1, -1
    pcall(function() double = tonumber(IsoDoor.getDoubleDoorIndex(door)) or -1 end)
    pcall(function() garage = tonumber(IsoDoor.getGarageDoorIndex(door)) or -1 end)
    return double < 0 and garage < 0
end

-- The door's edge: on the north (N) or west (W) side of its square. key, x, y, z, north.
function Protection.doorEdge(door)
    local _, sq = J.call(door, "getSquare")
    local _, x = J.call(sq, "getX")
    local _, y = J.call(sq, "getY")
    local _, z = J.call(sq, "getZ")
    if not (tonumber(x) and tonumber(y)) then return nil end
    x, y, z = math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)
    local _, north = J.call(door, "getNorth")
    north = north == true
    return x .. "," .. y .. "," .. z .. "," .. (north and "N" or "W"), x, y, z, north
end

-- The door on an opening's edge now (found again each time: whoever shut or opened it since), and its square.
function Protection.doorOf(e)
    local okCell, cell = pcall(getCell)
    local _, a = J.call(okCell and cell or nil, "getGridSquare", e.x, e.y, e.z)
    local _, b = J.call(okCell and cell or nil, "getGridSquare", e.north and e.x or e.x - 1, e.north and e.y - 1 or e.y, e.z)
    if a == nil or b == nil then return nil end
    local ok, door = J.call(a, e.kind == "window" and "getWindowTo" or "getDoorTo", b)
    return ok and door or nil, a
end

-- The window in an NPC's crossing direction (as openWindowAhead finds it), at a base, and whether it's open: window, open.
function Protection.windowAhead(shell, target)
    if shell == nil or type(target) ~= "table" or not shutting() or dedicated() then return nil end
    local sx, sy = objectXY(shell)
    if sx == nil or BaseAreas.baseAt(sx, sy, 2) == nil then return nil end   -- (cheap first: A-Life asks every tick)
    local t = ProjectALife and ProjectALife.ObstacleTraversal
    if t == nil or type(t.crossingDirection) ~= "function" then return nil end
    local okD, dir = pcall(t.crossingDirection, shell, target)
    if not okD or dir == nil then return nil end
    local _, square = J.call(shell, "getSquare")
    local _, nextSquare = J.call(square, "getAdjacentSquare", dir)
    if square == nil or nextSquare == nil then return nil end
    local _, window = J.call(square, "getWindowTo", nextSquare)
    if window == nil then return nil end
    local _, open = J.call(window, "IsOpen")
    return window, open == true
end

-- Is A-Life shutting this window itself? A-Life 1.5 queues a window it opened for an NPC (ObstacleTraversal.queueWindow,
-- from noteWindowOpened) and shuts it behind them from Traversal.shutQueue once their tiles are clear (shutBehind). 1.4.6
-- queues no window (no queueWindow), so there ours shuts every one as before.
function Protection.alifeShuts(window)
    local t = ProjectALife and ProjectALife.ObstacleTraversal
    if window == nil or type(t) ~= "table" or type(t.queueWindow) ~= "function" or type(t.shutQueue) ~= "table" then return false end
    local record = t.shutQueue[window]
    return type(record) == "table" and record.window == true
end

-- A-Life just opened this window of a base for an NPC (it was shut before its call): theirs to shut behind them, unless
-- A-Life has it in its own queue (1.5: Protection.alifeShuts), when two would toggle the same pane.
function Protection.noteWindowOpened(window, shell, now)
    if window == nil or dedicated() or not shutting() then return false end
    if Protection.alifeShuts(window) then
        Protection.metrics.windowsLeftToAlife = (Protection.metrics.windowsLeftToAlife or 0) + 1
        return false
    end
    local _, open = J.call(window, "IsOpen")
    if open ~= true then return false end
    local key, x, y, z, north = Protection.doorEdge(window)
    if key == nil then return false end
    local base = BaseAreas.baseAt(x, y, 1)
    if base == nil then return false end
    now = now or J.nowMs()
    Protection.opened["w:" .. key] = { kind = "window", x = x, y = y, z = z, north = north, baseId = base.id, atMs = now,
        closeAtMs = now + Protection.idleShutMs, by = shell }
    return true
end

-- A-Life's openDoor just settled this door (on this machine, for an NPC): open at a base now, it's an NPC's opening.
function Protection.noteOpened(door, now)
    if J.shuttingDoor or door == nil or dedicated() or not shutting() then return false end
    local _, open = J.call(door, "IsOpen")
    if open ~= true or not Protection.singleDoor(door) then return false end
    local key, x, y, z, north = Protection.doorEdge(door)
    if key == nil then return false end
    local base = BaseAreas.baseAt(x, y, 1)
    if base == nil then return false end
    now = now or J.nowMs()
    Protection.opened[key] = { x = x, y = y, z = z, north = north, baseId = base.id, atMs = now, closeAtMs = now + Protection.idleShutMs }
    return true
end

-- Did a step from (lx, ly) to (x, y) on floor z go through this opening's door? (Either side of its line, one of the
-- two tiles in the door's own column or row: a step past its end doesn't count.)
function Protection.crossedDoor(e, lx, ly, x, y, z)
    if z ~= e.z then return false end
    if e.north then return (ly < e.y) ~= (y < e.y) and (lx == e.x or x == e.x) end
    return (lx < e.x) ~= (x < e.x) and (ly == e.y or y == e.y)
end

-- Every shutWatchMs where the NPC AI runs: forget openings shut since (by anyone), gone or stale; note residents of the
-- opening's base going through it (queued: closeAtMs); shut what's due once it's clear.
Protection.shutWatchMs = 100
function Protection.shutTick(now)
    local drop = {}
    for key, e in pairs(Protection.opened) do
        local door = Protection.doorOf(e)
        local _, open = J.call(door, "IsOpen")
        local _, smashed = J.call(door, "isSmashed")
        local _, barred = J.call(door, "isBarricaded")
        if door == nil or open ~= true or now - e.atMs > Protection.openedMs or not shutting()
                or (e.kind == "window" and (smashed == true or barred == true)) then
            drop[#drop + 1] = key
        end
    end
    for _, key in ipairs(drop) do Protection.opened[key] = nil end
    if J.isEmpty(Protection.opened) then Protection.lastTile = {} return end
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local bindings = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings or {}
    local seen = {}
    for _, uid in ipairs(J.aiUids()) do
        local binding = bindings[uid]
        local shell = type(binding) == "table" and binding.shell or nil
        local _, sx = J.call(shell, "getX")
        local _, sy = J.call(shell, "getY")
        local _, sz = J.call(shell, "getZ")
        if tonumber(sx) and tonumber(sy) then
            local x, y, z = math.floor(sx), math.floor(sy), J.floorOf(sz)
            seen[uid] = true
            local last = Protection.lastTile[uid]
            if last and (last.x ~= x or last.y ~= y) then
                local resident
                for _, e in pairs(Protection.opened) do
                    if Protection.crossedDoor(e, last.x, last.y, x, y, z) then
                        if resident == nil then
                            local actor = actorOf(shell)
                            local r = actor and type(actor.memory) == "table" and actor.memory.jimmyResident or nil
                            resident = type(r) == "table" and r or false
                        end
                        if resident and resident.baseId == e.baseId then e.atMs, e.closeAtMs, e.by = now, now + Protection.shutDelayMs, shell end
                    end
                end
            end
            Protection.lastTile[uid] = { x = x, y = y, z = z }
        end
    end
    local gone = {}
    for uid in pairs(Protection.lastTile) do if not seen[uid] then gone[#gone + 1] = uid end end
    for _, uid in ipairs(gone) do Protection.lastTile[uid] = nil end
    local done = {}
    for key, e in pairs(Protection.opened) do
        if e.closeAtMs ~= nil and now >= e.closeAtMs then
            local door, square = Protection.doorOf(e)
            local bx, by = e.north and e.x or e.x - 1, e.north and e.y - 1 or e.y
            local clear = door ~= nil
                and not J.doorwayBusy(math.min(e.x, bx), math.min(e.y, by), e.x, e.y, e.z, Protection.shutReach, Protection.shutPlayerReach)
            if door ~= nil and e.kind == "window" and Protection.alifeShuts(door) then
                done[#done + 1] = key   -- (queued by A-Life since: its shut, not a second toggle)
            elseif clear and e.kind == "window" then
                J.call(door, "ToggleWindow", e.by)   -- (as A-Life opens one, by the NPC; it syncs itself)
                local _, still = J.call(door, "IsOpen")
                if still == false then
                    Protection.metrics.windowsShutBehind = (Protection.metrics.windowsShutBehind or 0) + 1
                    done[#done + 1] = key
                end
            elseif clear and not J.doorObstructed(door) and J.shutDoor(door, square) then
                Protection.metrics.doorsShut = (Protection.metrics.doorsShut or 0) + 1
                done[#done + 1] = key
            end
        end
    end
    for _, key in ipairs(done) do Protection.opened[key] = nil end
    if not J.isEmpty(Protection.relocks) then pcall(Protection.relockTick, now) end   -- (an outside door locks at once)
end

-- Is this door between two rooms (an inside door)? Its square and the one across its edge both in a room.
function Protection.insideDoor(door)
    local key, x, y, z, north = Protection.doorEdge(door)
    if key == nil then return false end
    local okCell, cell = pcall(getCell)
    local _, a = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
    local _, b = J.call(okCell and cell or nil, "getGridSquare", north and x or x - 1, north and y - 1 or y, z)
    local _, roomA = J.call(a, "getRoom")
    local _, roomB = J.call(b, "getRoom")
    return roomA ~= nil and roomB ~= nil
end

local function targetXY(target)
    if type(target) ~= "table" then return nil end
    if tonumber(target.x) and tonumber(target.y) then return tonumber(target.x), tonumber(target.y) end
    for _, key in ipairs({ "vehicle", "object", "square" }) do
        if target[key] ~= nil then return objectXY(target[key]) end
    end
    if target.container ~= nil then
        local parent
        pcall(function() parent = target.container:getParent() end)
        if parent ~= nil then return objectXY(parent) end
    end
    if type(target.stand) == "table" and tonumber(target.stand.x) then
        return tonumber(target.stand.x), tonumber(target.stand.y)
    end
    return nil
end

-- The last door or window refused to an NPC at a base, and why ("own_site": A-Life's own rule for their own
-- outpost, noted for residents only - every A-Life garrison NPC gets it all the time; "base": ours), for the log: one
-- line per NPC every refusalLogMs (a resident stuck at their own window re-plans the same route over and over).
Protection.refusalLogMs, Protection.lastRefusal, Protection.refusalLogged = 30000, {}, {}
function Protection.noteRefusal(shell, object, why)
    local actor = actorOf(shell)
    if why == "own_site" and not (type(actor) == "table" and type(actor.memory) == "table" and type(actor.memory.jimmyResident) == "table") then
        return
    end
    local uid = type(actor) == "table" and actor.uid or "?"
    local x, y = objectXY(object)
    local _, z = J.call(shell, "getZ")
    local what = isa(object, "IsoWindow") and "window" or isa(object, "IsoDoor") and "door" or isa(object, "IsoWindowFrame") and "window frame"
        or isa(object, "IsoBarricade") and "barricade" or "object"
    local now = J.nowMs()
    Protection.lastRefusal[uid] = { why = why, what = what, x = x, y = y, z = J.floorOf(z), atMs = now }
    Protection.metrics.refusals = (Protection.metrics.refusals or 0) + 1
    if now < (Protection.refusalLogged[uid] or 0) then return end
    Protection.refusalLogged[uid] = now + Protection.refusalLogMs
    -- (counted with the log line, at most once a resident every refusalLogMs: A-Life asks ownSiteObject on every movement
    -- tick while a window is ahead, openWindowAhead, so a count per call was ticks spent facing a window, not refusals)
    if why == "own_site" then Protection.metrics.ownSiteRefused = (Protection.metrics.ownSiteRefused or 0) + 1 end
    J.log(string.format("base protection: %s refused a %s at %s,%s,%d (%s)", J.nameOf(actor, tostring(uid)), what,
        tostring(x and math.floor(x) or "?"), tostring(y and math.floor(y) or "?"), J.floorOf(z), why))
end

local function protectedTarget(target)
    if not enabled() then return false end
    local x, y = targetXY(target)
    return x ~= nil and BaseAreas.contains(x, y, 0)
end


J.feature{
    id = "base_protection", option = "Base_Protect",
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        return { base_breach_refused = delta("breach", Protection.metrics.breachesRefused),
            base_pick_refused = delta("pick", Protection.metrics.picksRefused),
            base_scavenge_refused = delta("scavenge", Protection.metrics.scavengesRefused),
            base_resident_unlocks = delta("unlocks", Protection.metrics.residentUnlocks),
            base_key_unlocks = delta("key_unlocks", Protection.metrics.keyUnlocks or 0),
            base_window_unlatches = delta("window_unlatches", Protection.metrics.windowUnlatches or 0),
            base_windows_shut = delta("windows_shut", Protection.metrics.windowsShut or 0),
            base_doors_shut = delta("doors_shut", Protection.metrics.doorsShut or 0),
            base_windows_shut_behind = delta("windows_shut_behind", Protection.metrics.windowsShutBehind or 0),
            base_walk_ins_moved = delta("walkins", Protection.metrics.destinationsMoved or 0),
            base_kept_out = delta("keptout", Protection.metrics.keptOut or 0),
            -- A-Life 1.5: day-trip legs into a base refused, its points of interest in one left out, walk-up offers refused
            -- to a player at a base (a count of givers asked), day trips ended by a walk out
            base_trips_refused = delta("base_trips_refused", Protection.metrics.tripsRefused or 0),
            base_pois_dropped = delta("base_pois_dropped", Protection.metrics.poisDropped or 0),
            base_offers_refused = delta("base_offers_refused", Protection.metrics.offersRefused or 0),
            base_purposes_ended = delta("base_purposes_ended", Protection.metrics.purposesEnded or 0),
            -- A-Life's own-site rule refusing a resident at their own base (never counted in base_breach_refused, which is
            -- ours: it read 0 through dozens of these), and their own harmless windows let through
            base_own_site_refused = delta("base_own_site", Protection.metrics.ownSiteRefused or 0),
            base_resident_windows = delta("base_resident_windows", Protection.metrics.residentWindows or 0) }
    end,
    install = function()
        J.wrap("base_protection", "ProjectALife.SpawnPolicy", "playerBases", function(original)
            return function(...)
                local bases = original(...)
                if not enabled() then return bases end
                local result = {}
                for index, base in ipairs(type(bases) == "table" and bases or {}) do result[index] = base end
                for _, area in ipairs(BaseAreas.list()) do
                    result[#result + 1] = { key = "jimmy:" .. area.id,
                        x1 = area.x1, y1 = area.y1, x2 = area.x2, y2 = area.y2, z = 0,
                        x = (area.x1 + area.x2) / 2, y = (area.y1 + area.y2) / 2 }
                end
                return result
            end
        end)

        -- (routerRefusalKinds only steers Combat's refusal answers - detours in a fight - not ordinary walking; the
        -- way round for walking is Breaching's per-NPC set-aside edges, which Entrances.openings then skips.)
        local traversal = ProjectALife and ProjectALife.ObstacleTraversal
        if traversal and type(traversal.routerRefusalKinds) == "table" and traversal.routerRefusalKinds.own_outpost_reroute == nil then
            traversal.routerRefusalKinds.own_outpost_reroute = "ban"
        end
        J.wrap("base_protection", "ProjectALife.ObstacleTraversal", "ownSiteObject", function(original)
            return function(shell, object, ...)
                if enabled() and Protection.harmlessWindow(object) and Protection.residentHere(shell, 2) and Protection.windowPassed(shell, object) then
                    Protection.metrics.residentWindows = (Protection.metrics.residentWindows or 0) + 1
                    return false   -- their own window, nothing broken (A-Life's own-site rule would refuse it too)
                end
                if original(shell, object, ...) == true then
                    -- (A-Life 1.3.14 also asks as it queues a door it has just opened to be shut behind them,
                    -- Traversal.noteOpened: an open door isn't a refusal - not logged or counted)
                    local _, open = J.call(object, "IsOpen")
                    if not (open == true and J.isa(object, "IsoDoor")) then pcall(Protection.noteRefusal, shell, object, "own_site") end
                    return true
                end
                if not enabled() or object == nil then return false end
                local x, y = objectXY(object)
                if x == nil or not BaseAreas.contains(x, y, 1) then return false end
                if Protection.mayForce(shell) then return false end
                Protection.metrics.breachesRefused = Protection.metrics.breachesRefused + 1
                pcall(Protection.noteRefusal, shell, object, "base")
                return true
            end
        end)

        -- A-Life's courtesy never holds a resident back at home (Protection.homeObject), nor keeps them out of one of
        -- their base's buildings (Protection.dropHomeKeepOut, where the keep-out is renewed and read). All three are
        -- called through the table (entryCourtesyHolds, courtesyHolds, the lock pick, lockedDoor, beginBreach; refuseCourteously;
        -- enteringKeptOut, Entrances.claim / wayRound, ModuleBreach). beginBreach still asks ownSiteObject first (OT:994).
        J.wrap("base_protection", "ProjectALife.ObstacleTraversal", "breachAllowed", function(original)
            return function(shell, object, ...)
                if enabled() and Protection.homeObject(shell, object) then return true end
                return original(shell, object, ...)
            end
        end)
        J.wrap("base_protection", "ProjectALife.ObstacleTraversal", "keepOut", function(original)
            return function(shell, ...)
                local a, b = original(shell, ...)
                if enabled() then pcall(Protection.dropHomeKeepOut, shell) end
                return a, b
            end
        end)
        J.wrap("base_protection", "ProjectALife.ObstacleTraversal", "keptOutOf", function(original)
            return function(shell, ...)
                if enabled() then pcall(Protection.dropHomeKeepOut, shell) end
                return original(shell, ...)
            end
        end)

        -- Residents unlock their own doors with a key (Protection.keyAhead) and unlatch their own windows from the inside
        -- (Protection.latchAhead) before A-Life opens or tries them. (Combat tries a window only through try.)
        for _, fn in ipairs({ "openDoorAhead", "openWindowAhead", "try" }) do
            J.wrap("base_protection", "ProjectALife.ObstacleTraversal", fn, function(original)
                return function(shell, target, ...)
                    if fn ~= "openWindowAhead" then pcall(Protection.keyAhead, shell, target) end
                    local doorsOnly = ...   -- (try's third argument: a doorsOnly try refuses any window)
                    if fn == "openWindowAhead" then pcall(Protection.latchAhead, shell, target, true)
                    elseif fn == "try" and doorsOnly ~= true then pcall(Protection.latchAhead, shell, target) end
                    local window, wasOpen
                    if fn ~= "openDoorAhead" then
                        local okW, w, open = pcall(Protection.windowAhead, shell, target)
                        if okW then window, wasOpen = w, open end
                    end
                    local a, b, c, d = original(shell, target, ...)
                    if window ~= nil and wasOpen == false then pcall(Protection.noteWindowOpened, window, shell) end
                    return a, b, c, d
                end
            end)
        end
        -- A-Life's openDoor for a single door ends in settleLeaf once it's open: note an NPC opening at a base (shut behind them)
        J.wrap("base_protection", "ProjectALife.ObstacleTraversal", "settleLeaf", function(original)
            return function(object, square, ...)
                local home = original(object, square, ...)
                pcall(Protection.noteOpened, object)
                return home
            end
        end)
        J.wrap("base_protection", "ProjectALife.Stealth", "canPick", function(original)
            return function(shell, ...)
                -- (Residents got a yes here, "they have the keys", and A-Life's pick then opened the door. A-Life 1.3.15 picks
                -- no locks any more: its finishPick opens nothing, so a yes had a resident kneel at the lock for good. Their
                -- own doors are unlocked with the key before A-Life reaches them, Protection.keyAhead; else A-Life reroutes.)
                if original(shell, ...) ~= true then return false end
                if not enabled() then return true end
                if Protection.residentHere(shell, 2) then return true end   -- (at home, when A-Life lets them: their own locks)
                local x, y = objectXY(shell)
                if x == nil or not BaseAreas.contains(x, y, 2) then return true end
                if Protection.mayForce(shell) then return true end
                Protection.metrics.picksRefused = Protection.metrics.picksRefused + 1
                return false
            end
        end)
        J.wrap("base_protection", "ProjectALife.Stealth", "finishPick", function(original)
            return function(shell, door, ...)
                local resident = enabled() and door ~= nil and Protection.residentHere(shell, 2)
                local _, byKey = J.call(door, "isLockedByKey")
                local _, locked = J.call(door, "isLocked")
                local result = original(shell, door, ...)
                if resident and (byKey == true or locked == true) then
                    Protection.metrics.residentUnlocks = Protection.metrics.residentUnlocks + 1
                    -- (an outside door only, as keyAhead: an inside door they picked stays unlocked)
                    if not Protection.insideDoor(door) then
                        Protection.relocks[#Protection.relocks + 1] = { door = door, byKey = byKey == true, locked = locked == true,
                            untilMs = J.nowMs() + Protection.relockMs }
                    end
                end
                return result
            end
        end)

        -- A-Life 1.4's home privacy and flagged-base entry: a resident is invited at their own base (only 1.4 has them).
        local policy = ProjectALife and ProjectALife.DoorPolicy
        if type(policy) == "table" and type(policy.invitedAt) == "function" then
            J.wrap("base_protection", "ProjectALife.DoorPolicy", "invitedAt", function(original)
                return function(actor, x, y, ...)
                    if enabled() and Protection.invitedHome(actor, x, y) then
                        Protection.metrics.invitedHome = (Protection.metrics.invitedHome or 0) + 1
                        return true
                    end
                    return original(actor, x, y, ...)
                end
            end)
        end

        -- A-Life 1.4's night shelter and camp: never in a base (only 1.4 has them; they run where the NPC's AI runs)
        local life = ProjectALife and ProjectALife.ModuleIdleLife
        if type(life) == "table" and type(life.pickBuilding) == "function" then
            J.wrap("base_protection", "ProjectALife.ModuleIdleLife", "pickBuilding", function(original)
                return function(shell, radius, ...)
                    local id, square, building = original(shell, radius, ...)
                    if id ~= nil and enabled() and Protection.buildingBase(building) ~= nil then
                        Protection.metrics.sheltersRefused = (Protection.metrics.sheltersRefused or 0) + 1
                        return nil
                    end
                    return id, square, building
                end
            end)
        end
        if type(life) == "table" and type(life.makeCamp) == "function" then
            J.wrap("base_protection", "ProjectALife.ModuleIdleLife", "makeCamp", function(original)
                return function(actor, shell, context, ...)
                    if enabled() and Protection.campRefused(actor, shell) then
                        Protection.metrics.campsRefused = (Protection.metrics.campsRefused or 0) + 1
                        return nil
                    end
                    return original(actor, shell, context, ...)
                end
            end)
        end

        pcall(Protection.registerKeepOutModule)
        Protection.install15()
        J.wrap("base_protection", "ProjectALife.Programs", "destination", function(original)
            return function(actor, shell, ...)
                local target, intent, info, heading = original(actor, shell, ...)
                if not enabled() or type(target) ~= "table" or tonumber(target.x) == nil or tonumber(target.y) == nil then
                    return target, intent, info, heading
                end
                if (type(info) == "table" and info.pursuit) or not BaseAreas.contains(target.x, target.y, 2) then
                    return target, intent, info, heading
                end
                local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or {}
                local home = BaseAreas.baseAt(target.x, target.y, 2)
                if type(memory.jimmyResident) == "table" and home and memory.jimmyResident.baseId == home.id then return target, intent, info, heading end
                if Protection.mayForce(shell) or J.visitorOf(memory) ~= nil or J.alifeCompanion(memory) then return target, intent, info, heading end
                local nx, ny = target.x, target.y
                for _ = 1, 3 do   -- (bases next to each other)
                    local ax, ay = Protection.pushOut(nx, ny)
                    if ax == nil then break end
                    nx, ny = ax, ay
                end
                local out = Protection.standOutside(nx, ny)   -- (on the ground: an upstairs target pushed out was in mid-air)
                if type(info) == "table" and type(info.travelLeg) == "table" then   -- (A-Life keeps the leg for later thinks)
                    info.travelLeg.x, info.travelLeg.y, info.travelLeg.z = out.x, out.y, out.z
                end
                Protection.metrics.destinationsMoved = (Protection.metrics.destinationsMoved or 0) + 1
                return out, intent, info, heading
            end
        end)

        J.wrap("base_protection", "ProjectALife.Scavenging", "start", function(original)
            return function(actor, shell, options, ...)
                local plan, err = original(actor, shell, options, ...)
                if type(plan) ~= "table" or not protectedTarget(plan.target) then return plan, err end
                -- Undo the committed plan: its reservation, and the move it started.
                local ledger = ProjectALife.ActionLedger
                if ledger ~= nil and type(ledger.cancelActor) == "function" and type(actor) == "table" then
                    pcall(ledger.cancelActor, actor.uid, actor.generation, "jimmy_base_protected")
                end
                pcall(ProjectALife.Scavenging.cancel, plan, "jimmy_base_protected")
                Protection.metrics.scavengesRefused = Protection.metrics.scavengesRefused + 1
                return nil, "scavenge_target_protected"
            end
        end)
        J.wrap("base_protection", "ProjectALife.Scavenging", "targetAt", function(original)
            return function(spot, ...)
                if enabled() and type(spot) == "table" and BaseAreas.contains(spot.x, spot.y, 0) then
                    Protection.metrics.scavengesRefused = Protection.metrics.scavengesRefused + 1
                    return nil
                end
                return original(spot, ...)
            end
        end)
        J.wrap("base_protection", "ProjectALife.Scavenging", "findVehicleTarget", function(original)
            return function(...)
                local found = original(...)
                if found ~= nil and protectedTarget(found) then
                    Protection.metrics.scavengesRefused = Protection.metrics.scavengesRefused + 1
                    return nil
                end
                return found
            end
        end)
    end,
}

if Events ~= nil and Events.OnTick then
    local nextShut = 0
    Events.OnTick.Add(function()
        if J.isEmpty(Protection.opened) then return end
        local now = J.nowMs()
        if now < nextShut then return end
        nextShut = now + Protection.shutWatchMs
        pcall(Protection.shutTick, now)
    end)
end

if Events ~= nil and Events.OnTick then
    local nextMs = 0
    Events.OnTick.Add(function()
        if #Protection.relocks == 0 then return end
        local now = J.nowMs()
        if now < nextMs then return end
        nextMs = now + 1000
        pcall(Protection.relockTick, now)
    end)
end

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if not J.isEmpty(Protection.dropLeg) then pcall(Protection.dropLegs) end
    end)
    local nextWatch = 0
    Events.OnTick.Add(function()
        if J.isEmpty(Protection.askedAt) then return end
        local now = J.nowMs()
        if now < nextWatch then return end
        nextWatch = now + Protection.keep.watchMs
        pcall(Protection.watchEngaged, now)
    end)
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if J.isAuthority() then pcall(Protection.endHolds) end
    end)
end

return Protection
