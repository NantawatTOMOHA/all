-- v0.10.56: Survivor PDA battery, client side (immersive PDA mode only).
-- Right-click a Survivor PDA: its charge, REMOVE BATTERY (you get a battery with the
-- charge left) or INSERT BATTERY (pick one of the batteries you carry). A short
-- timed action asks the server, which moves the charge. While the PDA is on its
-- battery drains (mod option: minutes of use per battery); the use is reported to
-- the server every few seconds. At 0 the PDA switches off and will not turn on
-- until a charged battery is inserted.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
require 'TimedActions/ISBaseTimedAction'
require 'TimedActions/ISTimedActionQueue'
local Mode=require 'PRPGE_PDAMode'
local B={MODULE='PRPGEPDABattery',REPORT=10,pending=0}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
local function pda() local ok,D=pcall(require,'PRPGE_PDA');return ok and type(D)=='table' and D or nil end
local function halo(p,s,bad)
 if not p or not HaloTextHelper then return end
 if bad and HaloTextHelper.addTextWithArrow and HaloTextHelper.getColorRed then pcall(HaloTextHelper.addTextWithArrow,p,s,false,HaloTextHelper.getColorRed())
 elseif HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,s) end
end
function B.Ask(command,args)
 local p=player();if not p then return false end
 if single() then return PRPGE_SP_PDABattery and PRPGE_SP_PDABattery(p,command,args or {}) or false end
 if sendClientCommand then sendClientCommand(p,B.MODULE,command,args or {});return true end
 return false
end
function B.Percent(c) return tostring(math.floor((tonumber(c) or 0)*100+.5))..'%' end
----------------------------------------------------------------------------
-- Server answers.
----------------------------------------------------------------------------
local function findLocal(id)
 local p=player();if not p then return nil end
 for _,it in ipairs(Mode.All(p)) do if it:getID()==id then return it end end
end
B.HANDLERS={
 Charge=function(a)
  local it=findLocal(tonumber(a.id))
  if it then
   -- Keep what the screen used since the last report (not acknowledged yet).
   local c=tonumber(a.charge) or 0;if a.has and it==B.item then c=math.max(0,c-B.pending) end
   Mode.SetCharge(it,c,a.has==true)
  end
  local p=player();if p then Mode.Forget(p) end
 end,
 Result=function(a)
  local p=player();local D=pda()
  local s=T(tostring(a.code),tostring(a.code))
  if a.ok then if D and D.Sound then D.Sound(a.op=='Insert' and 'BatteryIn' or 'BatteryOut') end;halo(p,s,false)
  else if D and D.Sound then D.Sound('Deny') end;halo(p,s,true) end
  if p then Mode.Forget(p) end
 end,
}
if Events and Events.OnServerCommand then
 Events.OnServerCommand.Add(function(module,command,args)
  if module~=B.MODULE or type(args)~='table' then return end
  local h=B.HANDLERS[command];if h then local ok,err=pcall(h,args);if not ok then print('[PRPGE PDA battery] '..tostring(err)) end end
 end)
end
----------------------------------------------------------------------------
-- Insert / remove: a short timed action, then the server.
----------------------------------------------------------------------------
-- Carried by the survivor (main inventory or a bag on them).
local function carried(p,it)
 if not p or not it then return false end
 local ok,v=pcall(function() local c=it:getContainer();return c~=nil and (c==p:getInventory() or c:isInCharacterInventory(p)) end)
 return ok and v==true
end
B.Carried=carried
local Action=ISBaseTimedAction:derive('PRPGE_PDABatteryAction')
B.Action=Action
function Action:isValid()
 if not carried(self.character,self.pda) then return false end
 if (self.op=='Insert' or self.op=='Swap') and not carried(self.character,self.battery) then return false end
 return true
end
function Action:getDuration() return self.op=='Swap' and 90 or 60 end   -- v0.10.112: a swap takes longer
function Action:start()
 if CharacterActionAnims and CharacterActionAnims.Craft then pcall(function() self:setActionAnim(CharacterActionAnims.Craft) end) end
 local D=pda();if D and D.Sound then D.Sound('Key') end
end
function Action:perform()
 B.Ask(self.op,{pda=self.pda:getID(),bat=self.battery and self.battery:getID() or nil})
 ISBaseTimedAction.perform(self)
end
function Action:new(character,pdaItem,op,battery)
 local o=ISBaseTimedAction.new(self,character)
 o.pda=pdaItem;o.op=op;o.battery=battery;o.maxTime=Action.getDuration(o);o.stopOnWalk=false;o.stopOnRun=true
 return o
end
function B.Queue(p,pdaItem,op,battery)
 if not p or not pdaItem then return false end
 ISTimedActionQueue.add(Action:new(p,pdaItem,op,battery));return true
