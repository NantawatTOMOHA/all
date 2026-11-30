-- Survivor PDA 1.0.12 (user): live TRADES between two online survivors, decided on the server. From a contact in the
-- PDA (both in each other's book, both online, neither blocking the other) a survivor sends a trade request; it pops
-- up on the other PDA (ACCEPT / DECLINE, D.INVITE_MS). Once accepted both see the same trade: each puts items of
-- what they carry (shared/PRPGE_PlayerTradeData: never held, worn, attached, a full bag, money items or the only
-- PDA) and an amount of the money they carry; every change is sent to both at once and takes READY off for both.
-- When both are READY everything is checked once more, both see the swap for D.SWAP_MS, then it is checked again and
-- the items and the money change hands (the same item objects: condition, forge level, names kept); if anything was
-- moved, used or dropped meanwhile nothing changes hands. A trade ends when either cancels, leaves the server, dies
-- or stays idle D.IDLE_MS. Sessions live in server memory only. Single player has no one to trade with.
-- Module PRPGETrade.
if isClient and isClient() then return {} end
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local D=require 'PRPGE_PlayerTradeData'
local Cur=require 'PRPGE_Currency'
local X={MODULE='PRPGETrade',by={},invites={},seq=0,SEND_MS=120,PER_SEC=12,PRUNE_MS=1500,INVITE_GAP=3000,lastInv={},lastAct={}}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function cfg(key) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);return not ok or v~=false end
function X.Enabled() return cfg('MailEnabled') and cfg('PlayerTradeEnabled') end
local function user(p) local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
local function display(p)
 local ok,n=pcall(function() local d=p:getDescriptor();return d:getForename()..' '..d:getSurname() end)
 if ok and type(n)=='string' and n:gsub('%s','')~='' then return n end
 return user(p)
