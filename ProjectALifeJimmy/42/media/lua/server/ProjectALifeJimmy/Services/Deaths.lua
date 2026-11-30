-- Deaths: one hook on A-Life's kill-attributed death (Revenge.onActorDied, called for every NPC
-- death once A-Life has worked out who did it), passed on to our features as the event
--   J.emit("actorDied", { actor = record, shell, kind = "player" | "actor" | "zombie" | nil, key, x, y, cause })
-- before A-Life's own revenge bookkeeping runs. Features listen with J.on("actorDied", fn) instead
-- of each wrapping A-Life (five used to: hold-ups, mercy, grief, needs, zombie bites).
-- cause: what our own code killed them with, when it did ("bled_out" from Injuries, "hunger" / "thirst" /
-- "sickness" from Needs), a fire A-Life 1.3.14 burned them to death in ("burned", Injuries: A-Life kills them in the
-- name of whoever hit them last), or turning from an infection ("turned", Injuries, the same way; "bite" from ZombieBites,
-- which kills the infected at their turn itself while A-Life's NPC wounds are off): the machine running the NPC reports it ("npcDeathCause", also passed on as the event
-- J.emit("npcDeathCause", { uid, cause })) just before the kill. A-Life names a dead or missing attacker "zombie"
-- (its flags go with the body), so without it every bleed-out and starvation was mourned as zombies.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/NpcHits"
local J = ProjectALifeJimmy

local D = { causeMs = 30000, causes = {}, settled = {}, metrics = { deaths = 0 } }
D.knownCauses = { bled_out = true, hunger = true, thirst = true, sickness = true, burned = true, turned = true, bite = true }
J.Deaths = D

-- A cause reported for uid (kept causeMs: the death reaches A-Life a moment later).
function D.noteCause(uid, cause, now)
    if type(uid) ~= "string" or not D.knownCauses[cause] then return false end
    now = now or J.nowMs()
    for id, c in pairs(D.causes) do if now - c.atMs > D.causeMs then D.causes[id] = nil end end
    D.causes[uid] = { cause = cause, atMs = now }
    J.emit("npcDeathCause", { uid = uid, cause = cause })
    return true
end

-- A cause reported for a death that didn't happen after all (the kill failed): forgotten, if it's still that one.
function D.clearCause(uid, cause)
    local c = type(uid) == "string" and D.causes[uid] or nil
    if c == nil or (cause ~= nil and c.cause ~= cause) then return false end
    D.causes[uid] = nil
    return true
end

function D.causeOf(uid, now)
    local c = uid and D.causes[uid]
    if c == nil or (now or J.nowMs()) - c.atMs > D.causeMs then return nil end
    return c.cause
end

-- The cause a death just announced had (A-Life books the player's kill after this announcement).
function D.settledCause(uid, now)
    local c = uid and D.settled[uid]
    if c == nil or (now or J.nowMs()) - c.atMs > D.causeMs then return nil end
    return c.cause
end

-- The dying NPC's uid: their shell's own marks, else A-Life's list of delegated deaths (the marks can go with the body).
function D.uidOfShell(shell)
    local uid = J.NpcHits.uidOf(shell)
    if uid ~= nil then return uid end
    local executor = ProjectALife and ProjectALife.Executor
    if executor == nil or type(executor.dying) ~= "table" then return nil end
    for id, entry in pairs(executor.dying) do
        if type(entry) == "table" and entry.shell == shell then return id end
    end
    return nil
end

function D.tooFar(shell, x, y)
    local okX, sx = J.call(shell, "getX")
    local okY, sy = J.call(shell, "getY")
    if not okX or not okY or sx == nil or sy == nil or x == nil or y == nil then return false end
    local reach = J.NpcHits.reachTiles
    return math.abs(sx - x) > reach or math.abs(sy - y) > reach
end

-- A-Life names whoever wounded the NPC last, with no time on it, and everything it does for a kill (reputation, revenge,
-- personal reputation, people's opinions) hangs off that name. So the name is checked here, once: a player without a real
-- hit just before the death isn't the killer, and the death is nobody's. Deaths with no name go on as they were.
function D.resolveWrap(original)
    return function(shell, ...)
        local kind, key, x, y, killer = original(shell, ...)
        if kind ~= "player" then return kind, key, x, y, killer end
        local uid = D.uidOfShell(shell)
        if uid == nil then
            D.metrics.unknown = (D.metrics.unknown or 0) + 1
            return kind, key, x, y, killer
        end
        if J.NpcHits.killedBy(uid, key, D.causeOf(uid), D.tooFar(shell, x, y)) then return kind, key, x, y, killer end
        D.metrics.unnamed = (D.metrics.unnamed or 0) + 1
        J.log(string.format("death of %s: not in %s's name (no real hit just before it)", tostring(uid), tostring(key)))
        local attribution = ProjectALife.KillAttribution
        if type(attribution.remember) == "function" then attribution.remember(shell, nil, nil, nil, nil, nil) end
        return nil
    end
end

function D.announce(actor, shell, kind, key, x, y)
    if type(actor) ~= "table" then return end
    if kind == nil then
        local revenge = ProjectALife and ProjectALife.Revenge
        if revenge and type(revenge.attribute) == "function" then
            local ok, k, kk, xx, yy = pcall(revenge.attribute, shell)
            if ok then kind, key, x, y = k, kk, xx, yy end
        end
    end
    local cause = D.causeOf(actor.uid)
    D.causes[actor.uid or ""] = nil
    if actor.uid ~= nil then
        local at = J.nowMs()
        for id, c in pairs(D.settled) do if at - c.atMs > D.causeMs then D.settled[id] = nil end end
        D.settled[actor.uid] = cause and { cause = cause, atMs = at } or nil
    end
    D.metrics.deaths = D.metrics.deaths + 1
    J.emit("actorDied", { actor = actor, shell = shell, kind = kind, key = key, x = x, y = y, cause = cause })
end

J.command("npcDeathCause", function(player, args)
    if type(args) ~= "table" then return end
    if args.clear == true then D.clearCause(args.uid, args.cause) else D.noteCause(args.uid, args.cause) end
end)

J.addInstaller("deaths", function()
    J.wrap("deaths", "ProjectALife.KillAttribution", "resolve", D.resolveWrap)
    J.wrap("deaths", "ProjectALife.Revenge", "onActorDied", function(original)
        return function(actor, shell, kind, key, x, y, ...)
            pcall(D.announce, actor, shell, kind, key, x, y)
            return original(actor, shell, kind, key, x, y, ...)
        end
    end)
end)

return D
