require "ProjectALife/Talk/ALifeTalk3"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeTalk"

ProjectALife = ProjectALife or {}

local T3 = ProjectALife.Talk3
local HS = ProjectALife.TalkRowHookServer
local Hook = ProjectALife.TalkRowHook
local FT = ProjectALife.FactionTalk
local Talk = ProjectALife.Talk

local S3 = {}
ProjectALife.Talk3Server = S3

if HS == nil or type(HS.stateFor) ~= "function" then return S3 end

S3.previousStateFor = HS.stateFor

function HS.stateFor(record, shell, player)
    local state = S3.previousStateFor(record, shell, player)
    if type(state) ~= "table" or not T3.on("talk3_locked") then return state end
    local stance = Talk.stance ~= nil and Talk.stance(record, player) or nil
    local ctx = HS.ctx(record, shell, player, { stance = stance })
    ctx.stance = stance
    state.locked = T3.lockedFor(Hook, FT, ctx, HS.askedSet(record, player), T3.numbers.lockedMax)
    return state
end

return S3
