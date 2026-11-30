-- One-SP, purchase-only adapter for canonical native feature IDs.
local R=require 'PRPGE_CircularReflow'
local F=require 'PRPGE_HybridFeatures'
local State=require 'RPG_Server_State'
local C=require 'RPG_Server_Commands'
local Cache=require 'PRPGE_NodeCache'
-- Survivor PDA 1.0.4e: the Memory Stone node is retired: an owner gets its skill point back, once (also while the
-- skill tree is off and the node is put aside)
if not State._PRPGE_STONE_104E then
 local ensure=State.Ensure
 State.Ensure=function(player)
  local st=ensure(player)
  if type(st)=='table' then
   local back=0
   for _,k in ipairs({'nodes','prpgeParkedNodes'}) do
    local t=st[k]
    if type(t)=='table' and t.MemoryStone~=nil then if t.MemoryStone==true then back=back+1 end;t.MemoryStone=nil;Cache.Invalidate(t) end
   end
   if back>0 then st.spentPoints=math.max(0,(tonumber(st.spentPoints) or 0)-back) end
  end
  return st
 end
 State._PRPGE_STONE_104E=true
end
if not C._PRPGE_FEATURES_24 then
 local previous=C.ToggleNode
 C.ToggleNode=function(player,args)
  local id=type(args)=='table' and args.nodeId or nil
  if not F.DEFS[id] then return previous(player,args) end
  if not player or (player.isDead and player:isDead()) then return end
  local state=State.Ensure(player)
  if not state or not R.CanUnlock(id,state.nodes,R.AvailableSP(state),state.level) then return end
  state.nodes[id]=true;state.spentPoints=(tonumber(state.spentPoints) or 0)+1
  Cache.Invalidate(state.nodes)
  C.SyncPlayer(player)
  if player.transmitModData then player:transmitModData() end
 end
 C._PRPGE_FEATURES_24=true
end
return F
