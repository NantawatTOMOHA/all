require 'PRPGE_PerformanceServer'
local Cache=require 'PRPGE_NodeCache'
-- Server owns rank, currency, cycles and permanent selections. No client values
-- for price, reward, skill points or eligibility are trusted.
local A=require 'PRPGE_AscensionCore'
local State=require 'RPG_Server_State'
local Commands=require 'RPG_Server_Commands'
local Gene=require 'RPG_Shared_GeneTraits'
local S={MODULE='PRPGEPrestige'}
local busy=require('PRPGE_PlayerTables').New('PrestigeServer.busy')   -- v0.10.86
local function reply(player,args,ok,message)
 local data={requestId=args.requestId,ok=ok,message=message}
 if (not isMultiplayer or not isMultiplayer()) and triggerEvent then triggerEvent('OnServerCommand',S.MODULE,'Result',data)
 elseif sendServerCommand then sendServerCommand(player,S.MODULE,'Result',data) end
end
local function initialize(state)
 local p=state.prestige
 if type(p)~='table' then p={rank=0,points=0,nodes={},revision=0};state.prestige=p end
 p.nodes=type(p.nodes)=='table' and p.nodes or {}
 p.rank=math.max(0,math.floor(tonumber(p.rank) or 0))
 p.points=math.max(0,math.min(p.rank,math.floor(tonumber(p.points) or 0)))
 p.revision=math.max(0,math.floor(tonumber(p.revision) or 0))
 state.nodes=state.nodes or {}
 -- Refund retired support purchases once by removing their persisted flags.
 -- Rank, ordinary SP/XP and genuine prestige professions are preserved.
 local refunded=0;local changed=false
 for id in pairs(A.RETIRED) do
  if p.nodes[id]==true then refunded=refunded+1 end
  if p.nodes[id]~=nil or state.nodes[id]~=nil then changed=true end
  p.nodes[id]=nil;state.nodes[id]=nil
 end
 if changed then
  p.points=math.min(p.rank,p.points+refunded)
  p.retiredSupportRefunds=(tonumber(p.retiredSupportRefunds) or 0)+refunded
  p.revision=p.revision+1;Cache.Invalidate(state.nodes)
 end
 for id,on in pairs(p.nodes) do
  if on==true and A.DEFS[id] and A.DEFS[id].kind=='prestige' and state.nodes[id]~=true then state.nodes[id]=true;Cache.Invalidate(state.nodes) end
 end
 -- Survivor PDA 1.0.12 (Workshop report: a reset after a prestige lost the traders): the traders a prestige kept are
 -- permanent (prestige.traders); a survivor who prestiged before has the trader nodes owned now recorded once
 if type(p.traders)~='table' then
  p.traders={}
  if p.rank>0 then for id,on in pairs(state.nodes) do if on==true and tostring(id):match('^PRPGE_TR_%u%u$') then p.traders[id]=true end end end
 end
 for id,on in pairs(p.traders) do if on==true and state.nodes[id]~=true then state.nodes[id]=true;Cache.Invalidate(state.nodes) end end
 return p,changed
end
local function permanentNodes(p)
 local nodes={}
 for id,on in pairs(p.nodes) do if on==true and A.DEFS[id] and A.DEFS[id].kind=='prestige' then nodes[id]=true end end
 for id,on in pairs(type(p.traders)=='table' and p.traders or {}) do if on==true then nodes[id]=true end end   -- 1.0.12: the kept traders
 return nodes
