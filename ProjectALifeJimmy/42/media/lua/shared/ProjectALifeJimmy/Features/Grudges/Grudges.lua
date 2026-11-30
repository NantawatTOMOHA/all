-- Grudge tools.
--   summary(key): what really has a problem with a player - faction standing,
--     NPCs holding a personal grudge (grouped by crew), outposts hostile to
--     everyone, outposts where the player was caught stealing. A-Life's own
--     Status window only shows faction standing.
--   clear(key): admin reset of all of it.
-- A-Life merges grudge tables by union between server and owning client
-- (Executor.mergeGrudges), so a grudge cleared on the server comes back from a
-- client's copy. After a clear, every side drops the cleared keys from merges
-- for a short window while the server's copy propagates.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Grudges = { suppressed = {}, windowMs = 60000 }
J.Grudges = Grudges

local function factionName(factionId)
    local label
    pcall(function()
        local faction = ProjectALife.Catalog.faction(factionId)
        label = faction and faction.general and faction.general.name
    end)
    return label or tostring(factionId or "?")
end

function Grudges.suppress(keys, untilMs)
    for _, key in ipairs(keys) do Grudges.suppressed[key] = untilMs end
end

local function suppressedNow(key, now)
    local untilMs = Grudges.suppressed[key]
    if untilMs == nil then return false end
    if now > untilMs then Grudges.suppressed[key] = nil return false end
    return true
end

