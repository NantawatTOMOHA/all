-- Fair blame: A-Life's three wrong-player rules (docs/alife-review.md section 3).
--   * Outpost theft: any container count drop while ANY player is inside made
--     the whole outpost permanently hostile to EVERYONE. Now only the players
--     inside the outpost at the time get a grudge from its garrison.
--   * Outpost avenger: when a task squad is "wiped" (even by zombies) avengers
--     hunt the player nearest the outpost. Now they hunt a player who actually
--     killed one of that outpost's people in the last game day - or nobody.
--   * Manhunt fallback: a hunter whose named target is offline/out of range
--     switched to the nearest player. Now it keeps hunting its target only.
-- Theft and avenger run on the server; the manhunt check runs where AI runs.
-- Avenger and manhunt changes apply in multiplayer only: in single player there
-- is one player, and A-Life's nearest-player fallback is what makes hunts work.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Blame = {
    culprits = {},        -- outpostId -> { key, hours }
    theftList = nil,      -- player list of the Theft.tick in progress
    pendingSites = {},    -- site updates deferred until Theft.tick returns
    culpritHours = 24,
    metrics = { theftsTargeted = 0, avengersRetargeted = 0, avengersCancelled = 0, manhuntsHeld = 0 },
}
J.Blame = Blame

local function fair()
    return J.enabled("blame")
end

