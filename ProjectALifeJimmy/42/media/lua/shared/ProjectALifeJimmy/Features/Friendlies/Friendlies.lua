-- Friendlies, tier 1: follow me / wait here / go away, for people who like you.
-- A-Life reads these phrases (FOLLOW_ME, WAIT_HERE, GO_AWAY) and answers, but
-- nothing happens; "Maybe we can work together?" (JOIN_REQUEST, friendly only)
-- just buys 8 minutes of tolerance. A-Life *does* have orders (DecisionLoop.setOrder:
-- follow a player / hold a spot, with its own animations and acknowledgement),
-- used only by squad leaders on the machine running the AI.
--   Server  the talk hooks write the order into the crew's memory
--           (memory.jimmyOrder = { kind, player, anchor, untilHours }), only if your
--           standing with their faction is friendly or better and they're not fighting.
--   Owner   whichever machine runs the NPC's AI turns memory.jimmyOrder into
--           A-Life's own order, and clears it when it ends. Memory survives
--           ownership handoffs, so a new owner picks it up.
-- Follow lasts 3 game hours, wait 6; at most 4 followers per player.
-- A-Life 1.3.14 (0.4.3): a follower walks to a spot 1.8 tiles short of you and stands within 2.2 (its own gap). When
-- A-Life gives up on that spot (Movement.goalRefused) they take another round you, not their own routine (F.followSpot).
-- Tier 2, allied crews: a crew that's allied with you (allied standing with its
-- faction, or its own points +50) and following you defends you - anyone near you
-- holding a grudge against you is hostile to them too (a Relations.status hook on
-- the AI side). Zombies going after a friendly player are already theirs to fight
-- (ZombieFocus).
-- A-Life 1.4 orders people about itself (TalkOrders: "Fall in behind me" and the rest, memory.orderedTo). One owner per
-- NPC: ours aren't given to someone it holds, and someone on ours refuses its orders (F.heldByUs).
-- Keeping pace (AI side): A-Life's follow walks at its own pace whatever the leader does (a walk, a short jog now and
-- then, a jog in danger). Ours mirrors your gait: a walk while you walk (a catch-up run only once they're well behind), a
-- run while you run, sprint bursts while you sprint away from them, and a sneak while you sneak (F.paceFor, F.sneakFor;
-- a walk under way is re-paced each second).
-- Keeping moving (AI side, A-Life 1.4): A-Life's follow is a walk to a spot 1.8 short of where you were when it began; it
-- ends there (path cancelled, pace back to a walk), stands 800 ms, and only then starts another from a standstill, while
-- a "run" is a walk with a jog of 850 ms every 14 s. Ours aims a little ahead of you while you move, never closer than
-- minGap to you (F.aheadSpots, F.keepsGap), gives the walk under way its next spot before it ends (F.flowRetarget, in
-- A-Life's leaderRetarget slot), stops them where they are once you stop near them, and keeps a run a run (F.holdRun).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local F = { followHours = 3, waitHours = 6, maxFollowers = 4, crewRadius = 20, syncMs = 1000, nextSyncMs = 0,
    allyGroupPoints = 50, defendRadius = 30, followSpots = 8,
    pace = { sprintGap = 4.5, catchUpTiles = 10, catchUpMovingTiles = 6, walkTiles = 3, carryMs = 3000, sneakMs = 2500, pacedMs = 10000 },
    flow = { leadMs = 1000, maxLead = 2, minGap = 1, movingSpeed = 0.5, sampleMs = 200, staleMs = 1500, maxSpeed = 12,
        retargetMs = 600, stopMs = 250, nearEnd = 2, shift = 1, stopShift = 0.5, endShift = 0.3 },
    motion = {}, ranAt = {}, heldAt = {}, paced = {},
    allowed = { friendly = true, allied = true }, applied = {}, offOrder = {}, refusedWhy = {},
    metrics = { ordered = 0, refused = 0, applied = 0, cleared = 0, rerouted = 0, offOrder = 0, ran = 0, bursts = 0,
        retargets = 0, closeStops = 0, runHeld = 0, ahead = 0 } }
J.Friendlies = F

local function enabled() return J.enabled("friendlies") end

local function say(player, key, ...) J.notice(player, key, ...) end

-- ---------------------------------------------------------------- server: talk -> memory
-- The NPC's crew: same group (or outpost), alive, within crewRadius of them; not A-Life 1.5's companions (with their player).
function F.crew(record)
    local actors = ProjectALife.ActorRegistry
    local memory = type(record.memory) == "table" and record.memory or {}
    local px, py = J.xy(record.worldPosition)
    local out = { record.uid }
    if actors == nil or type(actors.each) ~= "function" or memory.groupId == nil or px == nil then return out end
    pcall(actors.each, function(r)
        local m = type(r.memory) == "table" and r.memory or {}
        local qx, qy = J.xy(r.worldPosition)
        if r.uid ~= record.uid and r.lifecycle == "active" and m.groupId == memory.groupId and qx ~= nil
                and (qx - px) ^ 2 + (qy - py) ^ 2 <= F.crewRadius ^ 2 and not J.alifeCompanion(m) then
            out[#out + 1] = r.uid
        end
    end)
    return out
end

local function followersOf(key)
    local actors, n = ProjectALife.ActorRegistry, 0
    if actors == nil or type(actors.each) ~= "function" then return 0 end
    local hours = J.worldHours()
    pcall(actors.each, function(r)
        local o = type(r.memory) == "table" and r.memory.jimmyOrder or nil
        if type(o) == "table" and o.kind == "follow" and o.player == key and hours < (tonumber(o.untilHours) or 0)
                and r.lifecycle ~= "dead" then
            n = n + 1
        end
    end)
    return n
end

local function writeOrder(uid, order)
    local actors = ProjectALife.ActorRegistry
    local record = actors and actors.read and actors.read(uid) or nil
    if record == nil then return false end
    return actors.update(uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory.jimmyOrder = order
    end) ~= nil
end

-- Is this player liked enough by the NPC's faction to give orders?
function F.mayOrder(player, record)
    local standing = J.StandingService
    local key = J.playerKey(player)
    if standing ~= nil and key ~= nil and record.factionId ~= nil then
        return F.allowed[standing.labelFor(key, record.factionId)] == true
    end
    local talk = ProjectALife.Talk
    return talk ~= nil and type(talk.stance) == "function" and F.allowed[talk.stance(record, player)] == true
end

-- Allied with this crew: allied standing with its faction, or the crew owes you (+50 of its own).
function F.isAlly(key, record)
    local standing = J.StandingService
    if standing == nil or key == nil or type(record) ~= "table" then return false end
    if record.factionId ~= nil and standing.labelFor(key, record.factionId) == "allied" then return true end
    local memory = type(record.memory) == "table" and record.memory or {}
    local groupId = memory.groupId or (memory.outpostId and ("outpost:" .. tostring(memory.outpostId))) or nil
    return groupId ~= nil and standing.groupPoints(key, groupId) >= F.allyGroupPoints
end

-- Give the crew an order. kind = follow | hold | clear. Returns true, or false and why.
function F.order(player, record, kind)
    local key = J.playerKey(player)
    if key == nil or type(record) ~= "table" then return false, "unknown" end
    local talk = ProjectALife.Talk
    if kind ~= "clear" then
        local memory = type(record.memory) == "table" and record.memory or {}
        local relay = J.relayCopy(memory) or {}
        if memory.jimmyTrader ~= nil or relay.jimmyTrader ~= nil then return false, "trader" end   -- (their visit walks them; an order would do nothing)
        -- (A-Life 1.5's companion: A-Life walks them with their player and gives their orders; one owner per NPC, no line)
        if J.alifeCompanion(memory) then return false, "companion" end
        if talk and type(talk.inCombat) == "function" and talk.inCombat(record) then return false, "busy" end
        if J.alifeOrderOf(memory) ~= nil then return false, "alife_order" end   -- (A-Life 1.4's talk orders hold them)
        if not F.mayOrder(player, record) then F.metrics.refused = F.metrics.refused + 1 return false, "not_friendly" end
    end
    local crew = F.crew(record)
    local hours = J.worldHours()
    if kind == "follow" then
        local room = F.maxFollowers - followersOf(key)
        if room <= 0 then return false, "too_many" end
        while #crew > room do table.remove(crew) end
    end
    local p = type(record.worldPosition) == "table" and record.worldPosition or {}
    local ally = kind == "follow" and F.isAlly(key, record)
    for _, uid in ipairs(crew) do
        local order
        if kind == "follow" then
            order = { kind = "follow", player = key, untilHours = hours + F.followHours, ally = ally or nil }
        elseif kind == "hold" then
            local actors = ProjectALife.ActorRegistry
            local member = actors.read(uid)
            local q = member and type(member.worldPosition) == "table" and member.worldPosition or p
            order = { kind = "hold", player = key, untilHours = hours + F.waitHours,
                anchor = { x = q.x, y = q.y, z = q.z or 0 } }
        end
        writeOrder(uid, order)
    end
    F.metrics.ordered = F.metrics.ordered + 1
    J.log(string.format("friendlies: %s told %d of %s's crew to %s", tostring(key), #crew, tostring(record.factionId), kind))
    J.emit("npcOrdered", { uids = crew, kind = kind, player = key })   -- (a resident due to relieve a guard gets replaced: Shifts)
    return true, #crew
end

F.intents = { FOLLOW_ME = "follow", WAIT_HERE = "hold", GO_AWAY = "clear" }
F.refusals = { not_friendly = "IGUI_ALJ_Friendlies_NotFriendly", busy = "IGUI_ALJ_Friendlies_Busy", too_many = "IGUI_ALJ_Friendlies_TooMany",
    trader = "IGUI_ALJ_Friendlies_Trader", alife_order = "IGUI_ALJ_Friendlies_AlifeOrder" }

-- A-Life 1.4's talk orders (follow, get out, hands up...) to someone on one of our orders (follow / wait, a resident's
-- or a captive's hold): one owner per NPC, so they refuse (its own soft refusal) until ours ends. And ours wait for its
-- (F.order: "alife_order").
function F.heldByUs(memory, hours)
    local o = type(memory) == "table" and memory.jimmyOrder or nil
    return type(o) == "table" and (hours or J.worldHours()) < (tonumber(o.untilHours) or 0)
end

-- Someone on one of our short orders whom A-Life 1.5 takes on as a companion (Features/Ownership's companionTaken, on the
-- server once its recruit wrote): our order goes at once, so the two never pull them both ways. ctx.record: as read before.
function F.dropForCompanion(ctx)
    local memory = type(ctx) == "table" and type(ctx.record) == "table" and ctx.record.memory or nil
    if type(memory) ~= "table" or type(memory.jimmyOrder) ~= "table" then return false end
    if not writeOrder(ctx.uid, nil) then return false end
    F.metrics.droppedForCompanion = (F.metrics.droppedForCompanion or 0) + 1
    return true
end
J.on("companionTaken", function(ctx) if J.isAuthority() then pcall(F.dropForCompanion, ctx) end end)

-- Drop orders past their time (server).
function F.expire()
    local actors = ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" then return end
    local hours, done = J.worldHours(), {}
    pcall(actors.each, function(r)
        local o = type(r.memory) == "table" and r.memory.jimmyOrder or nil
        if type(o) == "table" and (hours >= (tonumber(o.untilHours) or 0) or r.lifecycle == "dead") then done[#done + 1] = r.uid end
    end)
    for _, uid in ipairs(done) do writeOrder(uid, nil) end
end

-- ---------------------------------------------------------------- owner: memory -> A-Life order
local function playerByKey(key) return J.playerByKey(key) end

-- For each NPC this machine runs, make A-Life's order match memory.jimmyOrder.
function F.sync(nowMs)
    local decisions, actors = ProjectALife.DecisionLoop, ProjectALife.ActorRegistry
    if decisions == nil or type(decisions.setOrder) ~= "function" or actors == nil then return end
    decisions.orders = type(decisions.orders) == "table" and decisions.orders or {}
    local hours = J.worldHours()
    for _, uid in ipairs(J.aiUids()) do
        local record = actors.read(uid)
        local o = record and type(record.memory) == "table" and record.memory.jimmyOrder or nil
        local want = type(o) == "table" and hours < (tonumber(o.untilHours) or 0) and o or nil
        local have = decisions.orders[uid]
        local mark = F.applied[uid]
        if want ~= nil then
            local stamp = tostring(want.kind) .. ":" .. tostring(want.player) .. ":" .. tostring(want.untilHours)
            local fighting = type(decisions.states) == "table" and type(decisions.states[uid]) == "table" and decisions.states[uid].kind == "combat"
            -- (another order in A-Life's slot - a squad leader's hold - is left to run out: putting ours back over it replays
            -- A-Life's acknowledgement, gesture and voice, each time the leader orders again)
            if (mark ~= stamp or have == nil) and not fighting then   -- setOrder resets their state: never mid-fight (next sync)
                local player = want.kind == "follow" and playerByKey(want.player) or nil
                if want.kind ~= "follow" or player ~= nil then
                    local ok, why = decisions.setOrder(uid, record.generation, { kind = want.kind, player = player, anchor = want.anchor,
                        untilMs = nowMs + math.max(0, (tonumber(want.untilHours) - hours)) * 3600000, source = "player",
                        quiet = want.source == "surrender" or nil })   -- no "stop" gesture over someone's raised hands
                    if ok then
                        F.applied[uid], F.refusedWhy[uid], F.offOrder[uid] = stamp, nil, nil
                        F.metrics.applied = F.metrics.applied + 1
                    elseif F.refusedWhy[uid] ~= tostring(why) then
                        F.refusedWhy[uid] = tostring(why)
                        J.log(string.format("friendlies: A-Life refused %s's %s order (%s)", J.nameOf(record, tostring(uid)), tostring(want.kind), tostring(why)))
                    end
                end
            elseif mark == stamp and type(have) == "table" and have.source == "player" then
                pcall(F.noteOffOrder, uid, record, want, decisions)
                if want.kind == "follow" then pcall(F.keepPace, uid, record, nowMs) end
            end
        elseif mark ~= nil then
            if type(have) == "table" and have.source == "player" then
                decisions.orders[uid] = nil
                if type(decisions.states) == "table" then
                    decisions.states[uid] = { kind = "idle", intent = "order_released", cooldownUntilMs = 0 }
                end
            end
            F.applied[uid], F.offOrder[uid], F.paced[uid], F.ranAt[uid] = nil, nil, nil, nil
            pcall(F.sneakFor, J.shellOf(uid), false, nowMs)
            F.metrics.cleared = F.metrics.cleared + 1
        end
    end
    -- (readings of someone this machine no longer runs, or whose follow ended elsewhere)
    for uid, r in pairs(F.paced) do
        if type(r) ~= "table" or nowMs - (tonumber(r.at) or 0) > F.pace.pacedMs then F.paced[uid] = nil end
    end
end

-- Diagnostics (the fifth Full test: "order: follow, doing: movement/patrol", and a waiting ally that walked 11 tiles; the
-- cause isn't in the logs): an NPC with our order in A-Life's slot but walking for some other reason is logged once per
-- episode, with what it's doing and how far it is from you (follow) or the spot (wait). Fighting isn't counted: it
-- outranks orders. The move watch logs why A-Life turned their walks down.
function F.noteOffOrder(uid, record, want, decisions)
    local state = type(decisions.states) == "table" and decisions.states[uid] or nil
    local intent = type(state) == "table" and state.kind == "movement" and tostring(state.intent) or nil
    if intent == want.kind then intent = nil end
    if intent == F.offOrder[uid] then return end
    F.offOrder[uid] = intent
    if intent == nil then return end
    F.metrics.offOrder = F.metrics.offOrder + 1
    local x, y = J.xy(record.worldPosition)
    local tx, ty = nil, nil
    if want.kind == "follow" then
        local player = playerByKey(want.player)
        local okX, px = J.call(player, "getX")
        local okY, py = J.call(player, "getY")
        if okX and okY then tx, ty = tonumber(px), tonumber(py) end
    elseif type(want.anchor) == "table" then
        tx, ty = tonumber(want.anchor.x), tonumber(want.anchor.y)
    end
    local far = x ~= nil and tx ~= nil and ty ~= nil and string.format("%.1f", math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2)) or "?"
    J.log(string.format("friendlies: %s has our %s order but is doing movement/%s, %s tiles from %s", J.nameOf(record, tostring(uid)),
        tostring(want.kind), intent, far, want.kind == "follow" and "you" or "the spot"))
end

-- ---------------------------------------------------------------- following on A-Life 1.3.14 (AI side)
local function uidOfShell(shell)
    local _, data = J.call(shell, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    return type(uid) == "string" and uid or nil
end

-- Our order as this machine applied it ("follow" / "hold"), or nil.
local function appliedKind(uid)
    local mark = uid and F.applied[uid]
    return type(mark) == "string" and string.match(mark, "^(%a+):") or nil
end

-- A-Life 1.3.14 refuses any walk within 1.5 tiles of the one goal per NPC it last gave up on (Movement.goalRefused: 15 s
-- after a body stood frozen, 60 s after an opening it couldn't get round; begin, ALifeMovement.lua 744). A follower asks
-- for the same spot, 1.8 short of you, every time while you stand still, so once it's refused A-Life's orders module
-- answers nothing (ALifeModuleTravel.lua 36-44) and they go off on their own routine with the order still on. Here:
-- another spot round you at A-Life's gap (followSpots of them, nearest first, the first A-Life hasn't refused: at most
-- three fall inside the refusal). Whether this is what the fifth Full test showed ("order: follow, doing:
-- movement/patrol") isn't known: F.noteOffOrder and the move watch log it. out: A-Life's answer for spot (the one followed).
function F.followSpot(shell, out, spot)
    if type(out) ~= "table" or out.close == true or type(spot) ~= "table" or tonumber(spot.x) == nil then return out end
    local uid = uidOfShell(shell)
    if appliedKind(uid) ~= "follow" then return out end
    local decisions, movement = ProjectALife and ProjectALife.DecisionLoop, ProjectALife and ProjectALife.Movement
    local order = decisions and type(decisions.orders) == "table" and decisions.orders[uid] or nil
    if type(order) ~= "table" or order.kind ~= "follow" or order.source ~= "player"
            or movement == nil or type(movement.goalRefused) ~= "function" then return out end
    local okR, refused = pcall(movement.goalRefused, uid, out)
    if not (okR and refused == true) then return out end
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    if tonumber(sx) == nil or tonumber(sy) == nil then return out end
    local gap = tonumber(decisions.followGap) or 1.8
    local spots = {}
    for i = 1, F.followSpots do
        local a = (i - 1) * 2 * math.pi / F.followSpots
        local c = { x = spot.x + math.cos(a) * gap, y = spot.y + math.sin(a) * gap, z = out.z or spot.z, i = i }
        c.d = (c.x - sx) ^ 2 + (c.y - sy) ^ 2
        spots[#spots + 1] = c
    end
    table.sort(spots, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.i < b.i end)   -- (Kahlua's sort isn't stable)
    for _, c in ipairs(spots) do
        local okC, no = pcall(movement.goalRefused, uid, c)
        if okC and no ~= true then
            F.metrics.rerouted = F.metrics.rerouted + 1
            return { x = c.x, y = c.y, z = c.z }
        end
    end
    return out
end

-- ---------------------------------------------------------------- keeping pace (AI side)
-- The player an NPC is following on our order, as this machine applied it into A-Life's slot, or nil.
function F.leaderOf(uid)
    if appliedKind(uid) ~= "follow" then return nil end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local order = decisions and type(decisions.orders) == "table" and decisions.orders[uid] or nil
    if type(order) ~= "table" or order.kind ~= "follow" or order.source ~= "player" then return nil end
    local player = order.player
    if player == nil or type(player) ~= "userdata" and type(player) ~= "table" then return nil end
    if order.jimmyExact == true or (type(player) == "table" and player.jimmySpot == true) then return nil end   -- (a spot, a patient)
    return player
end

-- How fast the leader is going: velocity (tiles a second) from their position sampled at most every sampleMs, half the
-- old estimate and half the new; standing still over a sample (or a teleport, or a gap of staleMs) reads as stopped at
-- once, so a stop is seen within one sample. Keyed by player; returns vx, vy, speed.
function F.leaderMotion(player, now)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    x, y, now = tonumber(x), tonumber(y), tonumber(now) or J.nowMs()
    if x == nil or y == nil then return 0, 0, 0 end
    local key = J.playerKey(player) or tostring(player)
    local m = F.motion[key]
    if m == nil then
        F.motion[key] = { x = x, y = y, t = now, vx = 0, vy = 0 }
        return 0, 0, 0
    end
    local fl, dt = F.flow, now - m.t
    if dt >= fl.sampleMs then
        local ix, iy = (x - m.x) * 1000 / dt, (y - m.y) * 1000 / dt
        local inst = math.sqrt(ix * ix + iy * iy)
        if dt > fl.staleMs or inst > fl.maxSpeed or inst < fl.movingSpeed / 3 then
            m.vx, m.vy = 0, 0
        else
            m.vx, m.vy = (m.vx + ix) / 2, (m.vy + iy) / 2
        end
        m.x, m.y, m.t = x, y, now
    end
    return m.vx, m.vy, math.sqrt(m.vx * m.vx + m.vy * m.vy)
end

-- How to keep up with the leader, mirroring their gait: pace "run" or "walk", whether to sprint (a burst), the gap in
-- tiles, and whether to sneak. They run while the leader runs or sprints (a sprint burst while the leader sprints more than
-- sprintGap away). While the leader walks, stands or sneaks they walk, unless they've fallen behind: more than
-- catchUpMovingTiles while the leader walks on (an NPC's walk is no faster than a player's, so the gap only grows), more
-- than catchUpTiles while the leader stands or sneaks; then they run to catch up until within walkTiles (uid given: kept
-- across legs while the last catch-up was within carryMs). They sneak while the leader sneaks and they walk (no sneaking
-- at a run, as A-Life's own sneak roll has it). With a uid, the reading is kept in F.paced for the release check.
function F.paceFor(shell, player, uid, now)
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    if tonumber(sx) == nil or tonumber(px) == nil or tonumber(sy) == nil or tonumber(py) == nil then return nil end
    now = tonumber(now) or J.nowMs()
    local gap = math.sqrt((px - sx) ^ 2 + (py - sy) ^ 2)
    local _, running = J.call(player, "isRunning")
    local _, sprinting = J.call(player, "isSprinting")
    local _, sneaking = J.call(player, "isSneaking")
    local _, _, speed = F.leaderMotion(player, now)
    local fast = running == true or sprinting == true
    local catching = false
    if not fast then
        local behind = (sneaking ~= true and speed >= F.flow.movingSpeed) and F.pace.catchUpMovingTiles or F.pace.catchUpTiles
        catching = gap > behind
        if not catching and uid ~= nil and gap > F.pace.walkTiles and now - (tonumber(F.ranAt[uid]) or -1e12) <= F.pace.carryMs then
            catching = true
        end
    end
    if uid ~= nil then F.ranAt[uid] = catching and now or nil end
    local pace = (fast or catching) and "run" or "walk"
    local sneak = sneaking == true and pace == "walk"
    if uid ~= nil then
        local gait = sprinting == true and "sprint" or running == true and "run" or sneaking == true and "sneak" or "walk"
        F.paced[uid] = { at = now, gait = gait, gap = gap, pace = pace, sneak = sneak, catching = catching,
            moving = speed >= F.flow.movingSpeed }
    end
    return pace, sprinting == true and gap > F.pace.sprintGap, gap, sneak
end

-- A follower sneaks while their leader does: A-Life's own request for quiet movement on the body (ProjectALifeSneakWant
-- until ProjectALifeSneakUntilMs, what its companions get while their owner sneaks, regardless of its "seen" block), which
-- its stealth stance reads and its AI fence turns into the crouched walk and quiet steps (ProjectALifeSneakActive) on the
-- machine running them, outside a fight. Ours lasts sneakMs and is renewed each second, marked jimmyFollowSneak with its
-- end; once the leader stands up only a request still ours is taken back (A-Life's own, set since, stays). A-Life drops a
-- sneak whenever a player has them in view, their own leader included: for ours only a hostile in sight ends it
-- (F.noticedWrap), and then none is asked for until A-Life's block from that sighting is over (jimmyFollowSneakSeen).
-- Returns whether they're asked to sneak.
function F.sneakFor(shell, sneak, now)
    local okData, data = J.call(shell, "getModData")
    if not okData or type(data) ~= "table" then return false end
    now = tonumber(now) or J.nowMs()
    if sneak == true and now >= (tonumber(data.jimmyFollowSneakSeen) or 0) then
        data.ProjectALifeSneakWant = true
        data.ProjectALifeSneakUntilMs = now + F.pace.sneakMs
        data.jimmyFollowSneak = data.ProjectALifeSneakUntilMs
        F.metrics.sneaks = (F.metrics.sneaks or 0) + 1
        return true
    end
    if data.jimmyFollowSneak ~= nil then
        if data.ProjectALifeSneakUntilMs == data.jimmyFollowSneak then
            data.ProjectALifeSneakWant = nil
            data.ProjectALifeSneakUntilMs = nil
        end
        data.jimmyFollowSneak = nil
    end
    return false
end

-- Is the sneak request on this body ours, and still running?
function F.ourSneak(data, now)
    return type(data) == "table" and data.jimmyFollowSneak ~= nil and data.ProjectALifeSneakWant == true
        and data.ProjectALifeSneakUntilMs == data.jimmyFollowSneak and (tonumber(now) or J.nowMs()) <= (tonumber(data.jimmyFollowSneak) or 0)
end

-- Caution.noticed for a body sneaking on our request: A-Life's check runs only for a hostile in sight (a threat that isn't
-- a zombie), never for a player merely watching (its playerWatching counts the leader a few tiles off, who always sees
-- them). When it does end ours, the block it sets is kept as ours to honour (jimmyFollowSneakSeen). Returns the original's
-- answer, or false when it was passed over.
function F.noticedWrap(original, actor, shell, threat, kind, now, ...)
    local _, data = J.call(shell, "getModData")
    if not F.ourSneak(data, J.nowMs()) then return original(actor, shell, threat, kind, now, ...) end
    if threat == nil or kind == "zombie" then
        F.metrics.sneakKept = (F.metrics.sneakKept or 0) + 1
        return false
    end
    local out = original(actor, shell, threat, kind, now, ...)
    if data.ProjectALifeSneakWant ~= true then
        data.jimmyFollowSneakSeen = tonumber(data.ProjectALifeSneakBlockUntilMs) or J.nowMs()
        data.jimmyFollowSneak = nil
    end
    return out
end

-- Caution.sneakRoll clears the request before every follow leg (follow isn't one of its sneaking intents): ours, running
-- before the roll, is put back for a follow leg at a walk.
function F.sneakRollWrap(original, actor, shell, intent, options, now, ...)
    local _, data = J.call(shell, "getModData")
    local ours = F.ourSneak(data, J.nowMs())
    local untilMs = ours and data.jimmyFollowSneak or nil
    local out = original(actor, shell, intent, options, now, ...)
    local pace = type(options) == "table" and options.pace or nil
    if ours and intent == "follow" and pace ~= "run" and pace ~= "sprint" and data.ProjectALifeSneakWant ~= true then
        data.ProjectALifeSneakWant, data.ProjectALifeSneakUntilMs, data.jimmyFollowSneak = true, untilMs, untilMs
        return true
    end
    return out
end

local function burst(actor, shell, player, now, gap)
    local gait = ProjectALife and ProjectALife.Gait
    if gait == nil or type(gait.grantBurst) ~= "function" then return false end
    local ok, granted = pcall(gait.grantBurst, actor, shell, player, now, gap, F.pace.sprintGap)
    if ok and granted == true then F.metrics.bursts = F.metrics.bursts + 1 return true end
    return false
end

-- A-Life 1.5's follow legs pass followCatchup (ModuleTravel, TalkOrders' ordered follow): Movement then walks them within
-- 8 tiles of the leg's goal and runs beyond, whatever pace was asked, before its own jog window (Movement.runWindows,
-- which F.holdRun holds open). Where our pace says run, that catch-up rule is dropped so the run stands; where it says
-- walk it stays: A-Life's run past 8 tiles of a goal 1.8 short of the leader is about our catch-up past
-- F.pace.catchUpTiles (10) for a leader standing still; with the leader walking on ours starts sooner (catchUpMovingTiles,
-- 6) and drops it. Nothing to drop on 1.4.6.
function F.dropCatchup(shell)
    local movement = ProjectALife and ProjectALife.Movement
    local catchup = type(movement) == "table" and movement.followCatchup or nil
    if type(catchup) ~= "table" or shell == nil or catchup[shell] == nil then return false end
    catchup[shell] = nil
    F.metrics.catchupDropped = (F.metrics.catchupDropped or 0) + 1
    return true
end

-- Movement.begin for a follower on our order: their pace from the leader's (never lowering a pace A-Life asked for).
function F.beginOptions(actor, shell, options)
    local uid = type(actor) == "table" and actor.uid or nil
    local player = uid and F.leaderOf(uid)
    if player == nil then return options end
    local given = type(options) == "table" and options or {}
    if given.pace ~= nil and given.pace ~= "walk" then return options end
    local pace, sprint, gap = F.paceFor(shell, player, uid, J.nowMs())
    if pace == nil then return options end
    local out = {}
    for k, v in pairs(given) do out[k] = v end
    out.pace = pace
    if pace == "run" then
        F.metrics.ran = F.metrics.ran + 1
        if out.followCatchup == true then out.followCatchup = nil F.metrics.catchupDropped = (F.metrics.catchupDropped or 0) + 1 end
    end
    if sprint then burst(actor, shell, player, J.nowMs(), gap) end
    return out
end

-- Doing what a sneaking follower may sneak through: walking our follow (no pace of A-Life's own: a run, a sprint, a
-- guard) or standing by the leader (the follow's own idle, or ours once close).
F.sneakIntents = { follow = true, follow_close = true }
function F.sneakFollowing(state, data)
    if type(state) ~= "table" or not F.sneakIntents[tostring(state.intent)] then return false end
    if state.kind == "movement" then
        local requested = type(data) == "table" and data.ProjectALifeRequestedPace or nil
        return requested == nil or requested == "walk"
    end
    return state.kind == "idle"
end

-- Each second, for a follow walk already under way: its pace again from the leader's (A-Life keeps the pace it began with).
-- The sneak is renewed only while they're on the follow at a walk, or standing by the leader (F.sneakFollowing).
function F.keepPace(uid, record, now)
    local player = F.leaderOf(uid)
    if player == nil then return false end
    local decisions, movement = ProjectALife.DecisionLoop, ProjectALife.Movement
    local state = type(decisions.states) == "table" and decisions.states[uid] or nil
    local shell = J.shellOf(uid)
    local okData, data = J.call(shell, "getModData")
    if not okData or type(data) ~= "table" then return false end
    local pace, sprint, gap, sneak = F.paceFor(shell, player, uid, now)
    if pace == nil then return false end
    F.sneakFor(shell, sneak and F.sneakFollowing(state, data), now)
    if type(state) ~= "table" or state.kind ~= "movement" or state.intent ~= "follow" then return false end
    if movement == nil or type(movement.refreshPace) ~= "function" then return false end
    if sprint then burst(record, shell, player, now, gap) end
    local requested = data.ProjectALifeRequestedPace
    if requested ~= nil and requested ~= "walk" and requested ~= "run" then return false end   -- (sprint / guard: A-Life's own)
    local dropped = pace == "run" and F.dropCatchup(shell)
    if requested ~= pace or sprint or dropped then
        data.ProjectALifeRequestedPace = pace
        pcall(movement.refreshPace, shell)
    end
    return true
end

-- ---------------------------------------------------------------- keeping moving (AI side)
-- Where to aim a follower while the leader moves: their spot moved on along their heading by what leadMs covers at their
-- speed (at most maxLead tiles), then half and a quarter of that, each only when someone can stand there, so the walk
-- heads where they're going rather than to where they were. A-Life's followTarget puts the walk 1.8 short of the spot
-- it's given, which for a follower behind you is (1.8 - lead) behind you: the follow wrap takes the first of these whose
-- walk still ends minGap or more from you (F.keepsGap), else A-Life's own. spot: where the leader is (orderedTarget's);
-- nil: use it as it is.
function F.aheadSpots(shell, spot, now)
    if type(spot) ~= "table" or tonumber(spot.x) == nil or tonumber(spot.y) == nil then return nil end
    local uid = J.shellUid(shell)
    local player = uid and F.leaderOf(uid)
    if player == nil then return nil end
    local _, sz = J.call(shell, "getZ")
    if math.abs((tonumber(sz) or 0) - (tonumber(spot.z) or tonumber(sz) or 0)) > 0.5 then return nil end   -- (stairs: A-Life's)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    if tonumber(px) == nil or tonumber(py) == nil or math.abs(px - spot.x) > 0.01 or math.abs(py - spot.y) > 0.01 then return nil end
    local vx, vy, speed = F.leaderMotion(player, now)
    if speed < F.flow.movingSpeed then return nil end
    local lead = math.min(speed * F.flow.leadMs / 1000, F.flow.maxLead)
    local out = {}
    for _, part in ipairs({ 1, 0.5, 0.25 }) do
        local x, y = spot.x + vx / speed * lead * part, spot.y + vy / speed * lead * part
        if J.standable(x, y, spot.z) then out[#out + 1] = { x = x, y = y, z = spot.z } end
    end
    return #out > 0 and out or nil
end

-- The furthest of F.aheadSpots, or nil.
function F.aheadSpot(shell, spot, now)
    local spots = F.aheadSpots(shell, spot, now)
    return spots and spots[1] or nil
end

-- Whether a follow walk aimed ahead (followTarget's answer for an ahead spot) keeps its distance from the leader: not
-- "close" (that's for the leader's own spot to say) and minGap or more from where they are. spot: the leader's.
function F.keepsGap(out, spot)
    if type(out) ~= "table" or out.close == true or tonumber(out.x) == nil or tonumber(out.y) == nil then return false end
    return (out.x - spot.x) ^ 2 + (out.y - spot.y) ^ 2 >= F.flow.minGap ^ 2
end

-- What to do with a follow walk under way: "keep", "close" (stop where they are: they're within A-Life's 2.2 of where
-- they should be and the leader has stopped; while the leader moves the walk goes on, so they keep pace) or "retarget" (give the walk its next spot without stopping). here: the NPC; leg: where the walk goes;
-- want: what the follow asks for now (followTarget, with close); moving: the leader moving now; legMoving: moving when
-- the walk was given; sinceMs: since it was given. The leader stopping gets its final spot after stopMs (so they stand
-- short of you, not where you were heading); otherwise at most every retargetMs: when the spot moved shift tiles, or
-- moved at all (endShift) while the walk is nearEnd from its end and the leader still moves.
function F.retargetChoice(here, leg, want, moving, legMoving, sinceMs)
    if type(want) ~= "table" or tonumber(want.x) == nil or tonumber(want.y) == nil then return "keep" end
    if type(leg) ~= "table" or tonumber(leg.x) == nil or tonumber(leg.y) == nil then return "keep" end
    if math.abs((tonumber(want.z) or 0) - (tonumber(leg.z) or tonumber(want.z) or 0)) > 0.5 then return "keep" end   -- (stairs: A-Life's)
    if want.close == true then return moving and "keep" or "close" end
    local fl = F.flow
    local shift = math.sqrt((want.x - leg.x) ^ 2 + (want.y - leg.y) ^ 2)
    if not moving and legMoving and sinceMs >= fl.stopMs and shift >= fl.stopShift then return "retarget" end
    if sinceMs < fl.retargetMs then return "keep" end
    if shift >= fl.shift then return "retarget" end
    local toEnd = type(here) == "table" and tonumber(here.x) ~= nil
        and math.sqrt((leg.x - here.x) ^ 2 + (leg.y - here.y) ^ 2) or math.huge
    if moving and toEnd <= fl.nearEnd and shift >= fl.endShift then return "retarget" end
    return "keep"
end

-- Movement.begin options for a follow leg, as A-Life's startMovement passes them (its movement settings); the pace is
-- left to F.beginOptions.
function F.legOptions()
    local settings = ProjectALife.BehaviorSettings
    local m = type(settings) == "table" and type(settings.movement) == "table" and settings.movement or {}
    return { stallMs = m.stallMs, pathStartupGraceMs = m.pathStartupGraceMs, maximumRepathMs = m.maximumRepathMs,
        maximumConsecutiveStalls = m.maximumConsecutiveStalls, maximumTraversalFailures = m.maximumTraversalFailures,
        timeoutMs = m.patrolTimeoutMs }
end

-- A-Life 1.4's slot for re-aiming a walk under way (DecisionLoop.leaderRetarget, asked each think while one runs; its
-- own serves a squad leader's hold only). For someone on our follow order walking to follow: a stop where they are, or
-- the next leg begun before this one ends. The old walk is settled as done without A-Life's cancel (which stops the body
-- and drops the pace to a walk), so Movement.begin re-aims the path the body is on (its retarget, as a pursuit's repath
-- does) instead of starting one from a standstill. The spot a leg was given is kept (jimmyGoal); while Movement has the
-- body on its way somewhere else for it (a door into a building, a route round a window it may not climb: action.target
-- moves off the goal) or climbing, only a stop close by applies, so its route isn't thrown away. Returns the new
-- decision state, or nil for A-Life's.
function F.flowRetarget(actor, shell, state, now)
    if type(actor) ~= "table" or type(state) ~= "table" or state.kind ~= "movement" or state.intent ~= "follow"
            or state.cautionSkip == true then return nil end   -- (a detour round zombies is Caution's)
    local uid = actor.uid
    local player = F.leaderOf(uid)
    if player == nil then return nil end
    local action = state.action
    if type(action) ~= "table" or action.status ~= "running" or type(action.target) ~= "table" then return nil end
    local decisions, movement, ledger = ProjectALife.DecisionLoop, ProjectALife.Movement, ProjectALife.ActionLedger
    if type(decisions) ~= "table" or type(decisions.followTarget) ~= "function" or type(movement) ~= "table"
            or type(movement.begin) ~= "function" or type(ledger) ~= "table" then return nil end
    local traversal = ProjectALife.ObstacleTraversal
    if type(traversal) == "table" and type(traversal.isBusy) == "function" and traversal.isBusy(shell) == true then return nil end
    now = tonumber(now) or J.nowMs()
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    local t = action.target
    if tonumber(sx) == nil or tonumber(sy) == nil or tonumber(px) == nil or tonumber(py) == nil
            or tonumber(t.x) == nil or tonumber(t.y) == nil then return nil end
    local _, _, speed = F.leaderMotion(player, now)
    local moving = speed >= F.flow.movingSpeed
    if state.jimmyLegMoving == nil then   -- (a leg A-Life began: first look)
        state.jimmyLegMoving, state.jimmyGoal = moving, { x = t.x, y = t.y, z = t.z }
    end
    local goalNow = type(state.jimmyGoal) == "table" and state.jimmyGoal or t
    local routing = (t.x - goalNow.x) ^ 2 + (t.y - goalNow.y) ^ 2 > 0.25
    local want = decisions.followTarget(shell, { x = px, y = py, z = tonumber(pz) or 0 })
    local choice = F.retargetChoice({ x = sx, y = sy }, goalNow, want, moving, state.jimmyLegMoving == true,
        now - (tonumber(state.startedAtMs) or now))
    if routing and choice == "retarget" then return nil end
    if choice == "close" then
        if type(ledger.cancelActor) ~= "function" then return nil end
        ledger.cancelActor(uid, actor.generation, "jimmy_follow_close")
        F.metrics.closeStops = F.metrics.closeStops + 1
        return { kind = "idle", intent = "follow_close", cooldownUntilMs = now + 500 }
    end
    if choice ~= "retarget" or type(ledger.complete) ~= "function" or type(action.operationId) ~= "string" then return nil end
    local goal = { x = want.x, y = want.y, z = tonumber(want.z) or tonumber(pz) or 0 }
    if type(movement.goalRefused) == "function" and movement.goalRefused(uid, goal, now) == true then return nil end
    local homes = ProjectALife.DoorPolicy
    if type(homes) == "table" and type(homes.pathRefusal) == "function" and homes.pathRefusal(actor, shell, goal, "follow") ~= nil then
        return nil
    end
    ledger.complete(action.operationId, "jimmy_follow_retarget")
    local moved = movement.begin(actor, shell, goal, F.legOptions())
    if type(moved) ~= "table" then return nil end   -- (begin stopped them itself; A-Life's next think starts over)
    F.metrics.retargets = F.metrics.retargets + 1
    return { kind = "movement", action = moved, intent = "follow", cooldownUntilMs = 0, startedAtMs = now, jimmyLegMoving = moving,
        jimmyGoal = goal }
end

-- Movement.setPace with "run" for someone on our follow order: A-Life's run is a jog of runActiveMs (850) every runCycleMs
-- (14 s) and a walk between, so its jog window is held open for them (Movement.runWindows: the cycle starts now). Its
-- own reasons to walk all still apply (winded, a hurt leg, sneaking, run switched off).
function F.holdRun(shell, now)
    local uid = J.shellUid(shell)
    if uid == nil or F.leaderOf(uid) == nil then return false end
    local movement = ProjectALife.Movement
    local windows = type(movement) == "table" and movement.runWindows or nil
    if type(windows) ~= "table" then return false end
    now = tonumber(now) or J.nowMs()
    windows[shell] = { cycleStartedAtMs = now }
    if now - (tonumber(F.heldAt[uid]) or -1e12) > 5000 then F.metrics.runHeld = F.metrics.runHeld + 1 end
    F.heldAt[uid] = now
    return true
end

-- ---------------------------------------------------------------- allies defend you (AI side)
-- Would this allied follower treat `target` as hostile on its player's behalf?
function F.defends(source, target)
    local memory = type(source) == "table" and type(source.memory) == "table" and source.memory or nil
    local order = memory and memory.jimmyOrder
    if type(order) ~= "table" or order.kind ~= "follow" or order.ally ~= true then return false end
    if J.worldHours() >= (tonumber(order.untilHours) or 0) then return false end
    local tm = type(target) == "table" and type(target.memory) == "table" and target.memory or {}
    local grudge = type(tm.hostileToPlayerKeys) == "table" and tm.hostileToPlayerKeys[order.player] == true
    if not grudge then
        local player = playerByKey(order.player)
        local relations = ProjectALife and ProjectALife.Relations
        if player == nil or relations == nil or type(relations.hostileToPlayer) ~= "function" then return false end
        local ok, hostile = pcall(relations.hostileToPlayer, target, player)
        if not (ok and hostile == true) then return false end
    end
    local player = playerByKey(order.player)
    local okX, px = J.call(player, "getX")
    local okY, py = J.call(player, "getY")
    local tx, ty = J.xy(target.worldPosition)
    return okX and okY and tx ~= nil and (tx - px) ^ 2 + (ty - py) ^ 2 <= F.defendRadius ^ 2
end

J.feature{
    id = "friendlies", option = "Friendlies_Enabled", default = true,
    diag = function(delta, side)
        if side == "ai" then
            return { friend_orders_applied = delta("friend_orders_applied", F.metrics.applied), friend_rerouted = delta("friend_rerouted", F.metrics.rerouted),
                friend_off_order = delta("friend_off_order", F.metrics.offOrder), friend_ran = delta("friend_ran", F.metrics.ran),
                friend_bursts = delta("friend_bursts", F.metrics.bursts), friend_retargets = delta("friend_retargets", F.metrics.retargets),
                friend_close_stops = delta("friend_close_stops", F.metrics.closeStops), friend_run_held = delta("friend_run_held", F.metrics.runHeld),
                friend_ahead = delta("friend_ahead", F.metrics.ahead) }
        end
        return { friend_orders = delta("friend_orders", F.metrics.ordered), friend_refused = delta("friend_refused", F.metrics.refused) }
    end,
    install = function()
        J.wrap("friendlies", "ProjectALife.Relations", "status", function(original)
            return function(source, target, ...)
                local stance = original(source, target, ...)
                if stance ~= "hostile" and enabled() and type(target) == "table" and target.uid ~= nil then
                    local ok, defends = pcall(F.defends, source, target)
                    if ok and defends then return "hostile" end
                end
                return stance
            end
        end)
        J.wrap("friendlies", "ProjectALife.Movement", "begin", function(original)
            return function(actor, shell, target, options, ...)
                if enabled() then
                    local ok, paced = pcall(F.beginOptions, actor, shell, options)
                    if ok then options = paced end
                end
                return original(actor, shell, target, options, ...)
            end
        end)
        J.wrap("friendlies", "ProjectALife.DecisionLoop", "followTarget", function(original)
            return function(shell, spot, ...)
                if not enabled() then return original(shell, spot, ...) end
                local out, used
                local okA, aheads = pcall(F.aheadSpots, shell, spot)
                if okA and type(aheads) == "table" then
                    for _, ahead in ipairs(aheads) do
                        local candidate = original(shell, ahead, ...)
                        if F.keepsGap(candidate, spot) then out, used = candidate, ahead break end
                    end
                end
                if out == nil then
                    out, used = original(shell, spot, ...), spot
                else
                    F.metrics.ahead = F.metrics.ahead + 1
                end
                local ok, better = pcall(F.followSpot, shell, out, used)
                if ok and better ~= nil then return better end
                return out
            end
        end)
        -- (a follower sneaking on our request: A-Life's "seen" check and its leg-start sneak roll leave ours standing; its
        -- Caution is server Lua, there wherever the AI runs once a world starts, so only where it is)
        if J.resolve("ProjectALife.Caution.noticed") ~= nil then
            J.wrap("friendlies", "ProjectALife.Caution", "noticed", function(original)
                return function(...)
                    if not enabled() then return original(...) end
                    return F.noticedWrap(original, ...)
                end
            end)
        end
        if J.resolve("ProjectALife.Caution.sneakRoll") ~= nil then
            J.wrap("friendlies", "ProjectALife.Caution", "sneakRoll", function(original)
                return function(...)
                    if not enabled() then return original(...) end
                    return F.sneakRollWrap(original, ...)
                end
            end)
        end
        J.wrap("friendlies", "ProjectALife.Movement", "setPace", function(original)
            return function(shell, pace, ...)
                if pace == "run" and enabled() then pcall(F.holdRun, shell) end
                return original(shell, pace, ...)
            end
        end)
        -- (A-Life's follow slot: our flow keeps them moving instead of its stop-and-go)
        J.wrap("friendlies", "ProjectALife.DecisionLoop", "leaderRetarget", function(original)
            return function(actor, shell, state, now, ...)
                if enabled() then
                    local ok, moved = pcall(F.flowRetarget, actor, shell, state, now)
                    if ok and moved ~= nil then return moved end
                end
                return original(actor, shell, state, now, ...)
            end
        end)
        J.talkAnswer("friendlies_alife_orders", 8, function(ctx)
            local memory = type(ctx.record) == "table" and ctx.record.memory or nil
            if enabled() and J.isAuthority() and J.isAlifeOrder(ctx.intent) and F.heldByUs(memory) then
                F.metrics.alifeOrdersRefused = (F.metrics.alifeOrdersRefused or 0) + 1
                return J.refuseAlifeOrder(ctx)
            end
            return nil
        end)
        J.on("talking", function(ctx)
            if not enabled() or not J.isAuthority() or ctx.record == nil then return end
            local kind = F.intents[ctx.intent]
            if kind == nil then return end
            local done, why = F.order(ctx.player, ctx.record, kind)
            if not done and F.refusals[why] then say(ctx.player, F.refusals[why]) end
        end)
        -- "Maybe we can work together?" -> yes: they come along (if they like you enough).
        J.wrap("friendlies", "ProjectALife.Talk", "accept", function(original)
            return function(record, player, ask, now, ...)
                local result = original(record, player, ask, now, ...)
                if enabled() and J.isAuthority() and (ask == "JOIN_GROUP" or ask == "WALK_TOGETHER") then
                    local ok, err = pcall(F.order, player, record, "follow")
                    if not ok then J.log("friendlies join failed: " .. tostring(err)) end
                end
                return result
            end
        end)
    end,
}

if Events ~= nil then
    if Events.OnTick then
        Events.OnTick.Add(function()
            local now = J.nowMs()
            if now < F.nextSyncMs or not enabled() then return end
            F.nextSyncMs = now + F.syncMs
            local ok, err = pcall(F.sync, now)
            if not ok then J.log("friendlies sync failed: " .. tostring(err)) end
        end)
    end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function()
            if enabled() and J.isAuthority() then pcall(F.expire) end
        end)
    end
end

return F
