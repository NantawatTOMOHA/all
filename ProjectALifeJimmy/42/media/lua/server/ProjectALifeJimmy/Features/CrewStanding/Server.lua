-- Crew standing (server): publish each player's crew labels that differ from their
-- faction's (see shared/.../CrewStanding/CrewStanding.lua), once a game minute, sending
-- the table to clients only when it changed. With it, each player's Standing labels that aren't hostile (factions),
-- for Standing's vote in A-Life's hostility slot on the client running the NPC; also sent soon after Standing writes one.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/CrewStanding/CrewStanding"
local J = ProjectALifeJimmy
local C = J.CrewStanding

-- key -> { groupId -> label } for crews at least a step from their faction.
function C.compute()
    local S = J.StandingService
    local out = {}
    if S == nil or not J.enabled("crew_standing") then return out end
    for key, state in pairs(S.data().players or {}) do
        local groups = type(state) == "table" and type(state.groups) == "table" and state.groups or {}
        for groupId, group in pairs(groups) do
            local points = type(group) == "table" and tonumber(group.points) or 0
            if group.factionId ~= nil and S.steps(points) ~= 0 then
                local crew = S.labelFor(key, group.factionId, points)
                if crew ~= S.labelFor(key, group.factionId) then
                    out[key] = out[key] or {}
                    out[key][groupId] = crew
                end
            end
        end
    end
    return out
end

-- key -> { factionId -> label }: the rows Standing wrote into A-Life's store that aren't hostile (only labels away
-- from the faction's default are written, so the table stays small).
function C.computeFactions()
    local out = {}
    local reputation = ProjectALife and ProjectALife.Reputation
    if not J.enabled("standing") or type(reputation) ~= "table" or reputation.TAG == nil or ModData == nil then return out end
    local store = ModData.getOrCreate(reputation.TAG)
    for key, rows in pairs(type(store) == "table" and type(store.players) == "table" and store.players or {}) do
        for factionId, entry in pairs(type(rows) == "table" and rows or {}) do
            if type(entry) == "table" and entry.cause == C.standingCause and C.peaceful[entry.status] then
                out[key] = out[key] or {}
                out[key][factionId] = entry.status
            end
        end
    end
    return out
end

local function signature(t, factions)
    local parts = {}
    for key, groups in pairs(t) do
        for groupId, label in pairs(groups) do parts[#parts + 1] = key .. "|" .. groupId .. "|" .. label end
    end
    for key, rows in pairs(factions) do
        for factionId, label in pairs(rows) do parts[#parts + 1] = "f|" .. key .. "|" .. tostring(factionId) .. "|" .. label end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

function C.publish()
    C.publishSoon = nil
    local fresh, factions = C.compute(), C.computeFactions()
    local sig = signature(fresh, factions)
    if sig == C.lastSig then return false end
    C.lastSig = sig
    local data = C.data()
    data.players, data.factions = fresh, factions
    if type(isServer) == "function" and isServer() and type(ModData.transmit) == "function" then ModData.transmit(C.KEY) end
    return true
end

-- A reset player's crew labels go at once, not on the next minute.
local function publishing() return J.enabled("crew_standing") or J.enabled("standing") end

J.on("standingReset", function()
    if publishing() and ModData ~= nil then C.publish() end
end)

-- Standing wrote a label into A-Life's store: send it on the next tick (one publish for a batch of writes).
J.on("standingApplied", function() C.publishSoon = true end)

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if not C.publishSoon then return end
        C.publishSoon = nil
        if publishing() and J.isAuthority() and ModData ~= nil then pcall(C.publish) end
    end)
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not publishing() or not J.isAuthority() or ModData == nil then return end
        pcall(C.publish)
    end)
end

return C
