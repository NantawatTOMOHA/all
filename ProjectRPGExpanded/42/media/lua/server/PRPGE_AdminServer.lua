-- v0.10.48: quick admin actions from the PDA Settings tab ("server director").
-- Server-authoritative: every command re-checks that the sender may edit the
-- server (single player, or a multiplayer admin); clients only ask.
local Settings=require 'PRPGE_Settings'
local SettingsServer=require 'PRPGE_SettingsServer'
local State=require 'RPG_Server_State'
local Commands=require 'RPG_Server_Commands'
local M={MODULE='PRPGEAdmin'}
local BOXES={Normal='RPGSkillTree.Randombox_Normal',Rare='RPGSkillTree.Randombox_Rare',Legendary='RPGSkillTree.Randombox_Legendary'}
local XP={[1000]=true,[10000]=true,[100000]=true}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function reply(p,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',M.MODULE,'Result',args) end
 elseif p and sendServerCommand then sendServerCommand(p,M.MODULE,'Result',args) end
end
local function name(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
-- The target: an online player by user name, or the admin himself.
local function target(p,who)
 if single() or type(who)~='string' or who=='' or who==name(p) then return p end
 if getOnlinePlayers then
  local list=getOnlinePlayers()
  for i=0,list:size()-1 do local o=list:get(i);if name(o)==who then return o end end
 end
 return nil
end
-- Every client gets the new world rules (permissions checked per player).
local function broadcastSettings(p)
 local function send(pl) SettingsServer.Respond(pl) end   -- v0.10.100: with each player's own access
 if single() then send(p);return end
 if getOnlinePlayers then local list=getOnlinePlayers();for i=0,list:size()-1 do send(list:get(i)) end end
end
local function setWorld(key,value)
 local d=Settings.BY_KEY[key];if not d or not Settings.Valid(d,value) then return false end
 return SettingsServer.Commit({[key]=value})   -- Survivor PDA 1.0.5: only this setting is stored (the rest follow the sandbox)
end
M.ACTIONS={}
M.ACTIONS.GiveSP=function(p,tp,args)
 local n=math.floor(tonumber(args.amount) or 0);if n==0 or n<-100 or n>100 then return 'AdminInvalid' end
 local d=State.Ensure(tp);if not d then return 'AdminNoTarget' end
 local available=(tonumber(d.skillPoints) or 0)-(tonumber(d.spentPoints) or 0)-(tonumber(d.geneSpentPoints) or 0)
 if n<0 then n=math.max(n,-available) end -- never below what is already spent
 d.skillPoints=(tonumber(d.skillPoints) or 0)+n
 Commands.SyncPlayer(tp);return nil
end
M.ACTIONS.GiveXP=function(p,tp,args)
 local n=math.floor(tonumber(args.amount) or 0);if not XP[n] then return 'AdminInvalid' end
 Commands.GiveXP(tp,n);return nil
end
M.ACTIONS.GiveRP=function(p,tp,args)
 local d=State.Ensure(tp);if not d then return 'AdminNoTarget' end
 d.resetPoints=(tonumber(d.resetPoints) or 0)+1;Commands.SyncPlayer(tp);return nil
end
M.ACTIONS.GiveBox=function(p,tp,args)
 local ft=BOXES[args.tier];if not ft then return 'AdminInvalid' end
 local inv=tp.getInventory and tp:getInventory();if not inv then return 'AdminNoTarget' end
 local ok,item=pcall(function() return inv:AddItem(ft) end)
 if not ok or not item then return 'AdminFailed' end
 if tp.sendAddItemToContainer then pcall(function() tp:sendAddItemToContainer(inv,item) end)
 elseif sendAddItemToContainer then pcall(function() sendAddItemToContainer(inv,item) end) end
 return nil
end
M.ACTIONS.ForceStage=function(p,tp,args)
 local s=math.floor(tonumber(args.stage) or -1);if s<0 or s>5 then return 'AdminInvalid' end
 if not setWorld('WorldDangerForcedStage',s) then return 'AdminFailed' end
 broadcastSettings(p);return nil
end
-- v0.10.49: PDA network and per-tab access for survivors (admins keep access).
local TAB_KEYS={home='PDATabHome',tree='PDATabTree',danger='PDATabDanger',ops='PDATabOps',traders='PDATabTraders',contacts='PDATabContacts',settings='PDATabSettings'}
-- v0.10.100: ALL sets the world value (everyone, now) and clears the single-player values of that switch;
-- one player sets only that player's value (it wins over the world value for them).
local function setAccess(p,tp,all,key,on)
 if all or single() then
  if not setWorld(key,on) then return 'AdminFailed' end
  SettingsServer.ClearAccess(key)
 elseif not SettingsServer.SetAccess(name(tp),key,on) then return 'AdminFailed' end
 broadcastSettings(p);return nil
end
M.ACTIONS.SetPDA=function(p,tp,args)
 if type(args.on)~='boolean' then return 'AdminInvalid' end
 return setAccess(p,tp,args.all,'PDAEnabled',args.on)
end
M.ACTIONS.SetTab=function(p,tp,args)
 local key=TAB_KEYS[args.tab];if not key or type(args.on)~='boolean' then return 'AdminInvalid' end
 return setAccess(p,tp,args.all,key,args.on)
end
M.ACTIONS.StartHorde=function(p,tp,args)
 if not Settings.Get('HordesEnabled') then return 'AdminHordesOff' end
 local Raid=require 'RPG_Shared_HordeRaid';local st=Raid.worldState and Raid.worldState()
 if not st then return 'AdminFailed' end
 if st.active==true then return 'AdminHordeActive' end
 -- One guaranteed roll on the target, cooldown cleared.
 st.nextEligibleAt=0
 local chance=Raid.chancePercent;Raid.chancePercent=function() return 100 end
 local ok,started=pcall(Raid.onKill,tp)
 Raid.chancePercent=chance
 return (ok and started) and nil or 'AdminFailed'
end
M.ACTIONS.EndHorde=function(p,tp,args)
 local Raid=require 'RPG_Shared_HordeRaid';local st=Raid.worldState and Raid.worldState()
 if not st or st.active~=true then return 'AdminNoHorde' end
 st.endsAt=Raid.worldTime and Raid.worldTime() or st.endsAt
 pcall(Raid.update);return nil
end
-- Survivor PDA 1.0.4e: the whole progress back to a new character's: level 1, no XP, the world's starting skill points,
-- no reset points, no nodes (prestige too), trait edits undone. Kept: kill accounting, the sync order, the HUD
-- layout, request receipts and every other record (trader relations, real kills).
M.WIPE={'level','xp','totalXP','skillPoints','resetPoints','spentPoints','geneSpentPoints','geneEdits','resetEarnedTotal','nodes',
 'prpgeParkedNodes','prpgeGeneUndo','prpgeMasteryResets','prpgeBoxSpent','prpgeBoxHold'}
M.ACTIONS.ResetProgress=function(p,tp,args)
 local d=State.Ensure(tp);if not d then return 'AdminNoTarget' end
 if type(d.geneEdits)=='table' and next(d.geneEdits)~=nil then
  local okP,Prestige=pcall(require,'PRPGE_PrestigeServer')
  if not (okP and type(Prestige)=='table' and Prestige.UndoGenes) then return 'AdminFailed' end
  local ok,done=pcall(Prestige.UndoGenes,tp,d);if not ok or not done then return 'AdminFailed' end
 end
 local fresh=State.Default()
 for _,k in ipairs(M.WIPE) do d[k]=fresh[k] end
 d.xpNext=nil;d.geneEditSeq=(tonumber(d.geneEditSeq) or 0)+1
 local old=type(d.prestige)=='table' and d.prestige or {}
 d.prestige={rank=0,points=0,nodes={},revision=(tonumber(old.revision) or 0)+1,receipts=old.receipts,receiptOrder=old.receiptOrder}
 pcall(function() require('PRPGE_NodeCache').Invalidate() end)
 Commands.SyncPlayer(tp)
 return nil
end
-- v0.10.100: actions given to each player when the target is ALL (the others act on the world once)
M.EACH={GiveSP=true,GiveXP=true,GiveRP=true,GiveBox=true,ResetProgress=true}
function M.Everyone(p)
 if single() or not getOnlinePlayers then return {p} end
 local out={};local list=getOnlinePlayers();for i=0,list:size()-1 do out[#out+1]=list:get(i) end
 return out
end
function M.Handle(p,command,args)
 if not p or (isClient and isClient()) then return end
 args=type(args)=='table' and args or {}
 local action=M.ACTIONS[command];if not action then return end
 if not SettingsServer.CanEdit(p) then reply(p,{ok=false,command=command,message='AdminDenied'});return end
 -- v0.10.87: the admin panel is off unless switched on (Features). 1.0.7b: in single player only - a multiplayer
 -- admin always has the admin panel
 if single() and not require('PRPGE_Settings').Get('AdminPanelEnabled') then reply(p,{ok=false,command=command,message='AdminPanelOff'});return end
 -- v0.10.100: target '*' = every player at once (gifts to each one online; switches for the whole world)
 local all=args.target=='*';args.all=all
 local tp=all and p or target(p,args.target)
 if not tp then reply(p,{ok=false,command=command,message='AdminNoTarget'});return end
 local ok,err
 if all and M.EACH[command] then
  local done,first=0,nil
  for _,o in ipairs(M.Everyone(p)) do local okA,e=pcall(action,p,o,args);if okA and e==nil then done=done+1 elseif not first then first=okA and e or 'AdminFailed' end end
  ok=true;err=done==0 and (first or 'AdminNoTarget') or nil
 else ok,err=pcall(action,p,tp,args) end
 local failure=(not ok and 'AdminFailed') or err
 if not ok then print('[PDA Admin] '..tostring(command)..' failed: '..tostring(err)) end
 local who=all and '*' or name(tp)
 reply(p,{ok=failure==nil,command=command,target=who,message=failure or 'AdminDone'})
 if failure==nil then print('[PDA Admin] '..name(p)..' -> '..tostring(command)..' on '..(all and 'ALL' or who)) end
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==M.MODULE then M.Handle(p,command,args) end end)
end
PRPGE_SP_Admin=function(p,command,args)
 if not single() then return false end
 M.Handle(p,command,args);return true
end
return M
