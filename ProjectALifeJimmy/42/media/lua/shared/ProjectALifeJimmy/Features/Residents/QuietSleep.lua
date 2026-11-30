-- Quiet sleep (shared): a resident asleep in their base's Quarters (or Main) doesn't get up for a threat that isn't close.
-- Our own wake rules (Residents/Sweep.lua W.mayWake, the base alarm) only cover what the server decides. On the
-- machine running the NPC, A-Life's own senses got sleepers out of bed for any zombie they could see: its passive
-- interrupt (DecisionLoop interruptPassiveState) asks Perception.findThreat every 0.25-2.5 s, and any threat clears a held
-- pose or an "idle_" intent (Animations.clear, which ends our sleep act as interrupted: Services/Acts.lua, quiet for
-- A.quietMs) or stands a sitter up, and then fights or flees. A-Life's fear reactions (panic, withdraw, flee; on 1.4 also
-- gunFear) take over the same way.
-- While a resident is asleep (Q.asleep: a live sleep block, R.liveDay act "sleep", lying or sitting at its spot, or in
-- their bed beside it, inside a building of their base, with no post, order or alarm, nobody they must answer: an
-- attacker A-Life holds a grudge against, a threat it remembers, their crew in contact), these wraps hold:
--   * Perception.findThreat passes over a threat that isn't close (Q.close: on their floor within Q.wakeTiles, in their
--     room, or after them), briefly ignored (Perception.ignore, Q.ignoreMs) so a close one behind it is still found,
--     within the poll's skip budget shared with ZombieFocus (J.threatPoll in Core);
--   * ModuleRegistry.allows answers false for the fear modules whose "off" means doing nothing (Q.muted: panic, withdraw,
--     flee, gunFear) and, on 1.4, fear: its flight from zombies and the first days' panic alarm (FirstDays asks
--     allows "fear" before it startles or panics anyone); residents get fear off on 1.4 anyway (R.overrides14), this
--     covers a sleeper before the switch reaches them. Not withdraw on 1.4 (Q.unmuted14): its Survival.evaluate asks
--     allows(actor, "withdraw") before a hurt NPC retreats, so muting it kept a wounded sleeper in bed under attack.
--     Not warning (A-Life reads it off as "shoot without a warning") or zombieAvoid (a mode switch: off means fight
--     on sight).
--   * and their voice (sleepers kept muttering to themselves and chatting in the quarters at night): Voice.tickAmbient
--     says nothing for a sleeper (without spending or rescheduling their ambient timer), Gossip.participants leaves
--     sleepers out of an awake housemate's scene, and on 1.4 ChatterDirector.calmCheck answers false, "asleep" (a reason
--     outside its dangerReasons: the cluster isn't taken for one in danger). Scenes are picked on the server (A-Life's
--     Gossip.tryStart refuses on a client), which plays no acts and no poses: there, for a body another machine runs, the
--     sleep block and the spot decide (Q.lyingDown answers yes, Q.remote).
-- Their record is never written here; the only state touched is A-Life's short in-memory ignore list. So nothing needs
-- putting back: the moment the act ends (a hit, a close threat, the block over) or they leave the bed, Q.asleep answers
-- false and A-Life's own behaviour is back. Being hit ends the act (Acts.lua "a hit or a fall"), so a raider breaking in
-- still wakes them through the fight. Runs where NPC AI runs (MP clients too). Numbers in docs/tuning.md ("Quiet sleep").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local Q = R.quietSleep or {}
R.quietSleep = Q

