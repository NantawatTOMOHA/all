-- Survivor PDA 1.0.12 (user): SOUL MENDING at the FORGE, decided on the server (single player: the same code on the
-- player's game). S.ACT.SoulMend {id, repair, slots={5,7,10 ...}}: the weapon of the main inventory (by its id) is
-- repaired and / or its bonus slots rerolled for money from the account and Evil Souls carried (shared/
-- PRPGE_SoulMendData: costs, chance). Paid and decided at once; a success changes the weapon once the PDA's build-up
-- has played (like the forge: a.mpend, settled by the forge's own tick), a failure changes nothing.
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local FD=require 'PRPGE_ForgeData'
local M=require 'PRPGE_SoulMendData'
local X=require 'PRPGE_BankForge'
local Y={}
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function Y.PricePct() return num('BankMendPricePercent',100,0,1000) end
function Y.SoulPct() return num('BankMendSoulPercent',100,0,1000) end
local function safe(fn) return pcall(fn) end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
local function log(a,k,amount,x)
 a.log=type(a.log)=='table' and a.log or {}
 table.insert(a.log,1,{k=k,a=math.floor(amount),h=hours(),x=x})
 local BD=require 'PRPGE_BankData';while #a.log>(BD.LOG or 24) do table.remove(a.log) end
end
-- the souls carried in the main inventory (as the forge takes its blood)
function Y.SoulCount(inv)
 local items=inv and inv:getItems();if not items then return 0 end
 local n=0;for i=0,items:size()-1 do local it=items:get(i);if it and it.getFullType and it:getFullType()==M.SOUL_ITEM then n=n+1 end end
 return n
end
local function takeSouls(inv,n)
 if n<=0 then return true end
 local items=inv:getItems();local list={}
 for i=0,items:size()-1 do local it=items:get(i);if #list<n and it and it.getFullType and it:getFullType()==M.SOUL_ITEM then list[#list+1]=it end end
 if #list<n then return false end
 for _,it in ipairs(list) do safe(function() inv:Remove(it) end);if sendRemoveItemFromContainer then safe(function() sendRemoveItemFromContainer(inv,it) end) end end
 return true
end
local function now() return getTimestampMs and getTimestampMs() or 0 end
function Y.Wait(n) return math.floor(M.Dur(n)*1000)-150 end
function S.ACT.SoulMend(p,a,args)
 if not X.On() then return 'BankForgeOff' end
 if a.mpend then Y.Settle(p,a,true) end   -- an earlier mend first
 if a.fpend then X.Settle(p,a,true) end   -- and a forge try
 local item=X.Find(p,args.id);if not item or not FD.IsWeapon(item) then return 'BankForgeNoItem' end
 local f=FD.Level(item)
 local repair=args.repair==true and M.Worn(item)
 -- the slots asked for: each once, with a bonus and another bonus it could get
 local slots=M.Slots(item);local want={};local steps={}
 for _,s in ipairs(type(args.slots)=='table' and args.slots or {}) do
  local at=math.floor(tonumber(s) or 0)
  for _,sl in ipairs(slots) do if sl.at==at and sl.key and sl.alt>0 and not want[at] then want[at]=sl;steps[#steps+1]=sl.step end end
 end
 if not repair and #steps==0 then return 'BankMendNothing' end
 local q=M.Quote(f,repair,steps,Y.PricePct(),Y.SoulPct())
 if a.bal<q.price then return 'BankNoFunds' end
 local inv=p:getInventory();if Y.SoulCount(inv)<q.souls then return 'BankMendNoSouls' end
 if not takeSouls(inv,q.souls) then return 'BankMendNoSouls' end
 a.bal=a.bal-q.price
 local res=(S.Rand(100000)/100000<q.ok) and 'success' or 'fail'
 -- a success: the new bonuses rolled now (no two the same), given with the result
 local new,old=nil,{}
 for at,sl in pairs(want) do old[tostring(at)]=sl.key end
 if res=='success' and #steps>0 then
  new={};local used={};for _,v in pairs(FD.Perks(item)) do used[v]=true end
  for _,at in ipairs(FD.PERK_AT) do if want[at] then local k=M.Reroll(item,at,S.Rand(100000)/100000,used);if k then new[tostring(at)]=k;used[k]=true end end end
 end
 a.mpend={id=tonumber(args.id),res=res,repair=repair,new=new,at=now()+Y.Wait(q.n)};X.busy=true
 log(a,'mend',-q.price,res)
 local name=FD.Strip(item.getName and item:getName() or '')
 return nil,{res=res,id=tonumber(args.id),name=name,item=item:getFullType(),price=q.price,souls=q.souls,ok=q.ok,repair=repair,new=new,old=old,n=q.n}
end
-- a mend that waits: applied once its time came (force: now - another try, tests)
function Y.Settle(p,a,force)
 local m=type(a)=='table' and a.mpend;if type(m)~='table' then return false end
 if not force and now()<(tonumber(m.at) or 0) then return false end
 a.mpend=nil
 if m.res~='success' then return true end
 -- the weapon in the main inventory or a bag; not carried right now: the paid mend waits for it (10 minutes at most)
 local item=X.FindAny and X.FindAny(p,m.id) or X.Find(p,m.id)
 if not item then
  m.drop=tonumber(m.drop) or (now()+600000)
  if now()<m.drop then a.mpend=m;X.busy=true end
  return false
 end
 local md=item:getModData()
 if type(m.new)=='table' then
  md.PRPGEForgePerks=type(md.PRPGEForgePerks)=='table' and md.PRPGEForgePerks or {}
  for at,k in pairs(m.new) do
   local was=md.PRPGEForgePerks[at];local pw=was and FD.PERKS[was]
   -- the old bonus's stat goes back to the weapon's own (the range is written by the forge's stats)
   if pw and was~='range' then local b=md['PRPGE_B_'..pw.stat];if type(b)=='number' and item['set'..pw.stat] then safe(function() item['set'..pw.stat](item,b) end) end end
   if FD.PERKS[k] then md.PRPGEForgePerks[at]=k end
  end
 end
 X.Apply(item)
 if m.repair then local okM,cm=pcall(function() return item:getConditionMax() end);if okM and tonumber(cm) then safe(function() item:setCondition(cm) end) end end
 X.Sync(p,item)
 return true
end
-- the forge's tick looks at the mends that wait too
do
 local tick=X.Tick
 X.Tick=function(...)
  if not X.busy then return end   -- nothing waits (the forge's tick keeps X.busy for the mends too)
  local r=tick(...)
  local d=S.Data();local users=d.users or {}
  local function look(p) local ok,u=pcall(function() return p:getUsername() end);local a=ok and users[tostring(u)];if type(a)=='table' and a.mpend then pcall(Y.Settle,p,a) end end
  if isServer and isServer() then local ops=getOnlinePlayers and getOnlinePlayers();if ops then for i=0,ops:size()-1 do look(ops:get(i)) end end
  elseif getSpecificPlayer then for i=0,3 do local q=getSpecificPlayer(i);if q then look(q) end end end
  return r
 end
end
-- the page knows the mending prices
local snapshot=S.Snapshot
function S.Snapshot(p,...)
 local out=snapshot(p,...)
 if type(out)=='table' and type(out.forge)=='table' then out.forge.mp=Y.PricePct();out.forge.sp=Y.SoulPct() end
 return out
end
PRPGE_BankSoulMend=Y
return Y
