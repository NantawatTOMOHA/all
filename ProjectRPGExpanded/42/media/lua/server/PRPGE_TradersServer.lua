-- v0.10.57/58: SURVIVOR.NET traders, server-authoritative (PDA Traders / Operations).
-- A trader works for a survivor who owns the trader's skill-tree node. Everything is
-- measured in in-game hours (world age, decided by the server):
--   * stock: 5 items to buy and 5 wanted, restocked every 3 in-game days;
--   * job board: 3 jobs; every in-game day the oldest leaves and a new one arrives,
--     accepted or not; extra work can be asked for (every 6 h) and she agrees more
--     often the more she trusts you;
--   * relationship -100..100 (starts at 0): accepting, trading and finishing jobs
--     raise it; declining and abandoning lower it; finishing a job for one trader
--     pleases her allies and annoys her rivals;
--   * mail: occasional, random and rate-limited (tips, chat, reminders, requests,
--     reactions); gifts for trusted survivors.
-- Base-game money: Base.Money bills and Base.MoneyBundle (100 bills; change given).
local T=require 'PRPGE_TradersData'
local Cur=require 'PRPGE_Currency'   -- Survivor PDA 1.0.9: the world's and each trader's currency
local Mail=require 'PRPGE_MailServer'
local Pool=require 'PRPGE_TraderPool'
local State=require 'RPG_Server_State'
local Commands=require 'RPG_Server_Commands'
local S={MODULE='PRPGETraders',STORE='PRPGE_Traders'}
-- v0.10.72: world settings (PDA settings page or sandbox).
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function mult(key) local v=tonumber(cfg(key,1));if not v or v~=v or v<0 then return 1 end;return v end
function S.Enabled() return cfg('TradersEnabled',true)~=false end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
function S.Hours()
 local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end)
 return ok and tonumber(h) or 0