end
local function empty(t) for _ in pairs(t) do return false end;return true end   -- (Kahlua's next is not to be trusted)
local function alive(p) local ok,dead=pcall(function() return p:isDead() end);return not (ok and dead) end
function X.Online()
 local set={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then set[user(p)]=p end;return set end
 if getOnlinePlayers then
  local ok,list=pcall(getOnlinePlayers)
  if ok and list then for i=0,list:size()-1 do local o=list:get(i);local u=user(o);if u~='' then set[u]=o end end end
 end
 return set
end
local function send(p,cmd,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',X.MODULE,cmd,args) end
 elseif p and sendServerCommand then sendServerCommand(p,X.MODULE,cmd,args) end
end
X.Send=send
local function mail() local ok,M=pcall(require,'PRPGE_MailServer');return ok and type(M)=='table' and M or nil end
-- both in each other's contact book, neither blocking the other
function X.Contacts(a,b)
 local M=mail();if not M or not M.Data then return false,'TradeNoContact' end
 local d=M.Data();local ua,ub=d.users[a],d.users[b]
 if not (ua and ua.book and ua.book[b] and ub and ub.book and ub.book[a]) then return false,'TradeNoContact' end
 if (ua.blocked and ua.blocked[b]) or (ub.blocked and ub.blocked[a]) then return false,'TradeBlocked' end
 return true
end
local function look(u) local M=mail();local d=M and M.Data and M.Data();local b=d and d.users[u];return b and b.look or nil end
----------------------------------------------------------------------------
-- 1.0.12 (player report: one survivor stays home, the other loots and trades it all back from anywhere): the COURIER
-- FEE (shared/PRPGE_PlayerTradeData D.Fee). Free near each other (TradeFreeTiles: the same house / base); farther away
-- each side pays for what it sends, from its bank account (an opened one with enough) or else from its carried money.
-- The fee is shown to both live and frozen when the swap starts (s.fee).
----------------------------------------------------------------------------
local function setting(key,def,lo,hi) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);v=ok and tonumber(v) or nil;if not v or v~=v then v=def end;return math.max(lo,math.min(hi,v)) end
function X.FeeCfg() return {base=setting('TradeFeeBase',5,0,1000000),kg=setting('TradeFeeKg',10,0,1000000),pct=setting('TradeFeeMoneyPercent',5,0,100),free=setting('TradeFreeTiles',40,0,100000)} end
local function pos(p) local ok,x,y=pcall(function() return p:getX(),p:getY() end);if ok and tonumber(x) and tonumber(y) then return tonumber(x),tonumber(y) end;return nil end
function X.Dist(pa,pb) if not pa or not pb then return math.huge end;local ax,ay=pos(pa);local bx,by=pos(pb);if not (ax and bx) then return math.huge end;return math.sqrt((ax-bx)*(ax-bx)+(ay-by)*(ay-by)) end
function X.KgOf(p,o) local by=D.Index(p);local w=0;for _,id in ipairs(o.ids) do local it=by[id];if it then w=w+D.Weight(it) end end;return w end
-- {[user]={fee,kg,m}}, the distance, the settings
function X.Fees(s,on)
 on=on or X.Online();local dist=X.Dist(on[s.a],on[s.b]);local c=X.FeeCfg();local out={}
 for _,u in ipairs({s.a,s.b}) do
  local o=s.off[u];local p=on[u];local kg=(p and #o.ids>0) and X.KgOf(p,o) or 0
  local fee,m=D.Fee(#o.ids,kg,o.money,dist,c);out[u]={fee=fee,kg=math.floor(kg*100+.5)/100,m=m}
 end
 return out,dist,c
end
local function bank(p) local ok,B=pcall(require,'PRPGE_BankServer');if not ok or type(B)~='table' or not B.Account then return nil,nil end;local a=B.Account(p);if a and a.opened then return a,B end;return nil,nil end
-- where a survivor's fee comes from: 'bank' (an opened account with enough), 'cash' (carried money besides what is offered), nil
function X.FeeFrom(p,fee,money)
 if fee<=0 then return 'none' end
 if not p then return nil end
 local a=bank(p);if a and (tonumber(a.bal) or 0)>=fee then return 'bank' end
 if Cur.Value(p)>=fee+(money or 0) then return 'cash' end
 return nil
end
local function feeLog(a,amount)
 local okH,h=pcall(function() return getGameTime():getWorldAgeHours() end)
 a.log=type(a.log)=='table' and a.log or {};table.insert(a.log,1,{k='tradefee',a=-math.floor(amount),h=okH and tonumber(h) or 0})
 local okD,BD=pcall(require,'PRPGE_BankData');local n=okD and type(BD)=='table' and BD.LOG or 24;while #a.log>n do table.remove(a.log) end
end
-- takes the fee; returns how it was paid (for a refund) or nil
function X.TakeFee(p,fee,money)
 local from=X.FeeFrom(p,fee,money);if not from then return nil end
 if from=='bank' then local a,B=bank(p);a.bal=math.floor(a.bal-fee);feeLog(a,fee);if B.Sync then pcall(B.Sync,p) end
 elseif from=='cash' then if not Cur.Charge(p,fee) then return nil end end
 return from
end
function X.GiveFee(p,fee,from)
 if not p or fee<=0 or not from or from=='none' then return end
 if from=='bank' then local a,B=bank(p);if a then a.bal=math.floor((tonumber(a.bal) or 0)+fee);feeLog(a,-fee);if B.Sync then pcall(B.Sync,p) end end
 else Cur.Pay(p,fee) end
end
local function feeView(s,u)
 local f,dist,c=X.Fees(s);local o=s.a==u and s.b or s.a
 local mine,their=(s.fee and s.fee[u]) or f[u],(s.fee and s.fee[o]) or f[o]
 return {mine=mine.fee,kg=mine.kg,m=mine.m,their=their.fee,d=dist~=math.huge and math.floor(dist) or nil,free=c.free,b=c.base,kc=c.kg,p=c.pct}
end
X.FeeView=feeView
----------------------------------------------------------------------------
-- What each survivor sees.
----------------------------------------------------------------------------
local function side(s,u) local o=s.off[u];return {it=o.desc,m=o.money,r=s.ready[u]==true} end
function X.View(s,u)
 local o=s.a==u and s.b or s.a;local t=ms()
 return {id=s.id,other={u=o,n=s.n[o]},mine=side(s,u),theirs=side(s,o),st=s.state,left=s.state=='swap' and math.max(0,s.swapAt-t) or nil,
  swap=D.SWAP_MS,max=D.MAX_ITEMS,rev=s.rev,fee=feeView(s,u)}
end
local function push(s,force)
 local t=ms();if not force and t-(s.sentAt or 0)<X.SEND_MS then s.dirty=true;return end
 s.sentAt=t;s.dirty=false
 local on=X.Online()
 for _,u in ipairs({s.a,s.b}) do if on[u] then send(on[u],'State',X.View(s,u)) end end
end
local function changed(s,keepReady)
 s.rev=s.rev+1;s.at=ms()
 if not keepReady then s.ready[s.a]=nil;s.ready[s.b]=nil end
 push(s)
end
function X.Close(s,why,by)
 if not s or s.closed then return end
 s.closed=true;X.by[s.a]=nil;X.by[s.b]=nil;X.lastAct[s.a]=nil;X.lastAct[s.b]=nil
 local on=X.Online()
 for _,u in ipairs({s.a,s.b}) do if on[u] then send(on[u],'Closed',{id=s.id,why=why,by=by and s.n[by] or nil,mine=by==u or nil}) end end
end
----------------------------------------------------------------------------
-- Requests.
----------------------------------------------------------------------------
function X.Invite(p,a)
 local me=user(p);local to=type(a.u)=='string' and a.u or ''
 if single() then return 'TradeSolo' end
 if to=='' or me=='' then return 'TradeFailed' end
 if to==me then return 'TradeSelf' end
 local ok,why=X.Contacts(me,to);if not ok then return why end
 local on=X.Online();local o=on[to];if not o or not alive(o) then return 'TradeOffline' end
 if X.by[me] then return 'TradeBusy' end
 if X.by[to] then return 'TradeTheyBusy' end
 local t=ms();if X.lastInv[me] and t-X.lastInv[me]<X.INVITE_GAP then return 'TradeTooFast' end
 X.lastInv[me]=t
 -- they asked you first: this is a yes
 local mine=X.invites[me];if mine and mine[to] and t-mine[to].at<D.INVITE_MS then return X.Answer(p,{u=to,accept=true}) end
 X.invites[to]=X.invites[to] or {}
 X.invites[to][me]={at=t,n=display(p)}
 send(o,'Invite',{u=me,n=display(p),look=look(me),ttl=D.INVITE_MS})
 send(p,'Invited',{u=to,n=display(o),ttl=D.INVITE_MS})
 return 'TradeInvited'
end
function X.Unvite(p,a)
 local me=user(p);local to=type(a.u)=='string' and a.u or ''
 local l=X.invites[to];if l and l[me] then l[me]=nil;local o=X.Online()[to];if o then send(o,'Uninvite',{u=me}) end end
 return 'TradeUninvited'
end
function X.Answer(p,a)
 local me=user(p);local from=type(a.u)=='string' and a.u or ''
 local l=X.invites[me];local inv=l and l[from];if l then l[from]=nil end
 if not inv or ms()-inv.at>=D.INVITE_MS then return 'TradeNoInvite' end
 local on=X.Online();local o=on[from]
 if a.accept~=true then if o then send(o,'Declined',{u=me,n=display(p)}) end;return 'TradeDeclined' end
 if not o or not alive(o) then return 'TradeOffline' end
 if not alive(p) then return 'TradeFailed' end
 local ok,why=X.Contacts(me,from);if not ok then return why end
 if X.by[me] then return 'TradeBusy' end
 if X.by[from] then return 'TradeTheyBusy' end
 X.seq=X.seq+1
 local s={id=X.seq,a=from,b=me,n={[from]=display(o),[me]=display(p)},off={[from]={ids={},desc={},money=0},[me]={ids={},desc={},money=0}},
  ready={},state='open',rev=1,at=ms()}
 X.by[from]=s;X.by[me]=s
 -- other requests between the two are answered by this trade
 if X.invites[from] then X.invites[from][me]=nil end
 for _,u in ipairs({s.a,s.b}) do send(on[u],'Open',X.View(s,u)) end
 s.sentAt=ms()
 return 'TradeOpened'
end
----------------------------------------------------------------------------
-- The offer.
----------------------------------------------------------------------------
local function mineOf(p) local me=user(p);local s=X.by[me];if not s or s.closed then return nil,'TradeNone' end;return s,nil,me end
local function rate(me)
 local t=ms();local r=X.lastAct[me]
 if type(r)~='table' or t-r.t>=1000 or t<r.t then r={t=t,n=0};X.lastAct[me]=r end
 r.n=r.n+1;return r.n<=X.PER_SEC
end
X.Rate=rate
-- the PDAs already in an offer (a survivor never gives away the last one)
local function pdasIn(o) local n=0;for _,d in ipairs(o.desc) do if D.PDA[tostring(d.t)] then n=n+1 end end;return n end
local function descOf(o,id) for _,d in ipairs(o.desc) do if d.id==id then return d end end;return nil end
local function has(o,id) for _,x in ipairs(o.ids) do if x==id then return true end end;return false end
function X.Put(p,a)
 local s,err,me=mineOf(p);if not s then return err end
 if s.state~='open' then return 'TradeLocked' end
 if not rate(me) then return 'TradeTooFast' end
 local o=s.off[me];local by,pdas=D.Index(p);local added,why=0,nil
 if type(a.ids)=='table' then
  for i=1,math.min(#a.ids,D.MAX_ITEMS) do
   local id=tonumber(a.ids[i])
   if #o.ids>=D.MAX_ITEMS then why='TradeFull';break end
   local it=id and by[id]
   if it and not has(o,id) then
    local w=D.Why(p,it,pdas-pdasIn(o))
    if w then why='TradeCant_'..w else o.ids[#o.ids+1]=id;o.desc[#o.desc+1]=D.Desc(it);added=added+1 end
   elseif not it then why='TradeGone' end
  end
 end
 if added>0 then changed(s) end
 if added==0 then return why or 'TradeFailed' end
 return why or 'TradePut'
end
local function drop(o,id)
 for i,x in ipairs(o.ids) do if x==id then table.remove(o.ids,i);break end end
 for i,d in ipairs(o.desc) do if d.id==id then table.remove(o.desc,i);break end end
end
function X.Take(p,a)
 local s,err,me=mineOf(p);if not s then return err end
 if s.state~='open' then return 'TradeLocked' end
 if not rate(me) then return 'TradeTooFast' end
 local o=s.off[me];local n=0
 if type(a.ids)=='table' then for i=1,math.min(#a.ids,D.MAX_ITEMS) do local id=tonumber(a.ids[i]);if id and has(o,id) then drop(o,id);n=n+1 end end end
 if n>0 then changed(s) end
 return 'TradeTaken'
end
function X.Money(p,a)
 local s,err,me=mineOf(p);if not s then return err end
 if s.state~='open' then return 'TradeLocked' end
 if not rate(me) then return 'TradeTooFast' end
 local o=s.off[me];local want=D.Money(a.n);local have=Cur.Value(p)
 local code='TradeMoney';if want>have then want=have;code='TradeNoMoney' end
 if want~=o.money then o.money=want;changed(s) end
 return code
end
-- everything in the offer still carried and allowed, the money still there (nil = fine)
function X.Check(s,on)
 for _,u in ipairs({s.a,s.b}) do
  local p=on[u];if not p or not alive(p) then return 'TradeOffline',u end
  local by,pdas=D.Index(p);local o=s.off[u]
  local np=0
  for _,id in ipairs(o.ids) do
   local it=by[id];if not it or D.Why(p,it,pdas) then return 'TradeChanged',u end
   local d=descOf(o,id);if not d or D.Key(D.Desc(it))~=D.Key(d) then return 'TradeChanged',u end
   if D.PDA[D.Full(it) or ''] then np=np+1 end
  end
  if np>0 and np>=pdas then return 'TradeChanged',u end
  if o.money>0 and Cur.Value(p)<o.money then return 'TradeNoMoney',u end
 end
 -- the courier fee (the frozen one during the swap)
 local fees=s.fee or X.Fees(s,on)
 for _,u in ipairs({s.a,s.b}) do local f=fees[u];if f and f.fee>0 and not X.FeeFrom(on[u],f.fee,s.off[u].money) then return 'TradeNoFee',u end end
 return nil
end
function X.Ready(p,a)
 local s,err,me=mineOf(p);if not s then return err end
 if s.state~='open' then return 'TradeLocked' end
 if not rate(me) then return 'TradeTooFast' end
 local on_=a.on~=false
 if not on_ then if s.ready[me] then s.ready[me]=nil;changed(s,true) end;return 'TradeUnready' end
 -- READY counts only for the offer the survivor saw (a change arriving first must not be accepted unseen)
 if a.rev~=nil and tonumber(a.rev)~=s.rev then push(s,true);return 'TradeChanged' end
 local A,B=s.off[s.a],s.off[s.b]
 if #A.ids==0 and #B.ids==0 and A.money==0 and B.money==0 then return 'TradeEmpty' end
 s.ready[me]=true
 if s.ready[s.a] and s.ready[s.b] then
  local why=X.Check(s,X.Online())
  if why then s.ready[s.a]=nil;s.ready[s.b]=nil;X.Prune(s);s.rev=s.rev+1;s.at=ms();push(s,true);return why end
  s.state='swap';s.swapAt=ms()+D.SWAP_MS;s.fee=X.Fees(s)   -- the fee each pays, as both saw it
 end
 s.rev=s.rev+1;s.at=ms();push(s,true)
 return 'TradeReady'
end
function X.Cancel(p)
 local s,err,me=mineOf(p);if not s then return err end
 if s.settling then return 'TradeLocked' end
 X.Close(s,'cancel',me);return 'TradeCancelled'
end
-- items that left a survivor's hands meanwhile leave the offer (READY off for both)
function X.Prune(s)
 local on=X.Online();local out=false
 for _,u in ipairs({s.a,s.b}) do
  local p=on[u]
  if p then
   local by,pdas=D.Index(p);local o=s.off[u]
   local np=0
   for i=#o.ids,1,-1 do
    local id=o.ids[i];local it=by[id]
    if not it or D.Why(p,it,pdas) then drop(o,id);out=true
    else
     local d=descOf(o,id);local nd=D.Desc(it)
     if not d or D.Key(nd)~=D.Key(d) then for k,x in ipairs(o.desc) do if x.id==id then o.desc[k]=nd end end;out=true end
     if D.PDA[D.Full(it) or ''] then np=np+1;if np>=pdas then drop(o,id);out=true end end
    end
   end
   if o.money>0 then local have=Cur.Value(p);if have<o.money then o.money=have;out=true end end
  end
 end
 s.prunedAt=ms()
 return out
end
----------------------------------------------------------------------------
-- The swap.
----------------------------------------------------------------------------
local function take(it)
 local c=it:getContainer();if not c then return false end
 c:Remove(it);if sendRemoveItemFromContainer then pcall(sendRemoveItemFromContainer,c,it) end
 return true
end
local function give(p,it)
 local inv=p:getInventory();local ok,got=pcall(function() return inv:AddItem(it) end)
 if ok and got then if sendAddItemToContainer then pcall(sendAddItemToContainer,inv,got) end;return true end
 return false
end
-- nothing changes hands: back to the offers, READY off, both told why
local function fail(s,on,why,who)
 s.state='open';s.swapAt=nil;s.fee=nil;s.ready[s.a]=nil;s.ready[s.b]=nil;X.Prune(s);s.rev=s.rev+1;s.at=ms();push(s,true)
 for _,u in ipairs({s.a,s.b}) do if on[u] then send(on[u],'Failed',{id=s.id,code=why,who=who and s.n[who] or nil,mine=who==u or nil}) end end
 return false
end
-- the item goes back to its owner (or at the owner's feet when the inventory refuses it)
local function back(p,it)
 if p and give(p,it) then return true end
 local ok=pcall(function() p:getCurrentSquare():AddWorldInventoryItem(it,0.5,0.5,0) end);return ok
end
function X.Move(s,on)
 local pa,pb=on[s.a],on[s.b];local A,B=s.off[s.a],s.off[s.b]
 -- the courier fees first (each side for what it sends): one that cannot be paid stops everything
 local fees=s.fee or X.Fees(s,on);local fa,fb=(fees[s.a] or {}).fee or 0,(fees[s.b] or {}).fee or 0
 local pfa=X.TakeFee(pa,fa,A.money);if not pfa then return fail(s,on,'TradeNoFee',s.a) end
 local pfb=X.TakeFee(pb,fb,B.money);if not pfb then X.GiveFee(pa,fa,pfa);return fail(s,on,'TradeNoFee',s.b) end
 local function refund() X.GiveFee(pa,fa,pfa);X.GiveFee(pb,fb,pfb) end
 -- the money first: one that cannot be taken stops everything (the other gets theirs back)
 if A.money>0 and not Cur.Charge(pa,A.money) then refund();return fail(s,on,'TradeNoMoney',s.a) end
 if B.money>0 and not Cur.Charge(pb,B.money) then if A.money>0 then Cur.Pay(pa,A.money) end;refund();return fail(s,on,'TradeNoMoney',s.b) end
 local ia,ib=D.Index(pa),D.Index(pb);local ga,gb={},{}
 for _,id in ipairs(A.ids) do local it=ia[id];if it and take(it) then ga[#ga+1]=it end end
 for _,id in ipairs(B.ids) do local it=ib[id];if it and take(it) then gb[#gb+1]=it end end
 if #ga~=#A.ids or #gb~=#B.ids then
  -- one item could not be taken: everything goes back, nothing changes hands
  for _,it in ipairs(ga) do back(pa,it) end;for _,it in ipairs(gb) do back(pb,it) end
  if A.money>0 then Cur.Pay(pa,A.money) end;if B.money>0 then Cur.Pay(pb,B.money) end;refund()
  return fail(s,on,'TradeChanged',#ga~=#A.ids and s.a or s.b)
 end
 for _,it in ipairs(ga) do if not give(pb,it) then back(pa,it) end end
 for _,it in ipairs(gb) do if not give(pa,it) then back(pb,it) end end
 if A.money>0 then Cur.Pay(pb,A.money) end
 if B.money>0 then Cur.Pay(pa,B.money) end
 print('[PRPGE Trade] '..s.a..' gave '..#ga..' items $'..A.money..' (fee $'..fa..') / '..s.b..' gave '..#gb..' items $'..B.money..' (fee $'..fb..')')
 s.closed=true;X.by[s.a]=nil;X.by[s.b]=nil;X.lastAct[s.a]=nil;X.lastAct[s.b]=nil
 send(pa,'Done',{id=s.id,got=B.desc,gotM=B.money,gave=A.desc,gaveM=A.money,n=s.n[s.b],fee=fa})
 send(pb,'Done',{id=s.id,got=A.desc,gotM=A.money,gave=B.desc,gaveM=B.money,n=s.n[s.a],fee=fb})
 return true
end
function X.Settle(s)
 if s.closed or s.settling then return end
 local on=X.Online();local why,who=X.Check(s,on)
 if why then return fail(s,on,why,who) end
 -- one go only: an error halfway closes the trade instead of trying (and charging) again on the next tick
 s.settling=true
 local ok,res=pcall(X.Move,s,on)
 s.settling=nil
 if not ok then print('[PRPGE Trade] swap error: '..tostring(res));X.Close(s,'error');return false end
 return res
end
function X.Sync(p)
 local me=user(p);local s=X.by[me]
 if s and not s.closed then send(p,'State',X.View(s,me)) else send(p,'State',{none=true}) end
 local l=X.invites[me];local t=ms()
 for u,v in pairs(l or {}) do if t-v.at<D.INVITE_MS then send(p,'Invite',{u=u,n=v.n,look=look(u),ttl=D.INVITE_MS-(t-v.at)}) end end
 return nil
end
----------------------------------------------------------------------------
-- Server tick: swaps, leavers, idle trades, late sends, old requests.
----------------------------------------------------------------------------
function X.Tick()
 if isClient and isClient() then return end
 if empty(X.by) and empty(X.invites) then return end
 local t=ms();local on=nil;local seen,list={},{}
 for _,s in pairs(X.by) do if s and not seen[s] then seen[s]=true;list[#list+1]=s end end   -- a copy: closing a trade changes X.by
 for _,s in ipairs(list) do
  if not s.closed then
   on=on or X.Online()
   local pa,pb=on[s.a],on[s.b]
   if not pa or not pb or not alive(pa) or not alive(pb) then X.Close(s,'gone',(not pa or not alive(pa)) and s.a or s.b)
   elseif s.state=='swap' then if t>=s.swapAt then X.Settle(s) end
   elseif t-s.at>=D.IDLE_MS then X.Close(s,'idle')
   else
    if t-(s.prunedAt or 0)>=X.PRUNE_MS and X.Prune(s) then changed(s) end
    -- the fee follows the distance (they walk): sent again when it changes, checked every 2 s
    if t-(s.feeAt or 0)>=2000 then s.feeAt=t;local f=X.Fees(s,on);local k=tostring(f[s.a].fee)..':'..tostring(f[s.b].fee);if s.feeKey and k~=s.feeKey then s.dirty=true end;s.feeKey=k end
    if s.dirty then push(s) end
   end
  end
 end
 local old={}
 for to,l in pairs(X.invites) do
  local gone={};for u,v in pairs(l) do if t-v.at>=D.INVITE_MS then gone[#gone+1]=u end end
  for _,u in ipairs(gone) do l[u]=nil end
  if empty(l) then old[#old+1]=to end
 end
 for _,to in ipairs(old) do X.invites[to]=nil end
end
local OK={TradeInvited=true,TradeUninvited=true,TradeOpened=true,TradeDeclined=true,TradePut=true,TradeTaken=true,TradeMoney=true,TradeReady=true,TradeUnready=true,TradeCancelled=true}
X.HANDLERS={Invite=X.Invite,Unvite=X.Unvite,Answer=X.Answer,Put=X.Put,Take=X.Take,Money=X.Money,Ready=X.Ready,Cancel=X.Cancel,Sync=X.Sync}
function X.Handle(p,command,args)
 local h=X.HANDLERS[command];if not h or not p then return false end
 if not X.Enabled() then send(p,'Result',{ok=false,code='TradeDisabled',op=command});return false end
 local ok,code=pcall(h,p,type(args)=='table' and args or {})
 if not ok then print('[PRPGE Trade] '..tostring(command)..': '..tostring(code));code='TradeFailed' end
 if code then send(p,'Result',{ok=OK[code]==true,code=code,op=command}) end
 return ok
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==X.MODULE then X.Handle(p,command,args) end end)
end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(X.Tick,10,'PlayerTrade') end end
PRPGE_SP_Trade=function(p,command,args) if not single() then return false end;return X.Handle(p,command,args) end
PRPGE_PlayerTradeServer=X
return X
