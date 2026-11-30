-- Survivor PDA 1.0.12 (player requests, user): the PAWN of the SURVIVOR.NET BANK, decided on the server (single player:
-- the same code on the player's game). Ambrose Whitlock opens on the WEEKEND only (Saturday - Sunday of the game's calendar;
-- BankPawnEveryDay: every day). When he opens, the weekend's offer is rolled once (shared/PRPGE_PawnData: 5 kinds, a price
-- roll each) and kept in world ModData PRPGE_Pawn; every survivor with an opened account gets his mail with the wanted
-- kinds and their prices, and another when he closes. S.ACT.Pawn {sel={{t=type,n=count},...}}: only while open, only
-- wanted kinds; the items are found again on the server (main inventory and bags; never worn, in the hands, attached or
-- favourite), taken and paid into the account. (user) He has ONE purse a weekend for the whole world: BankPawnWeekCap
-- ($25,000; 0 = none) is shared by every survivor - every sale by anyone takes from it (world ModData PRPGE_Pawn paid / paidWk,
-- the server checks it on every sale); whole items, dearest first - what does not fit stays with the survivor.
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local PD=require 'PRPGE_PawnData'
local Y={}
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function Y.On() return cfg('BankPawnEnabled',true)~=false and S.PartOn('pawn') end
function Y.Pct() return num('BankPawnPricePercent',100,0,1000) end
function Y.Cap() return math.floor(num('BankPawnWeekCap',150000,0,100000000)) end
-- 2026-11-05 (Workshop request + user): each survivor's own limit a weekend too, so one watcher cannot empty the purse (0 = none)
function Y.MyCap() return math.floor(num('BankPawnPlayerCap',5000,0,100000000)) end
function Y.Every() return cfg('BankPawnEveryDay',false)==true end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
local function log(a,k,amount,x)
 a.log=type(a.log)=='table' and a.log or {}
 table.insert(a.log,1,{k=k,a=math.floor(amount),h=hours(),x=x})
 local BD=require 'PRPGE_BankData';while #a.log>(BD.LOG or 24) do table.remove(a.log) end
end
function Y.Data()
 local d=ModData.getOrCreate('PRPGE_Pawn')
 if type(d.offer)~='table' then d.offer=nil end
 return d
end
Y.Rand=function() return (ZombRand and ZombRand(1000000) or 0)/1000000 end
-- the weekend's offer (rolled the first time it is asked for: also a world that starts in a weekend)
function Y.Offer(wk)
 local d=Y.Data()
 if not d.offer or tonumber(d.offer.wk)~=tonumber(wk) then d.offer=PD.Roll(wk,Y.Rand) end
 return d.offer
end
-- open now? {open, wk, hrs (until it opens / closes), offer (while open)}
function Y.State()
 local open,wk,hrs=PD.Now(Y.Every())
 if not Y.On() then open=false end
 return {open=open,wk=wk,hrs=hrs,offer=open and Y.Offer(wk) or nil}
end
-- what he has paid out this weekend, to everyone (a new weekend starts at 0)
function Y.Paid(wk)
 local d=Y.Data()
 if tonumber(d.paidWk)~=tonumber(wk) then d.paidWk=wk;d.paid=0 end
 return math.max(0,math.floor(tonumber(d.paid) or 0))
end
function Y.Left(wk) local cap=Y.Cap();if cap<=0 then return nil end;return math.max(0,cap-Y.Paid(wk)) end
-- what this survivor sold this weekend (shown on the page; the purse is the shared one)
function Y.Sold(a,wk)
 if tonumber(a.pawnWk)~=tonumber(wk) then a.pawnWk=wk;a.pawnSold=0 end
 return math.max(0,math.floor(tonumber(a.pawnSold) or 0))
end
-- what this survivor may still sell this weekend (own limit; nil = none)
function Y.MyLeft(a,wk) local cap=Y.MyCap();if cap<=0 then return nil end;return math.max(0,cap-Y.Sold(a,wk)) end
local function take(it)
 local ok,c=pcall(function() return it:getContainer() end);if not ok or not c then return false end
 local okR=pcall(function() c:Remove(it) end);if not okR then return false end
 if sendRemoveItemFromContainer then pcall(sendRemoveItemFromContainer,c,it) end
 return true
