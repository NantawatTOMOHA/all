-- Aim calm: your own people, and someone you're saving from zombies, don't mind where your gun points.
-- A-Life's ThreatWatch barks AIMED_AT ("Whoa, point that somewhere else!") at anyone a player aims at who isn't hostile
-- to them, and may turn a careful crew on them. In a fight it swaps that for "Not me! Shoot them!" only when the NPC's
-- own record shows them fighting (Watch.fightingOther: Talk.inFight, held 6 s), so an escort following you, in cover or
-- reloading while you shoot raiders barked as if nothing were going on.
-- Here nobody on your side reacts to your aim at all, nor anyone you're saving:
--   own side   your own people, those following or waiting for you (Core J.isOwnSide): always;
--   allies     a crew allied with you (allied standing with its faction, or +allyGroupPoints of its own): while a fight
--              is on round them (they or anyone within fightRadius in a fight, A-Life's Talk.inFight).
--   rescue     anyone else being mauled: a real zombie within rescueTiles of them, and your aim on a zombie near them
--              (Services/ZombieCrowd: within aimSlack degrees and the zombie's width, as A-Life's own aim test; nearer to
--              you than they are, or nearer to your line of aim, so one behind them doesn't count), kept a
--              second per NPC and player. A-Life's fight filter only counts an NPC in a fight of its own or deciding about a
--              zombie, so a stranger grabbed, reloading or backing off took the gun on the zombies as aimed at them, and its
--              careful crew could turn on their rescuer. Here A-Life's fight path runs: its "Not me! Shoot them!" if you hold
--              your sights on the NPC itself (fightAim), nothing else.
-- Never for someone hostile to you or fighting you. The scan (server, or single player) treats them as busy with a fight
-- (fightingOther true, so A-Life's other aim checks filter the aim the same way) and says nothing (fightAim); react,
-- Panic.onAimedAt and HostileAct.noteAim (AimWatch asks it with no fight filter) stand down too, for A-Life's sandbox with
-- its fight filter off (the scan skips fightingOther then).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ZombieCrowd"
local J = ProjectALifeJimmy

local A = { allyGroupPoints = 50, fightRadius = 30, fightCacheMs = 1000, fights = {},
    rescueTiles = 5, aimSlack = 16, aimReach = 20, rescueCacheMs = 1000, rescues = {},
    metrics = { quietOwn = 0, quietAlly = 0, quietRescue = 0, fightLinesHeld = 0 } }
J.AimCalm = A

local function enabled() return J.enabled("aim_calm") end

-- Allied with this crew: allied standing with its faction, or the crew owes you allyGroupPoints of its own.
function A.isAlly(key, record)
    local memory = type(record.memory) == "table" and record.memory or {}
    local o = memory.jimmyOrder
    if type(o) == "table" and o.ally == true and J.sameSide(o.player, key) then return true end
    local standing = J.StandingService
    if standing == nil or key == nil then return false end
    if record.factionId ~= nil and standing.labelFor(key, record.factionId) == "allied" then return true end
    local groupId = memory.groupId or (memory.outpostId and ("outpost:" .. tostring(memory.outpostId))) or nil
    return groupId ~= nil and (tonumber(standing.groupPoints(key, groupId)) or 0) >= A.allyGroupPoints
end

-- Is a fight on round them: they, or anyone within fightRadius, in a fight (A-Life's Talk.inFight)? Kept a second per NPC.
function A.fightNear(record, now)
    local talk, actors = ProjectALife.Talk, ProjectALife.ActorRegistry
    if talk == nil or type(talk.inFight) ~= "function" then return false end
    local uid = tostring(record.uid)
    local cached = A.fights[uid]
    if cached ~= nil and now >= cached.at and now - cached.at < A.fightCacheMs then return cached.on end
    local okSelf, own = pcall(talk.inFight, record, now)
    local on = okSelf and own == true
    local x, y = J.xy(record.worldPosition)
    if not on and x ~= nil and actors ~= nil and type(actors.each) == "function" then
        pcall(actors.each, function(r)
            if on or r.uid == record.uid or r.lifecycle ~= "active" then return end
            local rx, ry = J.xy(r.worldPosition)
            if rx == nil or (rx - x) ^ 2 + (ry - y) ^ 2 > A.fightRadius ^ 2 then return end
            local ok, fighting = pcall(talk.inFight, r, now)
            if ok and fighting == true then on = true end
        end)
    end
    A.fights[uid] = { at = now, on = on }
    return on
end

-- Against this player: hostile to them (A-Life's Relations), or fighting them.
local function against(record, key)
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.combatTargetKind == "player" and memory.combatTargetPlayerKey ~= nil and J.sameSide(memory.combatTargetPlayerKey, key) then
        return true
    end
    local relations, player = ProjectALife.Relations, J.playerByKey(key)
    if player == nil or relations == nil or type(relations.hostileToPlayer) ~= "function" then return false end
    local ok, hostile = pcall(relations.hostileToPlayer, record, player)
    return ok and hostile == true
end

-- Is this NPC being mauled while the player's aim is on a zombie beside them: a real zombie within rescueTiles of them, and
-- the player facing one of those zombies? Kept rescueCacheMs per NPC and player.
function A.rescue(record, key, now)
    local id = tostring(record.uid) .. "|" .. tostring(key)
    local cached = A.rescues[id]
    if cached ~= nil and now >= cached.at and now - cached.at < A.rescueCacheMs then return cached.on end
    local C = J.ZombieCrowd
    local x, y, z = C.xyz(J.shellOf(record.uid))
    if x == nil then
        x, y = J.xy(record.worldPosition)
        z = x ~= nil and tonumber(record.worldPosition.z) or 0
    end
    local player = J.playerByKey(key)
    local on = false
    if x ~= nil and player ~= nil then
        local n, _, rows = C.near(x, y, z, A.rescueTiles, now)
        on = n > 0 and C.inLine(player, rows, A.aimSlack, A.aimReach, x, y)
    end
    for other, entry in pairs(A.rescues) do
        if now < entry.at or now - entry.at >= A.rescueCacheMs then A.rescues[other] = nil end
    end
    A.rescues[id] = { at = now, on = on }
    return on
end

-- Does this NPC let the player's aim go: "own", "ally", "rescue", or nil. player: the player or their key.
function A.exempt(record, player, now)
    if type(record) ~= "table" or player == nil then return nil end
    local key = J.playerKey(player)
    if key == nil then return nil end
    now = tonumber(now) or J.nowMs()
    local own = J.isOwnSide(record, key, now)
    local friend = own or A.isAlly(key, record)
    if friend and against(record, key) then return nil end
    if own then return "own" end
    if friend and A.fightNear(record, now) then return "ally" end
    if not A.rescue(record, key, now) then return nil end
    if not friend and against(record, key) then return nil end
    return "rescue"
end

local function count(why)
    if why == "own" then A.metrics.quietOwn = A.metrics.quietOwn + 1
    elseif why == "rescue" then A.metrics.quietRescue = A.metrics.quietRescue + 1
    else A.metrics.quietAlly = A.metrics.quietAlly + 1 end
end

J.feature{
    id = "aim_calm", option = "AimCalm_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { aim_calm_own = delta("aim_calm_own", A.metrics.quietOwn), aim_calm_ally = delta("aim_calm_ally", A.metrics.quietAlly),
            aim_calm_rescue = delta("aim_calm_rescue", A.metrics.quietRescue) }
    end,
    install = function()
        J.wrap("aim_calm", "ProjectALife.ThreatWatch", "fightingOther", function(original)
            return function(record, playerKey, now, ...)
                local busy = original(record, playerKey, now, ...)
                if busy == true or not enabled() then return busy end
                local ok, why = pcall(A.exempt, record, playerKey, now)
                if ok and why ~= nil then return true end
                return busy
            end
        end)
        J.wrap("aim_calm", "ProjectALife.ThreatWatch", "fightAim", function(original)
            return function(record, shell, player, playerKey, now, ...)
                if enabled() then
                    local ok, why = pcall(A.exempt, record, playerKey or player, now)
                    if ok and why == "rescue" then
                        count(why)   -- (A-Life's own fight path: its line if your sights stay on them)
                    elseif ok and why ~= nil then
                        local watch = ProjectALife.ThreatWatch
                        if type(watch.held) == "table" then watch.held[tostring(playerKey) .. ":" .. tostring(record.uid)] = nil end
                        count(why)
                        A.metrics.fightLinesHeld = A.metrics.fightLinesHeld + 1
                        return false
                    end
                end
                return original(record, shell, player, playerKey, now, ...)
            end
        end)
        J.wrap("aim_calm", "ProjectALife.ThreatWatch", "react", function(original)
            return function(record, shell, player, kind, now, ...)
                if enabled() then
                    local ok, why = pcall(A.exempt, record, player, now)
                    if ok and why ~= nil then count(why) return false end
                end
                return original(record, shell, player, kind, now, ...)
            end
        end)
        J.wrap("aim_calm", "ProjectALife.ModulePanic", "onAimedAt", function(original)
            return function(record, shell, player, now, ...)
                if enabled() then
                    local ok, why = pcall(A.exempt, record, player, now)
                    if ok and why ~= nil then return false end
                end
                return original(record, shell, player, now, ...)
            end
        end)
        J.wrap("aim_calm", "ProjectALife.HostileAct", "noteAim", function(original)
            return function(record, shell, player, now, ...)
                if enabled() then
                    local ok, why = pcall(A.exempt, record, player, now)
                    if ok and why ~= nil then return false end
                end
                return original(record, shell, player, now, ...)
            end
        end)
    end,
}

return A