Q.wakeTiles = 4          -- a threat this close on their floor wakes them (W.wakeTiles, the Sweep's bedside rule)
Q.spotTiles = 2.5        -- asleep only this close to their block's spot (the bed is beside it)
Q.bedTiles = 3.5         -- ... or this close, lying on a bed (their own, beside which the spot is: DayActs.lua)
Q.ignoreMs = 750         -- a far threat passed over is ignored this long (ZombieFocus's ignoreMs)
Q.homeMs = 10000         -- "is this spot in one of their base's buildings" is kept this long per resident
Q.muted = { panic = true, withdraw = true, flee = true, gunFear = true }
Q.muted14 = { fear = true }   -- (A-Life's own newer fear module)
Q.unmuted14 = { withdraw = true }   -- not muted after all: A-Life's Survival asks it (a wounded sleeper's retreat)
Q.home = Q.home or {}    -- uid -> { key, inside, untilMs }
Q.metrics = Q.metrics or { passed = 0, woke = 0, muted = 0 }
Q.metrics.hushed = Q.metrics.hushed or 0   -- (ambient lines, scene places and 1.4 chatter a sleeper was kept out of)

local function xyz(object)
    local _, x = J.call(object, "getX")
    local _, y = J.call(object, "getY")
    local _, z = J.call(object, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    return x, y, J.floorOf(z)
end

-- Is the tile (x, y) on floor z inside a building area (main or quarters; a quarters room on its own floor) of baseId?
-- A quarters area dragged out only where the square is indoors (BaseAreas.coversBuilding): a sleeper in a tent outdoors
-- wakes as A-Life decides.
function Q.inBuilding(baseId, x, y, z)
    local B = J.BaseAreas
    if B == nil or type(B.areasOf) ~= "function" then return false end
    x, y = math.floor(x), math.floor(y)
    for _, a in ipairs(B.areasOf(baseId)) do
        if B.coversBuilding(a, x, y, z) then return true end
    end
    return false
end

-- Their block's spot in one of their base's buildings (kept Q.homeMs per resident and spot)?
function Q.homeSpot(uid, baseId, spot, now)
    local sx, sy, sz = math.floor(spot.x), math.floor(spot.y), J.floorOf(spot.z)
    local key = tostring(baseId) .. ":" .. sx .. "," .. sy .. "," .. sz
    local kept = Q.home[uid]
    if kept ~= nil and kept.key == key and now < kept.untilMs then return kept.inside end
    local inside = Q.inBuilding(baseId, sx, sy, sz)
    Q.home[uid] = { key = key, inside = inside, untilMs = now + Q.homeMs }
    return inside
end

-- A body this machine can't see the pose of: on a multiplayer server (which plays no acts and no poses), one whose AI
-- another machine runs (not in J.aiUids).
function Q.remote(shell)
    if not (type(isServer) == "function" and isServer() == true) then return false end
    local uid = J.shellUid(shell)
    for _, u in ipairs(J.aiUids()) do if u == uid then return false end end
    return true
end

-- Lying or sitting at the spot: one of our acts on them and not on its way out (the day plan's sleep, or a bed's), or
-- A-Life's sitting pose (the day plan off: Mover.lua sits a sleeper down). Standing there they're awake. Where the pose
-- can't be seen (Q.remote: a multiplayer server), yes: the sleep block and the spot decide (Q.asleep).
function Q.lyingDown(shell)
    local act = J.Acts ~= nil and type(J.Acts.live) == "table" and J.Acts.live[shell] or nil
    if act ~= nil then return not act.stopping end
    local animations = ProjectALife and ProjectALife.Animations
    local current = animations and type(animations.current) == "table" and animations.current[shell] or nil
    if current == "sit_ground" then return true end
    return Q.remote(shell)
end

-- Seated or lying (not a standing act such as a smoke, a drink or press-ups): our act's step on a bed or a seat, or one of
-- the floor's (Q.floorSteps), or A-Life's sitting pose. NightLights asks this, not Q.lyingDown (which counts any act).
Q.floorSteps = { sit_down = true, doze = true, sit_down_eat = true, floor_eat = true, sit_down_relax = true, floor_sit = true }
function Q.seated(shell)
    local A = J.Acts
    local act = A ~= nil and type(A.live) == "table" and A.live[shell] or nil
    if act ~= nil then
        if act.stopping then return false end
        local step = act.step or act.id
        local def = type(A.def) == "function" and A.def(step) or nil
        return Q.floorSteps[step] == true or (type(def) == "table" and def.furniture ~= nil and string.sub(tostring(step), 1, 6) ~= "stood_")
    end
    local animations = ProjectALife and ProjectALife.Animations
    local current = animations and type(animations.current) == "table" and animations.current[shell] or nil
    return current == "sit_ground"
end

-- Is this resident asleep at home right now (see the header)? shell: their body here (found when not given).
function Q.asleep(actor, shell, now)
    local resident = R.residentOf(actor)
    if resident == nil or actor.uid == nil or actor.lifecycle == "dead" or resident.now == "guard" then return false end
    local m = actor.memory
    if m.jimmyTargetHold == true or type(m.jimmyOrder) == "table" or R.alarmed(actor) then return false end
    local day = R.liveDay(actor)
    if day == nil or day.act ~= "sleep" or type(day.spot) ~= "table" or tonumber(day.spot.x) == nil or tonumber(day.spot.y) == nil then
        return false
    end
    shell = shell or J.shellOf(actor.uid)
    if shell == nil then return false end
    local x, y, z = xyz(shell)
    local act = J.Acts ~= nil and type(J.Acts.live) == "table" and J.Acts.live[shell] or nil
    local reach = (type(act) == "table" and type(act.placed) == "table" and act.placed.bed ~= nil) and Q.bedTiles or Q.spotTiles
    if x == nil or z ~= J.floorOf(day.spot.z) or (x - day.spot.x) ^ 2 + (y - day.spot.y) ^ 2 > reach ^ 2 then return false end
    if not Q.lyingDown(shell) then return false end
    now = now or J.nowMs()
    if Q.answering(actor, now) then return false end
    return Q.homeSpot(actor.uid, resident.baseId, day.spot, now)
end

-- Someone they must answer, as the day module's D.threat ends its act for (with the day plan off nothing else stands a
-- sitting sleeper up): an attacker A-Life holds a grudge against (Perception.retaliationTarget: ignoring that attacker
-- would wipe the grudge), a threat it remembers (lastKnownFor: whoever shot at them), or their crew in contact.
function Q.answering(actor, now)
    local perception = ProjectALife and ProjectALife.Perception
    if perception ~= nil and type(perception.retaliationTarget) == "function" then
        local ok, attacker = pcall(perception.retaliationTarget, actor.uid, now)
        if ok and attacker ~= nil then return true end
    end
    if perception ~= nil and type(perception.lastKnownFor) == "function" then
        local ok, last = pcall(perception.lastKnownFor, actor, now)
        if ok and last ~= nil then return true end
    end
    local M = R.mover
    return M ~= nil and type(M.inContact) == "function" and M.inContact(actor.memory.groupId, now) == true
end

-- A-Life's grudge target for them (the attacker it retaliates against), or nil. Read straight from Perception.attackers,
-- not through retaliationTarget, which can drop the entry.
function Q.grudge(uid)
    local perception = ProjectALife and ProjectALife.Perception
    local entry = perception and type(perception.attackers) == "table" and perception.attackers[uid] or nil
    return type(entry) == "table" and entry.attacker or nil
end

-- Close enough to wake a sleeper: the attacker A-Life holds a grudge against (uid's), after them (its target), on their
-- floor within wakeTiles, or in their room.
function Q.close(shell, threat, uid)
    if uid ~= nil and threat == Q.grudge(uid) then return true end
    local _, target = J.call(threat, "getTarget")
    if target ~= nil and target == shell then return true end
    local x, y, z = xyz(shell)
    local tx, ty, tz = xyz(threat)
    if x == nil or tx == nil then return true end   -- (no position to judge by: A-Life's answer stands)
    if z ~= tz then return false end
    if (tx - x) ^ 2 + (ty - y) ^ 2 <= Q.wakeTiles ^ 2 then return true end
    local _, here = J.call(shell, "getCurrentSquare")
    local _, there = J.call(threat, "getCurrentSquare")
    local room = here ~= nil and J.roomKey(here) or nil
    return room ~= nil and there ~= nil and J.roomKey(there) == room
end

-- The findThreat wrap's work: A-Life's own answer unless they're asleep (asked first: nobody else pays for a re-ask);
-- asleep, the first close threat within the poll's shared skip budget (J.threatSkip), or none.
function Q.findThreat(original, actor, shell, mode, ...)
    if shell == nil or type(actor) ~= "table" or not J.enabled("residents") then return original(actor, shell, mode, ...) end
    local ok, asleep = pcall(Q.asleep, actor, shell)
    if not ok or not asleep then return original(actor, shell, mode, ...) end
    local perception = ProjectALife.Perception
    local threat, flat, kind = original(actor, shell, mode, ...)
    while threat ~= nil do
        if Q.close(shell, threat, actor.uid) then
            Q.metrics.woke = Q.metrics.woke + 1
            return threat, flat, kind
        end
        Q.metrics.passed = Q.metrics.passed + 1
        if type(perception.ignore) ~= "function" or not J.threatSkip() then return nil end
        pcall(perception.ignore, actor.uid, threat, Q.ignoreMs)
        threat, flat, kind = original(actor, shell, mode, ...)
    end
    return nil
end

-- The allows wrap's question: is this fear module muted for them now?
function Q.mutes(actor, id)
    if not (Q.muted[id] or Q.muted14[id]) or Q.unmuted14[id] or not J.enabled("residents") then
        return false
    end
    local ok, asleep = pcall(Q.asleep, actor)
    if ok and asleep then
        Q.metrics.muted = Q.metrics.muted + 1
        return true
    end
    return false
end

-- ---------------------------------------------------------------- their voice
-- The record of the NPC on this shell (A-Life's registry, by the uid it stamps on the body), or nil.
function Q.recordOfShell(shell)
    local uid = J.shellUid(shell)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if uid == nil or type(actors) ~= "table" then return nil end
    local read = type(actors.peek) == "function" and actors.peek or actors.read
    if type(read) ~= "function" then return nil end
    local ok, record = pcall(read, uid)
    return ok and type(record) == "table" and record or nil
end

-- Is the NPC on this shell (record: theirs, when the caller has it) a resident asleep at home? Lying or sitting is asked
-- first: it's two table reads, and nobody else pays for the registry.
function Q.hushed(shell, record)
    if shell == nil or not J.enabled("residents") or not Q.lyingDown(shell) then return false end
    record = type(record) == "table" and record or Q.recordOfShell(shell)
    if record == nil then return false end
    local ok, asleep = pcall(Q.asleep, record, shell)
    if ok and asleep then
        Q.metrics.hushed = Q.metrics.hushed + 1
        return true
    end
    return false
end

-- Gossip.participants' list without the sleepers (the same order).
function Q.awakeOnly(list)
    if type(list) ~= "table" or #list == 0 then return list end
    local out, dropped = {}, false
    for _, p in ipairs(list) do
        if type(p) == "table" and Q.hushed(p.shell, p.actor) then dropped = true
        else out[#out + 1] = p end
    end
    return dropped and out or list
end

-- The wraps, once their tables are loaded (A-Life's server/ Lua loads at world start on clients): from the residents
-- install and again each game minute, quietly until then.
function Q.install()
    local alife = ProjectALife
    local perception = alife and alife.Perception
    if type(perception) == "table" and type(perception.findThreat) == "function" then
        J.wrap("residents", "ProjectALife.Perception", "findThreat", function(original)
            return function(actor, shell, mode, ...) return J.threatPoll(original, Q.findThreat, actor, shell, mode, ...) end
        end)
    end
    local registry = alife and alife.ModuleRegistry
    if type(registry) == "table" and type(registry.allows) == "function" then
        J.wrap("residents", "ProjectALife.ModuleRegistry", "allows", function(original)
            return function(actor, id, ...)
                if Q.mutes(actor, id) then return false end
                return original(actor, id, ...)
            end
        end)
    end
    local voice = alife and alife.Voice
    if type(voice) == "table" and type(voice.tickAmbient) == "function" then
        J.wrap("residents", "ProjectALife.Voice", "tickAmbient", function(original)
            return function(shell, ...)
                if Q.hushed(shell) then return false, "asleep" end
                return original(shell, ...)
            end
        end)
    end
    local gossip = alife and alife.Gossip
    if type(gossip) == "table" and type(gossip.participants) == "function" then
        J.wrap("residents", "ProjectALife.Gossip", "participants", function(original)
            return function(...)
                local list = original(...)
                local ok, awake = pcall(Q.awakeOnly, list)
                if ok then return awake end
                return list
            end
        end)
    end
    local director = alife and alife.ChatterDirector   -- (A-Life 1.4)
    if type(director) == "table" and type(director.calmCheck) == "function" then
        J.wrap("residents", "ProjectALife.ChatterDirector", "calmCheck", function(original)
            return function(entry, now, ...)
                if type(entry) == "table" and Q.hushed(entry.shell, entry.actor) then return false, "asleep" end
                return original(entry, now, ...)
            end
        end)
    end
end

return Q
