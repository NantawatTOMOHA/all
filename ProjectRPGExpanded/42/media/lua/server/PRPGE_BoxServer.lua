-- One server-authoritative default-pool reward for one NON-REFUNDABLE skill point.
require 'PRPGE_BoxBalance'
local Catalog=require 'RPG_Shared_BoxCatalog'
local State=require 'RPG_Server_State'
local Commands=require 'RPG_Server_Commands'
local Delivery=require 'PRPGE_BoxDelivery'
local S={MODULE='PRPGEBoxes'}
local busy=require('PRPGE_PlayerTables').New('BoxServer.busy')   -- v0.10.86
local lastAt=require('PRPGE_PlayerTables').New('BoxServer.lastAt')
local function respond(player,data)
 local packet={};for k,v in pairs(data) do packet[k]=v end
 if data.ok then
  packet.previewEntries={}
  local box=Catalog.get('default')
  for _,row in ipairs(box and box.rewards or {}) do packet.previewEntries[#packet.previewEntries+1]={type=row.type,tier=Catalog.rewardTier(row),chance=row.chance,n=Catalog.Count(row)} end
 end
 data=packet
 if type(isMultiplayer)=='function' and not isMultiplayer() then
  if triggerEvent then triggerEvent('OnServerCommand',S.MODULE,'Result',data) end
 elseif sendServerCommand then sendServerCommand(player,S.MODULE,'Result',data) end
end
local function sync(player)
 if Commands.SyncPlayer then return Commands.SyncPlayer(player) end
end
function S.Handle(player,args)
 if not player or type(args)~='table' then return end
 local id=args.requestId
 if type(id)~='string' or #id<1 or #id>48 or id:find('[%c]') then return end
 if player.isDead and player:isDead() then respond(player,{requestId=id,error='BoxDead'});return end
 local state=State.Ensure(player)
 if not state then return end
 state.prpgeBoxReceipts=state.prpgeBoxReceipts or {}
 state.prpgeBoxReceiptOrder=state.prpgeBoxReceiptOrder or {}
 local receipts=state.prpgeBoxReceipts
 if receipts[id] then sync(player);respond(player,receipts[id]);return end
 local cfg=require 'PRPGE_Settings'
 if not cfg.Get('BoxSPEnabled') then respond(player,{requestId=id,error='FeatureDisabled'});return end
 if not require('PRPGE_BoxGate').Open(state) then respond(player,{requestId=id,error='BoxNeedTrader'});return end   -- 1.0.12: a trader unlocked first
 local cost=cfg.Get('BoxSPCost')
 if busy[player] then respond(player,{requestId=id,error='BoxBusy'});return end
 local now=getTimestampMs and getTimestampMs() or 0
 if now>0 and lastAt[player] and now-lastAt[player]<750 then respond(player,{requestId=id,error='BoxBusy'});return end
 local available=(tonumber(state.skillPoints) or 0)-(tonumber(state.spentPoints) or 0)-(tonumber(state.geneSpentPoints) or 0)
 if available<cost then respond(player,{requestId=id,error='BoxNoSP'});return end
 local box=Catalog.get('default')
 local checked=box and Catalog.validate(box)
 if not checked then respond(player,{requestId=id,error='BoxInvalidPool'});return end
 local reward=Catalog.rollRewardEntry('default')
 local inv=player.getInventory and player:getInventory()
 if not reward or not inv then respond(player,{requestId=id,error='BoxGrantFailed'});return end
 local mgr=ScriptManager and ScriptManager.instance or getScriptManager and getScriptManager()
 if not mgr or not mgr.FindItem or not mgr:FindItem(reward.type) then respond(player,{requestId=id,error='BoxInvalidPool'});return end
 busy[player]=true
 -- Deduct from total SP, not spentPoints: original full reset must not refund rolls.
 local before=state.skillPoints
 state.skillPoints=before-cost
 -- v0.10.51: delivered when the scene is claimed (skill points refunded if it fails).
 local ok=Delivery.Hold(player,id,1,reward.type,{refundSP=cost,n=Catalog.Count(reward)})   -- 1.0.12: the amount
 if not ok then
  state.skillPoints=before;busy[player]=nil
  respond(player,{requestId=id,error='BoxGrantFailed'});return
 end
 state.prpgeBoxSpent=(tonumber(state.prpgeBoxSpent) or 0)+cost
 local data={requestId=id,claimId=id,ok=true,reward=reward.type,rewardTier=Catalog.rewardTier(reward),n=Catalog.Count(reward),paid=cost}
 receipts[id]=data;state.prpgeBoxReceiptOrder[#state.prpgeBoxReceiptOrder+1]=id
 if #state.prpgeBoxReceiptOrder>32 then receipts[table.remove(state.prpgeBoxReceiptOrder,1)]=nil end
 lastAt[player]=now;busy[player]=nil
 -- The receipt and payment are recorded before any external event/callback.
 sync(player)
 respond(player,data)
end
Events.OnClientCommand.Add(function(module,command,player,args)
 if module==S.MODULE and command=='Roll' then S.Handle(player,args) end
end)
PRPGE_SP_BoxRoll=function(player,args)
 if (isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer()) then return false end
 S.Handle(player,args);return true
end
return S
