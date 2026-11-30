-- Defenders: people on your side step in when someone hostile to you comes at you.
-- A-Life decides NPC-vs-NPC fights by faction relations alone, so an NPC who is hostile
-- only to you (their faction hates players, a grudge, a provoked mark) could fight you
-- right next to your residents or an allied crew and they'd stand and watch. Here, on
-- whichever machine runs the AI, a Relations.status hook makes that NPC hostile to:
--   residents   of a base you belong to: anywhere against a raid party or a grudge against
--               the base's owner or creator, or anyone attacking the base's people (hitting
--               a resident lately, or fighting one of its players); anyone else hostile to
--               you (or to all players) only near one of the base's players (residentRadius)
--               or its grounds (groundsMargin), and within their reach: A-Life keeps their fight
--               inside its combat leash round their spot, so from there, `reach` with a gun they
--               can use and `meleeReach` without (from where they stand only with no leash).
--               Until 0.4.1 it was anywhere: residents froze in standoffs with an outpost's
--               guards 30-40 tiles off, which neither side could close (the user's call,
--               2026-09-28, docs/tuning.md);
--   allied NPCs (their stance to you is allied) within alliedRadius of you;
--   friendly NPCs only when it's right on you (friendlyRadius): actually attacking.
--   Neither goes at someone inside a base's building from outside it (0.4.1: a friendly stranger threw himself at a
--   base window for a whole fight; base protection refuses outsiders every base's windows, so any base).
-- Both ways, so the one they turn on fights back. Never between people on the same
-- side (same faction, crew or outpost), and never over a player they're friendly to.
-- Following allies have their own, wider rule (Friendlies).
-- stepped_in counts episodes (a pair stepping in after episodeGapMs without), not the
-- status answers flipped (A-Life asks several times a frame per fighter).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local D = { alliedRadius = 25, friendlyRadius = 6, residentRadius = 30, groundsMargin = 20, reach = 20, meleeReach = 3, cacheMs = 1000,
    episodeGapMs = 10000, logEveryMs = 60000, cache = {}, cacheAtMs = 0, lastOn = {}, loggedAt = {},
    metrics = { stepped_in = 0, flips = 0 } }
J.Defenders = D

local function relations() return ProjectALife and ProjectALife.Relations end

