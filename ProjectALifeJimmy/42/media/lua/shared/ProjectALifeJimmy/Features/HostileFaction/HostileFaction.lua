-- Hostile faction: a player faction's people treat every player outside it as hostile (multiplayer only).
-- The faction's leader turns it on in My people > Reputation ("Our people treat other players as hostile"), when the
-- server allows it (sandbox HostileFactions_Allow, off by default). The server keeps the switch per A-Life faction of
-- ours (jimmy_pf_<vanilla faction> or jimmy_pp_<player>) in a global table, with who counts as one of them (the
-- vanilla faction's members, the owner, the creators of its bases) and whether the server has PvP on, and sends it to
-- clients when it changes (server/.../HostileFaction/Server.lua). Here, on every machine that asks A-Life about
-- hostility (the NPC's AI machine, the server checking a client's hit, each player's hover tags):
--   Relations.hostileToPlayer  true, and Relations.playerStance "hostile", for one of the faction's people (a resident
--                              of its bases, or anyone of its A-Life faction: a party out) toward a player who isn't one
--                              of them
-- Never while the server's PvP is off, never toward a player in ghost mode, invisible or with the game's PvP safety on
-- (server SafetySystem), never while A-Life holds a truce (a robbery truce with that player, hostileOverride false). A-Life's own protections
-- (TargetPolicy.protection: safehouses, and non-PvP zones as its Combat_NonPvpZoneShield says) still stop every attack, and
-- Residents still spares its base's own people.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
local J = ProjectALifeJimmy

local H = J.HostileFaction or { KEY = "ProjectALifeJimmy.HostileFactions" }
J.HostileFaction = H
H.metrics = H.metrics or { hostile = 0 }

-- The sandbox switch (the server allows player factions to be hostile to other players).
function H.allowed() return J.enabled("hostile_faction") end

-- { pvp = true | false | nil (unknown), allowed (the sandbox option when last published), last = { [factionId] = hours
-- flipped }, factions = { [factionId] = { kind, name, owner, by, h, allies = { key = true } } } }. Read only: clients
-- never write into the server's table (H.store on the server fills in what's missing).
local NONE = {}
function H.data()
    if ModData == nil then return { factions = NONE } end
    local data = ModData.getOrCreate(H.KEY)
    if type(data.factions) ~= "table" then return { factions = NONE, pvp = data.pvp } end
    return data
end

-- Our A-Life faction id for a scope: a vanilla faction's ("faction", name) or a lone player's ("player", key).
function H.factionIdFor(kind, name)
    if name == nil then return nil end
    return (kind == "faction" and "jimmy_pf_" or "jimmy_pp_") .. J.slug(name)
end

-- The entry this NPC answers to, or nil: their own A-Life faction's, else (a resident who hasn't joined it,
-- Residents_JoinFaction off) their base's owner's.
-- A resident's base must be the entry's own (ids are slugs, which two names can share).
function H.entryOf(actor, data)
    if type(actor) ~= "table" then return nil end
    local factions = (data or H.data()).factions
    local memory = type(actor.memory) == "table" and actor.memory or nil
    local resident = memory and type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    local B = J.BaseAreas
    local base = resident and B and type(B.base) == "function" and B.base(resident.baseId) or nil
    if type(base) == "table" then
        local kind = base.ownerKind == "faction" and "faction" or "player"
        local entry = factions[H.factionIdFor(kind, base.owner)]
        if entry == nil or entry.kind ~= kind or (kind == "faction" and entry.name ~= base.owner) or (kind == "player" and entry.owner ~= base.owner) then
            return nil
        end
        return entry
    end
    return actor.factionId ~= nil and factions[actor.factionId] or nil
end

-- One of the faction's own (never a target): the owner, a listed ally (the vanilla faction's members, its bases'
-- creators: the server's list), or in the vanilla faction it is (this machine's view, for a join the list hasn't caught).
function H.isOwn(entry, player, key)
    if key == entry.owner or (type(entry.allies) == "table" and entry.allies[key] == true) then return true end
    local B = J.BaseAreas
    local faction = B and type(B.factionName) == "function" and B.factionName(player) or nil
    return entry.kind == "faction" and faction ~= nil and faction == entry.name
end

-- Never a target, whatever the switch: in ghost mode or invisible (admins watching), or with the game's PvP safety on.
function H.exempt(player)
    local _, ghost = J.call(player, "isGhostMode")
    local _, invisible = J.call(player, "isInvisible")
    return ghost == true or invisible == true or J.gameSafetyOn(player) == true
end

-- A-Life's truces win: a robbery truce with this player still running, or the NPC forced friendly (hostileOverride false).
function H.truce(actor, key)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil then return false end
    if memory.hostileOverride == false then return true end
    local untilMs = type(memory.robberyTruce) == "table" and tonumber(memory.robberyTruce[key]) or nil
    return untilMs ~= nil and J.nowMs() < untilMs
end

-- Is this NPC one of a hostile faction's people, and the player not one of them? (multiplayer, the server's PvP on)
function H.hostileTo(actor, player)
    if player == nil or not H.allowed() or not J.isMultiplayer() then return false end
    local data = H.data()
    if data.pvp == false or J.isEmpty(data.factions) then return false end
    local entry = H.entryOf(actor, data)
    if entry == nil then return false end
    local key = J.playerKey(player)
    if key == nil or H.isOwn(entry, player, key) or H.exempt(player) or H.truce(actor, key) then return false end
    return true
end

J.feature{
    id = "hostile_faction", option = "HostileFactions_Allow", default = false,
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        return { hostile_faction_answers = delta("hostile_faction_answers", H.metrics.hostile) }
    end,
    install = function()
        -- Wraps, not A-Life's hostility slot: A-Life answers from the faction's recorded status before it asks the slot,
        -- and our own factions are recorded allied with their owner (Standing).
        J.wrap("hostile_faction", "ProjectALife.Relations", "hostileToPlayer", function(original)
            return function(actor, player, ...)
                local ok, yes = pcall(H.hostileTo, actor, player)
                if ok and yes then
                    H.metrics.hostile = H.metrics.hostile + 1
                    return true
                end
                return original(actor, player, ...)
            end
        end)
        J.wrap("hostile_faction", "ProjectALife.Relations", "playerStance", function(original)
            return function(actor, player, ...)
                local ok, yes = pcall(H.hostileTo, actor, player)
                if ok and yes then return "hostile" end
                return original(actor, player, ...)
            end
        end)
    end,
}

-- Clients: take the server's table.
if Events ~= nil and Events.OnReceiveGlobalModData then
    Events.OnReceiveGlobalModData.Add(function(key, data)
        if key == H.KEY and type(data) == "table" and ModData ~= nil then ModData.add(H.KEY, data) end
    end)
end
if Events ~= nil and Events.OnInitGlobalModData then
    Events.OnInitGlobalModData.Add(function()
        if ModData == nil then return end
        if J.isMultiplayerClient() then
            if type(ModData.request) == "function" then pcall(ModData.request, H.KEY) end
        elseif type(isServer) == "function" and isServer() and H.store then pcall(H.store) end
    end)
end

return H