end
-- Undo only traits recorded as purchased RPG edits, preserving the character's
-- original traits. Refuse the reset if the engine cannot safely apply the undo.
local function undoGenes(player,state)
 if PRPGE_EnsureBuiltins then PRPGE_EnsureBuiltins() end
 if not next(state.geneEdits or {}) then return true end
 if not player.getCharacterTraits or not Gene.find or not Gene.has then return false end
 local ops={};local traits=player:getCharacterTraits()
 if not traits then return false end
 for id,action in pairs(state.geneEdits) do
  local row=Gene.find(id,action,isMultiplayer and isMultiplayer() or false)
  if not row then return false end
  ops[#ops+1]={trait=row.trait,before=Gene.has(player,row.trait),want=action=='remove'}
 end
 table.sort(ops,function(a,b) return not a.want and b.want end)
 local ok=pcall(function()
  for _,op in ipairs(ops) do
   if op.want then traits:add(op.trait) else traits:remove(op.trait) end
   assert(Gene.has(player,op.trait)==op.want)
  end
 end)
 if not ok then
  for _,op in ipairs(ops) do pcall(function() if op.before then traits:add(op.trait) else traits:remove(op.trait) end end) end
 end
 return ok
end
S.UndoGenes=undoGenes
function S.Handle(player,command,args)
 if PRPGE_EnsureBuiltins then PRPGE_EnsureBuiltins() end
 if not player or type(args)~='table' then return end
 local id=args.requestId
 if type(id)~='string' or #id<1 or #id>64 or id:find('[%c]') then return end
 if command~='Ascend' and command~='Buy' then return end
 if not require('PRPGE_Settings').Get('PrestigeEnabled') then reply(player,args,false,'FeatureDisabled');return end
 if player.isDead and player:isDead() then reply(player,args,false,'PrestigeDead');return end
 if busy[player] then reply(player,args,false,'PrestigeChanged');return end
 local state=State.Ensure(player);if not state then return end
 local p=initialize(state)
 -- Persistent bounded receipts reconcile late/repeated network requests.
 p.receipts=p.receipts or {};p.receiptOrder=p.receiptOrder or {}
 if p.receipts[id] then Cache.Invalidate();Commands.SyncPlayer(player);reply(player,args,true,p.receipts[id]);return end
 if args.rank~=p.rank or args.revision~=p.revision then Cache.Invalidate();Commands.SyncPlayer(player);reply(player,args,false,'PrestigeChanged');return end
 busy[player]=true
 local message
 if command=='Ascend' then
  -- v0.10.92: no separate reset any more - a prestige profession is activated directly.
  busy[player]=nil;reply(player,args,false,'PrestigeLocked');return
 end
 local nodeId=args.nodeId
 local legacy=type(nodeId)=='string' and not A.CanBuy(state,nodeId) and A.CanBuyLegacy(state,nodeId)
 if type(nodeId)~='string' or not (A.CanBuy(state,nodeId) or legacy) then busy[player]=nil;reply(player,args,false,'PrestigeReach');return end
 if legacy then
  p.points=p.points-1;p.nodes[nodeId]=true;state.nodes[nodeId]=true
  message='Purchased'
 else
  if not undoGenes(player,state) then busy[player]=nil;reply(player,args,false,'PrestigeGeneError');return end
  local undone=state.geneEdits
  p.lifetimeXP=(tonumber(p.lifetimeXP) or 0)+(tonumber(state.totalXP) or 0)
  p.rank=p.rank+1;p.nodes[nodeId]=true   -- the profession, permanent; the rank counts them
  state.level=1;state.xp=0;state.totalXP=0;state.skillPoints=0;state.spentPoints=0
  state.resetPoints=0;state.resetEarnedTotal=0
  state.geneSpentPoints=0;state.geneEdits={};state.geneEditSeq=(tonumber(state.geneEditSeq) or 0)+1
  state.prpgeGeneUndo={revision=state.geneEditSeq,edits=undone}
  -- v0.10.97: the traders already know you - the trader nodes you own (their shops) stay; relationships are
  -- kept apart (traders' world data) and never touched by a prestige.
  local traders={};for id,on in pairs(state.nodes or {}) do if on==true and tostring(id):match('^PRPGE_TR_%u%u$') then traders[id]=true end end
  p.traders=type(p.traders)=='table' and p.traders or {};for id in pairs(traders) do p.traders[id]=true end   -- 1.0.12: kept for good (resets too)
  state.nodes=permanentNodes(p);for id in pairs(traders) do state.nodes[id]=true end
  message='PrestigeDone'
 end
 p.revision=p.revision+1;p.receipts[id]=message;p.receiptOrder[#p.receiptOrder+1]=id
 if #p.receiptOrder>32 then p.receipts[table.remove(p.receiptOrder,1)]=nil end
 -- Commit before callbacks / broadcasts. A replay never charges or grants twice.
 busy[player]=nil;Cache.Invalidate();Commands.SyncPlayer(player)
 if player.transmitModData then pcall(function() player:transmitModData() end) end
 reply(player,args,true,message)
end
if not Commands._PRPGE_PERMANENT_22 then
 local reset=Commands.ResetNodes
 Commands.ResetNodes=function(player,...)
  local state=State.Ensure(player)
  if not state or type(state.prestige)~='table' then return reset(player,...) end
  local p=initialize(state)
  if (tonumber(state.resetPoints) or 0)<=0 then return end
  state.resetPoints=state.resetPoints-1;state.nodes=permanentNodes(p);state.spentPoints=0
  Cache.Invalidate();Commands.SyncPlayer(player)
  if player.transmitModData then pcall(function() player:transmitModData() end) end
 end
 local ensure=State.Ensure
 State.Ensure=function(player)
  local state=ensure(player)
  if state and type(state.prestige)=='table' then
   local _,changed=initialize(state)
   if changed then require('RPG_Server_Calculate').CalculateAndStoreFactors(player) end
  end
  return state
 end
 Commands._PRPGE_PERMANENT_22=true
end
Events.OnClientCommand.Add(function(module,command,player,args) if module==S.MODULE then S.Handle(player,command,args) end end)
PRPGE_SP_Prestige=function(player,command,args)
 if (isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer()) then return false end
 S.Handle(player,command,args);return true
end
return S
