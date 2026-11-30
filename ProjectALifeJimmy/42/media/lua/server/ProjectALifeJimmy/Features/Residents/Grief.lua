-- Grief: when a resident dies, the rest of their base mourn them for three game days:
--   memory.jimmyGrief = { name, untilHours, killer }   (Tasks shows "Mourning <name>" off
--   duty, and one of them says so - Announce, once per death)
--   raids on the base: they fight worse while mourning (Sieges reads jimmyGrief)
--   the killer: a player who isn't one of the base's people - the residents turn on them;
--   an NPC - their crew now counts as holding a grudge, so you can send people to hunt them
--   (Missions' "Hunt a grudge"). Zombies, or you and your own people: just the grief.
-- Deaths are noticed as residents go missing from the base's list; who did it comes from
-- A-Life's own kill attribution (Revenge.onActorDied). Sandbox Residents_Grief.
-- Gone from the list isn't dead: only a record marked dead, or one gone from the registry after
-- A-Life reported the death, is mourned. An admin purge or a test's tidy removes the record with
-- no death (A-Life keeps dead records, 256 of them), and was mourned as one "(unknown)"; so was
-- everyone who left on a mission (taken off the map as they go). Let go (not a resident any more)
-- is never a death. Deaths A-Life never hears of are passed on as events instead: a raid on the
-- base while you're away ("siegeKilled", Sieges removes the fallen), and a mission's dead
-- ("missionReturned" / "missionLost" with `fallen`: mourned when the rest come back, or don't).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/NpcHits"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local G = { hours = 72, killers = {}, known = {}, metrics = { mourned = 0, grudges = 0 } }
R.grief = G

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function on() return J.enabled("residents") and J.opt("Residents_Grief", true) == true end

-- Is someone grieving now? Their loss's name, or nil.
function G.mourning(memory, hours)
    local g = type(memory) == "table" and memory.jimmyGrief or nil
    if type(g) ~= "table" or (hours or J.worldHours()) >= (tonumber(g.untilHours) or 0) then return nil end
    return g.name
end

-- A resident's death, as A-Life attributes it: remember who did it (and what, when our code killed them: cause
-- "bled_out", "hunger"... - A-Life names a dead or missing attacker "zombie", which a bleed-out's often is).
function G.onDied(actor, kind, key, cause)
    if type(actor) ~= "table" or R.residentOf(actor) == nil then return false end
    G.killers[actor.uid] = { kind = kind, key = key, cause = cause, uid = actor.uid, atMs = J.nowMs() }
    return true
end

-- For the log: "zombie", "actor palife:...", "bled_out (A-Life: zombie)", "unknown".
function G.killerText(killer)
    if type(killer) ~= "table" then return "unknown" end
    local who = tostring(killer.kind or "unknown") .. (killer.key ~= nil and (" " .. tostring(killer.key)) or "")
    if killer.cause ~= nil then return tostring(killer.cause) .. " (A-Life: " .. who .. ")" end
    return who
end

-- A fire or turning is nobody's doing: A-Life kills them in the name of whoever hit them last (Kill(lastAttacker or
-- shell)), which isn't who killed them. Nor is a player the killer without a real hit just before (Services/NpcHits.lua).
-- No grudge, no one to blame in the mourning.
function G.blames(killer)
    if type(killer) ~= "table" or J.NpcHits.nobodys[killer.cause or ""] then return false end
    return killer.kind ~= "player" or J.NpcHits.within(killer.uid, killer.key, killer.atMs)
end

-- base mourns the resident uid (name). killer = { kind = "player"|"actor"|"zombie", key }.
function G.mourn(base, uid, name, killer, hours)
    local reg = actors()
    hours = hours or J.worldHours()
    local living = R.residents(base.id)
    for _, r in ipairs(living) do
        reg.update(r.uid, r.revision, function(x)
            x.memory.jimmyGrief = { name = name, untilHours = hours + G.hours, killer = G.blames(killer) and killer.key or nil }
            if killer and killer.kind == "player" and killer.grudge then
                x.memory.hostileToPlayerKeys = type(x.memory.hostileToPlayerKeys) == "table" and x.memory.hostileToPlayerKeys or {}
                x.memory.hostileToPlayerKeys[killer.key] = true
            end
        end)
    end
    G.metrics.mourned = G.metrics.mourned + 1
    J.log(string.format("residents: %s mourn %s (%s)", tostring(base.name or base.id), tostring(name), G.killerText(killer)))
    return #living
