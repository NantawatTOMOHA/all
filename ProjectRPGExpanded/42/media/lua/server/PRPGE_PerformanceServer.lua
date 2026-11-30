local Cache=require 'PRPGE_NodeCache'
local State=require 'RPG_Server_State'
local Commands=require 'RPG_Server_Commands'
if not Commands._PRPGE_CACHE_23 then
 for _,key in ipairs({'ToggleNode','ResetNodes'}) do
  local original=Commands[key]
  Commands[key]=function(player,...)
   local state=State.Ensure(player)
   if state then Cache.Invalidate(state.nodes) end
   return original(player,...)
  end
 end
 Commands._PRPGE_CACHE_23=true
end
return true