-- Garrison members of site (not its task squads), living.
local function garrisonOf(siteId)
    local members, actors = {}, ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" then return members end
    actors.each(function(record)
        local m = type(record.memory) == "table" and record.memory or {}
        if m.outpostId == siteId and m.outpostSquadId == nil and record.lifecycle ~= "dead" then
            members[#members + 1] = record
        end
    end)
    return members
end

-- Give siteId's garrison a grudge against each key; remember the thieves on the site.
function Blame.punishThieves(site, keys)
    local actors = ProjectALife.ActorRegistry
    for _, record in ipairs(garrisonOf(site.id)) do
        local fresh = (actors.read and actors.read(record.uid)) or record
        actors.update(fresh.uid, fresh.revision, function(r)
            r.memory = r.memory or {}
            r.memory.hostileToPlayerKeys = r.memory.hostileToPlayerKeys or {}
            for _, key in ipairs(keys) do r.memory.hostileToPlayerKeys[key] = true end
        end)
    end
    -- Don't touch the site record yet: A-Life's Theft.tick is about to update it
    -- with the revision it read ("exempt" path resets the container counts),
    -- and a revision bump from us would make that update fail.
    Blame.pendingSites[#Blame.pendingSites + 1] = { id = site.id, keys = keys }
    Blame.metrics.theftsTargeted = Blame.metrics.theftsTargeted + 1
    J.log(string.format("theft at %s blamed on %s only", tostring(site.id), table.concat(keys, ",")))
end

function Blame.flushSites()
    local registry = ProjectALife.OutpostRegistry
    local pending = Blame.pendingSites
    Blame.pendingSites = {}
    if registry == nil or type(registry.update) ~= "function" then return end
    for _, entry in ipairs(pending) do
        local current = registry.read and registry.read(entry.id)
        if current ~= nil then
            registry.update(current.id, current.revision, function(s)
                s.thefts = (tonumber(s.thefts) or 0) + 1
                s.jimmyThieves = s.jimmyThieves or {}
                for _, key in ipairs(entry.keys) do s.jimmyThieves[key] = J.worldHours() end
            end)
        end
    end
end

local function playersInside(site)
    local theft, keys = ProjectALife.OutpostTheft, {}
    for _, entry in ipairs(Blame.theftList or {}) do
        local inside = theft and type(theft.inside) == "function"
            and theft.inside(site, entry.x, entry.y, (theft.settings and theft.settings.insideMargin) or 2)
        local key = inside and J.playerKey(entry.player) or nil
        if key ~= nil then keys[#keys + 1] = key end
    end
    return keys
end

function Blame.noteKill(player, actor)
    local record = J.recordOf(actor)
    local memory = type(record) == "table" and record.memory or nil
    local key = J.username(player)
    if memory == nil or key == nil or memory.outpostId == nil then return end
    Blame.culprits[memory.outpostId] = { key = key, hours = J.worldHours() }
end

J.feature{
    id = "blame", option = "Blame_Fair",
    status = function(ctx)
        local m = Blame.metrics
        return { title = J.t("IGUI_ALJ_Blame_Title"), adminOnly = true, order = 65, lines = {
            J.t("IGUI_ALJ_Blame_Thefts", m.theftsTargeted),
            J.t("IGUI_ALJ_Blame_Avengers", m.avengersRetargeted, m.avengersCancelled),
            J.t("IGUI_ALJ_Blame_Manhunts", m.manhuntsHeld) } }
    end,
    install = function()
        J.wrap("blame", "ProjectALife.OutpostTheft", "tick", function(original)
            return function(site, list, ...)
                Blame.theftList = list
                local ok, a, b = pcall(original, site, list, ...)
                Blame.theftList = nil
                pcall(Blame.flushSites)
                if not ok then error(a, 0) end
                return a, b
            end
        end)
        J.wrap("blame", "ProjectALife.OutpostTheft", "judge", function(original)
            return function(site, ...)
                local verdict = original(site, ...)
                if verdict ~= "flip" or not fair() or not J.isAuthority() then return verdict end
                local keys = playersInside(site)
                if #keys == 0 then return "exempt" end
                Blame.punishThieves(site, keys)
                -- "exempt" makes A-Life accept the new container counts instead of
                -- flipping the whole outpost hostile to every player.
                return "exempt"
            end
        end)

        local function recorder(original)
            return function(player, actor, ...)
                local a, b, c = original(player, actor, ...)
                pcall(Blame.noteKill, player, actor)
                return a, b, c
            end
        end
        J.wrap("blame", "ProjectALife.Reputation", "onPlayerKilledActor", recorder)
        J.wrap("blame", "ProjectALife.DebugService", "spawnEncounter", function(original)
            return function(player, args, ...)
                local id = type(args) == "table" and args.encounterId
                if not fair() or not J.isMultiplayer() or type(id) ~= "string"
                        or string.sub(id, 1, 15) ~= "outpostavenger:" then
                    return original(player, args, ...)
                end
                local culprit = Blame.culprits[args.outpostId]
                local online
                if culprit ~= nil and J.worldHours() - culprit.hours <= Blame.culpritHours
                        and type(getPlayerFromUsername) == "function" then
                    pcall(function() online = getPlayerFromUsername(culprit.key) end)
                end
                if online == nil then
                    Blame.metrics.avengersCancelled = Blame.metrics.avengersCancelled + 1
                    J.log("avenger for " .. tostring(args.outpostId) .. " cancelled: no known culprit online")
                    return false
                end
                args.targetUsername = culprit.key
                Blame.metrics.avengersRetargeted = Blame.metrics.avengersRetargeted + 1
                J.log("avenger for " .. tostring(args.outpostId) .. " hunts culprit " .. culprit.key)
                return original(online, args, ...)
            end
        end)

        J.wrap("blame", "ProjectALife.Programs", "pursuitTarget", function(original)
            return function(actor, ...)
                local target, mode, position = original(actor, ...)
                if target == nil or not fair() or not J.isMultiplayer() then return target, mode, position end
                local wanted = type(actor) == "table" and type(actor.memory) == "table" and actor.memory.targetUsername
                if type(wanted) ~= "string" or wanted == "" then return target, mode, position end
                local name = J.username(target)
                if name ~= nil and string.lower(name) == string.lower(wanted) then return target, mode, position end
                Blame.metrics.manhuntsHeld = Blame.metrics.manhuntsHeld + 1
                return nil, mode
            end
        end)
    end,
}



return Blame
