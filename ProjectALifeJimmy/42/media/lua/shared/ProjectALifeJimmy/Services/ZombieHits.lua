-- Zombie hits: when each player last hit a real zombie (not an A-Life NPC shell).
-- NPCs are zombies to the engine, so a swing or shot at a zombie next to an NPC can
-- hit the NPC too; Standing uses this to tell an accident from an attack.
-- OnHitZombie fires where the hit is processed (the attacker's client in MP), so
-- clients forward it to the server (at most once a second per player).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Z = { last = {}, sentAt = 0, sendEveryMs = 1000 }
J.ZombieHits = Z

local function isNpcShell(zombie)
    local ok, data = J.call(zombie, "getModData")
    if ok and type(data) == "table" and data.ProjectALifeUID ~= nil then return true end
    local okVar, uid = J.call(zombie, "GetVariable", "ALifeUID")
    return okVar and type(uid) == "string" and uid ~= ""
end

function Z.note(key, atMs)
    if key ~= nil then Z.last[key] = tonumber(atMs) or J.nowMs() end
end

-- Did this player hit a real zombie within windowMs of atMs?
function Z.near(key, atMs, windowMs)
    local last = key and Z.last[key]
    return last ~= nil and math.abs(last - atMs) <= windowMs
end

function Z.onHitZombie(zombie, attacker)
    if zombie == nil or attacker == nil or type(instanceof) ~= "function" then return end
    local okPlayer, isPlayer = pcall(instanceof, attacker, "IsoPlayer")
    if not okPlayer or not isPlayer or isNpcShell(zombie) then return end
    local key, now = J.playerKey(attacker), J.nowMs()
    Z.note(key, now)
    if J.isMultiplayerClient() and now - Z.sentAt >= Z.sendEveryMs and type(sendClientCommand) == "function" then
        Z.sentAt = now
        sendClientCommand(attacker, J.MODULE, "hitZombie", {})
    end
end

J.command("hitZombie", function(player)
    Z.note(J.playerKey(player), J.nowMs())
end)

if Events ~= nil and Events.OnHitZombie then
    Events.OnHitZombie.Add(function(zombie, attacker)
        pcall(Z.onHitZombie, zombie, attacker)
    end)
end

return Z
