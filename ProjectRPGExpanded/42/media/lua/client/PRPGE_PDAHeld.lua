-- v0.10.53: the survivor holds a real Survivor PDA item in the right hand while
-- the PDA is open, with the vanilla "HoldingUmbrellaRight" arm pose (as an
-- equipped item it is shown to every player in multiplayer and works while
-- walking). Whatever was in the hands is put back when the PDA closes. Every
-- survivor gets one PDA from the server. Settings > PDA can switch back to the
-- cosmetic pose of earlier versions.
require 'TimedActions/ISTimedActionQueue'
local M={TYPE='Base.PRPGE_SurvivorPDA',SHORT='PRPGE_SurvivorPDA',MODULE='PRPGEPDAItem'}
local function pda() local ok,D=pcall(require,'PRPGE_PDA');return ok and type(D)=='table' and D or nil end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
function M.Enabled()
 -- v0.10.55: the item exists only in immersive mode (permanent: cosmetic pose).
 if not (PRPGE_PDAMode and PRPGE_PDAMode.Immersive()) then return false end
 local D=pda();return not (D and D.Pref and D.Pref('holditem')==0)
end
-- 1.0.11: the PDA's own hand actions carry a mark: they never block the next open (PRPGE_PDA's UI.open clears them)
function M.Add(a) if type(a)=='table' then a.prpgeHeld=true;ISTimedActionQueue.add(a) end;return a end
function M.IsPDA(item)
 return item~=nil and item.getFullType and item:getFullType()==M.TYPE
end
-- The survivor's PDA: the one in the hands, else anywhere in the inventory.
function M.Find(p)
 if not p then return nil end
 -- v0.10.56: with a battery in use, the most charged PDA (the one in the hand if it works).
 if PRPGE_PDAMode and PRPGE_PDAMode.BatteryOn() then local b=PRPGE_PDAMode.Best(p);if b then return b end end
 local prim=p.getPrimaryHandItem and p:getPrimaryHandItem()
 if M.IsPDA(prim) then return prim end
 local inv=p.getInventory and p:getInventory();if not inv then return nil end
 local ok,item=pcall(function() return inv:getFirstTypeRecurse(M.TYPE) end)
 if ok and item then return item end
 ok,item=pcall(function() return inv:getFirstTypeRecurse(M.SHORT) end)
 return ok and item or nil
end
-- v0.10.55: no PDA is ever created for a survivor: in immersive mode it is crafted.
function M.Ensure(p) return M.Find(p)~=nil end
-- Before the PDA action: equip the PDA in the right hand (remembering the hands).
function M.Equip(ui,p)
 if not ui or not p or not M.Enabled() then return false end
 local item=M.Find(p)
 if not item then return false end
 local prim=p:getPrimaryHandItem();local sec=p:getSecondaryHandItem()
 local pend=M.pending;M.pending=nil   -- 1.0.11: hands still to restore from the last close (that action was cleared)
 if pend then pend.item=item end
 if prim==item then ui._heldRestore=ui._heldRestore or pend or {held=true,item=item};return true end
 if pend and prim==nil and sec==nil then ui._heldRestore=pend else ui._heldRestore={primary=prim,secondary=sec,twoHanded=prim~=nil and prim==sec,held=true,item=item} end
 -- From a bag first, then into the hand (vanilla actions: synced in multiplayer).
 if ISInventoryPaneContextMenu and ISInventoryPaneContextMenu.transferIfNeeded then pcall(ISInventoryPaneContextMenu.transferIfNeeded,p,item) end
 if ISEquipWeaponAction then M.Add(ISEquipWeaponAction:new(p,item,20,true,false)) end
 return true
end
function M.Active(p)
 return M.Enabled() and M.IsPDA(p and p.getPrimaryHandItem and p:getPrimaryHandItem())
end
-- After the PDA closes: the hands as they were (once).
function M.Restore(ui,p)
 local r=ui and ui._heldRestore;if not r or not p then return false end
 ui._heldRestore=nil
 if p.isDead and p:isDead() then return false end
 local inv=p:getInventory()
 local function has(item) return item and inv and (inv:contains(item) or (item.getContainer and item:getContainer() and item:getContainer():isInCharacterInventory(p))) end
 if r.primary and has(r.primary) and not M.IsPDA(r.primary) then
  M.Add(ISEquipWeaponAction:new(p,r.primary,20,true,r.twoHanded==true))
  if r.secondary and r.secondary~=r.primary and has(r.secondary) then M.Add(ISEquipWeaponAction:new(p,r.secondary,20,false,false)) end
 else
  local held=p:getPrimaryHandItem()
  if M.IsPDA(held) and ISUnequipAction then M.Add(ISUnequipAction:new(p,held,20)) end
  if r.secondary and has(r.secondary) and p:getSecondaryHandItem()~=r.secondary then M.Add(ISEquipWeaponAction:new(p,r.secondary,20,false,false)) end
 end
 M.Watch(p,r)   -- 1.0.4: checked again once nothing is queued
 if r.primary or r.secondary then M.pending={primary=r.primary,secondary=r.secondary,twoHanded=r.twoHanded,held=true} end   -- 1.0.11
 return true
