local State=require 'RPG_Server_State'
local Calc=require 'RPG_Server_Calculate'
local Cache=require 'PRPGE_NodeCache'
local M={}
if not State._PRPGE_REWORK34 then
 local default=State.Default
 State.Default=function(...)
  local s=default(...);s.prpgeReworkVersion=34;return s
 end
 local ensure=State.Ensure
 State.Ensure=function(player)
  local s=ensure(player)
  if s and (tonumber(s.prpgeReworkVersion) or 0)<34 then
   -- All earned XP/SP, purchases and prestige IDs survive the rework.
   -- One compensatory respec, once per existing invested character.
   s.prpgeReworkVersion=34
   if (tonumber(s.spentPoints) or 0)>0 then s.resetPoints=(tonumber(s.resetPoints) or 0)+1;s.prpgeReworkRespecGranted=true end
   Cache.Invalidate(s.nodes);Calc.CalculateAndStoreFactors(player)
  end
  return s
 end
 State._PRPGE_REWORK34=true
end
return M