-- Everything that holds something against key. Authority only.
function Grudges.summary(key)
    local result = { player = key, factions = {}, crews = {}, npcGrudges = 0, hostileOutposts = {}, thefts = {} }
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.snapshotFor) == "function" then
        local ok, snapshot = pcall(reputation.snapshotFor, key)
        if ok and type(snapshot) == "table" then
            for _, relation in ipairs(snapshot.relations or {}) do
                result.factions[#result.factions + 1] = { name = relation.factionName,
                    status = relation.status, cause = relation.cause }
            end
        end
    end
    local actors = ProjectALife.ActorRegistry
    if actors ~= nil and type(actors.each) == "function" then
        local byCrew = {}
        actors.each(function(record)
            local m = type(record.memory) == "table" and record.memory or nil
            if m == nil or record.lifecycle == "dead" then return end
            if type(m.hostileToPlayerKeys) == "table" and m.hostileToPlayerKeys[key] == true then
                result.npcGrudges = result.npcGrudges + 1
                local crew = tostring(m.squadId or m.outpostId or m.groupId or record.uid)
                local row = byCrew[crew]
                if row == nil then
                    row = { crew = crew, faction = factionName(record.factionId), count = 0 }
                    byCrew[crew] = row
                    result.crews[#result.crews + 1] = row
                end
                row.count = row.count + 1
            end
        end)
    end
    local outposts = ProjectALife.OutpostRegistry
    if outposts ~= nil and type(outposts.list) == "function" then
        for _, site in ipairs(outposts.list() or {}) do
            if site.state ~= "expired" then
                if site.hostileToPlayers == true then
                    result.hostileOutposts[#result.hostileOutposts + 1] = { id = site.id,
                        preset = site.presetId, faction = factionName(site.factionId), thefts = site.thefts }
                end
                if type(site.jimmyThieves) == "table" and site.jimmyThieves[key] ~= nil then
                    result.thefts[#result.thefts + 1] = { id = site.id, faction = factionName(site.factionId) }
                end
            end
        end
    end
    return result
end

-- Admin reset. keys: list of player keys. Returns counts. Authority only.
function Grudges.clear(keys, by, clearTheftOutposts)
    local counts = { factions = 0, npcs = 0, outposts = 0 }
    if not J.isAuthority() or type(keys) ~= "table" or #keys == 0 then return counts end
    local lookup = {}
    for _, key in ipairs(keys) do lookup[key] = true end

    local reputation = ProjectALife.Reputation
    local store = ModData and reputation and reputation.TAG and ModData.getOrCreate(reputation.TAG)
    if type(store) == "table" and type(store.players) == "table" then
        for key in pairs(lookup) do
            if store.players[key] ~= nil then
                for _ in pairs(store.players[key]) do counts.factions = counts.factions + 1 end
                store.players[key] = nil
            end
        end
        reputation.dirty = true
    end

    local actors = ProjectALife.ActorRegistry
    if actors ~= nil and type(actors.each) == "function" then
        local touched = {}
        actors.each(function(record)
            local m = type(record.memory) == "table" and record.memory or nil
            if m == nil then return end
            for key in pairs(lookup) do
                if (type(m.hostileToPlayerKeys) == "table" and m.hostileToPlayerKeys[key])
                        or (type(m.carefulPlayerKeys) == "table" and m.carefulPlayerKeys[key]) then
                    touched[#touched + 1] = record.uid
                    return
                end
            end
        end)
        for _, uid in ipairs(touched) do
            local fresh = actors.read(uid)
            if fresh ~= nil and actors.update(uid, fresh.revision, function(r)
                for key in pairs(lookup) do
                    if type(r.memory.hostileToPlayerKeys) == "table" then r.memory.hostileToPlayerKeys[key] = nil end
                    if type(r.memory.carefulPlayerKeys) == "table" then r.memory.carefulPlayerKeys[key] = nil end
                end
            end) ~= nil then counts.npcs = counts.npcs + 1 end
        end
    end

    local outposts = ProjectALife.OutpostRegistry
    if outposts ~= nil and type(outposts.list) == "function" then
        for _, site in ipairs(outposts.list() or {}) do
            local theftHostile = clearTheftOutposts and site.hostileToPlayers == true and (tonumber(site.thefts) or 0) > 0
            local ours = type(site.jimmyThieves) == "table"
            if theftHostile or ours then
                local changed = outposts.update(site.id, site.revision, function(s)
                    if type(s.jimmyThieves) == "table" then for key in pairs(lookup) do s.jimmyThieves[key] = nil end end
                    -- Back to A-Life's normal setting for a proposed site; nil is not a
                    -- value A-Life uses and would stop it ever sending hunters.
                    if theftHostile then s.hostileToPlayers = "faction" end
                end)
                if changed ~= nil and theftHostile then
                    counts.outposts = counts.outposts + 1
                    -- Stock A-Life set hostileOverride on the garrison when it flipped the site.
                    if actors ~= nil then
                        actors.each(function(record)
                            local m = type(record.memory) == "table" and record.memory or {}
                            if m.outpostId == site.id and m.hostileOverride == true then
                                actors.update(record.uid, record.revision, function(r) r.memory.hostileOverride = nil end)
                            end
                        end)
                    end
                end
            end
        end
    end

    J.emit("grudgesCleared", { keys = keys, by = by })   -- (Mercy drops the revenge it keeps standing on them)
    local untilMs = J.nowMs() + Grudges.windowMs
    Grudges.suppress(keys, untilMs)
    if type(sendServerCommand) == "function" and type(isServer) == "function" and isServer() then
        sendServerCommand(J.MODULE, "grudgesCleared", { keys = keys, windowMs = Grudges.windowMs })
    end
    if reputation ~= nil and type(reputation.sync) == "function" and type(getPlayerFromUsername) == "function" then
        for key in pairs(lookup) do
            local player
            pcall(function() player = getPlayerFromUsername(key) end)
            if player ~= nil then pcall(reputation.sync, player) end
        end
    end
    J.log(string.format("grudges cleared for %s by %s: %d faction entries, %d NPCs, %d outposts",
        table.concat(keys, ","), tostring(by), counts.factions, counts.npcs, counts.outposts))
    return counts
end

-- The "Your standing" section of the status panel.
local function standingLines(s)
    local lines = {}
    if #s.factions == 0 then lines[#lines + 1] = J.t("IGUI_ALJ_Grudges_NoFactions") end
    for _, f in ipairs(s.factions) do
        lines[#lines + 1] = J.t("IGUI_ALJ_Grudges_Faction", f.name, f.status, f.cause and (" (" .. f.cause .. ")") or "")
    end
    lines[#lines + 1] = J.t("IGUI_ALJ_Grudges_NpcGrudges", s.npcGrudges)
    for _, c in ipairs(s.crews) do lines[#lines + 1] = string.format("  - %s: %d (%s)", c.faction, c.count, c.crew) end
    for _, t in ipairs(s.thefts) do lines[#lines + 1] = J.t("IGUI_ALJ_Grudges_Theft", t.faction, t.id) end
    for _, o in ipairs(s.hostileOutposts) do
        lines[#lines + 1] = J.t("IGUI_ALJ_Grudges_HostileOutpost", o.faction, tostring(o.preset), o.id)
    end
    return lines
end

-- Every player key with a grudge anywhere (for "clear everyone's").
local function allGrudgeKeys()
    local keys, seen = {}, {}
    local function add(key) if key ~= nil and not seen[key] then seen[key] = true; keys[#keys + 1] = key end end
    local reputation = ProjectALife.Reputation
    local store = ModData and reputation and reputation.TAG and ModData.getOrCreate(reputation.TAG)
    for key in pairs(type(store) == "table" and type(store.players) == "table" and store.players or {}) do add(key) end
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    for i = 0, (online and online:size() or 0) - 1 do add(J.username(online:get(i))) end
    local actors = ProjectALife.ActorRegistry
    if actors ~= nil and type(actors.each) == "function" then
        actors.each(function(record)
            local grudges = type(record.memory) == "table" and record.memory.hostileToPlayerKeys
            for key in pairs(type(grudges) == "table" and grudges or {}) do add(key) end
        end)
    end
    return keys
end
Grudges.allGrudgeKeys = allGrudgeKeys

J.feature{
    id = "grudges",
    status = function(ctx)
        if ctx.player == nil then return nil end
        return { title = J.t("IGUI_ALJ_Grudges_Title", tostring(ctx.player)), order = 10,
            lines = standingLines(Grudges.summary(ctx.player)) }
    end,
    commands = {
        clearGrudges = function(player, args)
            if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_Grudges_AdminOnly") end
            args = type(args) == "table" and args or {}
            local keys = args.all == true and allGrudgeKeys()
                or { type(args.player) == "string" and args.player ~= "" and args.player or (J.username(player) or "?") }
            local counts = Grudges.clear(keys, J.username(player) or "?", args.all == true)
            J.notice(player, "IGUI_ALJ_Grudges_ClearedCounts", counts.factions, counts.npcs, counts.outposts)
        end,
    },
    install = function()
        J.wrap("grudges", "ProjectALife.Executor", "mergeGrudges", function(original)
            return function(own, theirs, ...)
                local merged = original(own, theirs, ...)
                if type(merged) ~= "table" or J.isEmpty(Grudges.suppressed) then return merged end
                local now = J.nowMs()
                for key in pairs(merged) do
                    if suppressedNow(key, now) then merged[key] = nil end
                end
                if J.isEmpty(merged) then return nil end
                return merged
            end
        end)
    end,
}

if Events ~= nil and Events.OnServerCommand then
    Events.OnServerCommand.Add(function(module, command, args)
        if module ~= J.MODULE or command ~= "grudgesCleared" or type(args) ~= "table" then return end
        Grudges.suppress(args.keys or {}, J.nowMs() + (tonumber(args.windowMs) or Grudges.windowMs))
    end)
end

return Grudges
