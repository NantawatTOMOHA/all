-- Hostile faction (server): the switch, who may flip it, and the table every machine reads
-- (see shared/.../HostileFaction/HostileFaction.lua).
--   hostileFactionSet { on }  the page's faction (the player's vanilla faction, or the player alone) on or off: only its
--                             leader (the vanilla faction's owner; a lone player for themselves) or an admin, only in
--                             multiplayer with the sandbox option on, at most once per H.cooldownHours for a faction, and
--                             never for an id another faction or player's name also makes (slugs). A News line at the
--                             faction's first base, and a note to whoever flipped it
--   the faction report        hostility = { on, may, why, pvpOff } for the Reputation section (nil in single player)
--   once a game minute        each entry's leader, allies (vanilla faction members, the owner, its bases' creators) and
--                             the server's PvP setting worked out again, sent to clients only when something changed.
--                             Entries go (with a News line) when their vanilla faction is disbanded, or when a lone player
--                             joins a vanilla faction (its leader decides from then on). The sandbox option turned back on
--                             with entries kept: a News line for each, as they're hostile again

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/HostileFaction/HostileFaction"
require "ProjectALifeJimmy/Services/PlayerFactions"
local J = ProjectALifeJimmy
local H = J.HostileFaction

H.cooldownHours = 1   -- game hours between two flips of one faction's switch
H.whyKeys = { off = "IGUI_ALJ_Hostile_WhyOff", leader = "IGUI_ALJ_Hostile_WhyLeader", single = "IGUI_ALJ_Hostile_WhySingle",
    cooldown = "IGUI_ALJ_Hostile_WhyCooldown", clash = "IGUI_ALJ_Hostile_WhyClash", kept = "IGUI_ALJ_Hostile_WhyOffKept" }

-- The table, writable (server and single player only).
function H.store()
    if ModData == nil then return { factions = {}, last = {} } end
    local data = ModData.getOrCreate(H.KEY)
    data.factions = type(data.factions) == "table" and data.factions or {}
    data.last = type(data.last) == "table" and data.last or {}
    return data
end

-- The server's PvP setting: true / false, nil when it can't be read (then A-Life's way: no check).
function H.serverPvp()
    if type(getServerOptions) ~= "function" then return nil end
    local ok, on = pcall(function() return getServerOptions():getBoolean("PVP") end)
    if ok and (on == true or on == false) then return on end
    return nil
end

-- The page's faction for this player: { id, kind, name, key } (FactionPage's scope: the vanilla faction, else the player).
function H.scopeOf(player)
    local who = J.BaseAreas.who(player)
    if who.faction ~= nil then return { id = H.factionIdFor("faction", who.faction), kind = "faction", name = who.faction, key = who.key }, who end
    return { id = H.factionIdFor("player", who.key), kind = "player", name = who.key, key = who.key }, who
end

-- The vanilla faction object by name (nil without one).
local function vanillaFaction(name)
    if name == nil or Faction == nil or type(Faction.getFaction) ~= "function" then return nil end
    local ok, faction = pcall(Faction.getFaction, name)
    return ok and faction or nil
end

-- The vanilla faction's leader (its owner's username), or nil.
function H.leaderOf(name)
    local _, owner = J.call(vanillaFaction(name), "getOwner")
    return type(owner) == "string" and owner ~= "" and owner or nil
end

