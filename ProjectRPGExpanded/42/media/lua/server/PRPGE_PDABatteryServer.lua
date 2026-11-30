-- v0.10.56: Survivor PDA battery (immersive PDA mode), server-authoritative.
-- The charge lives in the PDA item's mod data on the server. Clients ask to
-- insert a battery (the vanilla Base.Battery is taken out of the inventory and its
-- charge goes into the PDA), to remove it (a Base.Battery with the remaining charge
-- comes back) and report how much the screen used while open; the server caps that
-- report by the time passed and the configured battery life.
local Mode=require 'PRPGE_PDAMode'
local S={MODULE='PRPGEPDABattery'}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
function S.Reply(p,command,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',S.MODULE,command,args) end
 elseif p and sendServerCommand then sendServerCommand(p,S.MODULE,command,args) end
end
-- An item the player carries, by id (bags included).
function S.Find(p,id,fullType)
 id=tonumber(id);local inv=p and p.getInventory and p:getInventory()
 if not id or not inv then return nil end
 if inv.getItemWithIDRecursiv then
  local ok,it=pcall(function() return inv:getItemWithIDRecursiv(id) end)
  if ok and it then return (not fullType or it:getFullType()==fullType) and it or nil end
 end
 local ok,list=pcall(function() return inv:getAllTypeRecurse(fullType) end)
 if ok and list then for i=0,list:size()-1 do local it=list:get(i);if it:getID()==id then return it end end end
 return nil
end
local function state(p,item)
 local c,h=Mode.Charge(item)
 S.Reply(p,'Charge',{id=item:getID(),charge=c,has=h})
end
local function remove(item)
 local c=item:getContainer();if not c then return end
 c:Remove(item)
 if sendRemoveItemFromContainer then pcall(sendRemoveItemFromContainer,c,item) end
end
function S.Insert(p,args)
 if not Mode.BatteryOn() then return 'BatOff' end
 local pda=S.Find(p,args.pda,Mode.TYPE);if not pda then return 'BatNoPDA' end
 local _,has=Mode.Charge(pda);if has then return 'BatFull' end
 local bat=S.Find(p,args.bat,Mode.BATTERY_TYPE);if not bat then return 'BatNoBattery' end
 local ok,charge=pcall(function() return bat:getCurrentUsesFloat() end);charge=ok and tonumber(charge) or 0
 if charge<=0 then return 'BatDead' end
 remove(bat)
 Mode.SetCharge(pda,charge,true);state(p,pda);return nil
end
function S.Remove(p,args)
 if not Mode.BatteryOn() then return 'BatOff' end
 local pda=S.Find(p,args.pda,Mode.TYPE);if not pda then return 'BatNoPDA' end
 local charge,has=Mode.Charge(pda);if not has then return 'BatEmptySlot' end
 local inv=p:getInventory()
 local ok,bat=pcall(function() return inv:AddItem(Mode.BATTERY_TYPE) end)
 if not ok or not bat then return 'BatFailed' end
 pcall(function() bat:setUsedDelta(charge) end)
 if sendAddItemToContainer then pcall(sendAddItemToContainer,inv,bat) end
 Mode.SetCharge(pda,0,false);state(p,pda);return nil
end
-- v0.10.112: replace in one go: the old battery comes back with its charge, the new one goes in.
function S.Swap(p,args)
 if not Mode.BatteryOn() then return 'BatOff' end
 local pda=S.Find(p,args.pda,Mode.TYPE);if not pda then return 'BatNoPDA' end
 local bat=S.Find(p,args.bat,Mode.BATTERY_TYPE);if not bat then return 'BatNoBattery' end
 local ok,charge=pcall(function() return bat:getCurrentUsesFloat() end);charge=ok and tonumber(charge) or 0
 if charge<=0 then return 'BatDead' end
 local _,has=Mode.Charge(pda)
 if has then local e=S.Remove(p,args);if e then return e end end
 return S.Insert(p,args)
end
local lastDrain=require('PRPGE_PlayerTables').New('PDABattery.lastDrain')   -- v0.10.86
-- The client reports the charge used while the PDA was on; never more than the time allows.
function S.Drain(p,args)
 if not Mode.BatteryOn() then return end
 local pda=S.Find(p,args.pda,Mode.TYPE);if not pda then return end
 local charge,has=Mode.Charge(pda);if not has then return state(p,pda) end
 local t=ms();local last=lastDrain[p] or (t-30000);lastDrain[p]=t
 local allowed=math.max(0,(t-last)/1000)*Mode.DrainPerSecond()*1.5+.002
 local used=math.max(0,math.min(tonumber(args.used) or 0,allowed))
 used=used*require('PRPGE_TacticianDevices').Factor(require('PRPGE_VanguardCore').GetNodes(p))   -- v0.10.85: Tactician battery life
 Mode.SetCharge(pda,charge-used,true);state(p,pda)
end
function S.Query(p,args)
 local pda=S.Find(p,args.pda,Mode.TYPE);if pda then state(p,pda) end
end
local HANDLERS={
 Insert=function(p,a) local e=S.Insert(p,a);S.Reply(p,'Result',{ok=e==nil,code=e or 'BatInserted',op='Insert'}) end,
 Remove=function(p,a) local e=S.Remove(p,a);S.Reply(p,'Result',{ok=e==nil,code=e or 'BatRemoved',op='Remove'}) end,
 Swap=function(p,a) local e=S.Swap(p,a);S.Reply(p,'Result',{ok=e==nil,code=e or 'BatSwapped',op='Insert'}) end,   -- v0.10.112
 Drain=function(p,a) S.Drain(p,a) end,
 Query=function(p,a) S.Query(p,a) end,
}
function S.Handle(p,command,args)
 local h=HANDLERS[command];if not h or not p then return false end
 local ok,err=pcall(h,p,type(args)=='table' and args or {})
 if not ok then print('[PRPGE PDA battery] '..tostring(command)..': '..tostring(err)) end
 return ok
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==S.MODULE then S.Handle(p,command,args) end end)
end
PRPGE_SP_PDABattery=function(p,command,args) if not single() then return false end;return S.Handle(p,command,args) end
return S