end
-- Charged batteries carried, best first.
function B.Batteries(p)
 local out={};local inv=p and p:getInventory()
 local ok,list=pcall(function() return inv:getAllTypeRecurse(Mode.BATTERY_TYPE) end)
 if ok and list then
  for i=0,list:size()-1 do
   local it=list:get(i);local ok2,c=pcall(function() return it:getCurrentUsesFloat() end)
   if ok2 and tonumber(c) and c>0 then out[#out+1]={item=it,charge=c} end
  end
 end
 table.sort(out,function(a,b) return a.charge>b.charge end)
 return out
end
function B.Menu(playerNum,context,items)
 if not Mode.BatteryOn() or not context then return end
 local p=getSpecificPlayer and getSpecificPlayer(playerNum or 0);if not p then return end
 local item
 for _,v in ipairs(items or {}) do
  local it=type(v)=='table' and v.items and v.items[1] or v
  if it and Mode.IsPDA(it) then item=it;break end
 end
 if not item or not carried(p,item) then return end
 B.Fill(context,p,item)
end
-- v0.10.112: the battery entries of a context menu (inventory, player HUD, side panel button): the charge, then
-- REPLACE (charged batteries carried, best first) and REMOVE, or INSERT when the PDA has none.
local function batteryList(context,p,item,op,title)
 local bats=B.Batteries(p)
 if #bats==0 then
  local o=context:addOption(title,nil,nil);o.notAvailable=true
  if ISToolTip then local tip=ISToolTip:new();tip:initialise();tip.description=T('BatNoBattery','You have no charged battery.');o.toolTip=tip end
  return o
 end
 local parent=context:addOption(title,nil,nil)
 local sub=ISContextMenu:getNew(context);context:addSubMenu(parent,sub)
 for i,b in ipairs(bats) do
  if i>6 then break end
  sub:addOption(T('BatBattery','Battery')..' '..B.Percent(b.charge),p,function() B.Queue(p,item,op,b.item) end)
 end
 return parent
end
function B.Fill(context,p,item)
 if not context or not p then return false end
 if not item then
  local o=context:addOption(T('BatInfo','PDA battery')..': '..T('BatNoPDAShort','no PDA'),nil,nil);o.notAvailable=true;return true
 end
 local c,h=Mode.Charge(item)
 local info=context:addOption(T('BatInfo','PDA battery')..': '..(h and B.Percent(c) or T('BatNoneShort','no battery')),nil,nil)
 info.notAvailable=true
 if h then
  batteryList(context,p,item,'Swap',T('BatReplace','Replace battery'))
  context:addOption(T('BatRemove','Remove battery'),p,function() B.Queue(p,item,'Remove') end)
 else
  batteryList(context,p,item,'Insert',T('BatInsert','Insert battery'))
 end
 return true
end
-- The PDA in use, for the player HUD and side panel menus (immersive mode with batteries only).
function B.AddMenu(context,p)
 if not Mode.BatteryOn() or not context or not p then return false end
 return B.Fill(context,p,Mode.Best(p))
end
if Events and Events.OnFillInventoryObjectContextMenu then Events.OnFillInventoryObjectContextMenu.Add(B.Menu) end
----------------------------------------------------------------------------
-- Drain while the PDA is on (called by the PDA every frame while open).
----------------------------------------------------------------------------
function B.Tick(p)
 if not p or not Mode.BatteryOn() then B.last=nil;return true end
 local t=now();local dt=B.last and math.min(1,t-B.last) or 0;B.last=t
 local item=Mode.Best(p)
 if item~=B.item then B.Flush();B.item=item end
 local c,h=Mode.Charge(item)
 if not item or not h or c<=0 then return false end
 -- v0.10.85: the Tactician's device battery life; the server applies the same saving to what is reported
 local raw=dt*Mode.DrainPerSecond();local f=require('PRPGE_TacticianDevices').Factor(require('PRPGE_VanguardCore').GetNodes(p))
 local use=math.min(c,raw*f)
 Mode.SetCharge(item,c-use,true);B.pending=B.pending+raw
 if t-(B.reportAt or 0)>=B.REPORT then B.Flush() end
 if c-use<=0 then
  B.Flush()
  local D=pda();if D and D.NoPDA then D.NoPDA(p,'empty') end
  Mode.Forget(p);return false
 end
 return true
end
function B.Flush()
 B.reportAt=now()
 if B.item and B.pending>0 then B.Ask('Drain',{pda=B.item:getID(),used=B.pending}) end
 B.pending=0
end
-- PDA closed: report what is left to report; next opening starts a new count.
function B.Stop() B.Flush();B.last=nil end
-- Energy shown on the PDA: charge 0..1, or nil when no battery is used.
function B.Level(p)
 if not Mode.BatteryOn() or not p then return nil end
 local c,h=Mode.Charge(Mode.Best(p))
 return h and c or 0,h
end
PRPGE_PDABattery=B
return B
