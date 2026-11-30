-- v0.10.72: the skill tree switch (world settings: SkillTreeEnabled), server-authoritative,
-- single player and multiplayer. Loaded after every other server module (the Z) so its
-- guards wrap the final node commands.
-- Off: the nodes a survivor bought are put aside (state.prpgeParkedNodes), so every bonus
-- computed from nodes stops; nothing can be bought or reset. SP spent stays spent, levels,
-- XP and skill points keep counting. On again: the same nodes come back as they were.
local State=require 'RPG_Server_State'
local C=require 'RPG_Server_Commands'
local Calc=require 'RPG_Server_Calculate'
local Cache=require 'PRPGE_NodeCache'
local F={}
local function authority() return not (isClient and isClient()) end
function F.On()
 local ok,v=pcall(function() return require('PRPGE_Settings').Get('SkillTreeEnabled') end)
 return not ok or v~=false
end
-- Puts the nodes aside or brings them back to match the setting. True when it changed them.
function F.Apply(state)
 if type(state)~='table' then return false end
 local parked=state.prpgeParkedNodes
 if not F.On() then
  if type(parked)=='table' then return false end
  state.prpgeParkedNodes=type(state.nodes)=='table' and state.nodes or {}
  state.nodes={}
  Cache.Invalidate();return true
 end
 if type(parked)~='table' then return false end
 if type(state.nodes)=='table' then for id,v in pairs(state.nodes) do if v==true then parked[id]=true end end end
 state.nodes=parked;state.prpgeParkedNodes=nil
 Cache.Invalidate();return true
end
function F.Check(player)
 if not authority() or not player then return false end
 local ok,state=pcall(State.Ensure,player)
 if ok and F.Apply(state) then pcall(C.SyncPlayer,player);return true end
 return false
end
if not C._PRPGE_TREE_SWITCH_72 then
 -- Every state push recalculates the factors: the nodes match the setting first.
 local calculate=Calc.CalculateAndStoreFactors
 Calc.CalculateAndStoreFactors=function(player,...)
  if authority() and player then local ok,state=pcall(State.Ensure,player);if ok then F.Apply(state) end end
  return calculate(player,...)
 end
 for _,key in ipairs({'ToggleNode','ResetNodes'}) do
  local original=C[key]
  if type(original)=='function' then
   C[key]=function(player,...)
    if not F.On() then if player then pcall(C.SyncPlayer,player) end;return end
    return original(player,...)
   end
  end
 end
 C._PRPGE_TREE_SWITCH_72=true
end
local function everyone(fn)
 if not ((isServer and isServer()) or (isMultiplayer and isMultiplayer())) then
  local n=getNumActivePlayers and getNumActivePlayers() or 1
  for i=0,n-1 do local p=getSpecificPlayer and getSpecificPlayer(i);if p then fn(p) end end
 elseif getOnlinePlayers then
  local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do fn(l:get(i)) end end
 end
end
F.Everyone=everyone
-- A setting changed in the PDA (or a world loaded with the tree off): within a game minute.
if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(function() if authority() then everyone(F.Check) end end) end
PRPGE_FeaturesServer=F
return F
