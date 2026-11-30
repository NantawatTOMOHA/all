-- v0.1 #1: stop encounter crews and camps from blocking real squads.
-- A-Life refuses to render an off-screen squad when WorldPressure.crowded()
-- sees >= crowdCap groups of ANY kind within its crowd radius. While (and only while)
-- RenderProtocol.tick runs, count only ledger squads. Encounter spawning keeps
-- A-Life's original all-groups check so encounters still don't pile up.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Crowding = { inRender = false, metrics = { squadOnlyChecks = 0 } }
J.Crowding = Crowding

-- A-Life counts its whole neighbourhood: every live record (not only those on screen), the ledger's
-- squads off screen too (SquadLedger.eachLive), and leaves out the site or squad it is asking for (exclude: the squad
-- RenderProtocol is about to stage). Its radius is 240 and its caps one lower (WorldPressure.settings), tuned for that
-- count. Squads only still means the same there: of what it counts, ours keeps the squads and leaves encounter crews,
-- camps and loners out; the squad asked for is never its own crowd. With exclude.presentOnly (RenderProtocol's own
-- asks, 1.4.6) it counts only what is on the map: records active or spawning, ledger squads staging (or about to, and
-- not about to be released).
local function excluded(skip, squadId, siteId)
    return skip ~= nil and ((skip.squad ~= nil and squadId == skip.squad) or (skip.site ~= nil and siteId ~= nil and siteId == skip.site))
end

function Crowding.squadsNear(x, y, radius, exclude)
    local skip = type(exclude) == "table" and exclude or nil
    local presentOnly = skip ~= nil and skip.presentOnly == true
    local reach = radius * radius
    local seen, count = {}, 0
    local actors = ProjectALife.ActorRegistry
    if actors ~= nil and type(actors.each) == "function" then
        pcall(actors.each, function(record)
            if record.lifecycle == "dead" then return end
            if presentOnly and record.lifecycle ~= "active" and record.lifecycle ~= "spawning" then return end
            local memory = type(record.memory) == "table" and record.memory or nil
            local squadId = memory and memory.squadId
            if squadId == nil or seen[tostring(squadId)] or excluded(skip, squadId, memory.outpostId) then return end
            local px, py = J.xy(record.worldPosition)
            if px == nil then return end
            if (px - x) ^ 2 + (py - y) ^ 2 > reach then return end
            seen[tostring(squadId)] = true
            count = count + 1
        end)
    end
    local ledger = ProjectALife.SquadLedger
    if ledger ~= nil and type(ledger.eachLive) == "function" then
        pcall(ledger.eachLive, function(squad)
            if type(squad) ~= "table" or squad.id == nil or seen[tostring(squad.id)] or excluded(skip, squad.id, squad.homeOutpostId) then return end
            if presentOnly and (squad.releasePending ~= nil or (squad.state ~= "staging" and squad.stagePending == nil)) then return end
            local sx, sy = tonumber(squad.x), tonumber(squad.y)
            if sx == nil or sy == nil or (sx - x) ^ 2 + (sy - y) ^ 2 > reach then return end
            seen[tostring(squad.id)] = true
            count = count + 1
        end)
    end
    return count
end

J.feature{
    id = "crowding", option = "Crowding_SquadsOnly",
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { crowd_squad_checks = delta("crowd_squad_checks", Crowding.metrics.squadOnlyChecks) }
    end,
    install = function()
        J.wrap("crowding", "ProjectALife.RenderProtocol", "tick", function(original)
            return function(...)
                Crowding.inRender = true
                local ok, a, b, c = pcall(original, ...)
                Crowding.inRender = false
                if not ok then error(a, 0) end
                return a, b, c
            end
        end)
        J.wrap("crowding", "ProjectALife.WorldPressure", "crowd", function(original)
            return function(x, y, radius, exclude, ...)
                if not Crowding.inRender or J.opt("Crowding_SquadsOnly", true) ~= true then
                    return original(x, y, radius, exclude, ...)
                end
                x, y = tonumber(x), tonumber(y)
                if x == nil or y == nil then return 0 end
                local pressure = ProjectALife.WorldPressure
                radius = tonumber(radius) or (pressure.settings and pressure.settings.crowdRadius) or 120
                Crowding.metrics.squadOnlyChecks = Crowding.metrics.squadOnlyChecks + 1
                return Crowding.squadsNear(x, y, radius, exclude)
            end
        end)
    end,
}

return Crowding