end

-- An NPC killer: their crew holds a grudge against the base's founder (so they can be hunted).
function G.grudgeOn(killerUid, base)
    local reg = actors()
    local killer = reg and reg.read(killerUid)
    local memory = killer and type(killer.memory) == "table" and killer.memory or nil
    local founder = base.createdBy or (base.ownerKind == "player" and base.owner) or nil
    if memory == nil or founder == nil or R.residentOf(killer) ~= nil then return 0 end
    local crew = {}
    pcall(reg.each, function(r)
        local m = type(r.memory) == "table" and r.memory or {}
        if r.lifecycle ~= "dead" and (r.uid == killerUid or (memory.groupId ~= nil and m.groupId == memory.groupId)) then crew[#crew + 1] = r end
    end)
    for _, r in ipairs(crew) do
        reg.update(r.uid, r.revision, function(x)
            x.memory.hostileToPlayerKeys = type(x.memory.hostileToPlayerKeys) == "table" and x.memory.hostileToPlayerKeys or {}
            x.memory.hostileToPlayerKeys[founder] = true
        end)
    end
    G.metrics.grudges = G.metrics.grudges + 1
    return #crew
end

-- Each minute: residents missing since last time who are dead are mourned.
function G.tick(hours)
    if not on() then return end
    local reg = actors()
    if reg == nil then return end
    for _, base in pairs(J.BaseAreas.data().bases) do
        if base.siteId ~= nil then
            local now = {}
            for _, r in ipairs(R.residents(base.id)) do now[r.uid] = J.nameOf(r, J.t("IGUI_ALJ_Residents_OneOfThem")) end
            local before = G.known[base.id]
            if before ~= nil then
                for uid, name in pairs(before) do
                    if now[uid] == nil then
                        local record = reg.read(uid)
                        local killer = G.killers[uid]
                        G.killers[uid] = nil
                        if (record ~= nil and record.lifecycle == "dead") or (record == nil and killer ~= nil) then
                            if not G.blames(killer) then   -- (a fire: A-Life named whoever hit them last)
                            elseif killer.kind == "player" then
                                local ok, member = pcall(R.isMember, base.id, killer.key)
                                killer.grudge = not (ok and member)
                            elseif killer.kind == "actor" and killer.key ~= nil then
                                G.grudgeOn(killer.key, base)
                            end
                            G.mourn(base, uid, name, killer, hours)
                        end
                    end
                end
            end
            G.known[base.id] = now
        end
    end
end

-- Residents who died on a mission (Missions: fallen = { { uid, name } }): they left the list when they went.
function G.onFallen(baseId, fallen, hours)
    local B = J.BaseAreas
    local base = B and B.base(baseId)
    if not on() or actors() == nil or base == nil or type(fallen) ~= "table" then return 0 end
    for _, f in ipairs(fallen) do G.mourn(base, f.uid, f.name, { kind = "mission" }, hours) end
    return #fallen
end

J.on("actorDied", function(e) if e then G.onDied(e.actor, e.kind, e.key, e.cause) end end)
J.on("siegeKilled", function(e) if e then G.onDied(e.actor, "raid", nil) end end)
J.on("missionReturned", function(e) if e then G.onFallen(e.baseId, e.fallen) end end)
J.on("missionLost", function(e) if e then G.onFallen(e.baseId, e.fallen) end end)

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() then return end
        local ok, err = pcall(G.tick, J.worldHours())
        if not ok then J.log("residents grief failed: " .. tostring(err)) end
    end)
end

return G
