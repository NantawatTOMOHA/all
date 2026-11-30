-- Survivor PDA: game master actions of the admin panel that the quick admin keys did not have - any item to a
-- survivor (or everyone), a survivor healed (or everyone). The admin server checks the sender (an admin; single
-- player: with the Admin panel feature on); the heal runs on the survivor's own game (the game keeps a player's
-- body there), asked by the server.
local M={MODULE='PRPGEAdmin',MAX=100}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function known(full)
 if type(full)~='string' or not full:match('^[%w_%-]+%.[%w_%-%.]+$') or #full>120 then return false end
 local ok,it=pcall(function() return getScriptManager():FindItem(full) end)
 return ok and it~=nil
end
function M.GiveItem(p,tp,args)
 local full=args.item;local n=math.floor(tonumber(args.count) or 1)
 if not known(full) or n<1 or n>M.MAX then return 'AdminInvalid' end
 local inv=tp.getInventory and tp:getInventory();if not inv then return 'AdminNoTarget' end
 local given=0
 for _=1,n do
  local ok,item=pcall(function() return inv:AddItem(full) end)
  if ok and item then
   given=given+1
   if tp.sendAddItemToContainer then pcall(function() tp:sendAddItemToContainer(inv,item) end)
   elseif sendAddItemToContainer then pcall(function() sendAddItemToContainer(inv,item) end) end
  end
 end
 if given==0 then return 'AdminFailed' end
 return nil
end
-- the survivor's own game heals the body (wounds, infection not included: the game's rules stay)
function M.HealSelf(p)
 local bd=p and p.getBodyDamage and p:getBodyDamage();if not bd then return false end
 return pcall(function() bd:RestoreToFullHealth() end)
end
function M.Heal(p,tp,args)
 if single() then if not M.HealSelf(tp) then return 'AdminFailed' end;return nil end
 if sendServerCommand then sendServerCommand(tp,M.MODULE,'Heal',{}) end
 return nil
end
-- a present: a SURVIVOR.NET mail with a gift the survivor claims from the PDA (items or Mystery Boxes, a note)
M.PRESENT_MAX=50
function M.SendPresent(p,tp,args)
 local list=type(args.items)=='table' and args.items or {};local gift,total={},0
 for i=1,math.min(#list,12) do
  local g=list[i];local t=type(g)=='table' and g.t;local n=math.floor(tonumber(type(g)=='table' and g.n) or 0)
  if known(t) and n>=1 then gift[#gift+1]={t=t,n=n};total=total+n end
 end
 if #gift==0 or total>M.PRESENT_MAX then return 'AdminInvalid' end
 local ok,Mail=pcall(require,'PRPGE_MailServer');if not (ok and type(Mail)=='table' and Mail.SystemMail) then return 'AdminFailed' end
 local u=tp.getUsername and tostring(tp:getUsername() or '') or '';if u=='' then return 'AdminNoTarget' end
 local note=tostring(args.note or ''):gsub('[%c]',' '):sub(1,200)
 local by=p and p.getUsername and tostring(p:getUsername() or '') or ''
 local m=Mail.SystemMail(u,{sys='Present',v=(ZombRand and ZombRand(3) or 0)+1,gift=gift,note=note,by=by})
 if not m then return 'AdminMailOff' end
 return nil
end
-- 1.0.12 (user: "easy give money to players, all"): money from the server - into the survivor's bank account when it
-- is opened (how bank, the default), else cash in the inventory (bills and $100 bundles, at most M.CASH_MAX a time);
-- the survivor is told over the head (client/PRPGE_GMClient.lua)
M.MONEY_MAX=1000000;M.CASH_MAX=20000
function M.ToBank(tp,n)
 local okS,Set=pcall(require,'PRPGE_Settings');if okS and type(Set)=='table' and Set.Get and Set.Get('BankEnabled')==false then return false end
 local okB,Bank=pcall(require,'PRPGE_BankServer');if not (okB and type(Bank)=='table' and Bank.Account) then return false end
 local okA,a=pcall(Bank.Account,tp);if not (okA and type(a)=='table' and a.opened) then return false end
 a.bal=math.floor((tonumber(a.bal) or 0)+n);a.log=type(a.log)=='table' and a.log or {}
 local h=0;pcall(function() h=getGameTime():getWorldAgeHours() end)
 table.insert(a.log,1,{k='gm',a=n,h=tonumber(h) or 0});while #a.log>24 do table.remove(a.log) end
 if Bank.Sync then pcall(Bank.Sync,tp) end
 return true
end
function M.GiveMoney(p,tp,args)
 local n=math.floor(tonumber(args.n) or 0);if n~=n or n<1 or n>M.MONEY_MAX then return 'AdminInvalid' end
 local how='bank'
 if args.how=='cash' or not M.ToBank(tp,n) then
  how='cash';if n>M.CASH_MAX then return 'AdminCashMax' end
  local okC,Cur=pcall(require,'PRPGE_Currency');if not (okC and type(Cur)=='table' and Cur.Pay) then return 'AdminFailed' end
  local okP,paid=pcall(Cur.Pay,tp,n);if not okP or (tonumber(paid) or 0)<1 then return 'AdminFailed' end
 end
 if single() then if PRPGE_GMMoneyNote then pcall(PRPGE_GMMoneyNote,n,how) end
 elseif sendServerCommand then sendServerCommand(tp,M.MODULE,'Money',{n=n,how=how}) end
 return nil
end
local okA,Admin=pcall(require,'PRPGE_AdminServer')
if okA and type(Admin)=='table' and Admin.ACTIONS and not Admin._PRPGE_GM then
 Admin._PRPGE_GM=true
 Admin.ACTIONS.GiveItem=M.GiveItem;Admin.ACTIONS.Heal=M.Heal;Admin.ACTIONS.SendPresent=M.SendPresent
 Admin.ACTIONS.GiveMoney=M.GiveMoney;Admin.EACH=Admin.EACH or {};Admin.EACH.GiveMoney=true   -- 1.0.12
 Admin.EACH=Admin.EACH or {};Admin.EACH.GiveItem=true;Admin.EACH.Heal=true;Admin.EACH.SendPresent=true   -- ALL: every survivor online
end
PRPGE_GMServer=M
return M
