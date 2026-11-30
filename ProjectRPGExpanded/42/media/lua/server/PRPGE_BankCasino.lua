-- Survivor PDA 1.0.11: the SURVIVOR CASINO games of the bank, decided on the server (single player: the same code on the
-- player's game). Added to PRPGE_BankServer's commands (S.ACT) and to what the bank page gets (S.Snapshot):
--  * Wheel    - WHEEL OF FORTUNE: the price (BankWheelPrice, 0 = off) from the account, then a wait of BankWheelCooldown REAL minutes (60
--               by default, 0 = no wait) on the real clock, the slot rolled by its chance (shared/PRPGE_CasinoData), the prize paid at once;
--  * BJDeal / BJAct - BLACKJACK: a bet between BankBJMin and BankBJMax (0 = off), the shoe and every card drawn here,
--               the dealer's hole card hidden from the PDA until the dealer plays, real table rules (CasinoData.BJ).
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local D=require 'PRPGE_CasinoData'
local BD=require 'PRPGE_BankData'
local X={}
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function X.WheelPrice() return math.floor(num('BankWheelPrice',300,0,1000000)) end
function X.WheelSkipPrice() return math.floor(num('BankWheelSkipPrice',100,0,1000000)) end   -- pay to skip the wait (0 = no skip)
function X.WheelCooldown() return num('BankWheelCooldown',60,0,10080) end   -- real minutes (user: one real hour by default)
local function realSec() local ok,ms=pcall(getTimestampMs);return (ok and tonumber(ms) or 0)/1000 end
function X.BJMin() return math.floor(num('BankBJMin',10,1,1000000)) end
function X.BJMax() return math.floor(num('BankBJMax',500,0,1000000)) end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
local function rand(n) return S.Rand(n) end
local function log(a,k,amount,x)
 a.log=type(a.log)=='table' and a.log or {}
 table.insert(a.log,1,{k=k,a=math.floor(amount),h=hours(),x=x})
 while #a.log>BD.LOG do table.remove(a.log) end
end
X.Log=log
----------------------------------------------------------------------------
-- WHEEL OF FORTUNE
----------------------------------------------------------------------------
-- real seconds left before the next spin (the time of the last spin is a.wheelRt, real seconds)
function X.WheelLeft(a)
 local cd=X.WheelCooldown()*60;local at=tonumber(a.wheelRt);if cd<=0 or not at then return 0 end
 return math.max(0,math.min(cd,at+cd-realSec()))
end
-- a box into the inventory (the bank's own box delivery)
function X.GiveBox(p,tier)
 local inv=p.getInventory and p:getInventory();local t=D.BOX_ITEM[tier];if not (inv and t) then return false end
 local ok,item=pcall(function() return inv:AddItem(t) end);if not ok or not item then return false end
 if p.sendAddItemToContainer then pcall(function() p:sendAddItemToContainer(inv,item) end)
 elseif sendAddItemToContainer then pcall(sendAddItemToContainer,inv,item) end
 return true
end
-- 1.0.12: Zombie Blood into the inventory (n of them)
function X.GiveItems(p,t,n)
 local inv=p.getInventory and p:getInventory();if not (inv and t) then return false end
 n=math.max(1,math.min(1000,math.floor(tonumber(n) or 1)))
 local ok,list=pcall(function() return inv:AddItems(t,n) end)   -- all of them, one packet
 if not ok or not list or list:size()<1 then return false end
 if sendAddItemsToContainer and isMultiplayer and isMultiplayer() then pcall(sendAddItemsToContainer,inv,list) end
 return true
end
function X.GiveSP(p,n)
 local okS,State=pcall(require,'RPG_Server_State');local okC,Commands=pcall(require,'RPG_Server_Commands')
 if not (okS and State and State.Ensure) then return false end
 local ok,st=pcall(State.Ensure,p);if not (ok and st) then return false end
 st.skillPoints=(tonumber(st.skillPoints) or 0)+n
 if okC and Commands and Commands.SyncPlayer then pcall(Commands.SyncPlayer,p) end
 return true
end
-- skip the wait for BankWheelSkipPrice (the spin is paid after, as always)
function S.ACT.WheelSkip(p,a,args)
 if X.WheelPrice()<=0 then return 'BankWheelOff' end
 local cost=X.WheelSkipPrice();if cost<=0 then return 'BankWheelNoSkip' end
 if X.WheelLeft(a)<=0 then return nil,{skip=0} end
 if a.bal<cost then return 'BankNoFunds' end
 a.bal=a.bal-cost;a.wheelRt=nil;log(a,'wheel',-cost,'skip')
 return nil,{skip=cost}
end
-- a SURVIVOR.NET mail when the wheel can be spun again (the survivor's own switch on the wheel page, OFF by default)
function S.ACT.WheelMail(p,a,args)
 a.wheelMail=(type(args)=='table' and args.on==true) or nil
 return nil,{on=a.wheelMail==true}
end
function X.WatchWheel()
 local price=X.WheelPrice();if price<=0 or X.WheelCooldown()<=0 then return end
 for u,a in pairs(S.Data().users) do
  if type(a)=='table' and a.wheelMail and a.wheelRt and a.wheelMailed~=a.wheelRt and X.WheelLeft(a)<=0 then
   a.wheelMailed=a.wheelRt;S.Mail(u,{k='wheel',money=price})
  end
 end
end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() if S.PartOn('wheel') then pcall(X.WatchWheel) end end,600,'BankWheelMail') end end   -- about every 10 s
-- the Mystery Box won on the wheel, like a box of the shop but already paid: to the inventory, opened at once (it goes to
-- the inventory, the PDA opens it with the box reveal) or a gift by mail to a survivor online
local function clean(s,n) s=tostring(s or ''):gsub('[%c]',' ');if #s>n then s=s:sub(1,n) end;return s end
function S.ACT.WheelClaim(p,a,args)
 local wb=a.wheelBox;local item=type(wb)=='table' and D.BOX_ITEM[wb.t]
 if not item then a.wheelBox=nil;return 'BankWheelNoBox' end
 local mode=args.mode=='gift' and 'gift' or args.mode=='open' and 'open' or 'deliver'
 local me=p.getUsername and tostring(p:getUsername() or '') or ''
 if mode=='gift' then
  local to=tostring(args.to or '');if to=='' or to==me then return 'BankGiftNoOne' end
  local found=false;for _,q in ipairs(S.Online and S.Online() or {}) do if q.getUsername and tostring(q:getUsername())==to then found=true end end
  if not found then return 'BankGiftNoOne' end
  local ok,Mail=pcall(require,'PRPGE_MailServer');if not (ok and type(Mail)=='table' and Mail.SystemMail) then return 'BankGiftOff' end
  local m=Mail.SystemMail(to,{k='gift',sys='Bank',gift={{t=item,n=1}},note=clean(args.note,200),fn=S.Name and S.Name(p) or me,by=me,bt=wb.t})
  if not m then return 'BankGiftOff' end
  a.wheelBox=nil;return nil,{mode=mode,item=item,tier=wb.t,to=to}
 end
 if not X.GiveBox(p,wb.t) then return 'BankFailed' end
 a.wheelBox=nil;return nil,{mode=mode,item=item,tier=wb.t}
end
-- 1.0.12 (user): every casino game feeds the ONE jackpot of the server: a wheel spin and a blackjack hand dealt add $1
-- each (user: one play, +1; the slot machine keeps its own share of the bet); the slot machine and the wheel's
-- JACKPOT slot win it (no jackpot share set for the server = nothing added)
function X.Feed(stake)
 local cut=S.JackpotCut();stake=tonumber(stake) or 0;if cut<=0 or stake<=0 then return 0 end
 local BDj=require 'PRPGE_BankData';local d=S.Data();local add=1   -- one play, +1
 d.slots.jp=math.min(BDj.JACKPOT_MAX,(tonumber(d.slots.jp) or S.JackpotSeed())+add);S.jpDirty=true
 return add
end
function S.ACT.Wheel(p,a,args)
 local price=X.WheelPrice();if price<=0 then return 'BankWheelOff' end
 if X.WheelLeft(a)>0 then return 'BankWheelWait' end
 if type(a.wheelBox)=='table' then return 'BankWheelClaim' end   -- the Mystery Box won last time still waits for its choice
 if a.bal<price then return 'BankNoFunds' end
 local i=D.WheelPick(rand(D.WHEEL_TOTAL));local s=D.WHEEL[i]
 a.bal=a.bal-price;a.wheelRt=realSec()
 X.Feed(price)   -- 1.0.12: the spin feeds the jackpot
 local won=0
 if s.k=='money' and s.jp then   -- 1.0.12: the JACKPOT slot pays the whole jackpot of the server, which starts again
  local d=S.Data();won=math.floor(tonumber(d.slots.jp) or 0);a.bal=a.bal+won;d.slots.jp=S.JackpotSeed();S.jpDirty=true;S.Winner(p,won)
 elseif s.k=='money' then won=s.v;a.bal=a.bal+s.v
 elseif s.k=='box' then a.wheelBox={t=s.t,at=hours()}   -- user: a box won asks where it goes (WheelClaim: inventory, open now, a gift)
 elseif s.k=='sp' then if not X.GiveSP(p,s.v or 1) then a.bal=a.bal+price;a.wheelRt=nil;return 'BankFailed' end
 elseif s.k=='blood' then if not X.GiveItems(p,D.BLOOD_ITEM,s.v or 1) then a.bal=a.bal+price;a.wheelRt=nil;return 'BankFailed' end   -- 1.0.12
 elseif s.k=='soul' then if not X.GiveItems(p,D.SOUL_ITEM,s.v or 1) then a.bal=a.bal+price;a.wheelRt=nil;return 'BankFailed' end   -- 1.0.12: Evil Souls
 elseif s.k=='marrow' or s.k=='bile' then if not X.GiveItems(p,s.k=='marrow' and D.MARROW_ITEM or D.BILE_ITEM,s.v or 1) then a.bal=a.bal+price;a.wheelRt=nil;return 'BankFailed' end end   -- 1.0.12: the clothing forge
 log(a,'wheel',won-price,s.k=='box' and s.t or (s.k=='sp' and 'SP') or (s.k=='blood' and 'Blood') or (s.k=='soul' and 'Soul') or (s.k=='marrow' and 'Marrow') or (s.k=='bile' and 'Bile') or nil)
 return nil,{i=i,k=s.k,v=s.v,t=s.t,price=price,jp=s.jp and won or nil}
end
----------------------------------------------------------------------------
-- BLACKJACK
----------------------------------------------------------------------------
function X.Shoe(a)
 local s={};for _=1,D.BJ.DECKS do for c=1,52 do s[#s+1]=c end end
 for i=#s,2,-1 do local j=1+rand(i);s[i],s[j]=s[j],s[i] end
 a.bjShoe=s;a.bjPos=1
end
function X.Draw(a)
 if type(a.bjShoe)~='table' or #a.bjShoe==0 or (tonumber(a.bjPos) or 1)>#a.bjShoe*D.BJ.CUT then X.Shoe(a) end
 local c=a.bjShoe[a.bjPos];a.bjPos=a.bjPos+1;return c
end
-- the dealer plays: draws to 17, and draws on a soft 17
function X.DealerPlay(a,g)
 while true do local t,soft=D.Total(g.dealer);if t<17 or (t==17 and soft) then g.dealer[#g.dealer+1]=X.Draw(a) else break end end
end
-- every hand against the dealer: what comes back to the account
function X.Settle(a,g)
 local dt=D.Total(g.dealer);local back=0
 for _,h in ipairs(g.hands) do
  local pt=D.Total(h.c)
  if pt>21 then h.res='bust'
  elseif dt>21 or pt>dt then h.res='win';h.pay=h.bet*2
  elseif pt==dt then h.res='push';h.pay=h.bet
  else h.res='lose' end
  back=back+(h.pay or 0)
 end
 return back
end
function X.Finish(a,g,back)
 g.phase='over';a.bal=a.bal+back
 local staked=0;for _,h in ipairs(g.hands) do staked=staked+h.bet end
 g.net=back-staked;log(a,'bj',g.net)
end
-- the next hand still to play, or the dealer's turn
function X.Advance(a,g)
 for i,h in ipairs(g.hands) do if not h.done then g.cur=i;return end end
 local live=false;for _,h in ipairs(g.hands) do if D.Total(h.c)<=21 then live=true end end
 if live then X.DealerPlay(a,g) end
 X.Finish(a,g,X.Settle(a,g))
end
function S.ACT.BJDeal(p,a,args)
 local max=X.BJMax();if max<=0 then return 'BankBJOff' end
 local g=a.bj;if type(g)=='table' and g.phase=='play' then return 'BankBJBusy' end
 local bet=math.floor(tonumber(args.bet) or 0);if bet<X.BJMin() or bet>max then return 'BankBadAmount' end
 if a.bal<bet then return 'BankNoFunds' end
 a.bal=a.bal-bet
 X.Feed(bet)   -- 1.0.12: a hand dealt feeds the jackpot
 g={phase='play',bet=bet,hands={{c={},bet=bet}},dealer={},cur=1,seq=(type(a.bj)=='table' and tonumber(a.bj.seq) or 0)+1}
 a.bj=g
 local h=g.hands[1];h.c[1]=X.Draw(a);g.dealer[1]=X.Draw(a);h.c[2]=X.Draw(a);g.dealer[2]=X.Draw(a)
 local pbj=D.Natural(h.c);local up=D.Value(g.dealer[1])
 local dbj=(up==10 or up==11) and D.Natural(g.dealer)   -- the dealer peeks
 if pbj or dbj then
  h.done=true
  if pbj and dbj then h.res='push';h.pay=bet
  elseif pbj then h.res='bj';h.pay=bet+math.floor(bet*D.BJ.BJ_NUM/D.BJ.BJ_DEN)
  else h.res='lose' end
  if dbj then g.dbj=true end
  X.Finish(a,g,h.pay or 0)
 end
 return nil,X.View(a)
end
function S.ACT.BJAct(p,a,args)
 local g=a.bj;if type(g)~='table' or g.phase~='play' then return 'BankBJNone' end
 local h=g.hands[g.cur];if not h or h.done then X.Advance(a,g);return nil,X.View(a) end
 local act=tostring(args.act or '')
 if act=='hit' then
  h.c[#h.c+1]=X.Draw(a);local t=D.Total(h.c);if t>=21 then h.done=true end
 elseif act=='stand' then h.done=true
 elseif act=='double' then
  if #h.c~=2 or h.aces then return 'BankBJNo' end
  if a.bal<h.bet then return 'BankNoFunds' end
  a.bal=a.bal-h.bet;h.bet=h.bet*2;h.dbl=true;h.c[3]=X.Draw(a);h.done=true
 elseif act=='split' then
  if #g.hands~=1 or #h.c~=2 or D.Rank(h.c[1])~=D.Rank(h.c[2]) then return 'BankBJNo' end
  if a.bal<h.bet then return 'BankNoFunds' end
  a.bal=a.bal-h.bet
  local aces=D.Rank(h.c[1])==1
  local h2={c={h.c[2],X.Draw(a)},bet=h.bet,split=true,aces=aces}
  h.c={h.c[1],X.Draw(a)};h.split=true;h.aces=aces;g.hands[2]=h2
  if aces then h.done=true;h2.done=true end   -- split aces: one card each
 else return 'BankBJNo' end
 if h.done or g.hands[g.cur].done then X.Advance(a,g) end
 return nil,X.View(a)
end
-- what the PDA may see: the hole card is 0 (face down) while the hand is played
function X.View(a)
 local g=a.bj;if type(g)~='table' then return {phase='none'} end
 local v={phase=g.phase,cur=g.cur,seq=g.seq,net=g.net,dbj=g.dbj,hands={},dealer={}}
 for i,c in ipairs(g.dealer or {}) do v.dealer[i]=(g.phase=='play' and i==2) and 0 or c end
 for i,h in ipairs(g.hands or {}) do v.hands[i]={c=h.c,bet=h.bet,done=h.done,dbl=h.dbl,split=h.split,aces=h.aces,res=h.res,pay=h.pay} end
 return v
end
----------------------------------------------------------------------------
-- What the bank page gets
----------------------------------------------------------------------------
local snap=S.Snapshot
S.Snapshot=function(p,...)
 local out=snap(p,...)
 local a=S.Account(p)
 if type(out)=='table' and a then
  out.casino={wheel={price=X.WheelPrice(),cd=X.WheelCooldown()*60,left=X.WheelLeft(a),skip=X.WheelSkipPrice(),mail=a.wheelMail==true,box=type(a.wheelBox)=='table' and a.wheelBox.t or nil},bj={min=X.BJMin(),max=X.BJMax(),hand=X.View(a)}}
 end
 return out
end
PRPGE_BankCasino=X
return X
