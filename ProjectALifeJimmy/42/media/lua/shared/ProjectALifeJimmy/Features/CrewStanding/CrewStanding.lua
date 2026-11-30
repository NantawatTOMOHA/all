-- Crew standing: a crew acts on its own standing with you, not just its faction's.
-- Standing already keeps points per crew (group) as well as per faction; a crew you've
-- helped (or wronged) enough is a step or more apart from its faction: its label is the
-- faction's label moved by the crew's own points (25 / 75 / 150 / 250 a step, as for
-- factions). The server publishes those labels (only crews at least a step away) in a
-- small global table every game minute; here, on whichever machine runs the NPC's AI,
-- A-Life's attitude checks use it:
--   Relations.playerStance   the crew's label instead of the faction's
--   Relations.hostileToPlayer  a friendly or allied crew isn't hostile; a hostile crew is
-- A grudge against you (hostileToPlayerKeys), a raid (hostileOverride) or an attack on you or your people
-- (NpcSafety.attacking) still wins. On A-Life 1.4 a hostile crew waits on its Standoff and Fairness (C.hostileHeld14).
--
-- The same table carries each player's faction labels that Standing wrote into A-Life's reputation store and that
-- aren't hostile (factions[key][factionId]): A-Life's hostileToPlayer acts on a recorded "hostile" but ignores a
-- careful, neutral or friendly one, so a faction hostile by default kept attacking a player whose standing said
-- otherwise. Standing's vote in A-Life's hostility slot (J.voteHostility) answers "not hostile" for those. A-Life
-- asks the slot after grudges, ordered hostility, a recorded hostile or provoked status and hostileOverride (1.4: also
-- after its Standoff and Fairness), so those still win; Residents, CrewStanding and HostileFaction wrap hostileToPlayer
-- and still have the last word. On the server and in single player the vote reads A-Life's store itself; an MP client
-- running the NPC reads this table.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local C = J.CrewStanding or { KEY = "ProjectALifeJimmy.CrewStance" }
J.CrewStanding = C
C.metrics = C.metrics or { applied = 0 }

local function enabled() return J.enabled("crew_standing") end

function C.data()
    if ModData == nil then return {} end
    local data = ModData.getOrCreate(C.KEY)
    data.players = type(data.players) == "table" and data.players or {}   -- key -> { groupId -> label }
    data.factions = type(data.factions) == "table" and data.factions or {}   -- key -> { factionId -> label } (Standing's)
    return data
end

-- The crew an NPC belongs to, as Standing keys it.
function C.groupOf(actor)
    local m = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if m == nil then return nil end
    return m.groupId or (m.outpostId and ("outpost:" .. tostring(m.outpostId))) or nil
end

-- The crew's label for this player, if it differs from its faction's; nil otherwise.
function C.labelFor(actor, player)
    local group = C.groupOf(actor)
    local key = group and J.playerKey(player)
    local mine = key and C.data().players[key]
    return type(mine) == "table" and mine[group] or nil
end

-- Standing's labels that stop a faction being hostile (hostile is A-Life's own business: it acts on that row itself).
C.peaceful = { careful = true, neutral = true, friendly = true, allied = true }
C.standingCause = "jimmy_standing"   -- Standing's F.CAUSE: the cause it writes its rows into A-Life's store with

-- The label Standing wrote for this player with the actor's faction (only where it differs from the faction's
-- default); nil when there is none.
function C.standingLabel(actor, player)
    local factionId = type(actor) == "table" and actor.factionId or nil
    local key = factionId ~= nil and player ~= nil and J.playerKey(player) or nil
    if key == nil or ModData == nil then return nil end
    if J.isMultiplayerClient() then
        local mine = C.data().factions[key]
        return type(mine) == "table" and mine[factionId] or nil
    end
    local reputation = ProjectALife and ProjectALife.Reputation
    if type(reputation) ~= "table" or reputation.TAG == nil then return nil end
    local store = ModData.getOrCreate(reputation.TAG)
    local rows = type(store) == "table" and type(store.players) == "table" and store.players[key] or nil
    local entry = type(rows) == "table" and rows[factionId] or nil
    if type(entry) == "table" and entry.cause == C.standingCause then return entry.status end
    return nil
end

-- A-Life's hostility slot: not hostile when your standing with their faction is careful or better; else A-Life decides.
function C.standingVote(actor, player)
    if not J.enabled("standing") then return nil end
    local label = C.standingLabel(actor, player)
    if label ~= nil and C.peaceful[label] then return false end
    return nil
end
J.voteHostility("standing", C.standingVote)

