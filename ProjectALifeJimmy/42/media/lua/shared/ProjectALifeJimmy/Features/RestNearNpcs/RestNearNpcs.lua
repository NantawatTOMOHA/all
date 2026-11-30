-- Resting near NPCs: friendly NPCs no longer stop you sleeping, fast-forwarding or foraging.
-- To the engine an A-Life NPC is a zombie (its shell is an IsoZombie), so the game's own "is it safe?" counters
-- (Stats.getNumVisibleZombies / getNumChasingZombies / getNumVeryCloseZombies, counted in IsoPlayer.updateLOS) go up
-- for a resident walking past just as for a zombie: "Not safe to sleep here", fast-forward dropped to normal speed,
-- search mode switched off, panic for every NPC that comes into view, and the jump-scare sound for one that turns up
-- right beside you.
-- This file is the part every machine shares: who may still stop you (R.verdict), panic at a friendly face put back
-- (R.panicStep: where the game works panic out, which is single player and, in multiplayer, the server), and followers
-- giving a player who is sitting, resting or asleep some room (the game stands a seated player up when a "zombie" steps
-- onto a tile next to theirs). The hooks into the game's own menus and speed, and the jump-scare sound, are
-- client/.../RestNearNpcs/Client.lua.
-- On a dedicated server only the panic pass runs (OnTick, each online player): nobody rests there and no NPC's AI runs there.
-- Sandbox RestNearNpcs_Enabled. Every number is in docs/tuning.md ("Resting near NPCs").

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local R = J.RestNearNpcs or {}
J.RestNearNpcs = R

R.zombieTiles = 8      -- a zombie in view this near still stops you (any floor)
R.hostileTiles = 20    -- so does a hostile NPC this near, seen or not (your floor, one up or one down)
R.nearTiles = 8        -- nothing changes unless a harmless NPC is this near
R.cacheMs = 250        -- a verdict is kept this long (real time)
R.trustMult = 5        -- ... and, when the game has just dropped the speed, that long at 5x; less in proportion when faster
R.trustFloorMs = 100   -- ... but never less than this (each look while the speed is held is a look round; 40x was every frame)
R.chaseTrustMs = 100   -- ... and with anything counted after the player, no longer than this (a look is a cell walk then)
R.idMs = 2000          -- which zombie bodies are NPCs is kept this long (the game reuses zombie objects)
R.spaceGap = 3.0       -- a follower coming up to a player at rest walks to this far from them
R.spaceOut = 3.7       -- ... and one standing too near steps out to this far (A-Life ends a walk up to 0.8 short: 2.9 at
                       -- least, and past 2.83 tiles no spot is on a tile next to theirs)
R.spaceHold = 4.0      -- ... and stays put within this (3.0 + 0.8, and a little)
R.spaceSpots = 8       -- spots round the player tried when the straight one can't be stood on
R.sightTiles = 8       -- panic: who the player has in view is sorted (harmless NPC or not) within this
R.countTiles = 7       -- ... the game's count of zombies in view takes in a body within this (its own number)
R.bumpTiles = 4        -- ... and adds two for one first seen within this (its own too) ...
R.bumpWideTiles = 7    -- ... or within this, with more than R.bumpCrowd in the count
R.bumpCrowd = 4
R.spotMax = 60         -- ... with more than this many in view nothing is sorted, and no panic is put back
R.sweepMs = 60000      -- a server forgets a player it hasn't looked at for this long (they left)
R.whoMax = 3           -- a verdict names at most this many of the NPCs that block (Status panel, self-test)
R.metrics = R.metrics or { sleeps = 0, menus = 0, radials = 0, speedKept = 0, panic = 0, forage = 0, room = 0, noWindow = 0, errors = 0 }
R.metrics.scares = R.metrics.scares or 0
R.cache = {}           -- player -> the last verdict
R.lastBlock = {}       -- player -> { at, why, reasons, who }: the last verdict that wasn't calm because something blocked
R.ids = { at = 0, map = {} }
R.seen = {}            -- player -> { panic, visible, at, harmless, others }: what they had in view at the last look (R.panicStep)
R.sweptAt = 0

function R.on() return J.enabled("rest_near_npcs") end

-- ---------------------------------------------------------------- who is who
-- The uid a live NPC's shell carries, as A-Life itself tells one (its AutoAll adapter, its Perception): the uid in the
-- mod data of a body it owns (ProjectALifeOwned / ProjectALifeActor), else the ALifeUID variable (a replica another MP
-- client runs carries only that). Never a dead NPC's body, nor anything that body gets up as: A-Life marks those
-- (ProjectALifeCorpseOf, the ALifeActor variable "false") and they must count as zombies.
function R.identify(zombie)
    local _, data = J.call(zombie, "getModData")
    if type(data) == "table" then
        if data.ProjectALifeCorpseOf ~= nil then return nil end
        local uid = data.ProjectALifeUID
        if type(uid) == "string" and uid ~= "" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true) then return uid end
    end
    local _, actor = J.call(zombie, "GetVariable", "ALifeActor")
    if tostring(actor) == "false" then return nil end
    local _, uid = J.call(zombie, "GetVariable", "ALifeUID")
    if type(uid) == "string" and uid ~= "" then return uid end
    return nil
end

-- The uid of the NPC this zombie body is, or nil for a real zombie. Kept per body for R.idMs.
function R.uidOf(zombie, now)
    now = now or J.nowMs()
    if now - R.ids.at > R.idMs or now < R.ids.at then R.ids = { at = now, map = {} } end
    local known = R.ids.map[zombie]
    if known == nil then
        known = R.identify(zombie) or false
        R.ids.map[zombie] = known
    end
    return known or nil
