-- Survivor PDA 1.0.9: the SURVIVOR.NET BANK (player suggestion), decided here on the server (single player: the same
-- code on the player's game). An account per survivor name in the world's mod data (it outlives the survivor):
--   * deposit / withdraw the world's money (the game's money or the currency the admin set) with a fee;
--   * interest once per in-game day;
--   * a market of the SURVIVOR.NET trader companies: prices move every in-game hour (moods that last weeks, crashes,
--     news, what players buy and sell), shares bought and sold with a fee, stop loss / take profit orders, mail alerts;
--   * Mystery Boxes bought from the account (each box's price set by the admins; 0 = not sold);
--   * a slot machine paid from the account (the reels are rolled here; about 91 % paid back + a jackpot shared by the
--     whole server: all of it with the maximum bet).
-- Settings: BankEnabled, BankFeePercent, BankInterestPercent, BankBoxPrice, BankSlotMaxBet.
local Cur=require 'PRPGE_Currency'
local BD=require 'PRPGE_BankData'
local S={MODULE='PRPGEBank',STORE='PRPGE_Bank'}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function S.Enabled() return cfg('BankEnabled',true)~=false end
function S.Fee() return num('BankFeePercent',2,0,50)/100 end
function S.Interest() return num('BankInterestPercent',0.2,0,10)/100 end
function S.MaxBet() return math.floor(num('BankSlotMaxBet',10000,0,100000)) end   -- 1.0.11 (user): higher bets, typed up to the balance
-- the bet that wins the whole jackpot (a smaller one a part): $250, or the maximum when the admins set it lower
S.JACKPOT_BET=250
function S.JackpotBet() return math.max(1,math.min(S.MaxBet(),S.JACKPOT_BET)) end
function S.DefaultBoxPrice() return math.floor(num('BankBoxPrice',300,0,10000000)) end
function S.AccountFee() return math.floor(num('BankAccountFee',100,0,1000000)) end
-- 1.0.10: transfers between survivors (their own fee: a share of the amount, at least the minimum; a maximum per transfer)
function S.XferOn() return cfg('BankTransferEnabled',true)~=false end
-- 1.0.12: the world switch of a part of the bank (shared/PRPGE_BankParts: market, shop, casino, slots, wheel, bj, pachi, roulette, forge, mend, xfer)
function S.PartOn(id) local ok,BP=pcall(require,'PRPGE_BankParts');if not ok or type(BP)~='table' then return true end;return BP.On(id) end
function S.Parts() local ok,BP=pcall(require,'PRPGE_BankParts');if not ok or type(BP)~='table' then return nil end;return BP.All() end
function S.XferPct() return num('BankTransferFeePercent',1,0,50)/100 end
function S.XferMin() return math.floor(num('BankTransferFeeMin',1,0,1000000)) end
function S.XferMax() return math.floor(num('BankTransferMax',0,0,1000000000)) end
function S.XferFee(n) n=tonumber(n) or 0;if n<=0 then return 0 end;local f=math.ceil(n*S.XferPct());local mn=S.XferMin();if f<mn then f=mn end;return f end
-- the slot machine as the admins set it: every payout (x the bet), where the jackpot starts and the share of each bet it takes
function S.Paytable()
 local pt=BD.DefaultPaytable()
 for k,key in pairs(BD.PAY_KEYS) do pt.three[k]=math.floor(num(key,pt.three[k],0,10000)) end
 pt.cc=math.floor(num('BankPayCC',pt.cc,0,10000));pt.dd=math.floor(num('BankPayDD',pt.dd,0,10000));pt.d1=math.floor(num('BankPayD1',pt.d1,0,10000))
 return pt
end
function S.JackpotSeed() return math.floor(num('BankJackpotSeed',BD.JACKPOT_SEED,0,BD.JACKPOT_MAX)) end
function S.JackpotCut() return num('BankJackpotCut',BD.JACKPOT_CUT*100,0,20)/100 end
-- the three Mystery Boxes of the mod at the bank (0 = not sold): the Rare and Legendary ones roll with better chances
S.TIERS={{id='tier:Normal',item='RPGSkillTree.Randombox_Normal',key='BankBoxNormal',price=150,tier='Normal'},
 {id='tier:Rare',item='RPGSkillTree.Randombox_Rare',key='BankBoxRare',price=400,tier='Rare'},
 {id='tier:Legendary',item='RPGSkillTree.Randombox_Legendary',key='BankBoxLegendary',price=900,tier='Legendary'}}
function S.TierPrice(e) return math.floor(num(e.key,e.price,0,10000000)) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
local function user(p) local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
local function rand(n) if ZombRand then return ZombRand(n) end;return math.random(n)-1 end
local function unit() return rand(1000000)/1000000 end
S.Rand=rand
function S.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(S.STORE) or S._mem
 if not d then S._mem={};d=S._mem end
 d.users=type(d.users)=='table' and d.users or {}
 d.market=type(d.market)=='table' and d.market or {}
 d.slots=type(d.slots)=='table' and d.slots or {}
 d.slots.jp=tonumber(d.slots.jp) or S.JackpotSeed()
 return d
end
function S.Account(p)
 local u=user(p);if u=='' then return nil end
 local d=S.Data();local a=d.users[u]
 if type(a)~='table' then a={bal=0,shares={},cost={},log={}};d.users[u]=a end
 do local b=tonumber(a.bal) or 0;if b~=b or b==math.huge or b==-math.huge then b=0 end;a.bal=math.max(0,math.floor(b)) end;a.shares=type(a.shares)=='table' and a.shares or {}
 a.cost=type(a.cost)=='table' and a.cost or {};a.log=type(a.log)=='table' and a.log or {}
 if a.opened==nil then local any=false;for _ in pairs(a.shares) do any=true end;a.opened=(a.bal>0 or any or #a.log>0) or false end
 if a.opened and not a.no then a.no=S.Number(u) end
 return a
end
-- the account number: SN- and eight digits from the survivor's name (the same every time)
function S.Number(u)
 local h=7;for i=1,#u do h=(h*31+u:byte(i))-math.floor((h*31+u:byte(i))/99991)*99991 end
 local n=10000000+(h*977)-math.floor(h*977/89999999)*89999999
 return 'SN-'..tostring(math.floor(n))
end
local function log(a,k,amount,x)
 table.insert(a.log,1,{k=k,a=math.floor(amount),h=hours(),x=x})
 while #a.log>BD.LOG do table.remove(a.log) end
end
----------------------------------------------------------------------------
-- The market (saved with the world; it moves only while the world runs, one step per in-game hour). Each company has
-- a mood that lasts days or weeks (shared/PRPGE_BankData.lua MOODS): calm, normal, volatile, bear, bull or recover,
-- and now and then a crash. Steady companies (the clinic) move a few % a week; wild ones (army surplus) can lose or
-- gain half their value in a week, fall more often than they rise and may stay down for months.
----------------------------------------------------------------------------
local function rank(id) for i,x in ipairs(BD.CO_ORDER) do if x==id then return (i-1)/math.max(1,#BD.CO_ORDER-1) end end;return .5 end
local function noise() local s=0;for _=1,4 do s=s+unit() end;s=(s-2)*1.732;if rand(100)==0 then s=s*3 end;return s end   -- about N(0,1), fat tails
local function mod(a,b) return a-math.floor(a/b)*b end   -- never % (the game's Lua: wrong past 2^31, sign of a)
local function cents(v) return math.floor(v*100+.5)/100 end
function S.Market() local m=S.Data().market;m.news=type(m.news)=='table' and m.news or {};return m end
-- 1.0.10: the shares a company trades in an hour: its usual amount, more the further the price moved (a
-- move as big as an hour's usual swing doubles it), a little day-to-day variety from the price itself (no
-- random numbers: the market's other numbers stay the same), plus what survivors traded
function S.Volume(id,am,p,f)
 local def=BD.COMPANIES[id];local info=BD.CO_INFO and BD.CO_INFO[id] or {};local vb=tonumber(info.vol) or 3000
 local hv=math.max(1e-6,def.vol/math.sqrt(24));local k=math.floor((tonumber(p) or 1)*100+.5)*7919
 local j=(k-math.floor(k/1000)*1000)/1000
 return math.floor(vb*(f or 1)*(.55+.35*j+1.6*math.min(4,(tonumber(am) or 0)/hv)))
end
function S.Company(id)
 local m=S.Market();local c=m[id];local def=BD.COMPANIES[id]
 if type(c)~='table' then c={};m[id]=c end
 c.p=tonumber(c.p) or def.base;c.hh=type(c.hh)=='table' and c.hh or {};c.dd=type(c.dd)=='table' and c.dd or {}
 -- the high and the low of every hour (hx / hn) and of every day (ddx / ddn), next to the closing prices (hh / dd)
 for _,k in ipairs({'hx','hn','ddx','ddn'}) do if type(c[k])~='table' then c[k]={} end end
 c.dx=tonumber(c.dx) or c.p;c.dn=tonumber(c.dn) or c.p
 c.flow=tonumber(c.flow) or 0;c.left=tonumber(c.left) or 0;c.mood=BD.MOODS[c.mood] and c.mood or 'normal'
 c.jl=tonumber(c.jl) or 0;c.jh=tonumber(c.jh) or 0;c.jn=tonumber(c.jn) or 1
 -- 1.0.10: volumes (hourly vh, daily vd, today's vday), the live ticks (tk); a market from 1.0.9 gets volumes from its prices
 for _,k in ipairs({'vh','vd','tk'}) do if type(c[k])~='table' then c[k]={} end end
 c.vday=tonumber(c.vday) or 0;c.sv=tonumber(c.sv) or 0
 if #c.vh==0 and #c.hh>1 then for i=1,#c.hh do local a=i>1 and math.abs(math.log(c.hh[i]/math.max(.01,c.hh[i-1]))) or 0;c.vh[i]=S.Volume(id,a,c.hh[i]) end end
 if #c.vd==0 and #c.dd>1 then for i=1,#c.dd do local a=i>1 and math.abs(math.log(c.dd[i]/math.max(.01,c.dd[i-1])))/math.sqrt(24) or 0;c.vd[i]=S.Volume(id,a,c.dd[i],24) end end
 return c,def
end
local function pickMood(c,id)
 local r=rank(id);local far=c.p<BD.COMPANIES[id].base*.5
 if unit()<.02+.05*r then return 'crash' end
 local w={calm=.30-.18*r,normal=.30,volatile=.12+.18*r,bear=.12+.14*r,bull=.06+.05*r,recover=.06+(far and .22 or 0)}
 local tot=0;for _,k in ipairs(BD.MOOD_ORDER) do tot=tot+w[k] end
 local x=unit()*tot
 for _,k in ipairs(BD.MOOD_ORDER) do x=x-w[k];if x<=0 then return k end end
 return 'normal'
end
-- one hour for one company; returns a news item or nil
function S.Step(id,f)
 f=tonumber(f) or 1
 local c,def=S.Company(id);local r=rank(id);local news=nil
 if c.left<=0 then
  local mood=pickMood(c,id)
  if mood=='crash' then
   local size=.12+unit()*(.15+.25*r);c.jl=math.log(1-size);c.jh=24+rand(49);c.jn=c.jh
   news={co=id,up=false,pct=math.floor(size*100+.5),k=4};mood=unit()<.6 and 'bear' or 'volatile'
  elseif mood=='bull' and c.mood~='bull' then news={co=id,up=true,pct=0,k=5}
  elseif mood=='bear' and c.mood~='bear' then news={co=id,up=false,pct=0,k=5} end
  local d=BD.MOODS[mood].days;c.mood=mood;c.left=24*(d[1]+rand(d[2]-d[1]+1))
 end
 c.left=c.left-1
 local md=BD.MOODS[c.mood];local hv=def.vol*md.vx/math.sqrt(24)
 local move=f*(md.drift*def.vol/24)+noise()*hv*math.sqrt(f)-.5*hv*hv*f+math.log(def.base/math.max(1,c.p))*.004/24*f
 if c.jh>0 then move=move+c.jl/math.max(1,c.jn)*f;c.jh=c.jh-1 end
 -- what survivors bought and sold this hour (at most 2 %)
 move=move+math.max(-.02,math.min(.02,c.flow/(def.base*2000)));c.flow=0
 -- small news: about once every two or three weeks per company, 2-6 % for a steady one, up to 18 % for a wild one
 -- (a little more often down); the moods and crashes make the long trends, not this
 if not news and rand(400)==0 then
  local up=unit()<.47;local size=(.02+unit()*.04)*(1+2*r);move=move+(up and math.log(1+size) or math.log(1-math.min(.5,size)))
  news={co=id,up=up,pct=math.floor(size*100+.5),k=1+rand(3)}
 end
 local old=c.ho or c.p
 c.p=cents(math.max(1,math.min(def.base*50,c.p*math.exp(move))))
 -- the hour's high and low: the move itself plus how far the price wandered on the way (1.0.10: and the ticks)
 local hi=cents(math.max(old,c.p,c.ih or c.p)*math.exp(math.abs(noise())*hv*.45));local lo=cents(math.max(1,math.min(old,c.p,c.il or c.p)*math.exp(-math.abs(noise())*hv*.45)))
 table.insert(c.hh,c.p);table.insert(c.hx,hi);table.insert(c.hn,lo)
 while #c.hh>BD.HOURS do table.remove(c.hh,1) end;while #c.hx>BD.HOURS do table.remove(c.hx,1) end;while #c.hn>BD.HOURS do table.remove(c.hn,1) end
 c.dx=math.max(c.dx,hi);c.dn=math.min(c.dn,lo)
 -- 1.0.10: the hour's volume, the tick at the hour, the hour's own high / low done
 local vol=S.Volume(id,(tonumber(c.am) or 0)+math.abs(move),c.p)+math.floor(tonumber(c.sv) or 0)
 table.insert(c.vh,vol);while #c.vh>BD.HOURS do table.remove(c.vh,1) end;c.vday=(tonumber(c.vday) or 0)+vol
 table.insert(c.tk,c.p);while #c.tk>(BD.TICK_KEEP or 36) do table.remove(c.tk,1) end
 c.ho=nil;c.ih=nil;c.il=nil;c.am=0;c.sv=0
 return news
end
-- 1.0.10: a part f of the hour between hourly steps (every 10 in-game minutes): the same moods, drift and swing
-- (scaled to the part), no news, no mood change (those are the hourly step's)
function S.SubStep(id,f)
 local c,def=S.Company(id);local md=BD.MOODS[c.mood] or BD.MOODS.normal;local hv=def.vol*md.vx/math.sqrt(24)
 local move=f*(md.drift*def.vol/24)+noise()*hv*math.sqrt(f)-.5*hv*hv*f+math.log(def.base/math.max(1,c.p))*.004/24*f
 if c.jh>0 then move=move+c.jl/math.max(1,c.jn)*f end
 if c.ho==nil then c.ho=c.p end
 c.p=cents(math.max(1,math.min(def.base*50,c.p*math.exp(move))))
 c.ih=math.max(c.ih or c.ho,c.p);c.il=math.min(c.il or c.ho,c.p);c.am=(tonumber(c.am) or 0)+math.abs(move)
 table.insert(c.tk,c.p);while #c.tk>(BD.TICK_KEEP or 36) do table.remove(c.tk,1) end
end
local function closeDay(m)
 for _,id in ipairs(BD.CO_ORDER) do
  local c=S.Company(id);table.insert(c.dd,c.p);table.insert(c.ddx,c.dx);table.insert(c.ddn,c.dn);c.dx=c.p;c.dn=c.p
  table.insert(c.vd,math.floor(tonumber(c.vday) or 0));c.vday=0;while #c.vd>BD.DAYS do table.remove(c.vd,1) end   -- 1.0.10
  while #c.dd>BD.DAYS do table.remove(c.dd,1) end;while #c.ddx>BD.DAYS do table.remove(c.ddx,1) end;while #c.ddn>BD.DAYS do table.remove(c.ddn,1) end
 end
end
function S.Ago(c,n) local h=c.hh;if #h==0 then return c.p end;return h[math.max(1,#h-n)] end
function S.Change(c,n) local old=S.Ago(c,n);return old>0 and (c.p-old)/old or 0 end
-- a new market (or one from an older build): every company at its own price with 90 days behind it
function S.Init(m)
 print('[PRPGE Bank] market: a new market with 90 days of history')
 for _,id in ipairs(BD.CO_ORDER) do
  local def=BD.COMPANIES[id];local p0=cents(def.base*(.75+unit()*.5));m[id]={p=p0,hh={},dd={},hx={},hn={},ddx={},ddn={},dx=p0,dn=p0,mood='normal',left=0}
 end
 for h=1,BD.BACKFILL*24 do
  for _,id in ipairs(BD.CO_ORDER) do local n=S.Step(id);if n and h>(BD.BACKFILL-3)*24 then n.h=hours()-(BD.BACKFILL*24-h);table.insert(m.news,1,n) end end
  if mod(h,24)==0 then closeDay(m) end
 end
 while #m.news>8 do table.remove(m.news) end
 m.ver=3;m.rev=(tonumber(m.rev) or 0)+1
end
-- orders (stop loss / take profit) and alerts, checked after every step
local function mail(u,fields) local ok,M=pcall(require,'PRPGE_MailServer');if ok and type(M)=='table' and M.SystemMail then fields.sys='Bank';pcall(M.SystemMail,u,fields) end end
S.Mail=mail
local function sellAll(a,id,c,kind,u)
 local n=math.floor(tonumber(a.shares[id]) or 0);if n<=0 then return end
 local gain=math.floor(c.p*n*(1-S.Fee()));a.shares[id]=nil;a.cost[id]=nil;a.bal=a.bal+gain;c.flow=c.flow-c.p*n;c.sv=(tonumber(c.sv) or 0)+n
 log(a,kind,gain,id);mail(u,{k=kind,co=id,n=n,price=c.p,money=gain})
end
function S.Watch()
 local d=S.Data();local h=math.floor(hours())
 for u,a in pairs(d.users) do
  if type(a)=='table' and type(a.shares)=='table' then
   a.orders=type(a.orders)=='table' and a.orders or {};a.alerted=type(a.alerted)=='table' and a.alerted or {};a.log=type(a.log)=='table' and a.log or {}
   a.cost=type(a.cost)=='table' and a.cost or {};a.bal=math.floor(tonumber(a.bal) or 0)
   for _,id in ipairs(BD.CO_ORDER) do
    local own=math.floor(tonumber(a.shares[id]) or 0);local o=a.orders[id]
    if own<=0 then a.orders[id]=nil
    else
     local c=S.Company(id)
     if o and tonumber(o.stop) and c.p<=o.stop then a.orders[id]=nil;sellAll(a,id,c,'stop',u)
     elseif o and tonumber(o.take) and c.p>=o.take then a.orders[id]=nil;sellAll(a,id,c,'take',u)
     else
      local ch=S.Change(c,24)
      if (ch<=-.10 or ch>=.15) and (tonumber(a.alerted[id]) or -999)<h-24 then
       a.alerted[id]=h;mail(u,{k=ch<0 and 'fall' or 'rise',co=id,n=own,price=c.p,pct=math.floor(math.abs(ch)*100+.5)})
      end
     end
    end
   end
   S.Limits(a,u)   -- 1.0.10
  end
 end
end
-- 1.0.10: limit orders - buy when the price falls to the limit, sell when it rises to it (at the price then, never
-- worse than the limit); an order that cannot be filled (no money, no shares) is dropped with a mail
function S.Limits(a,u)
 if type(a.lim)~='table' then a.lim={};return end
 local i=1
 while i<=#a.lim do
  local o=a.lim[i];local done=false
  if type(o)~='table' or not BD.COMPANIES[o.co] then done=true
  else
   local c=S.Company(o.co);local have=math.floor(tonumber(a.shares[o.co]) or 0);local n=math.floor(tonumber(o.n) or 0)
   if o.side=='buy' and c.p<=(tonumber(o.px) or 0) then
    local cost=math.ceil(c.p*n*(1+S.Fee()));done=true
    if n>0 and a.bal>=cost and have+n<=BD.MAX_SHARES then
     a.bal=a.bal-cost;a.shares[o.co]=have+n;a.cost[o.co]=(tonumber(a.cost[o.co]) or 0)+cost;c.flow=c.flow+c.p*n;c.sv=(tonumber(c.sv) or 0)+n
     log(a,'lbuy',-cost,o.co);mail(u,{k='lbuy',co=o.co,n=n,price=c.p,money=cost})
    else mail(u,{k='lfail',co=o.co,n=n,price=o.px}) end
   elseif o.side=='sell' and c.p>=(tonumber(o.px) or 1e12) then
    n=math.min(n,have);done=true
    if n>0 then
     local gain=math.floor(c.p*n*(1-S.Fee()));local cost=tonumber(a.cost[o.co]) or 0
     a.cost[o.co]=have>n and math.floor(cost*(have-n)/have) or nil;a.shares[o.co]=have>n and have-n or nil;a.bal=a.bal+gain
     c.flow=c.flow-c.p*n;c.sv=(tonumber(c.sv) or 0)+n;log(a,'lsell',gain,o.co);mail(u,{k='lsell',co=o.co,n=n,price=c.p,money=gain})
    else mail(u,{k='lfail',co=o.co,n=math.floor(tonumber(o.n) or 0),price=o.px}) end
   end
  end
  if done then table.remove(a.lim,i) else i=i+1 end
 end
end
-- 1.0.10: the live market - every 10 in-game minutes each company takes a sixth of its hour (at most 5 a hour: the
-- hourly step takes the rest), then the orders are checked
function S.Tick()
 if not S.PartOn('market') then return 0 end   -- 1.0.12: the stock market switched off does nothing
 local m=S.Market();if m.ver~=3 then return 0 end
 local n=BD.TICKS or 6;local tc=tonumber(m.tc) or 0;if tc>=n-1 then return 0 end
 m.tc=tc+1
 for _,id in ipairs(BD.CO_ORDER) do S.SubStep(id,1/n) end
 S.Watch();m.rev=(tonumber(m.rev) or 0)+1;m.tick=(tonumber(m.tick) or 0)+1
 return 1
end
function S.Hourly()
 local m=S.Market();local h=math.floor(hours())
 if not S.PartOn('market') then if m.ver==3 then m.hour=h;m.tc=0 end;return 0 end   -- 1.0.12: switched off: frozen, it goes on from that hour when switched on
 if m.ver~=3 then S.Init(m);m.hour=h;return BD.BACKFILL*24 end   -- 3: with highs and lows
 local last=tonumber(m.hour) or h;local steps=math.min(24*14,h-last);if steps<=0 then return 0 end
 for k=1,steps do
  local hr=last+k
  local f=1;if k==1 then local n=BD.TICKS or 6;f=(n-math.min(n-1,tonumber(m.tc) or 0))/n end   -- 1.0.10: what the ticks left of this hour
  for _,id in ipairs(BD.CO_ORDER) do
   local n=S.Step(id,f)
   if n then n.h=hr;table.insert(m.news,1,n);while #m.news>8 do table.remove(m.news) end
    -- a crash: everyone holding it hears about it
    if n.k==4 then for u,a in pairs(S.Data().users) do if type(a)=='table' and type(a.shares)=='table' and (tonumber(a.shares[n.co]) or 0)>0 then mail(u,{k='crash',co=n.co,pct=n.pct}) end end end
   end
  end
  if mod(hr,24)==0 then closeDay(m) end
  S.Watch()
 end
 m.hour=h;m.tc=0;m.rev=(tonumber(m.rev) or 0)+1;return steps
end
function S.Online()
 local out={}
 if single() then local q=getSpecificPlayer and getSpecificPlayer(0);if q then out[1]=q end;return out end
 if getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do out[#out+1]=l:get(i) end end end
 return out
end
function S.Name(p) local n='';pcall(function() local d=p:getDescriptor();n=tostring(d:getForename() or '')..' '..tostring(d:getSurname() or '') end);if n==' ' or n=='' then n=user(p) end;return n end
-- interest once per in-game day, for every account
function S.Daily()
 local d=S.Data();local day=math.floor(hours()/24)
 if tonumber(d.day)==nil then d.day=day;return 0 end
 if day<=d.day then return 0 end
 local days=math.min(30,day-d.day);d.day=day;local rate=S.Interest();local paid=0
 if rate<=0 then return 0 end
 for _,a in pairs(d.users) do
  if type(a)=='table' and (tonumber(a.bal) or 0)>0 then
   local gain=0;for _=1,days do gain=gain+math.floor((a.bal+gain)*rate) end
   if gain>0 then a.bal=a.bal+gain;a.log=type(a.log)=='table' and a.log or {};log(a,'int',gain);paid=paid+gain end
  end
 end
 return paid
end
----------------------------------------------------------------------------
-- Actions (each returns an error code or nil, and what to tell the client).
----------------------------------------------------------------------------
local function amount(v,lo) v=math.floor(tonumber(v) or 0);if v~=v or v<(lo or 1) or v>1000000000 then return nil end;return v end
S.ACT={}
function S.ACT.Deposit(p,a,args)
 local spec=Cur.Spec(nil);local n=amount(args.amount);if not n then return 'BankBadAmount' end
 if not Cur.IsDefault(spec) then n=math.floor(n/spec.value)*spec.value;if n<=0 then return 'BankBadAmount' end end   -- whole items only
 if Cur.Value(p,spec)<n then return 'BankNoCash' end
 local fee=math.ceil(n*S.Fee());if fee>=n then return 'BankBadAmount' end
 if not Cur.Charge(p,n,spec) then return 'BankNoCash' end
 a.bal=a.bal+n-fee;log(a,'dep',n-fee,fee>0 and fee or nil);return nil,{amount=n-fee,fee=fee}
end
function S.ACT.Withdraw(p,a,args)
 local spec=Cur.Spec(nil);local n=amount(args.amount);if not n then return 'BankBadAmount' end
 if not Cur.IsDefault(spec) then n=math.floor(n/spec.value)*spec.value;if n<=0 then return 'BankBadAmount' end end
 local fee=math.ceil(n*S.Fee());if a.bal<n+fee then return 'BankNoFunds' end
 local paid=Cur.Pay(p,n,spec);if paid<=0 then return 'BankFailed' end
 a.bal=a.bal-paid-fee;log(a,'wd',-(paid+fee),fee>0 and fee or nil);return nil,{amount=paid,fee=fee}
end
function S.ACT.Buy(p,a,args)
 local id=args.co;if not BD.COMPANIES[id] then return 'BankBadAmount' end
 local n=amount(args.n);if not n then return 'BankBadAmount' end
 local c=S.Company(id);local have=math.floor(tonumber(a.shares[id]) or 0)
 if have+n>BD.MAX_SHARES then return 'BankBadAmount' end
 local cost=math.ceil(c.p*n*(1+S.Fee()))
 if a.bal<cost then return 'BankNoFunds' end
 a.bal=a.bal-cost;a.shares[id]=have+n;a.cost[id]=(tonumber(a.cost[id]) or 0)+cost;c.flow=c.flow+c.p*n;c.sv=(tonumber(c.sv) or 0)+n
 log(a,'buy',-cost,id);return nil,{co=id,n=n,cost=cost}
end
function S.ACT.Sell(p,a,args)
 local id=args.co;if not BD.COMPANIES[id] then return 'BankBadAmount' end
 local have=math.floor(tonumber(a.shares[id]) or 0);local n=amount(args.n);if not n then return 'BankBadAmount' end
 n=math.min(n,have);if n<=0 then return 'BankNoShares' end
 local c=S.Company(id);local gain=math.floor(c.p*n*(1-S.Fee()))
 local cost=tonumber(a.cost[id]) or 0;a.cost[id]=have>n and math.floor(cost*(have-n)/have) or nil
 a.shares[id]=have>n and have-n or nil;a.bal=a.bal+gain;c.flow=c.flow-c.p*n;c.sv=(tonumber(c.sv) or 0)+n
 log(a,'sell',gain,id);return nil,{co=id,n=n,gain=gain}
end
-- opening the account: the fee from the money carried (the world's currency), once
function S.ACT.Open(p,a,args)
 if a.opened then return 'BankAlready' end
 local fee=S.AccountFee();local spec=Cur.Spec(nil)
 if fee>0 then
  if Cur.Value(p,spec)<fee then return 'BankNoCash' end
  if not Cur.Charge(p,fee,spec) then return 'BankNoCash' end
 end
 a.opened=true;a.no=S.Number(user(p));a.since=hours();log(a,'open',-fee);return nil,{no=a.no,fee=fee}
end
-- the survivors online (a gift goes to one of them)
function S.ACT.Players(p,a,args)
 local me=user(p);local out={}
 for _,q in ipairs(S.Online()) do local u=user(q);if u~='' and u~=me then out[#out+1]={u=u,n=S.Name(q)} end end
 table.sort(out,function(x,y) return x.n<y.n end)
 return nil,{players=out}
end
----------------------------------------------------------------------------
-- 1.0.10 (user): transfers, bank to bank between survivors (multiplayer). Only survivors online with an opened account
-- are listed and can be paid; the sender pays the transfer fee on top. A request waits in the payer's account until it
-- is paid, declined, cancelled or S.REQ_HOURS in-game hours old. The receiver gets a mail and a notice at once.
----------------------------------------------------------------------------
local function xclean(v,n) v=tostring(v or ''):gsub('[%c]',' ');if #v>n then v=v:sub(1,n) end;return v end   -- a message: one line, at most n bytes
S.REQ_MAX=10;S.REQ_FROM=3;S.REQ_HOURS=72;S.XFER_GAP=1500;S.RECENT=6
local function accountOf(u) local d=S.Data();return type(d.users[u])=='table' and d.users[u] or nil end
local function onlineUser(u) for _,q in ipairs(S.Online()) do if user(q)==u then return q end end;return nil end
-- the survivor online with an opened account: the player and the account (nil otherwise; never one's own)
local function payee(u,me)
 u=tostring(u or '');if u=='' or u==me then return nil end
 local q=onlineUser(u);if not q or not accountOf(u) then return nil end
 local b=S.Account(q);if not (b and b.opened) then return nil end
 return q,b
end
function S.Payees(p)
 local me=user(p);local out={}
 if single() then return out end
 for _,q in ipairs(S.Online()) do
  local u=user(q)
  if u~='' and u~=me and accountOf(u) then local b=S.Account(q);if b and b.opened then out[#out+1]={u=u,n=S.Name(q),no=b.no} end end
 end
 table.sort(out,function(x,y) return x.n<y.n end);return out
end
local reqSeq=0
local function pruneReq(a)
 a.req=type(a.req)=='table' and a.req or {};local h=hours();local i=1
 while i<=#a.req do local r=a.req[i];if type(r)~='table' or h-(tonumber(r.h) or h)>S.REQ_HOURS then table.remove(a.req,i) else i=i+1 end end
 return a.req
end
local function remember(a,u,n)
 a.recent=type(a.recent)=='table' and a.recent or {}
 for i=#a.recent,1,-1 do if type(a.recent[i])~='table' or a.recent[i].u==u then table.remove(a.recent,i) end end
 table.insert(a.recent,1,{u=u,n=n});while #a.recent>S.RECENT do table.remove(a.recent) end
end
local function tell(q,args) if q then pcall(S.Reply,q,'Transfer',args);pcall(S.Sync,q) end end
local function xferCheck() if single() then return 'BankXferSolo' end;if not S.XferOn() then return 'BankXferOff' end;return nil end
-- the money moves, account to account; the fee stays with the bank
local function send(p,a,to,n,note)
 local e=xferCheck();if e then return e end
 n=amount(n);if not n then return 'BankBadAmount' end
 local mx=S.XferMax();if mx>0 and n>mx then return 'BankXferTooMuch' end
 local q,b=payee(to,user(p));if not q then return 'BankXferNoOne' end
 local fee=S.XferFee(n);if a.bal<n+fee then return 'BankNoFunds' end
 note=xclean(note,120);local me=S.Name(p);local them=S.Name(q)
 a.bal=a.bal-n-fee;b.bal=b.bal+n
 log(a,'tout',-(n+fee),them);log(b,'tin',n,me)
 remember(a,user(q),them);remember(b,user(p),me)
 mail(user(q),{k='tin',money=n,fn=me,by=user(p),note=note})
 tell(q,{k='in',a=n,n=me,note=note})
 return nil,{to=user(q),name=them,n=n,fee=fee}
end
function S.ACT.Payees(p,a,args) return nil,{payees=S.Payees(p)} end
function S.ACT.Send(p,a,args) return send(p,a,args.to,args.n,args.note) end
function S.ACT.Request(p,a,args)
 local e=xferCheck();if e then return e end
 local n=amount(args.n);if not n then return 'BankBadAmount' end
 local mx=S.XferMax();if mx>0 and n>mx then return 'BankXferTooMuch' end
 local q,b=payee(args.to,user(p));if not q then return 'BankXferNoOne' end
 local list=pruneReq(b);local mine=0;for _,r in ipairs(list) do if r.from==user(p) then mine=mine+1 end end
 if #list>=S.REQ_MAX or mine>=S.REQ_FROM then return 'BankReqFull' end
 reqSeq=reqSeq+1
 local r={id=tostring(math.floor(ms()))..'-'..tostring(reqSeq),from=user(p),fn=S.Name(p),n=n,note=xclean(args.note,120),h=hours()}
 list[#list+1]=r;remember(a,user(q),S.Name(q))
 mail(user(q),{k='rq',money=n,fn=r.fn,by=r.from,note=r.note})
 tell(q,{k='rq',a=n,n=r.fn,note=r.note})
 return nil,{to=user(q),name=S.Name(q),n=n}
end
local function findReq(a,id) id=tostring(id or '');for i,r in ipairs(pruneReq(a)) do if r.id==id then return i,r end end;return nil end
function S.ACT.PayReq(p,a,args)
 local i,r=findReq(a,args.rid);if not i then return 'BankReqGone' end
 local e,info=send(p,a,r.from,r.n,r.note);if e then return e end
 local j=findReq(a,args.rid);if j then table.remove(a.req,j) end
 return nil,info
end
function S.ACT.Decline(p,a,args)
 local i,r=findReq(a,args.rid);if not i then return 'BankReqGone' end
 table.remove(a.req,i)
 tell(onlineUser(r.from),{k='no',a=r.n,n=S.Name(p)})
 mail(r.from,{k='rqno',money=r.n,fn=S.Name(p),by=user(p)})
 return nil,{n=r.n,name=r.fn}
end
function S.ACT.Unrequest(p,a,args)
 local to=tostring(args.to or '');local b=accountOf(to);if not b then return 'BankReqGone' end
 local me=user(p);local id=tostring(args.rid or '')
 for i,r in ipairs(pruneReq(b)) do
  if r.id==id and r.from==me then table.remove(b.req,i);local q=onlineUser(to);if q then pcall(S.Sync,q) end;return nil,{} end
 end
 return 'BankReqGone'
end
-- the requests this survivor sent (they wait in the other accounts)
function S.Outgoing(p)
 local me=user(p);local out={}
 for u,b in pairs(S.Data().users) do
  if type(b)=='table' and type(b.req)=='table' then
   for _,r in ipairs(b.req) do if type(r)=='table' and r.from==me then out[#out+1]={id=r.id,to=u,n=r.n,note=r.note,h=r.h,tn=b.name or u} end end
  end
 end
 table.sort(out,function(x,y) return (tonumber(x.h) or 0)>(tonumber(y.h) or 0) end);return out
end
-- stop loss / take profit: a % under / over today's price (0 = none); the server sells all the shares when it is hit
function S.ACT.Orders(p,a,args)
 local id=args.co;if not BD.COMPANIES[id] then return 'BankBadAmount' end
 if math.floor(tonumber(a.shares[id]) or 0)<=0 then return 'BankNoShares' end
 local sp=math.floor(tonumber(args.stop) or 0);local tp=math.floor(tonumber(args.take) or 0)
 if sp<0 or sp>90 or tp<0 or tp>500 then return 'BankBadAmount' end
 local c=S.Company(id);a.orders=type(a.orders)=='table' and a.orders or {}
 -- one click removes one order (clear='stop' / 'take'; the other keeps its price) or both (clear='all')
 local o=a.orders[id]
 if args.clear=='all' or (args.clear and not o) then a.orders[id]=nil;return nil,{co=id,cleared=true} end
 if args.clear=='stop' or args.clear=='take' then
  if args.clear=='stop' then o.stop=nil;o.sp=0 else o.take=nil;o.tp=0 end
  if not o.stop and not o.take then a.orders[id]=nil end
  return nil,{co=id,cleared=true}
 end
 if sp==0 and tp==0 then a.orders[id]=nil;return nil,{co=id} end
 a.orders[id]={stop=sp>0 and cents(c.p*(1-sp/100)) or nil,take=tp>0 and cents(c.p*(1+tp/100)) or nil,sp=sp,tp=tp}
 return nil,{co=id,stop=a.orders[id].stop,take=a.orders[id].take}
end
-- 1.0.10: limit orders (side 'buy' or 'sell', n shares, px the limit price); a buy needs the money now (it is
-- checked again when it fills), a sell the shares
function S.ACT.Limit(p,a,args)
 local id=args.co;if not BD.COMPANIES[id] then return 'BankBadAmount' end
 local side=args.side=='sell' and 'sell' or 'buy';local n=amount(args.n);local px=tonumber(args.px)
 if not n or not px or px~=px or px<1 or px>BD.COMPANIES[id].base*50 then return 'BankBadAmount' end
 px=cents(px);a.lim=type(a.lim)=='table' and a.lim or {}
 if #a.lim>=(BD.MAX_LIMITS or 12) then return 'BankLimitFull' end
 local have=math.floor(tonumber(a.shares[id]) or 0)
 if side=='sell' and n>have then return 'BankNoShares' end
 if side=='buy' and (have+n>BD.MAX_SHARES) then return 'BankBadAmount' end
 if side=='buy' and a.bal<math.ceil(px*n*(1+S.Fee())) then return 'BankNoFunds' end
 a.lid=(tonumber(a.lid) or 0)+1
 a.lim[#a.lim+1]={id=a.lid,co=id,side=side,n=n,px=px,h=math.floor(hours())}
 return nil,{co=id,side=side,n=n,px=px}
end
function S.ACT.Cancel(p,a,args)
 local lid=tonumber(args.lid)
 for i,o in ipairs(type(a.lim)=='table' and a.lim or {}) do if o.id==lid then table.remove(a.lim,i);return nil,{co=o.co} end end
 return 'BankBadAmount'
end
-- Mystery Boxes: each box's price (box.price; nil = the default price setting; 0 = not sold)
local function catalog() local ok,C=pcall(require,'RPG_Shared_BoxCatalog');return ok and type(C)=='table' and C or nil end
function S.BoxPrice(box)
 local v=box and tonumber(box.price);if v==nil then return S.DefaultBoxPrice() end
 return math.max(0,math.floor(v))
end
function S.BoxEntry(id)
 for _,e in ipairs(S.TIERS) do if e.id==id then local pr=S.TierPrice(e);return pr>0 and {id=e.id,item=e.item,box='default',name=nil,price=pr,tier=e.tier} or nil end end
 local C=catalog();local box=C and type(id)=='string' and id~='default' and C.get(id);if not box then return nil end
 local pr=S.BoxPrice(box);if pr<=0 then return nil end
 return {id=box.id,item=C.PHYSICAL,box=box.id,name=box.name,price=pr,tier='Custom'}
end
local function clean(s,n) s=tostring(s or ''):gsub('[%c]',' ');if #s>n then s=s:sub(1,n) end;return s end
-- mode 'deliver' (to the inventory), 'open' (to the inventory; the PDA opens it at once with the box reveal) or 'gift'
-- (a mail with the box to claim and a message, to a survivor online)
function S.ACT.BuyBox(p,a,args)
 local e=S.BoxEntry(args.id);if not e then return 'BankNoBox' end
 local mode=args.mode=='gift' and 'gift' or args.mode=='open' and 'open' or 'deliver'
 if a.bal<e.price then return 'BankNoFunds' end
 local C=catalog()
 if mode=='gift' then
  local to=tostring(args.to or '');if to=='' or to==user(p) then return 'BankGiftNoOne' end
  local found=false;for _,q in ipairs(S.Online()) do if user(q)==to then found=true end end
  if not found then return 'BankGiftNoOne' end
  local ok,Mail=pcall(require,'PRPGE_MailServer');if not (ok and type(Mail)=='table' and Mail.SystemMail) then return 'BankGiftOff' end
  local g={t=e.item,n=1};if e.box~='default' then g.box=e.box end
  local m=Mail.SystemMail(to,{k='gift',sys='Bank',gift={g},note=clean(args.note,200),fn=S.Name(p),by=user(p),box=e.name,bt=e.tier})
  if not m then return 'BankGiftOff' end
  a.bal=a.bal-e.price;log(a,'gift',-e.price,to);return nil,{mode=mode,id=e.id,item=e.item,name=e.name,price=e.price,to=to}
 end
 local inv=p.getInventory and p:getInventory();if not inv then return 'BankFailed' end
 local ok,item=pcall(function() return inv:AddItem(e.item) end)
 if not ok or not item then return 'BankFailed' end
 if e.box~='default' and C then pcall(C.markItem,item,e.box) end
 if p.sendAddItemToContainer then pcall(function() p:sendAddItemToContainer(inv,item) end)
 elseif sendAddItemToContainer then pcall(sendAddItemToContainer,inv,item) end
 a.bal=a.bal-e.price;log(a,'box',-e.price,tostring(e.name or e.tier))
 return nil,{mode=mode,id=e.id,item=e.item,box=e.box,name=e.name,price=e.price}
end
-- the slot machine: the server picks where each reel stops
function S.ACT.Spin(p,a,args)
 local max=S.MaxBet();if max<=0 then return 'BankSlotsOff' end
 local bet=amount(args.bet);if not bet or bet>max then return 'BankBadAmount' end
 if a.bal<bet then return 'BankNoFunds' end
 local d=S.Data();local stops={}
 for r=1,3 do stops[r]=1+rand(BD.STOPS) end
 do local a,b,c=BD.Symbol(1,stops[1]),BD.Symbol(2,stops[2]),BD.Symbol(3,stops[3])   -- 1.0.11 (user): three of a kind a little rarer
  if a==b and b==c and rand(1000)<math.floor((BD.REROLL[a] or 0)*1000+.5) then stops[3]=1+rand(BD.STOPS) end end
 local x,kind=BD.Pays(BD.Symbol(1,stops[1]),BD.Symbol(2,stops[2]),BD.Symbol(3,stops[3]),S.Paytable())
 local win=bet*x;local jp=0
 local cut=S.JackpotCut();if cut>0 then d.slots.jp=math.min(BD.JACKPOT_MAX,d.slots.jp+math.max(1,math.floor(bet*cut))) end
 if kind=='jackpot' then
  jp=math.floor(d.slots.jp*math.min(1,bet/S.JackpotBet()));win=win+jp;d.slots.jp=math.max(S.JackpotSeed(),d.slots.jp-jp)
  S.Winner(p,jp)
 end
 S.jpDirty=true
 a.bal=a.bal-bet+win
 if win>0 then log(a,'win',win-bet) else log(a,'bet',-bet) end
 return nil,{stops=stops,bet=bet,win=win,kind=kind,x=x,jp=jp}
end
----------------------------------------------------------------------------
-- What the PDA page shows.
----------------------------------------------------------------------------
-- the price history goes with a copy only when the client's copy is older: the hours (and days) it misses when it is at
-- most 48 hours behind (1.0.9: a few hundred bytes instead of ~100 KB each in-game hour), everything otherwise
S.TAIL_HOURS=48
function S.Snapshot(p,rev,mh)
 local a=S.Account(p) or {bal=0,shares={},cost={},log={}};local d=S.Data();local spec=Cur.Spec(nil);local m=S.Market()
 local mOn=S.PartOn('market');if mOn and m.ver~=3 then pcall(S.Hourly) end   -- 1.0.12: no market built, sent or moved while it is off
 local full=tonumber(rev)~=tonumber(m.rev);a.orders=type(a.orders)=='table' and a.orders or {}
 local tail=nil;local hour=tonumber(m.hour);mh=tonumber(mh)
 if full and rev~=nil and mh and hour and hour-mh>=1 and hour-mh<=S.TAIL_HOURS then
  tail={k=hour-mh,dk=math.floor(hour/24)-math.floor(mh/24)};full=false
 elseif full and rev~=nil and mh and hour and hour==mh then
  tail={k=0,dk=0};full=false   -- 1.0.10: a tick moved the prices within the hour: no history to add
 end
 local out={enabled=S.Enabled(),bal=a.bal,cash=Cur.Value(p,spec),fee=S.Fee(),interest=S.Interest(),maxBet=S.MaxBet(),
  jackpot=d.slots.jp,winner=d.slots.winner,log=a.log,hours=hours(),currency=Cur.Data(),unit=Cur.IsDefault(spec) and 1 or spec.value,co={},boxes={},news=mOn and m.news or {},rev=m.rev,full=full,
  tail=tail,mhour=hour}
 for _,id in ipairs(mOn and BD.CO_ORDER or {}) do
  local c=S.Company(id);local o=a.orders[id]
  local e={id=id,p=c.p,own=math.floor(tonumber(a.shares[id]) or 0),cost=math.floor(tonumber(a.cost[id]) or 0),risk=BD.COMPANIES[id].risk,
   ch24=S.Change(c,24),ch7=S.Change(c,168),o=o and {stop=o.stop,take=o.take,sp=o.sp,tp=o.tp} or nil,
   pc=c.dd[#c.dd] or S.Ago(c,24),dh=c.dx,dl=c.dn,vt=math.floor(tonumber(c.vday) or 0),tk=c.tk}   -- 1.0.10: previous close, day high / low, today's volume, ticks
  if full then for _,k in ipairs({'hh','hx','hn','dd','ddx','ddn','vh','vd'}) do local src=c[k];local dst={};for i=1,#src do dst[i]=src[i] end;e[k]=dst end
  elseif tail then
   for _,k in ipairs({'hh','hx','hn','dd','ddx','ddn','vh','vd'}) do
    local src=c[k];local n=(k=='hh' or k=='hx' or k=='hn' or k=='vh') and tail.k or tail.dk;local dst={}
    for i=math.max(1,#src-n+1),#src do dst[#dst+1]=src[i] end;e[k]=dst
   end
  end
  out.co[#out.co+1]=e
 end
 local shopOn=S.PartOn('shop')
 for _,e in ipairs(shopOn and S.TIERS or {}) do local pr=S.TierPrice(e);if pr>0 then out.boxes[#out.boxes+1]={id=e.id,item=e.item,price=pr,tier=e.tier} end end
 local C=catalog()
 if C and shopOn then
  local ok,list=pcall(C.list)
  for _,b in ipairs(ok and list or {}) do
   if b.id~='default' then local pr=S.BoxPrice(b);if pr>0 then local r1=type(b.rewards)=='table' and b.rewards[1];out.boxes[#out.boxes+1]={id=b.id,item=C.PHYSICAL,name=b.name,price=pr,tier='Custom',n=#(b.rewards or {}),
    icon=type(r1)=='table' and r1.type or nil} end end   -- the first reward of its list is its picture
  end
 end
 out.pays=S.Paytable();out.opened=a.opened==true;out.no=a.no;out.fee=S.Fee();out.openFee=S.AccountFee();out.user=user(p);out.name=S.Name(p);out.since=a.since
 out.lim=type(a.lim)=='table' and a.lim or {};out.tick=m.tick;out.tc=m.tc   -- 1.0.10: open limit orders, the live tick
 -- 1.0.10: transfers - who can be paid, the requests waiting here and those sent, the fee and the limit
 if a.opened then a.name=S.Name(p) end
 out.mp=not single();out.xon=S.XferOn();out.xfee=S.XferPct();out.xmin=S.XferMin();out.xmax=S.XferMax()
 if a.opened and out.mp then out.req=pruneReq(a);out.reqOut=S.Outgoing(p);out.payees=S.Payees(p);out.recent=type(a.recent)=='table' and a.recent or {} end
 out.parts=S.Parts()   -- 1.0.12: the parts of the bank switched on (the PDA shows only those)
 return out
end
function S.Reply(p,command,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',S.MODULE,command,args) end
 elseif p and sendServerCommand then sendServerCommand(p,S.MODULE,command,args) end
end
function S.Sync(p,rev,mh) S.Reply(p,'State',S.Snapshot(p,rev,mh)) end
local last=require('PRPGE_PlayerTables').New('BankServer.rate')
function S.Handle(p,command,args)
 if not p then return false end
 args=type(args)=='table' and args or {}
 local t=ms();local l=last[p]
 if l and t-l.at<1000 then l.n=l.n+1;if l.n>6 then return false end else last[p]={at=t,n=1};l=last[p] end
 if command=='Sync' then S.Sync(p,args.rev,args.mh);return true end
 local fn=S.ACT[command];if not fn then return false end
 if command=='Spin' then if l.spin and t-l.spin<600 then return false end;l.spin=t end   -- one spin at a time
 if command=='Send' or command=='Request' or command=='PayReq' then   -- 1.0.10: one transfer at a time
  if l.xfer and t-l.xfer<S.XFER_GAP then S.Reply(p,'Result',{ok=false,op=command,code='BankXferWait'});return true end;l.xfer=t
 end
 local e,info
 if not S.Enabled() then e='FeatureDisabled'
 else
  local a=S.Account(p)
  if not a then e='BankFailed'
  elseif not a.opened and command~='Open' and command~='Players' then e='BankNoAccount'
  else local ok,err,res=pcall(fn,p,a,args);if not ok then print('[PRPGE Bank] '..tostring(command)..': '..tostring(err));e='BankFailed' else e,info=err,res end end
 end
 S.Reply(p,'Result',{ok=e==nil,op=command,code=e or ('Bank'..command..'Ok'),info=info})
 S.Sync(p,args.rev,args.mh);return true
end
-- 1.0.12: the commands of a part switched off are refused (what runs can be finished: BJAct, WheelClaim, the roulette's Leave)
do local handle=S.Handle
 local offAt={}
 S.Handle=function(p,command,args)
  if type(args)=='table' then
   local bad={};for k,v in pairs(args) do if type(v)=='number' and (v~=v or v==math.huge or v==-math.huge) then bad[#bad+1]=k end end
   for _,k in ipairs(bad) do args[k]=nil end
  end
  local ok,BP=pcall(require,'PRPGE_BankParts');local part=ok and type(BP)=='table' and BP.CMD[command]
  if part and not BP.On(part) then
   if p then
    local a=type(args)=='table' and args or {};S.Reply(p,'Result',{ok=false,op=command,code='BankPartOff'})
    local t=ms();local okU,u=pcall(function() return p:getUsername() end);u=okU and tostring(u) or '?'
    if not offAt[u] or t-offAt[u]>=3000 or t<offAt[u] then offAt[u]=t;S.Sync(p,a.rev,a.mh) end
   end
   return true
  end
  return handle(p,command,args)
 end
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==S.MODULE then S.Handle(p,command,args) end end)
end
-- the jackpot is one for the whole server: everyone online sees it grow (sent when it changed, at most every 2 s)
local online,name=S.Online,S.Name
function S.Winner(p,amount)
 local d=S.Data();d.slots.winner={n=name(p),a=amount,h=hours()}
 if single() then return end
 for _,q in ipairs(online()) do pcall(sendServerCommand,q,S.MODULE,'JackpotWon',{n=d.slots.winner.n,a=amount,jp=d.slots.jp}) end
end
S.jpSent=nil
function S.Broadcast()
 if single() or not S.jpDirty then return false end
 local jp=S.Data().slots.jp;if jp==S.jpSent then S.jpDirty=false;return false end
 S.jpDirty=false;S.jpSent=jp
 for _,q in ipairs(online()) do pcall(sendServerCommand,q,S.MODULE,'Jackpot',{jp=jp}) end
 return true
end
-- 1.0.9: the game loads this file on multiplayer clients too: the jobs below are the server's (or single player's) only -
-- a client built a market of its own at every join (half a second) and moved it every hour for nothing
local function serverSide() return not (isClient and isClient()) end
S.ServerSide=serverSide
do local okT,Tick=pcall(require,'PRPGE_Tick');if serverSide() and okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() if not single() and S.PartOn('casino') then S.Broadcast() end end,120,'BankJackpot') end end
local function hourly() if not serverSide() then return end;pcall(S.Hourly);pcall(S.Daily) end
if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(function() if serverSide() then pcall(S.Tick) end end) end   -- 1.0.10: the live market
if Events and Events.EveryHours then Events.EveryHours.Add(hourly) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(hourly) end
if Events and Events.OnServerStarted then Events.OnServerStarted.Add(hourly) end
-- 1.0.9 (user): money in the bank counts at the traders. A price is paid with the money carried (the trader's currency)
-- first; what is missing comes from the account. The trader page shows both together.
function S.Spendable(p) local a=S.Account(p);if a and a.opened and S.Enabled() then return a.bal,a end;return 0,nil end
local okT,TS=pcall(require,'PRPGE_TradersServer')
if okT and type(TS)=='table' and TS.Money and TS.Charge and not TS._PRPGE_BANK then
 TS._PRPGE_BANK=true
 local money,charge=TS.Money,TS.Charge
 TS.Money=function(p,tr) local v=money(p,tr);local b=S.Spendable(p);return v+b end
 TS.Charge=function(p,amount,tr)
  amount=math.floor(tonumber(amount) or 0);if amount<=0 then return true end
  local have=money(p,tr);if have>=amount then return charge(p,amount,tr) end
  local bal,a=S.Spendable(p);if not a then return false end
  local spec=Cur.Spec(tr);local unit=Cur.IsDefault(spec) and 1 or spec.value
  local use=math.floor(math.min(have,amount)/unit)*unit   -- whole items of the currency carried
  local rest=amount-use;if bal<rest then return false end
  if use>0 and not charge(p,use,tr) then return false end
  a.bal=a.bal-rest;log(a,'pay',-rest,tr);return true
 end
end
PRPGE_SP_Bank=function(p,command,args) if not single() then return false end;return S.Handle(p,command,args) end
PRPGE_BankServer=S
return S
