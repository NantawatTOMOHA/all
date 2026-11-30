-- NPC hits: when each player last really struck each NPC, for telling a kill from a death that only carries a name.
-- A-Life kills an NPC in the name of whoever wounded them last (Health.lastAttacker: no time on it, cleared only at death),
-- for fire, turning and bleeding out alike, and the engine's getAttackedBy goes as stale. So a name on a death says nothing
-- about when that player was last there.
-- OnHitZombie is the one place that sees every blow: it fires on the hitter's own machine whoever runs the NPC, before
-- A-Life weighs the hit, for a forgiven blow (FriendlyFire: no Standing deed) and for a blow that kills outright (no deed
-- before the kill). A hit an MP client handles alone never reaches the server's Reputation at all. An MP client forwards
-- the hit ("npcHit", per NPC at most every N.sendEveryMs); the server stamps its own clock, as the kill's time is its own.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local N = J.NpcHits or { hits = {}, sentAt = {} }
J.NpcHits = N
N.windowMs = 30000     -- a hit this long before the death still makes it that player's kill
N.keepMs = 120000      -- how long a hit is remembered (Grief asks up to a game minute after the death)
N.bleedMs = 120000     -- a bleed-out is slow: a hit this long before it still counts
N.reachTiles = 80      -- no further than this from the NPC, as A-Life's own check of a client's report
N.sendEveryMs = 250
-- Causes (Services/Deaths.lua) that nobody did, whoever A-Life names. A bleed-out isn't one: it goes by the hit.
N.nobodys = { burned = true, turned = true, bite = true, hunger = true, thirst = true, sickness = true }

function N.uidOf(shell)
    local ok, data = J.call(shell, "getModData")
    local uid = ok and type(data) == "table" and data.ProjectALifeUID or nil
    if uid == nil then
        local okVar, value = J.call(shell, "GetVariable", "ALifeUID")
        uid = okVar and value or nil
    end
    return type(uid) == "string" and uid ~= "" and uid or nil
end

function N.note(uid, key, atMs)
    if uid == nil or key == nil then return false end
    atMs = tonumber(atMs) or J.nowMs()
    for id, at in pairs(N.hits) do
        if atMs - at > N.keepMs then N.hits[id] = nil end
    end
    N.hits[tostring(uid) .. "|" .. tostring(key)] = atMs
    return true
end

-- Did this player hit this NPC within N.windowMs before atMs (or after it: a hit reaches the server after its kill)?
function N.within(uid, key, atMs)
    local at = N.hits[tostring(uid) .. "|" .. tostring(key)]
    return at ~= nil and (tonumber(atMs) or J.nowMs()) - at <= N.windowMs
end

-- May this player be named for this NPC's death? A real hit just before it, by someone within reach of the body.
function N.killedBy(uid, key, cause, far, atMs)
    if cause ~= nil and N.nobodys[cause] then return false end
    if far then return false end
    local at = N.hits[tostring(uid) .. "|" .. tostring(key)]
    if at == nil then return false end
    return (tonumber(atMs) or J.nowMs()) - at <= (cause == "bled_out" and N.bleedMs or N.windowMs)
end

-- A death at atMs in player key's name: "none" (nobody's doing), "real" (they hit them just now), else "accident".
function N.blame(uid, key, atMs, cause)
    if cause ~= nil and N.nobodys[cause] then return "none" end
    return N.within(uid, key, atMs) and "real" or "accident"
end

function N.onHitZombie(zombie, attacker)
    if not J.isa(attacker, "IsoPlayer") then return end
    local uid = N.uidOf(zombie)
    if uid == nil then return end
    if not J.isMultiplayerClient() then return N.note(uid, J.playerKey(attacker), J.nowMs()) end
    local _, here = J.call(attacker, "isLocalPlayer")
    local now = J.nowMs()
    if here ~= true or now - (N.sentAt[uid] or -N.sendEveryMs) < N.sendEveryMs or type(sendClientCommand) ~= "function" then return end
    for id, at in pairs(N.sentAt) do
        if now - at > N.keepMs then N.sentAt[id] = nil end
    end
    N.sentAt[uid] = now
    sendClientCommand(attacker, J.MODULE, "npcHit", { uid = uid })
end

J.command("npcHit", function(player, args)
    if type(args) == "table" and type(args.uid) == "string" and #args.uid <= 128 then N.note(args.uid, J.playerKey(player), J.nowMs()) end
end)

if Events ~= nil and Events.OnHitZombie then
    Events.OnHitZombie.Add(function(zombie, attacker)
        pcall(N.onHitZombie, zombie, attacker)
    end)
end

return N