end

-- Is this body the NPC's own, as far as this machine knows? Not when A-Life has that NPC in another body here (its
-- Watchdog binding, or the one this MP client runs): then this one is a leftover.
local function ownBody(uid, zombie)
    local alife = ProjectALife
    local watchdog, executor = alife and alife.Watchdog, alife and alife.Executor
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    if type(binding) == "table" and binding.shell ~= nil and binding.shell ~= zombie then return false end
    local entry = executor and type(executor.executed) == "table" and executor.executed[uid] or nil
    if type(entry) == "table" and entry.shell ~= nil and entry.shell ~= zombie then return false end
    return true
end

-- An NPC's record as this machine has it: the mirror the server sends an MP client, else A-Life's registry (peek: no copy).
function R.recordOf(uid)
    local alife = ProjectALife
    local executor, registry = alife and alife.Executor, alife and alife.ActorRegistry
    local mirror = executor and type(executor.mirror) == "table" and type(executor.mirror.records) == "table" and executor.mirror.records or nil
    local record = mirror and mirror[uid] or nil
    if record == nil and registry ~= nil then
        if type(registry.peek) == "function" then
            local ok, r = pcall(registry.peek, uid)
            if ok then record = r end
        end
        if record == nil and type(registry.read) == "function" then
            local ok, r = pcall(registry.read, uid)
            if ok then record = r end
        end
    end
    return type(record) == "table" and record or nil
end