end
local function user(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
function S.Reply(p,command,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',S.MODULE,command,args) end
 elseif p and sendServerCommand then sendServerCommand(p,S.MODULE,command,args) end
end
function S.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(S.STORE) or S._mem
 if not d then S._mem={};d=S._mem end
 d.users=d.users or {};d.next=tonumber(d.next) or 1
 return d
end
function S.User(d,u)
 local b=d.users[u]
 if not b then b={tr={},active={}};d.users[u]=b end
 b.tr=b.tr or {};b.active=b.active or {};b.mailOffers=b.mailOffers or {}
 b.offers=nil -- v0.10.57 offers: replaced by each trader's board
 return b
end
function S.Rel(b,id)
 local r=b.tr[id]
 if not r then r={v=2,rep=0,declines={}};b.tr[id]=r end
 if r.v~=2 then
  -- v0.10.57 used 0..1000: keep the same standing on the new -100..100 scale.
  r.rep=math.floor((tonumber(r.rep) or 0)/10);r.daily=nil;r.v=2
 end
 r.rep=T.Clamp(r.rep);r.declines=r.declines or {}
 return r
end
function S.Unlocked(p,id)
 local t=T.Get(id);if not t then return false end
 -- v0.10.72: with the skill tree switched off there are no nodes to buy: every trader is open.
 if cfg('SkillTreeEnabled',true)==false then return true end
 local ok,st=pcall(State.Ensure,p)
 return ok and type(st)=='table' and type(st.nodes)=='table' and st.nodes[t.node]==true
end
----------------------------------------------------------------------------
-- Deterministic choices (the same stock all cycle for the same survivor).
----------------------------------------------------------------------------
local function hash(s) local h=5381;for i=1,#s do h=(h*33+s:byte(i))%2147483647 end;return h end
local function rng(seed)
 local x=seed%2147483647;if x<=0 then x=x+2147483646 end
 return function(a,b) x=(x*16807)%2147483647;local f=(x-1)/2147483646;if a then return a+math.floor(f*(b-a+1)) end;return f end
end
S.rng=rng
local roll=function() return ZombRandFloat and ZombRandFloat(0,1) or 0 end
S.roll=roll
function S.Cycle(id,k) return math.floor(S.Hours()/T.Cycle(id or 'MD',k or 'sells')) end
-- v0.10.60: the shop and the wanted list restock on their own cycles.
function S.Stock(u,id,rel)
 local tier,info=T.Tier(rel.rep)
 local cs,cb=S.Cycle(id,'sells'),S.Cycle(id,'buys')
 local st=rel.stock
 if not st or st.keyS==nil then st={};rel.stock=st end
 local function pick(R,pool,count,qty,maxTier)
  local cand={};for i,e in ipairs(pool or {}) do if (e.tier or 1)<=maxTier then cand[#cand+1]=i end end
  local out={}
  for _=1,math.min(count,#cand) do local k=R(1,#cand);local i=table.remove(cand,k);local q=pool[i][qty];out[#out+1]={i=i,left=R(q[1],q[2])} end
  table.sort(out,function(a,c) return a.i<c.i end)
  return out
 end
 -- v0.10.72: an admin edit of her lists (Pool.Rev) restocks the shop and the wanted list.
 local pr=Pool.Rev(id)
 local ks=id..':'..cs..':'..tier..':'..pr
 if st.keyS~=ks then
  local new=pick(rng(hash(u..'|stock|'..id..'|'..cs..'|'..tier)),T.SELLS[id],T.OFFERS.sells,'stock',math.max(1,info.items))
  -- A level change within the cycle keeps the units already bought.
  if st.cycleS==cs and st.poolS==pr then for _,n in ipairs(new) do for _,o in ipairs(st.sells or {}) do if o.i==n.i then n.left=math.min(n.left,o.left) end end end end
  st.sells=new;st.keyS=ks;st.cycleS=cs;st.poolS=pr
 end
 if st.cycleB~=cb or (st.poolB or 0)~=pr then st.buys=pick(rng(hash(u..'|want|'..id..'|'..cb..(pr>0 and ('|'..pr) or ''))),T.BUYS[id],T.OFFERS.buys,'want',99);st.cycleB=cb;st.poolB=pr end
 return st
end
----------------------------------------------------------------------------
-- Money and items.
----------------------------------------------------------------------------
local function list(inv,t)
 local out={};local ok,l=pcall(function() return inv:getAllTypeRecurse(t) end)
 if ok and l then for i=0,l:size()-1 do out[#out+1]=l:get(i) end end
 return out
end
-- 1.0.8: items a survivor keeps on purpose are never handed over (each check alone: a missing method is no reason)
local function q(f) local ok,v=pcall(f);return ok and v==true end
-- in the hands, worn, on the belt / hotbar or holding something: never given, also when chosen in the PDA
local function hold(p,it)
 if q(function() return p:isEquipped(it) end) or q(function() return it:isEquipped() end) then return true end
 if q(function() return p:isAttachedItem(it) end) or q(function() return it:getAttachedSlot()>-1 end) then return true end
 if instanceof and instanceof(it,'InventoryContainer') and q(function() return it:getItemContainer():isEmpty()==false end) then return true end   -- a keyring with keys, a bag with things (only containers are asked)
 return false
end
S.Hold=hold
-- also kept unless chosen: favourites and keys put on a keyring (a custom name is no sign: the game names books,
-- comics, photos and dishes itself)
local function keep(p,it)
 if q(function() return it:isFavorite() end) or hold(p,it) then return true end
 if q(function() local c=it:getContainer();local ci=c and c:getContainingItem();return ci~=nil and tostring(ci:getType()):find('KeyRing')~=nil end) then return true end
 return false
end
S.kept=0
function S.Kept() return S.kept>0 end
PRPGE_TradersKept=S.Kept   -- read by the mail server without loading this module
local function usable(p,it)
 if keep(p,it) then S.kept=S.kept+1;return false end
 local ok,bad=pcall(function()
  if it.isFavorite and it:isFavorite() then return true end
  if p.isEquipped and p:isEquipped(it) then return true end
  if it.getCurrentUsesFloat and it.IsDrainable and it:IsDrainable() and it:getCurrentUsesFloat()<.95 then return true end
  return false
 end)
 return ok and not bad
end
-- 1.0.9: dollars carried in a trader's currency (tr nil: the world's; the game's money by default)
function S.Money(p,tr) return Cur.Value(p,Cur.Spec(tr)) end
local function remove(it)
 local c=it:getContainer();if not c then return end
 c:Remove(it);if sendRemoveItemFromContainer then pcall(sendRemoveItemFromContainer,c,it) end
end
function S.Give(p,t,n)
 local inv=p:getInventory();local given=0
 for _=1,n do
  local ok,it=pcall(function() return inv:AddItem(t) end)
  if ok and it then given=given+1;if sendAddItemToContainer then pcall(sendAddItemToContainer,inv,it) end end
 end
 return given
end
function S.Pay(p,amount,tr) amount=math.floor(amount);if amount<=0 then return end;Cur.Pay(p,amount,Cur.Spec(tr)) end   -- 1.0.9
function S.Charge(p,amount,tr) return Cur.Charge(p,amount,Cur.Spec(tr)) end   -- 1.0.9
function S.ChargeOld(p,amount)
 amount=math.floor(amount);if amount<=0 then return true end
 if S.Money(p)<amount then return false end
 local inv=p:getInventory();local need=amount
 for _,it in ipairs(list(inv,T.CURRENCY)) do if need<=0 then break end;remove(it);need=need-1 end
 while need>0 do
  local b=list(inv,T.BUNDLE)[1];if not b then return false end
  remove(b)
  if need<T.BUNDLE_VALUE then S.Give(p,T.CURRENCY,T.BUNDLE_VALUE-need);need=0 else need=need-T.BUNDLE_VALUE end
 end
 return true
end
-- Survivor PDA 1.0.4f: an item of a T.SAME group counts as any of its group (the asked type first)
local function members(inv,t)
 local out=list(inv,t);local g=T.SameOf and T.SameOf(t);if not g then return out end   -- 1.0.5: groups added at game start count too
 for _,x in ipairs(g) do if x~=t then for _,it in ipairs(list(inv,x)) do out[#out+1]=it end end end
 return out
end
S.Members=members
function S.Count(p,t)
 S.kept=0;local n=0;for _,it in ipairs(members(p:getInventory(),t)) do if usable(p,it) then n=n+1 end end;return n
end
-- 1.0.8: the copies the survivor chose in the PDA (their ids) go first, if still carried and not held; the rest
-- by the usual rule
function S.Chosen(p,pool,ids,n)
 local items,got={},{}
 if type(ids)~='table' then return items,got end
 local want,c={},0;for _,v in ipairs(ids) do local x=tonumber(v);if x and c<50 then want[x]=true;c=c+1 end end
 for _,it in ipairs(pool) do
  if #items>=n then break end
  local okI,id=pcall(function() return it:getID() end)
  if okI and want[id] and not got[it] then if hold(p,it) then S.kept=S.kept+1 else items[#items+1]=it;got[it]=true end end
 end
 return items,got
end
function S.Take(p,t,n,ids)
 S.kept=0;local pool=members(p:getInventory(),t);local items,got=S.Chosen(p,pool,ids,n)
 if type(ids)=='table' and #ids>0 and #items<math.min(n,#ids) then return false end   -- a chosen copy is gone or held: never another one
 for _,it in ipairs(pool) do if not got[it] and usable(p,it) then items[#items+1]=it end end
 if #items<n then return false end
 for k=1,n do remove(items[k]) end
 return true
end
-- Survivor PDA 1.0.4f: items by an ItemTag (a mission's "any book": every titled book is its own item type)
local function tagged(inv,tag)
 local out={};local okT,it=pcall(function() return ItemTag[tag] end);if not okT or not it or not ArrayList then return out end
 local ok,l=pcall(function() return inv:getAllTagRecurse(it,ArrayList.new()) end)
 if ok and l then for i=0,l:size()-1 do out[#out+1]=l:get(i) end end
 return out
end
-- or by a list of item types that are the same thing (a Gold Ring is one item type per finger)
local function anyOf(inv,types)
 local out={};for _,t in ipairs(types) do for _,it in ipairs(list(inv,t)) do out[#out+1]=it end end;return out
end
local function pick(p,g) if g.tag then return tagged(p:getInventory(),g.tag) end;local ts={g.t};for _,t in ipairs(g.alt or {}) do ts[#ts+1]=t end;return anyOf(p:getInventory(),ts) end
function S.CountAny(p,g) S.kept=0;local n=0;for _,it in ipairs(pick(p,g)) do if usable(p,it) then n=n+1 end end;return n end
function S.TakeAny(p,g,n)
 S.kept=0;local items={};for _,it in ipairs(pick(p,g)) do if usable(p,it) then items[#items+1]=it end end
 if #items<n then return false end
 for k=1,n do remove(items[k]) end
 return true
end
----------------------------------------------------------------------------
-- Prices and relationship.
----------------------------------------------------------------------------
-- v0.10.72: x TraderPriceMult (what you pay) and x TraderPayMult (what she pays you).
function S.BuyPrice(e,tier) local m=T.TIERS[tier].price or 0;return math.max(1,math.floor(e.price*T.ShopMult(e)*(1+m)*mult('TraderPriceMult')+.5)) end
function S.SellPrice(e,tier) local m=T.TIERS[tier].pay or 0;return math.max(1,math.floor(e.price*(T.PAY_MULT or 1)*(1+m)*mult('TraderPayMult')+.5)) end   -- v0.10.82: x PAY_MULT
function S.AddRep(rel,n) rel.rep=T.Clamp(rel.rep+n);return rel.rep end
-- v0.10.62: a shut shop (Distrust mood) and deals (Trusted / Family).
function S.Shut(rel,now) return rel~=nil and rel.shutUntil~=nil and (now or S.Hours())<rel.shutUntil end
function S.DealPct(rel,st,i) local dl=rel and rel.deal;if dl and st and dl.key==st.keyS and dl.i==i then return dl.pct end end
-- v0.10.88: an active discount voucher lowers every item of her shop (the larger of voucher and deal counts).
function S.VoucherPct(rel,now) local v=rel and rel.voucher;if v and (now or S.Hours())<(tonumber(v.untilH) or 0) then return tonumber(v.pct) or 0 end end
function S.ShopPrice(rel,st,i,e,tier)
 local base=S.BuyPrice(e,tier);local pct=S.DealPct(rel,st,i);local kind=pct and 'deal' or nil;local vp=S.VoucherPct(rel)
 if vp and vp>(pct or 0) then pct=vp;kind='voucher' end
 if pct then return math.max(1,math.floor(base*(1-pct)+.5)),pct,kind end;return base
end
----------------------------------------------------------------------------
-- Mail: random and rate-limited (welcome and gifts always arrive).
----------------------------------------------------------------------------
function S.Mail(u,id,ev,extra)
 local t=T.Get(id);if not t then return end
 if not S.Enabled() or cfg('MailEnabled',true)==false then return nil end
 local f={sys='Trader',fn=t.name,tr=id,ev=ev}
 for k,v in pairs(extra or {}) do f[k]=v end
 return Mail.SystemMail(u,f)
end
function S.Ambient(u,id,rel,cat,extra)
 local n=((T.AMBIENT[id] or {})[cat]) or 1
 extra=extra or {};extra.cat=cat;extra.n=1+math.floor(roll()*n)%n;extra.band=T.Band(rel.rep)
 rel.lastMail=S.Hours()
 return S.Mail(u,id,'Ambient',extra)
end
-- v0.10.88: gifts by mail. Money as bills / bundles; a voucher is claimed in the mail like an item.
function S.MoneyGift(amount,tr) return Cur.Gift(amount,Cur.Spec(tr)) end   -- 1.0.9: in the trader's currency
function S.MoneyGiftOld(amount)
 amount=math.floor(tonumber(amount) or 0);local g={};local nb=math.floor(amount/T.BUNDLE_VALUE);local nc=amount-nb*T.BUNDLE_VALUE
 if nb>0 then g[#g+1]={t=T.BUNDLE,n=nb} end;if nc>0 then g[#g+1]={t=T.CURRENCY,n=nc} end;return g
end
function S.OfferVoucher(u,id,kind,pct,h)
 if not pct or pct<=0 then return nil end
 return S.Mail(u,id,'Voucher'..kind,{gift={{v=1,tr=id,pct=pct,h=h}}})
end
-- Claimed: the countdown starts now (an active voucher of hers keeps the larger discount and the later end).
function S.Voucher(u,g)
 local id=tostring(g.tr or '');if not T.Get(id) then return false end
 local d=S.Data();local b=S.User(d,u);local rel=S.Rel(b,id);local now=S.Hours()
 local pct=math.max(0,math.min(.5,tonumber(g.pct) or 0));local h=math.max(1,tonumber(g.h) or 24);local v=rel.voucher
 if v and now<(tonumber(v.untilH) or 0) then v.pct=math.max(tonumber(v.pct) or 0,pct);v.untilH=math.max(v.untilH,now+h)
 else rel.voucher={pct=pct,untilH=now+h} end
 return true
end
-- Over: back to her normal prices, and she says so.
function S.VoucherTick(u,id,rel,now)
 local v=rel.voucher;if v and (now or S.Hours())>=(tonumber(v.untilH) or 0) then rel.voucher=nil;S.Mail(u,id,'VoucherEnd',{});return true end
 return false
end
-- First time at a closer level (Friendly, Trusted, Family): a voucher. The level you had before v0.10.88 counts as seen.
function S.CheckTier(u,id,rel)
 local tier=T.Tier(rel.rep);if rel.bestTier==nil then rel.bestTier=tier;return end
 if tier>rel.bestTier then
  rel.bestTier=tier;local pc=T.VOUCHER.tier.pct[tier]
  if pc then S.OfferVoucher(u,id,'Rel',pc,T.VOUCHER.tier.hours) end
 end
end
function S.EventMail(u,id,rel,ev,extra,r)
 local chance=T.EVENT_CHANCE[ev] or 0;local now=S.Hours()
 if chance<1 and rel.lastMail and now-rel.lastMail<T.EVENT_GAP then return nil end
 if (r or roll())>=chance then return nil end
 rel.lastMail=now
 -- What she writes depends on how she feels about you right now (the band) and one of
 -- her variants for that moment.
 extra=extra or {};extra.band=T.Band(rel.rep)
 local nv=((T.EVENT_N or {})[id] or {})[ev] or 1;extra.n=extra.n or (nv>1 and 1+math.floor(roll()*nv)%nv or 1)
 return S.Mail(u,id,ev,extra)
end
----------------------------------------------------------------------------
-- Jobs.
----------------------------------------------------------------------------
local function kills(p) local ok,v=pcall(function() return p:getZombieKills() end);return ok and tonumber(v) or 0 end
local function alive(p) local ok,v=pcall(function() return p:getHoursSurvived() end);return ok and tonumber(v) or 0 end
function S.Progress(p,m)
 if m.kind=='kill' then
  -- 1.0.3: real kills (PRPGE_KillGuard), not the game's counter a modded gun can raise; a job taken before
  -- keeps the progress it had
  local real=require('PRPGE_KillGuard').RealKills(p)
  if m.realBase==nil then m.realBase=real-math.min(m.n,math.max(0,kills(p)-(m.base or kills(p)))) end
  return math.min(m.n,math.max(0,real-m.realBase))
 end
 if m.kind=='survive' then return math.min(m.n,math.max(0,math.floor(alive(p)-(m.base or alive(p))))) end
 return math.min(m.n,S.Count(p,m.item))
end
function S.Reward(m,tier)
 -- v0.10.72: money and XP x TraderRewardMult (0 = only the relationship).
 local k=(1+(T.TIERS[tier].bonus or 0))*mult('TraderRewardMult')
 return {money=math.floor((m.money or 0)*k),rep=(m.rep or 0)+T.REP.complete,xp=math.floor((m.xp or 0)*k),sp=m.sp or 0}
end
local function find(listT,mid) for i,m in ipairs(listT) do if m.mid==mid then return i,m end end end
-- A new job from the trader's pool for the survivor's level (not one already on the board or taken).
function S.NewJob(d,b,u,id,rel,salt)
 local tier=math.max(2,(T.Tier(rel.rep)))  -- v0.10.62: Hostile still gets the simplest jobs
 local taken={};for _,m in ipairs(b.active) do taken[m.tid]=true end
 for _,m in ipairs(rel.board and rel.board.offers or {}) do taken[m.tid]=true end
 for _,m in ipairs(b.mailOffers or {}) do taken[m.tid]=true end
 local cand={};for _,e in ipairs(T.MISSIONS[id] or {}) do if (e.minTier or 1)<=tier and not taken[e.id] then cand[#cand+1]=e end end
 if #cand==0 then return nil end
 local R=rng(hash(u..'|job|'..id..'|'..tostring(d.next)..'|'..tostring(salt or '')))
 local e=cand[R(1,#cand)]
 -- Better levels ask for more and pay more (the level bonus applies on completion).
 local lo,hi=e.n[1],e.n[2];local f=math.max(0,math.min(1,(tier-2)/4))
 local n=math.max(1,math.floor(lo+(hi-lo)*f+R(0,math.max(0,math.floor((hi-lo)/4)))))
 if e.kind=='survive' then n=math.min(n,hi) end   -- (1.0.12) never more hours than its story says
 -- v0.10.72: how much a job asks for, x TraderJobSizeMult (the reward follows the amount).
 n=math.max(1,math.floor(n*mult('TraderJobSizeMult')+.5))
 -- v0.10.60: the reward follows how hard the job is (T.JobReward).
 local rw=T.JobReward(id,e,n)
 local m={mid=d.next,tid=e.id,tr=id,kind=e.kind,item=e.item,n=n,money=rw.money,rep=rw.rep,xp=rw.xp,sp=rw.sp,at=S.Hours()}
 d.next=d.next+1
 return m
end
-- The board: full at first; every BOARD_HOURS the oldest job leaves and a new one comes.
function S.Board(d,b,u,id,rel)
 local now=S.Hours();rel.board=rel.board or {offers={}}
 local bd=rel.board;bd.offers=bd.offers or {}
 if not bd.rotateAt then
  bd.rotateAt=now+T.Cycle(id,'board')
  -- v0.10.60: a newly unlocked trader has one job; the board fills one job per cycle.
  local m=S.NewJob(d,b,u,id,rel,'init1');if m then bd.offers[#bd.offers+1]=m end
 end
 local steps=0
 while now>=bd.rotateAt and steps<T.BOARD do
  steps=steps+1
  if #bd.offers>=T.BOARD then table.remove(bd.offers,1) end
  local m=S.NewJob(d,b,u,id,rel,'rot'..bd.rotateAt);if m then bd.offers[#bd.offers+1]=m end
  bd.rotateAt=bd.rotateAt+T.Cycle(id,'board')
 end
 if now>=bd.rotateAt then local c=T.Cycle(id,'board');bd.rotateAt=now+c-((now-bd.rotateAt)%c) end
 return bd
end
----------------------------------------------------------------------------
-- Snapshot for the PDA.
----------------------------------------------------------------------------
local function view(p,m,tier)
 local v={};for k,x in pairs(m) do v[k]=x end
 v.progress=S.Progress(p,m);v.reward=S.Reward(m,tier)
 return v
end
function S.Snapshot(p)
 -- v0.10.72: traders switched off: nothing to show (her data is kept for later).
 if not S.Enabled() then return {traders={},active={},offers={},money=S.Money(p),hours=S.Hours(),disabled=true} end
 local d=S.Data();local u=user(p);local b=S.User(d,u);local now=S.Hours()
 local out={traders={},active={},money=S.Money(p),hours=now}
 for _,id in ipairs(T.ORDER) do
  local t=T.Get(id);local unlocked=S.Unlocked(p,id);local rel=S.Rel(b,id)
  local tier=T.Tier(rel.rep)
  local e={id=id,unlocked=unlocked,active=t.active,rep=rel.rep,tier=tier,band=T.Band(rel.rep)}
  e.money=S.Money(p,id);local cs=Cur.Spec(id);if not Cur.IsDefault(cs) then e.cur={item=cs.item,value=cs.value} end   -- 1.0.9
  if unlocked and t.active then
   if not rel.welcomed then rel.welcomed=true;S.Mail(u,id,'Welcome',{band=T.Band(rel.rep)}) end
   e.shutIn=S.Shut(rel,now) and rel.shutUntil-now or nil
   e.closed=tier<=1 or e.shutIn~=nil
   S.VoucherTick(u,id,rel,now);S.CheckTier(u,id,rel)   -- v0.10.88
   local vp=S.VoucherPct(rel,now);if vp then e.voucher={pct=vp,left=rel.voucher.untilH-now} end
   local st=S.Stock(u,id,rel)
   e.sellsIn=(st.cycleS+1)*T.Cycle(id,'sells')-now;e.buysIn=(st.cycleB+1)*T.Cycle(id,'buys')-now;e.restockIn=e.sellsIn
   e.sellsEvery=T.Cycle(id,'sells');e.buysEvery=T.Cycle(id,'buys');e.boardEvery=T.Cycle(id,'board')
   e.sells={};for _,o in ipairs(st.sells) do local x=T.SELLS[id][o.i];local pr,dp,dk=S.ShopPrice(rel,st,o.i,x,tier);e.sells[#e.sells+1]={i=o.i,item=x.item,price=pr,deal=dp,voucher=dk=='voucher' or nil,base=S.BuyPrice(x,3),left=o.left,tier=x.tier} end
   e.buys={};for _,o in ipairs(st.buys) do local x=T.BUYS[id][o.i];e.buys[#e.buys+1]={i=o.i,item=x.item,price=S.SellPrice(x,tier),left=o.left,have=S.Count(p,x.item)} end
   local bd=S.Board(d,b,u,id,rel)
   e.board={};for _,m in ipairs(bd.offers) do e.board[#e.board+1]=view(p,m,tier) end
   e.rotateIn=bd.rotateAt-now;e.extraIn=math.max(0,(rel.extraAt or 0)-now)
  end
  out.traders[#out.traders+1]=e
 end
 for _,m in ipairs(b.active) do out.active[#out.active+1]=view(p,m,T.Tier(S.Rel(b,m.tr).rep)) end
 -- v0.10.60: job offers that came by mail (Operations); expired ones leave.
 do local cd=Cur.Data();out.currency={world=cd.world,traders=cd.traders} end   -- 1.0.9: the currencies for the client
 out.offers={}
 for i=#b.mailOffers,1,-1 do if (b.mailOffers[i].expires or now+1)<=now then table.remove(b.mailOffers,i) end end
 for _,m in ipairs(b.mailOffers) do local v=view(p,m,T.Tier(S.Rel(b,m.tr).rep));v.expiresIn=(m.expires or now)-now;out.offers[#out.offers+1]=v end
 return out
end
function S.Sync(p) S.Reply(p,'State',S.Snapshot(p)) end
----------------------------------------------------------------------------
-- Commands: nil = done, else an error code (UI_PRPGE_<code>).
----------------------------------------------------------------------------
local function ready(p,id)
 local t=T.Get(id);if not t then return nil,'TrUnknown' end
 if not S.Unlocked(p,id) then return nil,'TrLocked' end
 if not t.active then return nil,'TrSoon' end
 return t
end
local function trade(u,id,rel,r)
 rel.trades=(rel.trades or 0)+1
 if rel.trades%T.TRADE_EVERY~=0 then return false end
 S.AddRep(rel,T.REP.trade)
 if (r or roll())<T.TRADE_MAIL then S.Ambient(u,id,rel,'Trade') end
 return true
end
S.Trade=trade
function S.Buy(p,a)
 local t,e=ready(p,a.tr);if not t then return e end
 local d=S.Data();local u=user(p);local b=S.User(d,u);local rel=S.Rel(b,t.id);local tier=T.Tier(rel.rep)
 if tier<=1 then return 'TrClosed' end
 if S.Shut(rel) then return 'TrClosedTemp' end
 local st=S.Stock(u,t.id,rel);local qty=math.floor(tonumber(a.qty) or 1)
 if qty<1 or qty>20 then return 'TrBadQty' end
 local o;for _,x in ipairs(st.sells) do if x.i==tonumber(a.i) then o=x end end
 if not o then return 'TrNoOffer' end
 if o.left<qty then return 'TrNoStock' end
 local entry=T.SELLS[t.id][o.i];if not entry then return 'TrNoOffer' end
 local cost=S.ShopPrice(rel,st,o.i,entry,tier)*qty
 if not S.Charge(p,cost,t.id) then return 'TrNoMoney' end
 S.Give(p,entry.item,qty);o.left=o.left-qty;trade(u,t.id,rel)
 -- v0.10.88: a good customer gets a voucher every $2000 spent at her shop.
 rel.spent=(rel.spent or 0)+cost;local vs=T.VOUCHER.spend
 if rel.spent>=vs.every then rel.spent=rel.spent-vs.every;S.OfferVoucher(u,t.id,'Spend',vs.pct,vs.hours) end
 S.CheckTier(u,t.id,rel)
 return nil,{item=entry.item,qty=qty,money=cost}  -- v0.10.64: for the transfer scene
end
function S.Sell(p,a)
 local t,e=ready(p,a.tr);if not t then return e end
 local d=S.Data();local u=user(p);local b=S.User(d,u);local rel=S.Rel(b,t.id);local tier=T.Tier(rel.rep)
 if tier<=1 then return 'TrClosed' end
 if S.Shut(rel) then return 'TrClosedTemp' end
 local st=S.Stock(u,t.id,rel);local qty=math.floor(tonumber(a.qty) or 1)
 if qty<1 or qty>50 then return 'TrBadQty' end
 local o;for _,x in ipairs(st.buys) do if x.i==tonumber(a.i) then o=x end end
 if not o then return 'TrNoOffer' end
 if o.left<qty then return 'TrNoStock' end
 local entry=T.BUYS[t.id][o.i];if not entry then return 'TrNoOffer' end
 if not S.Take(p,entry.item,qty,a.ids) then return S.kept>0 and 'TrItemsKept' or 'TrNoItems' end
 local pay=S.SellPrice(entry,tier)*qty
 S.Pay(p,pay,t.id);o.left=o.left-qty;trade(u,t.id,rel)
 return nil,{item=entry.item,qty=qty,money=pay}  -- v0.10.64: for the transfer scene
end
-- v0.10.60: talking pleases her (+1), then not again for a while (3-24 h, hidden);
-- sometimes she writes to you afterwards (a chat mail).
function S.Talk(p,a,r1,r2,r3)
 local t,e=ready(p,a.tr);if not t then return e end
 local d=S.Data();local u=user(p);local b=S.User(d,u);local rel=S.Rel(b,t.id);local now=S.Hours()
 if rel.talkAt and now<rel.talkAt then return nil,{gain=0} end
 S.AddRep(rel,T.TALK.rep);rel.talkAt=now+T.TALK.min+(T.TALK.max-T.TALK.min)*(r1 or roll())
 if (r2 or roll())<T.TALK.mail and (not rel.lastMail or now-rel.lastMail>=T.EVENT_GAP) then S.Ambient(u,t.id,rel,T.Tier(rel.rep)<=2 and 'Grudge' or 'Chat') end
 return nil,{gain=T.TALK.rep}
end
-- Extra work: only with room on the board, every EXTRA_HOURS; she agrees by trust.
function S.Extra(p,a,r)
 local t,e=ready(p,a.tr);if not t then return e end
 local d=S.Data();local u=user(p);local b=S.User(d,u);local rel=S.Rel(b,t.id);local now=S.Hours()
 local tier,info=T.Tier(rel.rep)
 -- v0.10.62: her jobs stay open even when she will not trade (trust can be earned back).
 local bd=S.Board(d,b,u,t.id,rel)
 if #bd.offers>=T.BOARD then return 'TrBoardFull' end
 if rel.extraAt and now<rel.extraAt then return 'TrExtraWait' end
 rel.extraAt=now+T.EXTRA_HOURS
 if (r or roll())>=info.extra then return 'TrExtraNo' end
 local m=S.NewJob(d,b,u,t.id,rel,'extra'..now);if not m then return 'TrNoJob' end
 bd.offers[#bd.offers+1]=m
 return nil
end
local function boardOf(b,mid)
 local i0,m0=find(b.mailOffers or {},mid);if m0 then return {offers=b.mailOffers},i0,m0,m0.tr end
 for id,rel in pairs(b.tr) do
  local bd=rel.board;if bd then local i,m=find(bd.offers or {},mid);if m then return bd,i,m,id end end
 end
end
function S.Accept(p,a)
 local d=S.Data();local b=S.User(d,user(p));local bd,i,m=boardOf(b,tonumber(a.mid))
 if not m then return 'TrNoMission' end
 if #b.active>=T.MAX_ACTIVE then return 'TrFull' end
 table.remove(bd.offers,i)
 m.base=m.kind=='kill' and kills(p) or m.kind=='survive' and alive(p) or nil;m.acceptedAt=S.Hours()
 if m.kind=='kill' then m.realBase=require('PRPGE_KillGuard').RealKills(p) end   -- 1.0.3
 b.active[#b.active+1]=m
 S.AddRep(S.Rel(b,m.tr),T.REP.accept)
 return nil
end
local function displeased(u,rel,id,ev,mission)
 local now=S.Hours();local recent={}
 for _,h in ipairs(rel.declines) do if now-h<24 then recent[#recent+1]=h end end
 recent[#recent+1]=now;rel.declines=recent
 if ev=='Decline' and #recent>=3 then ev='Threat' end
 S.EventMail(u,id,rel,ev,{mission=mission})  -- v0.10.64: the job, for texts that name it
end
function S.Decline(p,a)
 local d=S.Data();local u=user(p);local b=S.User(d,u);local bd,i,m=boardOf(b,tonumber(a.mid))
 if not m then return 'TrNoMission' end
 table.remove(bd.offers,i);local rel=S.Rel(b,m.tr);S.AddRep(rel,T.REP.declineOffer);displeased(u,rel,m.tr,'Decline',m.tid)
 return nil
end
function S.Abandon(p,a)
 local d=S.Data();local u=user(p);local b=S.User(d,u);local i,m=find(b.active,tonumber(a.mid))
 if not m then return 'TrNoMission' end
 table.remove(b.active,i);local rel=S.Rel(b,m.tr);S.AddRep(rel,T.REP.abandon);displeased(u,rel,m.tr,'Abandon',m.tid)
 return nil
end
-- Finishing a job also moves the other traders. v0.10.63: a trader with a STANCE row counts
-- the jobs you finish for each other trader and reacts every few of them (T.STANCE_RULE);
-- the others keep the old per-job links.
function S.Links(p,u,b,id)
 local changes={}
 for _,other in ipairs(T.ORDER) do
  if other~=id and T.STANCE[other] then
   local st=T.Stance(other,id);local rule=st and T.STANCE_RULE[st]
   if rule then
    local rel=S.Rel(b,other);rel.seen=rel.seen or {};local c=(tonumber(rel.seen[id]) or 0)+1
    if c>=rule.every then
     c=0;S.AddRep(rel,rule.rep);changes[other]=rule.rep>0 and 1 or -1
     local ev=st=='ally' and ('Ally'..id) or rule.ev
     if ev and T.EVENT_CHANCE[ev] and T.Active(other) and S.Unlocked(p,other) then S.EventMail(u,other,rel,ev,{about=id}) end
    end
    rel.seen[id]=c
   end
  else
  local l=T.Link(id,other)
  if other~=id and l~=0 then
   local rel=S.Rel(b,other);S.AddRep(rel,l>0 and T.LINK_GAIN or T.LINK_LOSS);changes[other]=l
   if l<0 and T.Active(other) and S.Unlocked(p,other) then S.EventMail(u,other,rel,'Rival',{about=id}) end
  end
  end
 end
 return changes
end
function S.TurnIn(p,a)
 local d=S.Data();local u=user(p);local b=S.User(d,u);local i,m=find(b.active,tonumber(a.mid))
 if not m then return 'TrNoMission' end
 if S.Progress(p,m)<m.n then return 'TrNotDone' end
 if (m.kind=='deliver' or m.kind=='craft' or m.kind=='recover') and not S.Take(p,m.item,m.n,a.ids) then return S.kept>0 and 'TrItemsKept' or 'TrNoItems' end
 table.remove(b.active,i)
 local rel=S.Rel(b,m.tr);local r=S.Reward(m,T.Tier(rel.rep))
 S.AddRep(rel,r.rep)   -- v0.10.88: the payment goes with her thank-you mail (below)
 if r.xp>0 then pcall(Commands.GiveXP,p,r.xp) end
 if r.sp>0 then
  local ok,st=pcall(State.Ensure,p)
  if ok and st then st.skillPoints=(tonumber(st.skillPoints) or 0)+r.sp;pcall(Commands.SyncPlayer,p) end
 end
 S.Links(p,u,b,m.tr)
 -- v0.10.88: the payment comes attached to her thank-you mail (claimed in the mail); mail off: paid at once.
 if r.money>0 then
  local nv=((T.EVENT_N or {})[m.tr] or {}).Thanks or 1
  local gm=S.Mail(u,m.tr,'Thanks',{money=r.money,mission=m.tid,band=T.Band(rel.rep),n=1+math.floor(roll()*nv)%nv,gift=S.MoneyGift(r.money,m.tr)})
  if gm then rel.lastMail=S.Hours();r.mailed=true else S.Pay(p,r.money,m.tr) end
 else S.EventMail(u,m.tr,rel,'Thanks',{money=r.money,mission=m.tid}) end
 -- discount vouchers: sometimes after a job (more likely the closer you are), and on reaching a closer level
 local tier=T.Tier(rel.rep);local vj=T.VOUCHER.job
 if vj.chance[tier] and roll()<vj.chance[tier] then S.OfferVoucher(u,m.tr,'Job',vj.pct[tier],vj.hours) end
 S.CheckTier(u,m.tr,rel)
 -- v0.10.100: what was handed in, for the delivery scene on the client
 if m.kind=='deliver' or m.kind=='craft' or m.kind=='recover' then r.item=m.item;r.qty=m.n;r.tr=m.tr end
 return nil,r
end
----------------------------------------------------------------------------
-- Hourly life: gifts and occasional mail.
----------------------------------------------------------------------------
function S.Hourly(p,rolls)
 if not S.Enabled() then return {} end
 local d=S.Data();local u=user(p);local b=d.users[u];if not b then return {} end
 local now=S.Hours();local sent={}
 local function r(k) return rolls and rolls[k] or roll() end
 for _,id in ipairs(T.ORDER) do
  local t=T.Get(id);local rel=b.tr[id]
  if t.active and rel and S.Unlocked(p,id) then
   S.Rel(b,id);local tier,info=T.Tier(rel.rep)
   -- v0.10.62: her mood. Distrust: she may shut her shop to you for hours or days.
   if tier==2 and not S.Shut(rel,now) and r('shut')<T.ShutChance(rel.rep) then rel.shutUntil=now+T.ShutHours(rel.rep,r('shutlen'));sent[#sent+1]='Shut' end
   -- Trusted / Family: a deal on one item until her shop changes.
   local st=rel.stock
   if T.DEAL.chance[tier] and st and st.sells and #st.sells>0 and not (rel.deal and rel.deal.key==st.keyS) and r('deal')<T.DEAL.chance[tier] then
    local o=st.sells[1+math.floor(r('dealitem')*#st.sells)%#st.sells];local pr=T.DEAL.pct[tier]
    rel.deal={key=st.keyS,i=o.i,pct=(pr[1]+(pr[2]-pr[1])*r('dealpct'))/100};sent[#sent+1]='Deal'
   end
   if info.gift and (not rel.lastGift or now-rel.lastGift>=T.GIFT_HOURS) and r('gift')<T.GIFT_CHANCE then
    local cand={};for _,e in ipairs(T.SELLS[id] or {}) do if (e.tier or 1)<=info.items then cand[#cand+1]=e end end
    if #cand>0 then
     local e=cand[ZombRand and ZombRand(#cand)+1 or 1]
     rel.lastGift=now;rel.lastMail=now;local gm=S.Mail(u,id,'Gift',{gift={{t=e.item,n=1}},item=e.item,band=T.Band(rel.rep),n=1+math.floor(r('n')*((T.EVENT_N[id] or {}).Gift or 1))%((T.EVENT_N[id] or {}).Gift or 1)});if not gm then S.Give(p,e.item,1) end;sent[#sent+1]='Gift'   -- v0.10.88: attached
    end
   elseif (not rel.lastMail or now-rel.lastMail>=T.MAIL_HOURS) and r('mail')<T.MAIL_CHANCE then
    -- What she writes about: a job of hers left for long, something you carry that she
    -- wants, or just a tip / a chat.
    local cat,extra='Tip',{}
    for _,m in ipairs(b.active) do if m.tr==id and now-(m.acceptedAt or now)>=24 then cat='Reminder';extra.mission=m.tid end end
    if cat~='Reminder' and rel.stock then
     for _,o in ipairs(rel.stock.buys or {}) do local x=T.BUYS[id][o.i];if x and o.left>0 and S.Count(p,x.item)>0 then cat='Request';extra.item=x.item end end
    end
    if cat=='Tip' and r('chat')<.5 then cat='Chat' end
    -- v0.10.62: low trust - mostly resentment, never warm chat.
    if tier<=2 and (cat=='Tip' or cat=='Chat') and r('grudge')<T.GRUDGE then cat='Grudge' end
    -- v0.10.70: or gossip about another trader (praise 'P' or a complaint 'N' in place of the band).
    local band=T.Band(rel.rep);local n=(T.AMBIENT[id] or {})[cat] or 1
    if (cat=='Tip' or cat=='Chat') and T.GOSSIP and r('gossip')<T.GOSSIP then
     local ab,pol=T.Gossip(id,r('gosabout'),r('gospol'))
     if ab then cat='Gos'..ab;band=pol;n=T.GOSSIP_N end
    end
    extra.cat=cat;extra.n=1+math.floor(r('n')*n)%n;extra.band=band
    -- v0.10.100: idle talk (not reminders or requests) a little rarer; no mail this hour, no wait either
    if cat~='Reminder' and cat~='Request' and r('chatter')>=(T.CHATTER or 1) then
    else rel.lastMail=now;S.Mail(u,id,'Ambient',extra);sent[#sent+1]=cat end
   elseif tier>1 and (not rel.offerAt or now-rel.offerAt>=T.OFFER_GAP) and r('offer')<(T.OFFER_CHANCE[tier] or 0) then
    -- v0.10.60: a job offer by mail; it waits in Operations. Full: she says you look busy.
    rel.offerAt=now
    if #b.mailOffers>=T.MAIL_OFFERS or #b.active>=T.MAX_ACTIVE then S.Ambient(u,id,rel,'Busy');sent[#sent+1]='Busy'
    else
     local m=S.NewJob(d,b,u,id,rel,'mail'..now)
     if m then m.expires=now+T.OFFER_HOURS;m.mail=true;b.mailOffers[#b.mailOffers+1]=m;S.Ambient(u,id,rel,'JobOffer',{mission=m.tid});sent[#sent+1]='JobOffer' end
    end
   end
  end
 end
 return sent
end
local HANDLERS={Sync=function(p) S.Sync(p) end}
for name,fn in pairs({Buy=S.Buy,Sell=S.Sell,Extra=S.Extra,Accept=S.Accept,Decline=S.Decline,Abandon=S.Abandon,TurnIn=S.TurnIn,Talk=S.Talk}) do
 HANDLERS[name]=function(p,a)
  local e,extra
  if S.Enabled() then e,extra=(S[name] or fn)(p,a) else e='FeatureDisabled' end   -- 1.0.11: the current function (PRPGE_TraderPlaces wraps some)
  S.Reply(p,'Result',{ok=e==nil,code=e or (type(extra)=='table' and extra.mailed and 'TrTurnInMailed') or ('Tr'..name..'Ok'),op=name,tr=a.tr,mid=a.mid,reward=extra})
  S.Sync(p)
 end
end
local last=require('PRPGE_PlayerTables').New('TradersServer.rate')   -- v0.10.86
function S.Handle(p,command,args)
 local h=HANDLERS[command];if not h or not p then return false end
 local t=ms();local l=last[p];if l and t-l.at<1000 then l.n=l.n+1;if l.n>4 then return false end else last[p]={at=t,n=1} end
 local ok,err=pcall(h,p,type(args)=='table' and args or {})
 if not ok then print('[PRPGE Traders] '..tostring(command)..': '..tostring(err)) end
 return ok
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==S.MODULE then S.Handle(p,command,args) end end)
end
if Events and Events.EveryHours then
 Events.EveryHours.Add(function()
  if isClient and isClient() then return end   -- 1.0.9: the server's job (the game loads this file on clients too)
  if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then pcall(S.Hourly,p) end;return end
  if getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do pcall(S.Hourly,l:get(i)) end end end
 end)
end
PRPGE_SP_Traders=function(p,command,args) if not single() then return false end;return S.Handle(p,command,args) end
-- v0.10.78: buying a trader node opens her shop right away: the client hears the shop open, her welcome
-- mail is written and sent now and the traders state follows (no need to change PDA tab first).
if not Commands._PRPGE_TRADER_OPEN_78 then
 local previous=Commands.ToggleNode
 if type(previous)=='function' then
  Commands.ToggleNode=function(player,args)
   local before={};for _,id in ipairs(T.ORDER) do before[id]=S.Unlocked(player,id) end
   local r=previous(player,args)
   if S.Enabled() then
    local opened={};for _,id in ipairs(T.ORDER) do if not before[id] and S.Unlocked(player,id) and T.Active(id) then opened[#opened+1]=id end end
    if #opened>0 then
     for _,id in ipairs(opened) do S.Reply(player,'Unlocked',{tr=id}) end
     pcall(S.Sync,player)
    end
   end
   return r
  end
  Commands._PRPGE_TRADER_OPEN_78=true
 end
end
-- (1.0.12, user) a trader job pays at most $150 with the trust bonus (x the TraderRewardMult setting)
do local rw0=S.Reward
 function S.Reward(m,tier)
  local r=rw0(m,tier)
  if type(r)=='table' and tonumber(r.money) then r.money=math.min(r.money,math.floor((T.PAY_HI or 150)*mult('TraderRewardMult'))) end
  -- (second balance) XP at most T.XP_HI with the trust bonus (jobs taken before keep no bigger XP), the job's own relationship
  if type(r)=='table' and tonumber(r.xp) then r.xp=math.min(r.xp,math.floor((T.XP_HI or 500)*mult('TraderRewardMult'))) end
  if type(r)=='table' and type(m)=='table' and tonumber(m.rep) then r.rep=math.max(1,math.min(4,math.floor(tonumber(m.rep)))) end
  return r
 end
end
return S
