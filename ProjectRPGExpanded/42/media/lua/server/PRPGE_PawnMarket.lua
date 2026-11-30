-- Survivor PDA 1.0.12 (user): the MARKETPLACE of the PAWN, decided on the server (single player: the same code). Open while
-- the pawn shop is (the weekend; BankPawnEveryDay: every day). A survivor lists an item of their own (MkList {id, price}):
-- it leaves the inventory at once and waits off the map as plain data (shared/PRPGE_PawnMarketData M.Snap), at most M.MAX
-- (5) listings at a time. Anyone else can BUY it (MkBuy {id}: the price from the buyer's bank account to the seller's, the
-- item made again in the buyer's inventory) or make a COUNTER OFFER (MkOffer {id, price}: the money is held from the
-- buyer's account until it is answered; the seller gets a mail with ACCEPT / REFUSE). MkAnswer {id, oid, yes}: accepted =
-- the held money to the seller, the item to the buyer; refused = the money back and a mail to the buyer. MkWithdraw takes
-- one's own offer back (a mail to the seller), MkCancel one's own listing (the item back, every offer refunded and mailed).
-- When the weekend ends every listing goes back to its seller and every held offer is refunded (mails). Items for a
-- survivor who is away wait in queue[user] and are given the next time they are online. World ModData PRPGE_PawnMarket.
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local Y=require 'PRPGE_BankPawn'
local M=require 'PRPGE_PawnMarketData'
local D=require 'PRPGE_PlayerTradeData'
local X={}
local function user(p) local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
local function whole(v,lo,hi) v=tonumber(v);if not v or v~=v or v==math.huge or v==-math.huge then return nil end;v=math.floor(v);if v<lo or v>hi then return nil end;return v end
local function log(a,k,amount,x)
 if type(a)~='table' then return end
 a.log=type(a.log)=='table' and a.log or {}
 table.insert(a.log,1,{k=k,a=math.floor(amount),h=hours(),x=x})
 local BD=require 'PRPGE_BankData';while #a.log>(BD.LOG or 24) do table.remove(a.log) end
end
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function X.FeeBase() return num('BankPawnListFee',5,0,1000000) end
function X.FeeKg() return num('BankPawnListFeeKg',10,0,1000000) end
function X.Data()
 local d=ModData.getOrCreate('PRPGE_PawnMarket')
 if type(d.list)~='table' then d.list={} end
 if type(d.queue)~='table' then d.queue={} end
 d.next=math.max(1,math.floor(tonumber(d.next) or 1))
 return d
end
local function acc(u) local d=S.Data();local a=d.users and d.users[u];if type(a)=='table' then return a end end
local function online(u) for _,q in ipairs(S.Online()) do if user(q)==u then return q end end end
local function find(id) for i,l in ipairs(X.Data().list) do if l.id==id then return l,i end end end
local function mail(u,k,l,extra)
 local ok,Mail=pcall(require,'PRPGE_MailServer');if not (ok and type(Mail)=='table' and Mail.SystemMail) then return end
 local f={sys='PawnMarket',k=k,fn='SURVIVOR.NET',lid=l and l.id,card=l and l.d,price=l and l.price}
 for a,b in pairs(extra or {}) do f[a]=b end
 pcall(Mail.SystemMail,u,f)
end
-- an item made again for its owner: into the inventory now when they are online, else it waits for them
function X.Give(u,snap)
 local q=online(u)
 if q then
  local it=M.Restore(snap);local inv=q.getInventory and q:getInventory()
  if it and inv then
   local ok=pcall(function() inv:AddItem(it) end)
   if ok then
    if q.sendAddItemToContainer then pcall(function() q:sendAddItemToContainer(inv,it) end) elseif sendAddItemToContainer then pcall(sendAddItemToContainer,inv,it) end
    return true
   end
  end
 end
 local d=X.Data();d.queue[u]=type(d.queue[u])=='table' and d.queue[u] or {};table.insert(d.queue[u],snap)
 return false
end
function X.Deliver(q)
 local u=user(q);local d=X.Data();local list=d.queue[u];if type(list)~='table' or #list==0 then return 0 end
 d.queue[u]=nil;local n=0
 for _,s in ipairs(list) do if X.Give(u,s) then n=n+1 end end
 return n
end
-- the money held for an offer goes back to its maker
local function refund(o,l,why)
 local a=acc(o.u);if a then a.bal=(tonumber(a.bal) or 0)+o.price;log(a,'mkback',o.price,l and l.d and l.d.t) end
 if why then mail(o.u,why,l,{who=l and l.un,offer=o.price}) end
end
local function close(l,i,why)   -- every offer of a listing refunded (mailed with why), the listing gone
 for _,o in ipairs(l.o or {}) do refund(o,l,why) end
 l.o={};table.remove(X.Data().list,i)
end
local function mine(u) local n=0;for _,l in ipairs(X.Data().list) do if l.u==u then n=n+1 end end;return n end
local function open() local st=Y.State();return st.open,st.wk end
-- list an item: carried, allowed, a price; it leaves the inventory at once
function S.ACT.MkList(p,a,args)
 local isOpen,wk=open();if not isOpen then return 'BankPawnClosed' end
 local u=user(p);if mine(u)>=M.MAX then return 'MkFull' end
 local price=whole(args.price,1,M.MAX_PRICE);if not price then return 'MkBadPrice' end
 local id=tonumber(args.id);local idx=D.Index(p);local it=id and idx[id];if not it then return 'MkNoItem' end
 local pdas=0;for _,x in pairs(idx) do if D.PDA[D.Full(x)] then pdas=pdas+1 end end
 local why=M.Why(p,it,pdas);if why then return 'MkWhy_'..why end
 local snap=M.Snap(it);if not snap then return 'MkNoItem' end
 local card=M.Card(it,snap)
 -- (user: the buyer must get exactly what the listing shows) the item is made again once before it leaves: its card
 -- must be the same, value for value (condition, forge level, every stat) - else it cannot be listed
 local again=M.Restore(snap);if not again then return 'MkNoItem' end
 -- 1.0.12 (user: every item can be listed, whatever its forge level and stats): a difference left is only noted
 local same,diff=M.Same(card,M.Card(again,snap));if not same then print('[PRPGE Market] listed, a value made again differs: '..tostring(snap.t)..' '..tostring(diff)) end
 -- (user) the listing fee, by the item's weight, paid now from the account (not returned)
 local fee=M.Fee(card.w,X.FeeBase(),X.FeeKg())
 if (tonumber(a.bal) or 0)<fee then return 'MkNoFee' end
 local c=it.getContainer and it:getContainer();if not c then return 'MkNoItem' end
 local ok=pcall(function() c:Remove(it) end);if not ok then return 'MkNoItem' end
 if sendRemoveItemFromContainer then pcall(sendRemoveItemFromContainer,c,it) end
 local d=X.Data()
 if fee>0 then a.bal=a.bal-fee;log(a,'mkfee',-fee,card.t) end
 local l={id=d.next,u=u,un=S.Name(p),s=snap,d=card,price=price,at=hours(),wk=wk,o={}};d.next=d.next+1
 table.insert(d.list,l);d.wk=wk
 return nil,{id=l.id,price=price,card=card,fee=fee}
end
-- take one's own listing back
function S.ACT.MkCancel(p,a,args)
 local u=user(p);local l,i=find(tonumber(args.id));if not l or l.u~=u then return 'MkNoListing' end
 X.Give(u,l.s);close(l,i,'gone')
 return nil,{id=l.id}
end
-- buy at the listed price
function S.ACT.MkBuy(p,a,args)
 local isOpen=open();if not isOpen then return 'BankPawnClosed' end
 local u=user(p);local l,i=find(tonumber(args.id));if not l then return 'MkNoListing' end
 if l.u==u then return 'MkOwn' end
 if (tonumber(a.bal) or 0)<l.price then return 'BankNoFunds' end
 local sa=acc(l.u);if not sa then return 'MkNoListing' end
 a.bal=a.bal-l.price;sa.bal=(tonumber(sa.bal) or 0)+l.price
 log(a,'mkbuy',-l.price,l.d and l.d.t);log(sa,'mksell',l.price,l.d and l.d.t)
 X.Give(u,l.s)
 mail(l.u,'sold',l,{who=S.Name(p)})
 for x=#(l.o or {}),1,-1 do local o=l.o[x];if o.u==u then refund(o,l,nil) else refund(o,l,'lost') end end
 l.o={};table.remove(X.Data().list,i)
 return nil,{id=l.id,price=l.price,card=l.d}
end
-- a counter offer: the money held now, one offer per survivor and listing (a new one replaces the old)
function S.ACT.MkOffer(p,a,args)
 local isOpen=open();if not isOpen then return 'BankPawnClosed' end
 local u=user(p);local l=find(tonumber(args.id));if not l then return 'MkNoListing' end
 if l.u==u then return 'MkOwn' end
 local price=whole(args.price,1,M.MAX_PRICE);if not price then return 'MkBadPrice' end
 if price>=l.price then return 'MkOfferHigh' end
 l.o=type(l.o)=='table' and l.o or {}
 local old;for x,o in ipairs(l.o) do if o.u==u then old=x end end
 if not old and #l.o>=M.MAX_OFFERS then return 'MkOffersFull' end
 local back=old and l.o[old].price or 0
 if (tonumber(a.bal) or 0)+back<price then return 'BankNoFunds' end
 if old then a.bal=a.bal+back;table.remove(l.o,old) end
 a.bal=a.bal-price;log(a,'mkhold',-price,l.d and l.d.t)
 local d=X.Data();local o={oid=d.next,u=u,un=S.Name(p),price=price,at=hours()};d.next=d.next+1
 table.insert(l.o,o)
 mail(l.u,'offer',l,{who=o.un,offer=price,oid=o.oid})
 return nil,{id=l.id,oid=o.oid,price=price}
end
-- take one's own offer back
function S.ACT.MkWithdraw(p,a,args)
 local u=user(p);local l=find(tonumber(args.id));if not l then return 'MkNoListing' end
 for x,o in ipairs(l.o or {}) do
  if o.u==u then table.remove(l.o,x);refund(o,l,nil);mail(l.u,'withdrawn',l,{who=o.un,offer=o.price});return nil,{id=l.id} end
 end
 return 'MkNoOffer'
end
-- the seller answers an offer (from the page or from the offer's mail)
function S.ACT.MkAnswer(p,a,args)
 local u=user(p);local l,i=find(tonumber(args.id));if not l or l.u~=u then return 'MkNoListing' end
 local oid=tonumber(args.oid);local at
 for x,o in ipairs(l.o or {}) do if o.oid==oid then at=x end end
 if not at then return 'MkNoOffer' end
 local o=table.remove(l.o,at)
 if args.yes~=true then refund(o,l,'refused');return nil,{id=l.id,oid=oid,yes=false} end
 local isOpen=open();if not isOpen then table.insert(l.o,at,o);return 'BankPawnClosed' end
 a.bal=(tonumber(a.bal) or 0)+o.price;log(a,'mksell',o.price,l.d and l.d.t)
 local ba=acc(o.u);log(ba,'mkbuy',-o.price,l.d and l.d.t)
 X.Give(o.u,l.s)
 mail(o.u,'accepted',l,{who=l.un,offer=o.price})
 close(l,i,'lost')
 return nil,{id=l.id,oid=oid,yes=true,price=o.price}
end
-- the weekend is over: every listing back to its seller, every offer refunded
function X.Expire()
 local d=X.Data();local n=0
 for i=#d.list,1,-1 do local l=d.list[i];X.Give(l.u,l.s);mail(l.u,'expired',l,nil);close(l,i,'expiredo');n=n+1 end
 return n
end
function X.Watch()
 if isClient and isClient() then return end
 local d=X.Data();local isOpen,wk=open()
 if #d.list>0 and (not isOpen or tonumber(d.wk)~=tonumber(wk)) then X.Expire() end
 if isOpen then d.wk=wk end
 local any=false;for _ in pairs(d.queue) do any=true;break end
 if any then for _,q in ipairs(S.Online()) do X.Deliver(q) end end
end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() pcall(X.Watch) end,600,'PawnMarket') end end
-- an item waiting for this survivor is given with any bank command too
do
 local handle=S.Handle
 S.Handle=function(p,command,args,...)
  if p and type(command)=='string' and command:sub(1,2)=='Mk' then pcall(X.Deliver,p) end
  return handle(p,command,args,...)
 end
end
-- what every PDA sees: all the listings (newest first, at most M.MAX_SHOWN), the offers on one's own, one's own offers
local snapshot=S.Snapshot
function S.Snapshot(p,...)
 local out=snapshot(p,...)
 if type(out)=='table' then
  local u=user(p);local d=X.Data();local list={};local n=0
  for i=#d.list,1,-1 do
   local l=d.list[i];local e={id=l.id,s=l.un,d=l.d,p=l.price,no=#(l.o or {})}
   if l.u==u then e.mine=true;e.o={};for _,o in ipairs(l.o or {}) do e.o[#e.o+1]={oid=o.oid,un=o.un,p=o.price} end
   else for _,o in ipairs(l.o or {}) do if o.u==u then e.my=o.price;e.oid=o.oid end end end
   if e.mine or n<M.MAX_SHOWN then list[#list+1]=e;n=n+1 end
  end
  local wait=type(d.queue[u])=='table' and #d.queue[u] or 0
  out.market={list=list,max=M.MAX,wait=wait>0 and wait or nil,fb=X.FeeBase(),fk=X.FeeKg()}
 end
 return out
end
PRPGE_PawnMarket=X
return X