-- Hostile to this player? A-Life's own answers (what the hover tags show: a red skull blocks), and for a record with
-- no faction id our own fields only: asking A-Life about one dumps errors (its Reputation takes it for a shell; see
-- NpcSafety's askable). Can't tell: yes.
function R.hostile(record, player, key)
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(record.factionId) ~= "string" or record.factionId == "" then
        if memory.hostileOverride == true then return true end
        return key ~= nil and type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true
    end
    local relations = ProjectALife and ProjectALife.Relations
    if type(relations) ~= "table" or type(relations.hostileToPlayer) ~= "function" then return true end
    local ok, hostile = pcall(relations.hostileToPlayer, record, player)
    if not ok or hostile == true then return true end
    if type(relations.playerStance) == "function" then
        local okS, stance = pcall(relations.playerStance, record, player)
        if not okS or stance == "hostile" then return true end
    end
    return false
end

-- Does A-Life's record say this NPC is after this player (A-Life key)? Fighting them, holding them up, or hostile to them.
-- Its body's own target says nothing by itself: a shell's zombie AI keeps picking up the nearest player for a moment, and
-- A-Life clears it again, so a calm neighbour's body is "after you" now and then (fast-forward kept dropping beside one).
function R.recordAfter(record, player, key)
    local memory = type(record.memory) == "table" and record.memory or {}
    if record.activity == "combat" and memory.combatTargetKind == "player" and key ~= nil and memory.combatTargetPlayerKey == key then return true end
    if type(memory.robbery) == "table" and key ~= nil and memory.robbery.playerKey == key then return true end
    return R.hostile(record, player, key)
end

-- ---------------------------------------------------------------- the verdict
-- What one zombie body means for a player at (at.x, at.y, at.z) with A-Life key at.key and player index at.index:
--   a reason it still stops them resting ("zombie", "zombie_target", "npc_target", "npc_fighting", "robbery", "hostile",
--   "unknown"), or nil; for a harmless NPC, how far off they are; the NPC's uid (blocking or not); and stray = true for a
--   harmless NPC whose body is after them all the same (the game counts that body as chasing them: R.scanQuick).
-- A real zombie (or a body that was an NPC's): in view within R.zombieTiles, or coming for them from anywhere.
-- An NPC: attacking them from anywhere: A-Life's combat fields naming them, or its body's target when A-Life's record
-- agrees (R.recordAfter; a body after them with no record here: can't tell, it blocks); within
-- R.hostileTiles on their floor or the next (or in view within R.zombieTiles on any floor): hostile, holding them up
-- (A-Life answers "not hostile" during a robbery), or unknown (a uid with no record: as A-Life's own AutoAll adapter
-- treats one).
function R.blocker(zombie, player, at, now)
    local _, zx = J.call(zombie, "getX")
    local _, zy = J.call(zombie, "getY")
    zx, zy = tonumber(zx), tonumber(zy)
    if zx == nil or zy == nil then return nil end
    local d2 = (zx - at.x) ^ 2 + (zy - at.y) ^ 2
    local uid = R.uidOf(zombie, now)
    local record = uid ~= nil and R.recordOf(uid) or nil
    -- a body whose NPC A-Life has put away or dead, or has in another body: a zombie, whatever it's stamped
    if uid ~= nil and ((record ~= nil and record.lifecycle ~= nil and record.lifecycle ~= "active" and record.lifecycle ~= "spawning")
            or not ownBody(uid, zombie)) then
        uid, record = nil, nil
    end
    local _, target = J.call(zombie, "getTarget")
    local after = target ~= nil and target == player
    if after and (uid == nil or record == nil or R.recordAfter(record, player, at.key)) then return uid and "npc_target" or "zombie_target", nil, uid end
    local seen = false
    if d2 <= R.zombieTiles * R.zombieTiles then
        local _, alpha = J.call(zombie, "getTargetAlpha", at.index)
        seen = (tonumber(alpha) or 0) > 0
    end
    if uid == nil then return seen and "zombie" or nil end
    local near = seen
    if not near and d2 <= R.hostileTiles * R.hostileTiles then
        local _, zz = J.call(zombie, "getZ")
        near = math.abs(J.floorOf(zz) - at.floor) <= 1
    end
    if record == nil then return near and "unknown" or nil, nil, uid end
    local memory = type(record.memory) == "table" and record.memory or {}
    if record.activity == "combat" and memory.combatTargetKind == "player" and at.key ~= nil and memory.combatTargetPlayerKey == at.key then
        return "npc_fighting", nil, uid
    end
    if near then
        if type(memory.robbery) == "table" and at.key ~= nil and memory.robbery.playerKey == at.key then return "robbery", nil, uid end
        if R.hostile(record, player, at.key) then return "hostile", nil, uid end
    end
    return nil, math.sqrt(d2), uid, after
end

-- The game's own counters for this player, as the game reads them: zombies in view, very close ones, ones after them.
function R.counters(player)
    local _, stats = J.call(player, "getStats")
    local _, visible = J.call(stats, "getNumVisibleZombies")
    local _, close = J.call(stats, "getNumVeryCloseZombies")
    local _, chasing = J.call(stats, "getNumChasingZombies")
    return tonumber(visible) or 0, tonumber(close) or 0, tonumber(chasing) or 0
end

-- Would the game's "is it safe?" checks say no right now?
function R.raised(player)
    local visible, close, chasing = R.counters(player)
    return visible > 0 or close > 0 or chasing > 0
end

-- Not dead, and not a corpse being dragged (the game's own counts skip those).
local function alive(zombie)
    local _, dead = J.call(zombie, "isDead")
    if dead == true then return false end
    local _, corpse = J.call(zombie, "isReanimatedForGrappleOnly")
    return corpse ~= true
end

R.alive = alive

-- What this body is to a player wherever it stands: nil for a harmless NPC (known to A-Life, alive, in its own body, not
-- after them, not fighting them, not holding them up, not hostile to them), else why not: R.blocker's reasons, with no
-- distances ("zombie" for a real one or a body that was an NPC's, "unknown" for a uid with no record here). fresh: a
-- body the kept identities call a zombie is asked again (a shell A-Life has only just stamped).
function R.threat(zombie, player, key, now, fresh)
    local uid = R.uidOf(zombie, now)
    if uid == nil and fresh then
        uid = R.identify(zombie)
        if uid ~= nil then R.ids.map[zombie] = uid end
    end
    local record = uid ~= nil and R.recordOf(uid) or nil
    if uid ~= nil and ((record ~= nil and record.lifecycle ~= nil and record.lifecycle ~= "active" and record.lifecycle ~= "spawning")
            or not ownBody(uid, zombie)) then
        uid, record = nil, nil
    end
    local _, target = J.call(zombie, "getTarget")
    if target ~= nil and target == player and (uid == nil or record == nil or R.recordAfter(record, player, key)) then
        return uid and "npc_target" or "zombie_target"
    end
    if uid == nil then return "zombie" end
    if record == nil then return "unknown" end
    local memory = type(record.memory) == "table" and record.memory or {}
    if record.activity == "combat" and memory.combatTargetKind == "player" and key ~= nil and memory.combatTargetPlayerKey == key then
        return "npc_fighting"
    end
    if type(memory.robbery) == "table" and key ~= nil and memory.robbery.playerKey == key then return "robbery" end
    if R.hostile(record, player, key) then return "hostile" end
    return nil
end

-- Which body that is, for a player to report: the NPC's name (nil for a zombie; as this player may see it, J.shownName)
-- and how far off it is, in tiles.
local function nameFor(uid, player)
    local record = R.recordOf(uid)
    if player ~= nil and record ~= nil then return (J.shownName(record, player, uid)) end
    return J.nameOf(record, uid)
end
function R.bodyOf(zombie, uid, at, player)
    local _, zx = J.call(zombie, "getX")
    local _, zy = J.call(zombie, "getY")
    zx, zy = tonumber(zx), tonumber(zy)
    local tiles = (zx ~= nil and zy ~= nil) and math.sqrt((zx - at.x) ^ 2 + (zy - at.y) ^ 2) or nil
    return { name = uid ~= nil and nameFor(uid, player) or nil, uid = uid, tiles = tiles }
end

-- One body's answer, added to the verdict v: true when it blocks (and the look may stop there). An NPC that blocks is
-- named in v.who (up to R.whoMax, for the Status panel and the self-test), and the first body that blocks, zombie or
-- NPC, is v.by (R.bodyOf, with its reason); a harmless one whose body is after the player anyway adds one to v.stray.
local function tally(v, zombie, player, at, now)
    local reason, distance, uid, stray = R.blocker(zombie, player, at, now)
    -- (asked last, and only of a body that would count: most of a cell's zombies are far off and after nobody)
    if (reason == nil and distance == nil) or not alive(zombie) then return false end
    if reason ~= nil then
        v.blockers = v.blockers + 1
        v.reasons[reason] = (v.reasons[reason] or 0) + 1
        v.why = v.why or reason
        if uid ~= nil and #v.who < R.whoMax then v.who[#v.who + 1] = { name = nameFor(uid, player), reason = reason } end
        if v.by == nil then
            v.by = R.bodyOf(zombie, uid, at, player)
            v.by.reason = reason
        end
        return true
    end
    if stray then v.stray = v.stray + 1 end
    if v.nearest == nil or distance < v.nearest then v.nearest = distance end
    if distance <= R.nearTiles then v.shells = v.shells + 1 end
    return false
end

-- The game's own list of who this player saw in its last look round (IsoPlayer.getSpottedList), or nil when it can't be read.
function R.spotted(player)
    local _, list = J.call(player, "getSpottedList")
    local _, size = J.call(list, "size")
    size = tonumber(size)
    if size == nil then return nil end
    return list, size
end

-- Can this machine use the game's own counts instead of walking the cell? Single player (and a host): the counters
-- are worked out here, every frame, by the game itself. An MP client's zombies are run elsewhere, so it walks the cell.
function R.quickLook()
    return not J.isMultiplayerClient()
end

-- Look at every zombie body loaded here (the old way, and an MP client's): full: count them all (the self-test); else
-- stop at the first that blocks.
function R.scanCell(player, at, now, full, v)
    local okCell, cell = false, nil
    if type(getCell) == "function" then okCell, cell = pcall(getCell) end
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, zombie = J.call(list, "get", i)
        if zombie ~= nil and tally(v, zombie, player, at, now) and not full then break end
    end
    return v
end

-- The same answer from what the game already knows, never a walk over the cell's zombies (single player, R.quickLook):
--   A-Life's NPC bodies (J.npcShells): each one's answer, as in the walk;
--   zombies in view: who the game's last look round saw (R.spotted), each one's answer, as in the walk;
--   anything after the player, from anywhere: the game's own count (Stats.getNumChasingZombies: every zombie body whose
--     target is this player adds one in its postupdate, any distance; read from the 42.21 classes) above 0 means the
--     walk (returns nil), which reads every body's target now.
-- A body only a walk would find is a zombie out of view and after nobody, which never blocks. The list can't be read:
-- the walk too. The count can't block by itself, nor be weighed against the harmless NPCs whose body is after the
-- player (v.stray): it is a frame or two old (updateLOS hands out the last frame's adds, and resets them after
-- OnPlayerUpdate), the targets are read now. A shell's zombie AI picks up the nearest player for a moment and A-Life
-- clears it again, so a calm NPC's body is counted after the player for a frame it is no longer after them in; that
-- blocked ("chased") and fast-forward beside a calm NPC dropped for good, or was never kept. The other way, an NPC
-- that picked the player up this frame isn't counted yet and would cancel out a real zombie after them out of view.
function R.scanQuick(player, at, now, v)
    local list, size = R.spotted(player)
    if list == nil then return nil end
    local done = {}
    for _, entry in ipairs(J.npcShells(now)) do
        done[entry.shell] = true
        if tally(v, entry.shell, player, at, now) then return v end
    end
    for i = 0, size - 1 do
        local _, body = J.call(list, "get", i)
        if body ~= nil and body ~= player and not done[body] and J.isa(body, "IsoZombie") then
            done[body] = true
            if tally(v, body, player, at, now) then return v end
        end
    end
    -- (with no harmless NPC near the look is "not calm" whatever is after the player: no walk for nothing)
    local _, _, chasing = R.counters(player)
    if chasing > 0 and v.nearest ~= nil then return nil end
    return v
end

local function blank() return { calm = false, shells = 0, blockers = 0, reasons = {}, who = {}, stray = 0 } end

-- Look round this player. full: walk every zombie body loaded here and count them all (the self-test); else stop at the
-- first that blocks, from the game's own counts where this machine has them (R.scanQuick).
function R.scan(player, now, full)
    local v = blank()
    local okX, px = J.call(player, "getX")
    local okY, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    local _, index = J.call(player, "getPlayerNum")
    if not (okX and okY) or tonumber(px) == nil or tonumber(py) == nil then v.why = "no_position" return v end
    local at = { x = px, y = py, z = pz, floor = J.floorOf(pz), key = J.playerKey(player), index = tonumber(index) or 0 }
    local quick = not full and R.quickLook() and R.scanQuick(player, at, now, v) or nil
    if quick == nil then
        v = blank()   -- (what a quick look left half done is looked at again)
        R.scanCell(player, at, now, full, v)
    end
    v.calm = v.blockers == 0 and v.shells > 0
    if not v.calm and v.why == nil then v.why = "no_npc" end
    return v
end

-- May this player rest as if nobody were about? { calm, shells (harmless NPCs within R.nearTiles), nearest (the nearest
-- harmless NPC, tiles), blockers, why, reasons, at, visible, close }. calm: at least one harmless NPC near and nothing
-- that blocks; with no NPC near the game's own checks stand. Kept for R.cacheMs per player; fresh = true looks again.
-- A scan that fails is "not calm" (the game's own checks stand). A look that blocks is kept as the player's last block
-- (R.lastBlock, the Status panel's "last held back") unless it's a full count: those are the panel's and the self-test's
-- own looks, not what stopped the player resting.
function R.verdict(player, fresh, full)
    local now = J.nowMs()
    local kept = R.cache[player]
    if kept ~= nil and not fresh and not full and now >= kept.at and now - kept.at < R.cacheMs then return kept end
    local ok, v = pcall(R.scan, player, now, full)
    if not ok or type(v) ~= "table" then
        R.metrics.errors = R.metrics.errors + 1
        if R.metrics.errors <= 3 then J.log("rest near npcs: the look round failed: " .. tostring(v)) end
        v = { calm = false, shells = 0, blockers = 1, reasons = { error = 1 }, who = {}, stray = 0, why = "error" }
    end
    if v.blockers > 0 and not full then R.lastBlock[player] = { at = now, why = v.why, reasons = v.reasons, who = v.who, by = v.by } end
    v.at = now
    v.visible, v.close, v.chasing = R.counters(player)
    local _, spotted = R.spotted(player)
    v.spotted = spotted
    R.cache[player] = v
    return v
end

-- How long a kept "calm" may stand in for a look while the speed is being put back at this multiplier: R.cacheMs at 5x
-- or slower, less in proportion above it, never under R.trustFloorMs (20x and 40x: 100 ms). What comes into view in
-- between changes the game's list of who the player sees (R.current), which is a look at once; the age is for what
-- that list misses.
function R.trustMs(mult)
    mult = tonumber(mult) or 1
    if mult <= R.trustMult then return R.cacheMs end
    return math.max(R.trustFloorMs, R.cacheMs * R.trustMult / mult)
end

-- The verdict for a moment that can't wait for the cache (the game has just dropped the speed; mult: the multiplier
-- about to be put back): the kept one while it says calm, is young for that speed (R.trustMs) and the game's counters
-- (in view, very close, after the player) are no higher than when it was made (a calm look with anything after the
-- player read every body's target: R.scanQuick), and the game's list of who
-- they see holds as many as it did; a counter that went up, or a list that changed, means something new came into view
-- (a zombie at a window is in that list though in no counter: another room, past 3 tiles), and is looked at now. A
-- kept "not calm" is never trusted here: the drop itself says someone is near now, and a look that still says no ends
-- there (the player's wish for speed is dropped on the next update).
function R.current(player, mult)
    local now = J.nowMs()
    local kept = R.cache[player]
    if kept ~= nil and kept.calm and now >= kept.at and now - kept.at < R.trustMs(mult) then
        local visible, close, chasing = R.counters(player)
        -- (anything counted after the player: a look older than R.chaseTrustMs isn't trusted, so a new chaser swapped in
        -- for one that let go, the count unchanged, is found within that; a count that went up is looked at below, at once)
        if chasing > 0 and now - kept.at > R.chaseTrustMs then return R.verdict(player, true) end
        local _, spotted = R.spotted(player)
        if visible <= (kept.visible or 0) and close <= (kept.close or 0) and chasing <= (kept.chasing or 0) and spotted == kept.spotted then return kept end
    end
    return R.verdict(player, true)
end

-- Every reason a verdict can give, for its words (IGUI_ALJ_RestNear_Why_<reason>).
R.reasonKeys = { "zombie", "zombie_target", "npc_target", "npc_fighting", "robbery", "hostile", "unknown", "error", "no_position" }

-- One reason in words: what it means to a player, else the reason as it is.
function R.reasonText(reason)
    for _, known in ipairs(R.reasonKeys) do
        if known == reason then return J.t("IGUI_ALJ_RestNear_Why_" .. reason) end
    end
    return tostring(reason)
end

-- A body (R.bodyOf) in words: the NPC's name, else "a zombie", and how far off.
function R.bodyText(by)
    if type(by) ~= "table" then return "" end
    local name = by.name ~= nil and tostring(by.name) or J.t("IGUI_ALJ_RestNear_AZombie")
    return J.t("IGUI_ALJ_RestNear_Body", name, by.tiles ~= nil and string.format("%.1f", by.tiles) or "?")
end

-- What blocks in a verdict, in words a player can report: each reason with its id, how many and what it means, sorted by
-- id ("hostile 1 (...), zombie 2 (...)"), then the NPCs named ("Bob: npc_target"), then the first body that blocked
-- (v.by: who and how far). Empty when nothing blocks.
function R.reasonsText(v)
    local ids = {}
    for reason in pairs(type(v) == "table" and type(v.reasons) == "table" and v.reasons or {}) do ids[#ids + 1] = reason end
    table.sort(ids)
    local parts = {}
    for i, reason in ipairs(ids) do parts[i] = string.format("%s %d (%s)", reason, v.reasons[reason], R.reasonText(reason)) end
    local text = table.concat(parts, ", ")
    local names = {}
    for i, w in ipairs(type(v) == "table" and type(v.who) == "table" and v.who or {}) do names[i] = tostring(w.name) .. ": " .. tostring(w.reason) end
    if #names > 0 then text = text .. "; " .. J.t("IGUI_ALJ_RestNear_Who", table.concat(names, ", ")) end
    if type(v) == "table" and type(v.by) == "table" then text = text .. "; " .. J.t("IGUI_ALJ_RestNear_First", R.bodyText(v.by)) end
    return text
end

-- The verdict in words, counting everything (the self-test and the Full test, for the log). Also returns it.
function R.describe(player)
    local v = R.verdict(player, true, true)
    local blocking = R.reasonsText(v)
    local visible, close, chasing = R.counters(player)
    return string.format("%s; %d harmless NPC(s) within %d tiles%s%s; the game's own counters: %d in view, %d very close, %d after you",
        v.calm and "calm" or ("not calm (" .. tostring(v.why) .. ")"), v.shells, R.nearTiles,
        blocking ~= "" and ("; blocking: " .. blocking) or "", (v.stray or 0) > 0 and ("; " .. v.stray .. " harmless NPC(s) whose body is after you, let off") or "",
        visible, close, chasing), v
end

-- The Status panel's lines for this player: what the look round says now (full count), and the last time something held
-- them back (before this look), with how long ago, so a player can report what stopped them.
function R.statusLines(player)
    local lines = {}
    local last = R.lastBlock[player]
    local v = R.verdict(player, true, true)
    if v.calm then
        lines[1] = J.t("IGUI_ALJ_RestNear_NowCalm", v.shells, R.nearTiles)
    elseif v.blockers > 0 then
        lines[1] = J.t("IGUI_ALJ_RestNear_NowBlocked", R.reasonsText(v))
    else
        lines[1] = J.t("IGUI_ALJ_RestNear_NowNoNpc", R.nearTiles)
    end
    if last ~= nil then
        local ago = math.max(0, math.floor((J.nowMs() - last.at) / 1000 + 0.5))
        lines[2] = J.t("IGUI_ALJ_RestNear_LastBlocked", ago, R.reasonsText(last))
    end
    return lines
end

-- ---------------------------------------------------------------- panic at a friendly face
-- The game raises panic for a sighting in one place: BodyDamage.UpdatePanicState adds panic for every point the count
-- of zombies in view (Stats.numVisibleZombies) rose since the last update. IsoPlayer.updateLOS makes that count: one
-- for each zombie body the player sees within 7 tiles in their own room (not from a floor more than one below), and two
-- more for one first seen within 4 tiles on their floor (7 with more than 4 in view). Everybody seen in that look is in
-- the player's spotted list (IsoPlayer.getSpottedList: rebuilt by each updateLOS, on a server too), so who is new can
-- be told from it.

-- Sort who this player has in view within R.sightTiles into harmless NPCs (body -> how far) and everybody else
-- (body -> true), into the table given (with the time), and note for each what the game's count makes of them:
-- counted (within R.countTiles in the player's room, not from a floor more than one below, not playing dead) and, for
-- a harmless NPC, close (within the first-sighting reach on the player's floor: R.bumpTiles, or R.bumpWideTiles with
-- more than R.bumpCrowd in the count, into.visible). Can't be read, or more than R.spotMax in view: no sets (nothing
-- is put back from an unknown).
function R.look(player, into, now)
    into.at, into.harmless, into.others, into.counted, into.close = now, nil, nil, nil, nil
    local _, list = J.call(player, "getSpottedList")
    local _, size = J.call(list, "size")
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    size, px, py, pz = tonumber(size), tonumber(px), tonumber(py), tonumber(pz) or 0
    if size == nil or px == nil or py == nil or size > R.spotMax then return false end
    local harmless, others, counted, close = {}, {}, {}, {}
    local key, asked, room, roomRead = nil, false, nil, false
    local reach, count = R.sightTiles * R.sightTiles, R.countTiles * R.countTiles
    local bump = (tonumber(into.visible) or 0) > R.bumpCrowd and R.bumpWideTiles or R.bumpTiles
    for i = 0, size - 1 do
        local _, body = J.call(list, "get", i)
        if body ~= nil and body ~= player and J.isa(body, "IsoZombie") then
            local _, x = J.call(body, "getX")
            local _, y = J.call(body, "getY")
            x, y = tonumber(x), tonumber(y)
            if x == nil or y == nil then
                others[body], counted[body] = true, true
            else
                local d2 = (x - px) ^ 2 + (y - py) ^ 2
                if d2 <= reach then
                    if not asked then key, asked = J.playerKey(player), true end
                    if not roomRead then
                        local _, square = J.call(player, "getCurrentSquare")
                        local _, r = J.call(square, "getRoom")
                        room, roomRead = r, true
                    end
                    local _, z = J.call(body, "getZ")
                    z = tonumber(z) or 0
                    local friend = R.threat(body, player, key, now, true) == nil
                    if friend then harmless[body] = math.sqrt(d2) else others[body] = true end
                    if d2 < count and z >= pz - 1 then
                        local _, square = J.call(body, "getCurrentSquare")
                        local _, r = J.call(square, "getRoom")
                        local _, shamming = J.call(body, "isFakeDead")
                        if r == room and shamming ~= true then counted[body] = true end
                    end
                    if friend and d2 < bump * bump and math.floor(z) == math.floor(pz) then close[body] = true end
                end
            end
        end
    end
    into.harmless, into.others, into.counted, into.close = harmless, others, counted, close
    return true
end

-- One update of a player, on the machine that works their panic out (single player: OnPlayerUpdate, which comes before
-- the game's look round, so this sees the last frame's count and panic together; a server: OnTick, after every
-- player's update and before the server sends their stats). Panic that rose together with the count of zombies in view
-- is put back to what it was when everybody new to that count is a harmless NPC:
--   nobody else in view now who wasn't at the last look, or who is counted now and wasn't then;
--   at least one harmless NPC who is: one point for each newly counted, two for each close one not in view before;
--   and a rise no bigger than those points.
-- A real zombie or a hostile or unknown NPC new to the count in the same update keeps all of it. Rises with no new
-- sighting (a wound stitched, a phobia) and drops are never touched.
-- Who is in view is looked at again whenever the count changes (someone came or went) and every R.cacheMs otherwise
-- (bodies the count doesn't take in come and go with no change in it); never a scan of the cell.
-- Returns true when panic was put back.
function R.panicStep(player, now)
    -- Asleep: nothing is in view (the game's look round counts nobody for a sleeper), and panic is the game's own
    -- (a nightmare, intruders, anything very close wakes them with +70): never put back. The last look is forgotten,
    -- so waking up starts a fresh one.
    local _, asleep = J.call(player, "isAsleep")
    if asleep == true then
        R.seen[player] = nil
        return false
    end
    local _, stats = J.call(player, "getStats")
    local stat = CharacterStat and CharacterStat.PANIC
    if stats == nil or stat == nil then return false end
    local _, panic = J.call(stats, "get", stat)
    local _, visible = J.call(stats, "getNumVisibleZombies")
    panic, visible = tonumber(panic), tonumber(visible)
    if panic == nil or visible == nil then return false end
    now = now or J.nowMs()
    local last = R.seen[player]
    local first = last == nil
    if first then
        last = { panic = panic, visible = visible }
        R.seen[player] = last
    end
    local was, before = last.panic, last.visible
    last.panic, last.visible = panic, visible
    if not first and visible == before and now >= last.at and now - last.at < R.cacheMs then return false end
    local known = { harmless = last.harmless, others = last.others, counted = last.counted }
    local ok, err = pcall(R.look, player, last, now)
    if not ok then
        last.at, last.harmless, last.others, last.counted, last.close = now, nil, nil, nil, nil
        R.metrics.errors = R.metrics.errors + 1
        if R.metrics.errors <= 3 then J.log("rest near npcs: the look at who is in view failed: " .. tostring(err)) end
    end
    if not (visible > before and panic > was) then return false end
    if known.harmless == nil or known.others == nil or known.counted == nil or last.harmless == nil then return false end
    for body in pairs(last.others) do
        if not known.others[body] or (last.counted[body] and not known.counted[body]) then return false end
    end
    local explained = 0
    for body in pairs(last.harmless) do
        if last.counted[body] and not known.counted[body] then explained = explained + 1 end
        if last.close[body] and known.harmless[body] == nil then explained = explained + 2 end
    end
    if visible - before > explained then return false end   -- (the rise is 1 or more: nobody new and harmless explains nothing)
    J.call(stats, "set", stat, was)
    last.panic = was
    R.metrics.panic = R.metrics.panic + 1
    return true
end

-- A-Life 1.4's own calm near NPCs (CalmNearNpcs, client Lua, a per-player choice in its menu prefs): while only NPCs and
-- no live zombie are within its 25 tiles of a local player it holds the game's old count of zombies in view up (no
-- panic for a sighting), keeps the jump-scare timer under 600 and stops the sting. Is it doing that for this player
-- now (its own scan's verdict, on 1.4 only)? Then our panic and jump-scare parts stand down for them: everything else
-- (a zombie among friendly NPCs, a hostile one, a dedicated server, which never loads it) stays ours.
function R.calmCovers(player)
    local calm = ProjectALife and ProjectALife.CalmNearNpcs
    if type(calm) ~= "table" or type(calm.state) ~= "table" then return false end
    if type(calm.enabled) == "function" then
        local ok, on = pcall(calm.enabled)
        if not ok or on ~= true then return false end
    end
    local _, number = J.call(player, "getPlayerNum")
    local state = calm.state[tonumber(number) or 0]
    return type(state) == "table" and state.active == true
end

-- What R.panicStep knows for this player, in words (the self-test; plain English, for the log).
function R.describeSightings(player)
    local _, list = J.call(player, "getSpottedList")
    local _, size = J.call(list, "size")
    size = tonumber(size)
    if size == nil then return "the game's list of who you have in view can't be read on this build: panic at a friendly face isn't put back" end
    local into = {}
    local ok = pcall(R.look, player, into, J.nowMs())
    if not ok or into.harmless == nil then return string.format("%d in the game's list of who you have in view: too many to sort (more than %d), no panic is put back", size, R.spotMax) end
    local harmless, others, counted = 0, 0, 0
    for _ in pairs(into.harmless) do harmless = harmless + 1 end
    for _ in pairs(into.others) do others = others + 1 end
    for _ in pairs(into.counted) do counted = counted + 1 end
    return string.format("in view within %d tiles: %d harmless NPC(s), %d other(s), %d of them in the game's count (%d in the game's list)", R.sightTiles, harmless, others, counted, size)
end

-- A server's pass: every online player, each tick. Players it stopped seeing are forgotten after R.sweepMs.
function R.serverTick()
    if not R.on() or type(getOnlinePlayers) ~= "function" then return 0 end
    local okP, players = pcall(getOnlinePlayers)
    local _, size = J.call(okP and players or nil, "size")
    local now, put = J.nowMs(), 0
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, player = J.call(players, "get", i)
        if player ~= nil then
            local ok, back = pcall(R.panicStep, player, now)
            if not ok then
                R.metrics.errors = R.metrics.errors + 1
                if R.metrics.errors <= 3 then J.log("rest near npcs: the panic pass failed: " .. tostring(back)) end
            elseif back == true then
                put = put + 1
            end
        end
    end
    if now - R.sweptAt >= R.sweepMs or now < R.sweptAt then
        R.sweptAt = now
        local kept = {}
        for player, last in pairs(R.seen) do
            if last.at ~= nil and now >= last.at and now - last.at < R.sweepMs then kept[player] = last end
        end
        R.seen = kept
    end
    return put
end

-- ---------------------------------------------------------------- followers give you room
-- A-Life's follow stops 1.8 tiles short of whoever is followed and stands within 2.2 (DecisionLoop.followTarget), which
-- is often a tile next to theirs. For a player sitting on furniture, resting or asleep (J.atRest): stay put within
-- R.spaceHold when outside their personal space (J.inPersonalSpace); inside it, step out to R.spaceOut; further off,
-- come up to R.spaceGap. out: A-Life's answer for spot (where the followed player is). Returns the answer to use, or
-- nil for A-Life's. Orders aimed at a spot, and ours that must reach someone (jimmyExact: a medic), are left alone.
function R.giveRoom(shell, out, spot)
    if type(spot) ~= "table" or tonumber(spot.x) == nil or tonumber(spot.y) == nil then return nil end
    local uid = J.shellUid(shell)
    local decisions, movement = ProjectALife and ProjectALife.DecisionLoop, ProjectALife and ProjectALife.Movement
    local order = uid ~= nil and type(decisions) == "table" and type(decisions.orders) == "table" and decisions.orders[uid] or nil
    if type(order) ~= "table" or order.kind ~= "follow" or order.jimmyExact == true then return nil end
    local player = order.player
    if not J.isa(player, "IsoPlayer") or not J.atRest(player) then return nil end
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, sz = J.call(shell, "getZ")
    sx, sy = tonumber(sx), tonumber(sy)
    local z = tonumber(spot.z) or tonumber(sz) or 0
    if sx == nil or sy == nil or J.floorOf(sz) ~= J.floorOf(z) then return nil end   -- (another floor: come to theirs first)
    local dx, dy = sx - spot.x, sy - spot.y
    local d = math.sqrt(dx * dx + dy * dy)
    local inside = J.inPersonalSpace(sx, sy, z, player)
    if d <= R.spaceHold and not inside then
        if type(out) == "table" and out.close == true then return nil end   -- (A-Life already has them stand where they are)
        R.metrics.room = R.metrics.room + 1
        return { x = sx, y = sy, z = z, close = true }
    end
    local gap = inside and R.spaceOut or R.spaceGap
    local a0 = d > 0.01 and math.atan2(dy, dx) or 0
    for i = 0, R.spaceSpots - 1 do
        -- the straight line out from the player first, then either side of it, widening
        local turn = math.floor((i + 1) / 2) * (2 * math.pi / R.spaceSpots) * ((i % 2 == 1) and 1 or -1)
        local c = { x = spot.x + math.cos(a0 + turn) * gap, y = spot.y + math.sin(a0 + turn) * gap, z = z }
        local refused = false
        if type(movement) == "table" and type(movement.goalRefused) == "function" then
            local okR, no = pcall(movement.goalRefused, uid, c)
            refused = okR and no == true
        end
        if not refused and J.standable(c.x, c.y, z) then
            R.metrics.room = R.metrics.room + 1
            return c
        end
    end
    return nil
end

-- ---------------------------------------------------------------- the feature
J.feature{
    id = "rest_near_npcs", option = "RestNearNpcs_Enabled", default = true,
    diag = function(delta, side)
        local m = R.metrics
        if side ~= "ai" then
            -- (a server works panic out for its players: its own count, under its own name)
            if type(isServer) == "function" and isServer() then return { rest_panic_server = delta("rest_panic_server", m.panic) } end
            return nil
        end
        return { rest_sleeps = delta("rest_sleeps", m.sleeps), rest_menus = delta("rest_menus", m.menus + m.radials),
            rest_speed_kept = delta("rest_speed_kept", m.speedKept), rest_panic = delta("rest_panic", m.panic),
            rest_forage = delta("rest_forage", m.forage), rest_room = delta("rest_room", m.room),
            rest_scares = delta("rest_scares", m.scares) }
    end,
    status = function()
        if R.client == nil then return nil end   -- (built where the player plays: single player)
        local m = R.metrics
        local lines = {
            J.t(R.on() and "IGUI_ALJ_RestNear_On" or "IGUI_ALJ_RestNear_Off"),
            J.t("IGUI_ALJ_RestNear_Counts", m.sleeps, m.speedKept, m.forage, m.panic, m.scares),
        }
        local okP, player = false, nil
        if R.on() and type(getSpecificPlayer) == "function" then okP, player = pcall(getSpecificPlayer, 0) end
        if okP and player ~= nil then
            local ok, now = pcall(R.statusLines, player)
            if ok and type(now) == "table" then
                for _, line in ipairs(now) do lines[#lines + 1] = line end
            end
        end
        if R.on() and type(R.client.statusLines) == "function" then
            local ok, speed = pcall(R.client.statusLines)
            if ok and type(speed) == "table" then
                for _, line in ipairs(speed) do lines[#lines + 1] = line end
            end
        end
        return { title = J.t("IGUI_ALJ_RestNear_Title"), order = 70, lines = lines }
    end,
    install = function()
        -- A dedicated server has no player resting and runs no NPC's AI; the game's menus (client Lua) aren't loaded there,
        -- so the wraps below would be logged as missing every game minute. It does work panic out for every player
        -- (BodyDamage.Update returns at once on a client) and sends it to them each second: its pass puts a friendly
        -- face's panic back before that goes out.
        if type(isServer) == "function" and isServer() then
            if not R.serverAdded and Events ~= nil and Events.OnTick ~= nil then
                R.serverAdded = true
                Events.OnTick.Add(function()
                    local ok, err = pcall(R.serverTick)
                    if not ok then
                        R.metrics.errors = R.metrics.errors + 1
                        if R.metrics.errors <= 3 then J.log("rest near npcs: the server's panic pass failed: " .. tostring(err)) end
                    end
                end)
            end
            return
        end
        J.wrap("rest_near_npcs", "ProjectALife.DecisionLoop", "followTarget", function(original)
            return function(shell, spot, ...)
                local out = original(shell, spot, ...)
                if not R.on() then return out end
                local ok, better = pcall(R.giveRoom, shell, out, spot)
                if ok and better ~= nil then return better end
                return out
            end
        end)
        if R.client ~= nil and type(R.client.install) == "function" then R.client.install() end
    end,
}

return R
