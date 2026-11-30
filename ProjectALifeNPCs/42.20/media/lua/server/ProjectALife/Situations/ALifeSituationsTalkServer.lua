require "ProjectALife/Situations/ALifeSituationsData"
require "ProjectALife/Situations/ALifeSituations"
require "ProjectALife/Situations/ALifeSituationsTalk"
require "ProjectALife/Situations/ALifeSituationsServer"
require "ProjectALife/Talk/ALifeTalkRowHookServer"

ProjectALife = ProjectALife or {}

local S = ProjectALife.Situations
local Data = ProjectALife.SituationsData
local HS = ProjectALife.TalkRowHookServer

local TS = { metrics = { boosted = 0 } }
ProjectALife.SituationsTalkServer = TS

if HS == nil or type(HS.stateFor) ~= "function" then return TS end

TS.previousStateFor = HS.stateFor

function HS.stateFor(record, shell, player)
    local state = TS.previousStateFor(record, shell, player)
    if type(state) ~= "table" or type(state.open) ~= "table" or not S.enabled("factionscript_talk") then return state end
    local block = S.flagsOf(record)
    if block == nil or block.role ~= "crew" then return state end
    for _, id in ipairs(state.open) do
        if string.sub(id, 1, 4) == "FSC_" then
            state.slots = Data.limits.visible
            TS.metrics.boosted = TS.metrics.boosted + 1
            break
        end
    end
    return state
end

return TS