end
function S.ACT.Pawn(p,a,args)
 if not Y.On() then return 'BankPartOff' end
 local st=Y.State();if not st.open then return 'BankPawnClosed' end
 local pct=Y.Pct();if pct<=0 then return 'BankPartOff' end
 local sel=type(args)=='table' and type(args.sel)=='table' and args.sel or {}
 local want,order,lines={},{},0
 for _,e in ipairs(sel) do
  if type(e)=='table' and type(e.t)=='string' and PD.Price(e.t,st.offer,pct)>0 and not want[e.t] then
   local n=math.floor(tonumber(e.n) or 0);if n~=n then n=0 end
   if n>0 then lines=lines+1;if lines>PD.MAX_LINES then break end;want[e.t]=math.min(n,PD.MAX_ITEMS);order[#order+1]=e.t end
  end
 end
 if #order==0 then return 'BankPawnNothing' end
 local have={};for _,e in ipairs(PD.Carried(p,st.offer)) do have[e.t]=e end
 local left=Y.Left(st.wk)
 if left and left<=0 then return 'BankPawnLimit' end
 local mine=Y.MyLeft(a,st.wk)
 if mine and mine<=0 then return 'BankPawnLimitMine' end
 local byMe=mine~=nil and (left==nil or mine<left)   -- which limit stops this sale
 if byMe then left=mine end
 -- dearest first, so the limit takes the most valuable items (the PDA shows the same)
 table.sort(order,function(x,y) local px,py=PD.Price(x,st.offer,pct),PD.Price(y,st.offer,pct);if px~=py then return px>py end;return x<y end)
 local total,count,sold,stopped=0,0,{},false
 for _,t in ipairs(order) do
  local e=have[t];local price=PD.Price(t,st.offer,pct);local n=0
  if e and price>0 then
   for _,it in ipairs(e.items) do
    if n>=want[t] or count>=PD.MAX_ITEMS then break end
    if left and total+price>left then stopped=true;break end
    if take(it) then n=n+1;count=count+1;total=total+price end
   end
  end
  if n>0 then sold[#sold+1]={t=t,n=n,p=price} end
 end
 if count==0 then return stopped and (byMe and 'BankPawnLimitMine' or 'BankPawnLimit') or 'BankPawnNothing' end
 a.bal=(tonumber(a.bal) or 0)+total
 a.pawnSold=Y.Sold(a,st.wk)+total
 local d=Y.Data();d.paid=Y.Paid(st.wk)+total   -- the shared purse
 a.pawnAll=(tonumber(a.pawnAll) or 0)+total
 log(a,'pawn',total,count)
 return nil,{sold=sold,total=total,n=count,stopped=stopped or nil,byMe=(stopped and byMe) or nil,left=Y.Left(st.wk),mineLeft=Y.MyLeft(a,st.wk)}
end
----------------------------------------------------------------------------
-- his mails: when he opens (the wanted kinds and their prices) and when he closes
----------------------------------------------------------------------------
function Y.Mail(kind,st)
 local ok,Mail=pcall(require,'PRPGE_MailServer');if not (ok and type(Mail)=='table' and Mail.SystemMail) then return 0 end
 local n=0
 for u,a in pairs(S.Data().users or {}) do
  if type(a)=='table' and a.opened then
   local f={sys='Pawn',k=kind,fn=PD.NAME,wk=st.wk,pct=Y.Pct(),cap=Y.Cap(),me=Y.MyCap(),every=Y.Every() or nil}
   if kind=='open' and st.offer then local c={};for i,e in ipairs(st.offer.cats) do c[i]={c=e.c,r=e.r} end;f.cats=c end
   if Mail.SystemMail(u,f) then n=n+1 end
  end
 end
 return n
end
-- every ~10 s: has he opened or closed since? (nothing to do most of the time)
function Y.Watch()
 if isClient and isClient() then return end
 local d=Y.Data();local st=Y.State()
 if st.open then
  if d.state~='open' or tonumber(d.wk)~=tonumber(st.wk) then d.state='open';d.wk=st.wk;Y.Mail('open',st) end
 elseif d.state=='open' then
  d.state='closed';Y.Mail('close',st)
 end
end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() pcall(Y.Watch) end,600,'BankPawn') end end
-- the page knows whether he is open, the offer, the limit and what was sold this weekend
local snapshot=S.Snapshot
function S.Snapshot(p,...)
 local out=snapshot(p,...)
 if type(out)=='table' then
  local st=Y.State();local acc=S.Account(p)
  local cats=nil;if st.offer then cats={};for i,e in ipairs(st.offer.cats) do cats[i]={c=e.c,r=e.r} end end
  out.pawn={on=Y.On(),pct=Y.Pct(),cap=Y.Cap(),me=Y.MyCap(),sold=Y.Paid(st.wk),mine=acc and Y.Sold(acc,st.wk) or 0,open=st.open,wk=st.wk,hrs=st.hrs,cats=cats,every=Y.Every() or nil}   -- sold = the shared purse
 end
 return out
end
PRPGE_BankPawn=Y
return Y