end
-- Survivor PDA 1.0.4: the hands are checked again once nothing is queued, for up to 10 s (at most 3 corrections): the
-- PDA can still be on its way to the hand when the PDA closes (aiming right after opening it) and stayed there.
local watch={}
local function clock() return getTimestampMs and getTimestampMs() or 0 end
local function pdaOpen()
 local ui=RPGSkillTreeUI and RPGSkillTreeUI.instance
 -- Survivor PDA 1.0.6: a closing PDA counts as closed (the watch was dropped during the closing animation)
 return ui~=nil and ui._pda~=nil and not ui._pdaRemoved and ui._pda.phase~='closing'
end
function M.Watch(p,r) if p then watch[p]={r=r,until_=clock()+10000,tries=0} end end
-- 1.0.8b: busy = an action that is not a finished PDA reading action (one whose start failed stays in the queue and
-- in the action list for good; the unequip behind it never ran). Only such leftovers: taken out, not busy.
local function ours(t) return type(t)=='table' and t.Type=='PRPGE_PDAReadAction' and t.finished==true end
function M.Busy(p)
 local acts=p:getCharacterActions();if acts:isEmpty() then return false end
 local q=ISTimedActionQueue.getTimedActionQueue and ISTimedActionQueue.getTimedActionQueue(p)
 local left={}
 if q and type(q.queue)=='table' then for _,a in ipairs(q.queue) do if not ours(a) then return true end;left[#left+1]=a end end
 local ok,real=pcall(function()
  for i=0,acts:size()-1 do local x=acts:get(i)
   if not (instanceof and instanceof(x,'LuaTimedActionNew')) or not ours(x:getTable()) then return true end
  end
  return false
 end)
 if not ok or real then return true end
 for _,a in ipairs(left) do pcall(function() q:removeFromQueue(a) end) end
 pcall(function() for i=0,acts:size()-1 do acts:get(i):forceStop() end end)
 print('[PRPGE] PDA: a finished reading action was left in the action queue: cleared')
 return false
end
-- 1.0.11: only the PDA's own actions in the queue (its hand actions, a finished reading action)
function M.OnlyOurs(p)
 local ok,res=pcall(function()
  local acts=p:getCharacterActions();if acts:isEmpty() then return false end
  for i=0,acts:size()-1 do local x=acts:get(i);local t=instanceof and instanceof(x,'LuaTimedActionNew') and x:getTable() or nil
   if not (type(t)=='table' and (t.prpgeHeld or ours(t))) then return false end end
  local q=ISTimedActionQueue.getTimedActionQueue and ISTimedActionQueue.getTimedActionQueue(p)
  for _,a in ipairs(q and type(q.queue)=='table' and q.queue or {}) do if not (type(a)=='table' and (a.prpgeHeld or ours(a))) then return false end end
  return true
 end)
 return ok and res==true
end
local function report(p)
 local names={};pcall(function() local q=ISTimedActionQueue.getTimedActionQueue(p);for _,a in ipairs(q.queue or {}) do names[#names+1]=tostring(a.Type) end end)
 local n=-1;pcall(function() n=p:getCharacterActions():size() end)
 print('[PRPGE] PDA still in the hand after closing; queue: '..(#names>0 and table.concat(names,', ') or 'empty')..'; actions: '..tostring(n))
end
function M.Check(p,w)
 if not p or (p.isDead and p:isDead()) or clock()>w.until_ or w.tries>=3 or pdaOpen() then
  if p and not pdaOpen() and not M._reported and (M.IsPDA(p:getPrimaryHandItem()) or M.IsPDA(p:getSecondaryHandItem())) then M._reported=true;pcall(report,p) end   -- 1.0.8b: once
  watch[p]=nil;return
 end
 if M.Busy(p) then return end   -- something is still being done: wait for it (1.0.8b: not a dead PDA action)
 local r=w.r;local prim=p:getPrimaryHandItem();local sec=p:getSecondaryHandItem();local inv=p:getInventory()
 if r.primary and not M.IsPDA(r.primary) and prim~=r.primary and inv and inv:contains(r.primary) then
  w.tries=w.tries+1;M.Add(ISEquipWeaponAction:new(p,r.primary,20,true,r.twoHanded==true));return
 end
 if M.IsPDA(prim) and ISUnequipAction then w.tries=w.tries+1;M.Add(ISUnequipAction:new(p,prim,20));return end
 if M.IsPDA(sec) and sec~=prim and ISUnequipAction then w.tries=w.tries+1;M.Add(ISUnequipAction:new(p,sec,20));return end
 watch[p]=nil;M._reported=nil;M.pending=nil   -- the hands are as they were
end
-- A save where the PDA stayed in the hand: put away a few seconds after loading (only the held-PDA mode puts it there)
function M.Rescue(p)
 p=p or (getSpecificPlayer and getSpecificPlayer(0));if not p or not M.Enabled() or pdaOpen() then return false end
 if not M.IsPDA(p:getPrimaryHandItem()) and not M.IsPDA(p:getSecondaryHandItem()) then return false end
 if watch[p] or M.Busy(p) then return false end   -- 1.0.6: one watch at a time, never mid-action (1.0.8b: a dead PDA action is not an action)
 M.Watch(p,{});return true
end
if Events and Events.OnTick then
 local n,rescued=0,false
 require('PRPGE_Tick').Add(function()
  n=n+1;if n%15~=0 then return end
  if n>=180 and (not rescued or n%180==0) then rescued=true;pcall(M.Rescue) end   -- 1.0.6: every 3 s while the PDA is closed
  for p,w in pairs(watch) do pcall(M.Check,p,w) end
 end)
end
-- v0.10.55: every PDA carries its owner's name ("PDA of <survivor name>"): the first
-- survivor who carries an unnamed one owns it; someone else's keeps its name (and works).
function M.Name(p)
 local inv=p and p.getInventory and p:getInventory();if not inv or not inv.getAllTypeRecurse then return 0 end
 local ok,list=pcall(function() return inv:getAllTypeRecurse(M.TYPE) end);if not ok or not list then return 0 end
 local who
 pcall(function() local d=p:getDescriptor();who=d:getForename()..' '..d:getSurname() end)
 if not who or who:gsub('%s','')=='' then who=p.getUsername and tostring(p:getUsername() or '') or '' end
 if who=='' then return 0 end
 local okT,pre=pcall(getText,'UI_PRPGE_PDAOwnerPrefix');if not okT or type(pre)~='string' or pre=='UI_PRPGE_PDAOwnerPrefix' then pre='PDA of' end
 local n=0
 for i=0,list:size()-1 do
  local item=list:get(i)
  if item and item.isCustomName and not item:isCustomName() then
   item:setName(pre..' '..who);item:setCustomName(true)
   if item.syncItemFields then pcall(function() item:syncItemFields() end) end
   n=n+1
  end
 end
 return n
end
if Events then
 local function nameMine() local p=getSpecificPlayer and getSpecificPlayer(0);if p then pcall(M.Name,p) end end
 if Events.EveryTenMinutes then Events.EveryTenMinutes.Add(nameMine) end   -- v0.10.115: was every game minute (an inventory refresh names new ones at once)
 if Events.OnRefreshInventoryWindowContainers then Events.OnRefreshInventoryWindowContainers.Add(function(_,reason) if reason=='end' then nameMine() end end) end
end
-- v0.10.56: a new character in immersive mode asks for the starting PDA (the server
-- decides: option on, new character, once).
function M.AskStarter(p)
 p=p or (getSpecificPlayer and getSpecificPlayer(0));if not p then return false end
 if not (PRPGE_PDAMode and PRPGE_PDAMode.Immersive() and PRPGE_PDAMode.StartWithPDA()) then return false end
 local s=not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer()))
 if s then return PRPGE_SP_StarterPDA and PRPGE_SP_StarterPDA(p) or false end
 if sendClientCommand then sendClientCommand(p,'PRPGEPDAItem','Starter',{});return true end
 return false
end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function(_,p) pcall(M.AskStarter,p) end) end
if Events and Events.OnTick then
 local ticks=0
 local function later() ticks=ticks+1;if ticks>=120 then Events.OnTick.Remove(later);pcall(M.AskStarter) end end
 Events.OnTick.Add(later)
end
return M