-- Does another live name make this scope's id (J.slug lowercases, folds and cuts at 40)? Vanilla faction names for a
-- faction; for a lone player the owners of player bases, players online, and kept entries.
function H.clash(scope)
    local names = {}
    if scope.kind == "faction" then
        local okList, list = false, nil
        if Faction ~= nil and type(Faction.getFactions) == "function" then okList, list = pcall(Faction.getFactions) end
        local _, size = J.call(okList and list or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local _, f = J.call(list, "get", i)
            local _, name = J.call(f, "getName")
            if type(name) == "string" then names[#names + 1] = name end
        end
    else
        for _, base in pairs(J.BaseAreas.data().bases or {}) do
            if base.ownerKind ~= "faction" and base.owner ~= nil then names[#names + 1] = tostring(base.owner) end
        end
        local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
        local _, size = J.call(online, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local _, p = J.call(online, "get", i)
            local key = p and J.playerKey(p)
            if key ~= nil then names[#names + 1] = key end
        end
    end
    for id, entry in pairs(H.store().factions) do
        if id == scope.id then names[#names + 1] = scope.kind == "faction" and entry.name or entry.owner end
    end
    for _, name in ipairs(names) do
        if name ~= scope.name and H.factionIdFor(scope.kind, name) == scope.id then return true end
    end
    return false
end

-- May this player flip their page's switch? true, or false and why ("single", "off", "leader").
function H.mayToggle(player)
    if not J.isMultiplayer() then return false, "single" end
    if not H.allowed() then return false, "off" end
    local scope, who = H.scopeOf(player)
    if who.admin or scope.kind == "player" then return true end
    if H.leaderOf(scope.name) == scope.key then return true end
    return false, "leader"
end

function H.isOn(factionId) return factionId ~= nil and H.store().factions[factionId] ~= nil end

-- The faction's bases, by name (the News line goes to the first).
function H.basesOf(entry)
    local B, out = J.BaseAreas, {}
    for _, base in pairs(B.data().bases or {}) do
        if (entry.kind == "faction" and base.ownerKind == "faction" and base.owner == entry.name)
                or (entry.kind == "player" and base.ownerKind ~= "faction" and base.owner == entry.owner) then
            out[#out + 1] = base
        end
    end
    table.sort(out, function(a, b) return a.name < b.name or (a.name == b.name and a.id < b.id) end)
    return out
end

-- Who counts as one of the faction's own: the vanilla faction's members (the owner's for a lone player's entry), and the
-- creators and owners of its bases (Residents spares them too).
function H.alliesOf(entry)
    local P, out = J.PlayerFactions, {}
    local name = entry.kind == "faction" and entry.name or (P and P.of(entry.owner)) or nil
    local faction = vanillaFaction(name)
    if faction ~= nil and P ~= nil then
        for _, member in ipairs(P.members(faction)) do out[member] = true end
    end
    for _, base in ipairs(H.basesOf(entry)) do
        if base.createdBy ~= nil then out[base.createdBy] = true end
        if base.ownerKind ~= "faction" and base.owner ~= nil then out[base.owner] = true end
    end
    if entry.owner ~= nil then out[entry.owner] = true end
    return out
end

-- A change for the News (factionHostility: News.lua writes it at the faction's first base).
local function announce(id, entry, on, by, newsKey)
    local bases = H.basesOf(entry)
    J.emit("factionHostility", { factionId = id, on = on, by = by, baseId = bases[1] and bases[1].id or nil, newsKey = newsKey })
end

local function signature(data)
    local parts = { "pvp=" .. tostring(data.pvp), "allowed=" .. tostring(data.allowed) }
    for id, entry in pairs(data.factions) do
        local allies = {}
        for key in pairs(type(entry.allies) == "table" and entry.allies or {}) do allies[#allies + 1] = key end
        table.sort(allies)
        parts[#parts + 1] = id .. ":" .. tostring(entry.owner) .. ":" .. table.concat(allies, ",")
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

local function transmit()
    if type(isServer) == "function" and isServer() and ModData ~= nil and type(ModData.transmit) == "function" then ModData.transmit(H.KEY) end
end

-- Why an entry goes now, or nil: its vanilla faction disbanded, or a lone player who joined one.
local function gone(entry)
    if entry.kind == "faction" then
        if Faction ~= nil and type(Faction.getFaction) == "function" and vanillaFaction(entry.name) == nil then return "disbanded" end
        return nil
    end
    if J.PlayerFactions and J.PlayerFactions.of(entry.owner) ~= nil then return "joined" end
    return nil
end

-- The leaders, allies and PvP again; sent when changed (force: always). Returns whether it sent.
function H.publish(force)
    local data = H.store()
    data.pvp = H.serverPvp()
    local drop = {}
    for id, entry in pairs(data.factions) do
        local why = gone(entry)
        if why ~= nil then
            drop[#drop + 1] = { id = id, entry = entry, why = why }
        else
            if entry.kind == "faction" then entry.owner = H.leaderOf(entry.name) or entry.owner end   -- (a new leader: the old one is just a member now)
            entry.allies = H.alliesOf(entry)
        end
    end
    for _, d in ipairs(drop) do   -- (after the walk: never remove from a table pairs is going over)
        data.factions[d.id] = nil
        J.log("hostile faction: " .. tostring(d.id) .. " off - " .. (d.why == "disbanded" and ("faction " .. tostring(d.entry.name) .. " disbanded")
            or (tostring(d.entry.owner) .. " joined a vanilla faction")))
        announce(d.id, d.entry, false, d.entry.kind == "faction" and d.entry.name or d.entry.owner)
    end
    local allowed = H.allowed()
    if allowed and data.allowed == false then   -- (the option back on: the kept switches hold again)
        for id, entry in pairs(data.factions) do announce(id, entry, true, entry.by or entry.owner, "IGUI_ALJ_News_HostileBack") end
    end
    data.allowed = allowed
    local sig = signature(data)
    if sig == H.lastSig and not force then return false end
    H.lastSig = sig
    transmit()
    return true
end

-- The switch for this player's page: true, or false and why.
function H.set(player, on)
    local ok, why = H.mayToggle(player)
    if not ok then return false, why end
    local scope = H.scopeOf(player)
    local data = H.store()
    on = on == true
    if (data.factions[scope.id] ~= nil) == on then return true, nil, false end
    local now = J.worldHours()
    local last = tonumber(data.last[scope.id])
    if last ~= nil and now - last < H.cooldownHours then return false, "cooldown" end
    if on and H.clash(scope) then return false, "clash" end
    if on then
        local owner = scope.kind == "faction" and (H.leaderOf(scope.name) or scope.key) or scope.key
        data.factions[scope.id] = { kind = scope.kind, name = scope.name, owner = owner, by = scope.key, h = now }
    else
        data.factions[scope.id] = nil
    end
    data.last[scope.id] = now
    J.log("hostile faction: " .. tostring(scope.id) .. (on and " on" or " off") .. " by " .. tostring(scope.key))
    announce(scope.id, data.factions[scope.id] or { kind = scope.kind, name = scope.name, owner = scope.key }, on, scope.key)
    H.publish(true)
    return true, nil, true
end

-- The Reputation section's switch: nil in single player (no other players to be hostile to). Kept on while the server
-- no longer allows it: shown ticked, greyed, saying it's kept but not in force.
function H.reportFor(player)
    if not J.isMultiplayer() then return nil end
    local scope = H.scopeOf(player)
    local on = H.isOn(scope.id)
    local may, why = H.mayToggle(player)
    if why == "off" and on then why = "kept" end
    return { on = on, may = may == true, why = why and H.whyKeys[why] or nil, pvpOff = H.serverPvp() == false }
end

J.on("factionReportBuilt", function(report, player)
    if type(report) == "table" then report.hostility = H.reportFor(player) end
end)

J.command("hostileFactionSet", function(player, args)
    local on = type(args) == "table" and args.on == true
    local ok, why, changed = H.set(player, on)
    if ok and changed then J.notice(player, on and "IGUI_ALJ_Hostile_DoneOn" or "IGUI_ALJ_Hostile_DoneOff")
    elseif not ok then J.notice(player, H.whyKeys[why] or "IGUI_ALJ_Hostile_WhyOff") end   -- (the reason is the note: a key the client translates)
end)

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() or ModData == nil or not J.isMultiplayer() then return end
        pcall(H.publish)
    end)
end

return H
