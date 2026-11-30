-- v0.10.48: an admin can force the world danger stage (Settings tab, quick
-- actions). 0 = automatic (world age). Applies everywhere the stage is read:
-- zombie movement/health on the server, the HUD and the PDA.
local Danger=require 'RPG_Shared_WorldDanger'
local S=require 'PRPGE_Settings'
if not Danger._PRPGE_FORCED_48 then
 Danger._PRPGE_FORCED_48=true
 local automatic=Danger.stage
 Danger.automaticStage=automatic
 function Danger.forcedStage()
  local f=math.floor(tonumber(S.Get('WorldDangerForcedStage')) or 0)
  return (f>=1 and f<=5) and f or nil
 end
 Danger.stage=function(...)
  if not Danger.enabled() then return 0 end
  return Danger.forcedStage() or automatic(...)
 end
end
return Danger
