-- Reset currency is earned once per unique Mastery in each prestige cycle.
-- The persistent ledger survives respecs; XP is never a source of this currency.
local Prestige=require 'PRPGE_PrestigeServer'
local State=require 'RPG_Server_State'
local C=require 'RPG_Server_Commands'
local R=require 'PRPGE_CircularReflow'
local Cache=require 'PRPGE_NodeCache'
local A=require 'PRPGE_AscensionCore'
local M={}
local masteries={}
for id,node in pairs(R.NODES) do
 if (node.kind=='class' and node.stage==12) or (node.kind=='hybrid' and node.stage==6) then masteries[id]=true end
end
local function rank(state)
 return math.max(0,math.floor(tonumber(state.prestige and state.prestige.rank) or 0))
end
function M.Reconcile(state)
 local cycle=rank(state)
 local ledger=state.prpgeMasteryResets
 if type(ledger)~='table' or ledger.cycle~=cycle then
  ledger={cycle=cycle,earned={}};state.prpgeMasteryResets=ledger
 end
 if type(ledger.earned)~='table' then ledger.earned={} end
 local count=0
 for id in pairs(masteries) do
  if state.nodes[id]==true and not ledger.earned[id] then ledger.earned[id]=true;count=count+1 end
 end
 state.resetPoints=math.max(0,math.floor(tonumber(state.resetPoints) or 0))+count
 return count
end
if not C._PRPGE_MASTERY_RESETS_26 then
 local ensure=State.Ensure
 State.Ensure=function(player)
  local state=ensure(player)
  if state then
   local ledger=state.prpgeMasteryResets
   if type(ledger)~='table' or ledger.cycle~=rank(state) then M.Reconcile(state) end
  end
  return state
 end
 local giveXP=C.GiveXP
 C.GiveXP=function(player,amount)
  amount=tonumber(amount)
  if not player or not amount or amount~=amount or amount<=0 or amount==math.huge then return end
  local state=State.Ensure(player)
  if not state then return end
  -- The original command privately recalculates this legacy XP marker.
  -- Account for its upcoming total first, suppressing the obsolete grant while
  -- retaining the native XP, level rollover, factor and broadcast implementation.
  state.resetEarnedTotal=math.max(tonumber(state.resetEarnedTotal) or 0,math.floor(((tonumber(state.totalXP) or 0)+amount)/90000))
  return giveXP(player,amount)
 end
 local toggle=C.ToggleNode
 C.ToggleNode=function(player,args)
  if not player or (player.isDead and player:isDead()) then return end
  local result=toggle(player,args)
  local id=type(args)=='table' and args.nodeId or nil
  if masteries[id] then
   local state=ensure(player)
   if state and M.Reconcile(state)>0 then C.SyncPlayer(player) end
  end
  return result
 end
 -- Undo genetic edits as well as node factors. Preserve original character traits
 -- and retain permanent prestige nodes, as explicitly confirmed by the player.
 C.ResetNodes=function(player)
  if not player or (player.isDead and player:isDead()) then return end
  local state=State.Ensure(player)
  if not state or (tonumber(state.resetPoints) or 0)<1 then return end
  local hasOrdinary=false
  for id,on in pairs(state.nodes) do
   if on==true and not (A.DEFS[id] and A.DEFS[id].kind=='prestige') then hasOrdinary=true;break end
  end
  if not hasOrdinary and not next(state.geneEdits or {}) and (tonumber(state.spentPoints) or 0)<=0 and (tonumber(state.geneSpentPoints) or 0)<=0 then return end
  if not Prestige.UndoGenes(player,state) then return end
  local undone=state.geneEdits
  local nodes={}
  for id,on in pairs(state.prestige and state.prestige.nodes or {}) do
   if on==true and A.DEFS[id] and A.DEFS[id].kind=='prestige' then nodes[id]=true end
  end
  state.resetPoints=state.resetPoints-1
  state.nodes=nodes;state.spentPoints=0;state.geneSpentPoints=0;state.geneEdits={}
  state.geneEditSeq=(tonumber(state.geneEditSeq) or 0)+1
  state.prpgeGeneUndo={revision=state.geneEditSeq,edits=undone}
  Cache.Invalidate();C.SyncPlayer(player)
 end
 C._PRPGE_MASTERY_RESETS_26=true
end
M.MASTERIES=masteries
return M