-- Players to look after: online players (MP), else the local ones.
function D.players()
    local out = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(players, "size")
    if okSize and (tonumber(size) or 0) > 0 then
        for i = 0, size - 1 do out[#out + 1] = players:get(i) end
        return out
    end
    if type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            if p ~= nil then out[#out + 1] = p end
        end
    end
    return out
end

-- An NPC's shell on this machine (A-Life's Watchdog binding, or the Executor's entry on an MP client), or nil.
function D.shellOf(record)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and record.uid and watchdog.bindings[record.uid] or nil
    if type(binding) == "table" and binding.shell ~= nil then return binding.shell end
    local executor = ProjectALife and ProjectALife.Executor
    local entry = executor and type(executor.executed) == "table" and record.uid and executor.executed[record.uid] or nil
    return type(entry) == "table" and entry.shell or nil
end

-- Where an NPC is: its shell on this machine, else its record.
function D.xyOf(record)
    local shell = D.shellOf(record)
    local okX, x = J.call(shell, "getX")
    local okY, y = J.call(shell, "getY")
    if okX and okY and tonumber(x) and tonumber(y) then return x, y end
    return J.xy(record.worldPosition)
end

local function within(ax, ay, player, radius)
    local okX, px = J.call(player, "getX")
    local okY, py = J.call(player, "getY")
    if not (okX and okY) or ax == nil or tonumber(px) == nil then return false end
    return (ax - px) ^ 2 + (ay - py) ^ 2 <= radius ^ 2
end

local function hostileTo(target, player)
    local rel = relations()
    if rel == nil or type(rel.hostileToPlayer) ~= "function" then return false end
    local ok, hostile = pcall(rel.hostileToPlayer, target, player)
    return ok and hostile == true
end

-- How far from a player a non-resident `source` will step in for them (nil: won't). Residents: D.residentDefends.
function D.radiusFor(source, player)
    local rel = relations()
    if rel == nil or type(rel.playerStance) ~= "function" then return nil end
    local ok, stance = pcall(rel.playerStance, source, player)
    if not ok then return nil end
    return stance == "allied" and D.alliedRadius or stance == "friendly" and D.friendlyRadius or nil
end

-- Is (x, y) within margin tiles of one of this base's areas?
function D.nearBase(baseId, x, y, margin)
    local B = J.BaseAreas
    if B == nil or type(B.areasOf) ~= "function" then return false end
    for _, a in ipairs(B.areasOf(baseId)) do
        if x >= a.x1 - margin and x <= a.x2 + margin and y >= a.y1 - margin and y <= a.y2 + margin then return true end
    end
    return false
end

-- Attacking the base's people now: hit one of its residents lately (A-Life's Risk.attacked, filed under the victim's
-- group, jimmybase:<id>, for a minute), or fighting one of its players (A-Life's decision state, where their AI runs).
function D.attacking(target, baseId)
    local risk = ProjectALife and ProjectALife.Risk
    local hits = risk and type(risk.attacked) == "table" and risk.attacked["jimmybase:" .. tostring(baseId)] or nil
    if type(hits) == "table" and J.nowMs() < (tonumber(hits["npc:" .. tostring(target.uid)]) or 0) then return true end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[target.uid] or nil
    if type(state) == "table" and state.kind == "combat" and state.threatKind == "player" and state.threat ~= nil then
        return J.Residents.isMember(baseId, state.threat) == true
    end
    return false
end

-- How far past where they can stand the resident can fight: `reach` with a gun A-Life would use (loaded or reloadable:
-- Weapons.bestReloadableRanged, which its combat switches to), `meleeReach` without. Not loaded here: `reach`.
function D.weaponReach(source)
    local shell = D.shellOf(source)
    local weapons = ProjectALife and ProjectALife.Weapons
    if shell == nil or weapons == nil or type(weapons.bestReloadableRanged) ~= "function" then return D.reach end
    local ok, gun = pcall(weapons.bestReloadableRanged, shell)
    if not ok then return D.reach end
    return gun ~= nil and D.reach or D.meleeReach
end

-- Could the resident get at (tx, ty)? A-Life keeps a leashed NPC's fight inside the leash round their spot
-- (Combat.leashFor: 6 tiles round a garrison post) and holds them still at its edge, so it's measured from there: the
-- leash plus their weapon's reach. Where they stand counts only with no leash: a resident walking a leg home (their
-- spot 20 tiles ahead) was sent at a guard 20 tiles from them, and stood at the leash's edge out of reach (review,
-- 2026-09-28).
function D.reachable(source, tx, ty, sx, sy)
    local combat = ProjectALife and ProjectALife.Combat
    local okLeash, anchor, leash = false, nil, nil
    if combat and type(combat.leashFor) == "function" then okLeash, anchor, leash = pcall(combat.leashFor, source) end
    local ax, ay = J.xy(okLeash and anchor or nil)
    if ax == nil then return sx ~= nil and (tx - sx) ^ 2 + (ty - sy) ^ 2 <= D.reach ^ 2 end
    return (tx - ax) ^ 2 + (ty - ay) ^ 2 <= ((tonumber(leash) or 0) + D.weaponReach(source)) ^ 2
end

-- Someone the base welcomes (Residents' R.welcomeVisitor: near_base doesn't count them). Raiders and anyone attacking
-- are fought all the same.
function D.welcome(target, baseId, source)
    local residents = J.Residents
    local members = {}
    for _, player in ipairs(D.players()) do
        if residents.isMember(baseId, player) then members[#members + 1] = player end
    end
    return type(residents.welcomeVisitor) == "function" and residents.welcomeVisitor(target, members, source) == true
end

-- Would resident `source` fight `target`? true, why ("raider", "attacking", "near_member", "near_base") and the player
-- they're stepping in for (near_member), or false.
function D.residentDefends(source, resident, target, tx, ty, sx, sy)
    local residents = J.Residents
    local B = J.BaseAreas
    if residents.raider(target, B and B.base(resident.baseId)) then return true, "raider" end
    if D.attacking(target, resident.baseId) then return true, "attacking" end
    local why, who
    for _, player in ipairs(D.players()) do
        if why == nil and residents.isMember(resident.baseId, player) and within(tx, ty, player, D.residentRadius) and hostileTo(target, player) then
            why, who = "near_member", player
        end
    end
    if why == nil and D.nearBase(resident.baseId, tx, ty, D.groundsMargin) and not D.welcome(target, resident.baseId, source) then
        if hostileTo(target, nil) then why = "near_base" end
        for _, player in ipairs(D.players()) do
            if why == nil and residents.isMember(resident.baseId, player) and hostileTo(target, player) then why = "near_base" end
        end
    end
    if why == nil or not D.reachable(source, tx, ty, sx, sy) then return false end
    return true, why, who
end

-- The floor an NPC is on: its shell here, else its record (0 when neither says).
function D.zOf(record)
    local okZ, z = J.call(D.shellOf(record), "getZ")
    if okZ and tonumber(z) then return J.floorOf(z) end
    return J.floorOf(type(record.worldPosition) == "table" and record.worldPosition.z or 0)
end

-- Is someone at (tx, ty, tz) inside a building of a base (any base: base protection refuses outsiders every base's
-- windows), with the other one (sx, sy, sz) outside it (in no building, or another; unknown counts as outside)? A friendly or allied outsider sent at them there had to climb in:
-- base protection refuses them its windows, and they don't look for the doors in a fight (the Escapee spent a fight at the
-- bathroom window, 2026-09-28).
function D.intoBaseBuilding(tx, ty, tz, sx, sy, sz)
    local B = J.BaseAreas
    if B == nil or type(B.baseAt) ~= "function" or B.baseAt(tx, ty, 0) == nil then return false end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return false end
    local _, tsq = J.call(cell, "getGridSquare", math.floor(tx), math.floor(ty), tz or 0)
    local _, inside = J.call(tsq, "getBuilding")
    if inside == nil then return false end
    if sx == nil then return true end
    local _, ssq = J.call(cell, "getGridSquare", math.floor(sx), math.floor(sy), sz or 0)
    local _, here = J.call(ssq, "getBuilding")
    return here == nil or here ~= inside
end

-- Would `source` fight `target` on a player's behalf? true, why (a word for the log), or false.
function D.defends(source, target)
    if type(source) ~= "table" or type(target) ~= "table" or source.uid == nil or target.uid == nil or source.uid == target.uid then return false end
    local rel = relations()
    if rel and type(rel.sameSide) == "function" and rel.sameSide(source, target) then return false end
    local residents = J.Residents
    local resident = residents and residents.residentOf(source)
    local theirs = residents and residents.residentOf(target)
    if resident ~= nil and theirs ~= nil and theirs.baseId == resident.baseId then return false end
    local tx, ty = D.xyOf(target)
    if tx == nil then return false end
    local sx, sy = D.xyOf(source)
    if resident ~= nil then
        local yes, why, who = D.residentDefends(source, resident, target, tx, ty, sx, sy)
        if not yes then return false end
        J.emit("npcDefends", source.uid, who and J.playerKey(who) or nil, who and J.username(who) or nil)
        return true, why
    end
    for _, player in ipairs(D.players()) do
        local radius = D.radiusFor(source, player)
        if radius ~= nil and within(tx, ty, player, radius) and (sx == nil or within(sx, sy, player, radius + 15))
                and hostileTo(target, player) then
            -- (residents go in after them: their own base's windows and doors are theirs)
            if D.intoBaseBuilding(tx, ty, D.zOf(target), sx, sy, D.zOf(source)) then return false end
            J.emit("npcDefends", source.uid, J.playerKey(player), J.username(player))
            return true, radius == D.alliedRadius and "allied" or "friendly"
        end
    end
    return false
end

-- Either way round: the defender attacks, and the one attacked fights back. Cached a second. Returns yes, why.
function D.stance(source, target)
    local now = J.nowMs()
    if now - D.cacheAtMs > D.cacheMs then D.cache, D.cacheAtMs = {}, now end
    local key = tostring(source.uid) .. ">" .. tostring(target.uid)
    local hit = D.cache[key]
    if hit == nil then
        local yes, why = D.defends(source, target)
        if not yes then yes, why = D.defends(target, source) end
        hit = { yes = yes == true, why = why }
        D.cache[key] = hit
    end
    return hit.yes, hit.why
end

-- A flipped answer: a new episode for the pair (either way round) when they weren't at it in the last episodeGapMs,
-- logged at most every logEveryMs per pair.
function D.noteFlip(source, target, why, now)
    D.metrics.flips = D.metrics.flips + 1
    local a, b = tostring(source.uid), tostring(target.uid)
    if b < a then a, b = b, a end
    local pair = a .. "|" .. b
    local last = D.lastOn[pair]
    D.lastOn[pair] = now
    if last ~= nil and now - last <= D.episodeGapMs then return false end
    D.metrics.stepped_in = D.metrics.stepped_in + 1
    if now - (D.loggedAt[pair] or -math.huge) >= D.logEveryMs then
        D.loggedAt[pair] = now
        local sx, sy = D.xyOf(source)
        local tx, ty = D.xyOf(target)
        local dist = sx ~= nil and tx ~= nil and math.floor(math.sqrt((sx - tx) ^ 2 + (sy - ty) ^ 2) + 0.5) or -1
        J.log(string.format("defenders: %s vs %s (%s), %d tiles apart", J.nameOf(source, a), J.nameOf(target, b), tostring(why), dist))
    end
    for key, at in pairs(D.lastOn) do   -- (drop pairs long done: the table doesn't grow)
        if now - at > 10 * D.episodeGapMs then D.lastOn[key], D.loggedAt[key] = nil, nil end
    end
    return true
end

J.feature{
    id = "defenders", option = "Defenders_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        return { defenders_stepped_in = delta("defenders_stepped_in", D.metrics.stepped_in) }
    end,
    install = function()
        J.wrap("defenders", "ProjectALife.Relations", "status", function(original)
            return function(source, target, ...)
                local stance = original(source, target, ...)
                if stance ~= "hostile" and J.enabled("defenders") and type(source) == "table" and type(target) == "table" then
                    local ok, fight, why = pcall(D.stance, source, target)
                    if ok and fight then
                        pcall(D.noteFlip, source, target, why, J.nowMs())
                        return "hostile"
                    end
                end
                return stance
            end
        end)
    end,
}

return D