-- A grudge, a raid or an attack overrides everything.
local function overridden(actor, player)
    local m = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or {}
    if m.hostileOverride == true then return true end
    if type(m.jimmyResident) == "table" then return true end   -- residents: their base decides (Residents)
    local key = J.playerKey(player)
    if key ~= nil and type(m.hostileToPlayerKeys) == "table" and m.hostileToPlayerKeys[key] == true then return true end
    -- attacking you or your people (a raid, a hunt, fighting you or a resident): a friendly crew's label doesn't hide it
    local safety = J.NpcSafety
    if safety and type(safety.attacking) == "function" then
        local ok, yes = pcall(safety.attacking, actor, player)
        if ok and yes == true then return true end
    end
    return false
end

-- A-Life 1.4: a crew's hostile label is never forced past 1.4's own reasons not to fight: a standoff holding them
-- (Standoff.holdsFor, a talk-down or its truce) or its fairness rules (Fairness.hostilityStands: not the one to start it, or
-- a friend who hasn't earned it). There its own answer stands.
function C.hostileHeld14(actor, player)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    local key = J.playerKey(player)
    local standoff = ProjectALife and ProjectALife.Standoff
    if memory ~= nil and key ~= nil and type(standoff) == "table" and type(standoff.holdsFor) == "function" then
        local ok, holds = pcall(standoff.holdsFor, memory, key)
        if ok and holds == true then return true end
    end
    local fair = ProjectALife and ProjectALife.Fairness
    if type(fair) == "table" and type(fair.hostilityStands) == "function" then
        local ok, stands = pcall(fair.hostilityStands, actor, player)
        if ok and stands == false then return true end
    end
    return false
end

-- A wrap, not A-Life's hostility slot: the crew's standing must override the faction's recorded status too, which A-Life
-- checks before that slot. A-Life's second value (its reason: Perception logs the stance from it) goes back with its own answer.
function C.hostileWrap(original)
    return function(actor, player, ...)
        local hostile, why = original(actor, player, ...)
        if not enabled() or player == nil or overridden(actor, player) then return hostile, why end
        local ok, crew = pcall(C.labelFor, actor, player)
        if not ok or crew == nil then return hostile, why end
        if (crew == "friendly" or crew == "allied") and hostile == true then C.metrics.applied = C.metrics.applied + 1 return false end
        if crew == "hostile" and hostile ~= true then
            if C.hostileHeld14(actor, player) then return hostile, why end
            C.metrics.applied = C.metrics.applied + 1
            return true
        end
        return hostile, why
    end
end

J.feature{
    id = "crew_standing", option = "CrewStanding_Enabled", default = true,
    diag = function(delta) return { crew_stance_applied = delta("crew_stance_applied", C.metrics.applied) } end,
    install = function()
        J.wrap("crew_standing", "ProjectALife.Relations", "playerStance", function(original)
            return function(actor, player, ...)
                local stance = original(actor, player, ...)
                -- (J.standingRowsHidden: A-Life 1.4 is working out a person's opinion baseline for one reputation, which
                -- leaves our standing out - the crew's label is built from it - see Standing.lua F.baselineWrap)
                if not enabled() or player == nil or J.standingRowsHidden or overridden(actor, player) then return stance end
                local ok, crew = pcall(C.labelFor, actor, player)
                if ok and crew ~= nil and crew ~= stance then
                    if crew == "hostile" and C.hostileHeld14(actor, player) then return stance end
                    C.metrics.applied = C.metrics.applied + 1
                    return crew == "allied" and "friendly" or crew
                end
                return stance
            end
        end)
        J.wrap("crew_standing", "ProjectALife.Relations", "hostileToPlayer", C.hostileWrap)
    end,
}

-- Core's chain in A-Life's hostility slot, where Standing's vote sits (on whichever machine runs the NPC's AI).
J.feature{
    id = "standing_hostility",
    install = function()
        if not J.installHostilitySlot() then J.status.standing_hostility = "missing ProjectALife.Relations" end
    end,
}

-- Clients: take the server's table.
if Events ~= nil and Events.OnReceiveGlobalModData then
    Events.OnReceiveGlobalModData.Add(function(key, data)
        if key == C.KEY and type(data) == "table" and ModData ~= nil then ModData.add(C.KEY, data) end
    end)
end
if Events ~= nil and Events.OnInitGlobalModData then
    Events.OnInitGlobalModData.Add(function()
        if ModData == nil then return end
        if J.isMultiplayerClient() then
            if type(ModData.request) == "function" then pcall(ModData.request, C.KEY) end
        -- (the server has the table before anyone asks, so a join's request never finds it missing)
        elseif type(isServer) == "function" and isServer() then pcall(C.data) end
    end)
end

return C
