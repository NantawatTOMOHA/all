require "ProjectALife/Admin/ALifeAdminActions"
require "ProjectALife/Situations/ALifeSituationsData"
require "ProjectALife/Situations/ALifeSituations"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions
local S = ProjectALife.Situations
local Data = ProjectALife.SituationsData

local A = { ids = {} }
ProjectALife.SituationsActions = A

function A.row(extra)
    local copy = { section = "radio", keywords = "situation faction scripted encounter siege checkpoint hostage breakdown clinic farmhouse depot" }
    for name, value in pairs(extra) do copy[name] = value end
    return copy
end

function A.register()
    local count = 0
    for _, def in ipairs(S.order) do
        local id = "situation_spawn_" .. def.id
        Actions.add("world", id, "Spawn situation: " .. def.label,
            "Starts the " .. string.lower(def.label) .. " scene of " .. def.factionId .. " about " .. tostring(Data.n.adminSpawnReach) .. " tiles from you",
            "caution", "server", A.row({ command = "adminRadio", args = { action = id },
                riskNote = "Spawns a crew and, for sieges, a ring of zombies. Single player and co-op host." }))
        A.ids[#A.ids + 1] = id
        count = count + 1
    end
    for _, item in ipairs(Data.adminActions) do
        Actions.add("world", item.id, item.label, item.tip, item.risk, "server",
            A.row({ command = "adminRadio", args = { action = item.id }, riskNote = item.risk == "safe" and "Reads the situation director." or "Changes situation state." }))
        A.ids[#A.ids + 1] = item.id
        count = count + 1
    end
    return count
end

A.register()

return A
