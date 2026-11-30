-- Survivor PDA 1.0.12 (player requests, user): the PAWN of the SURVIVOR.NET BANK. Ambrose Whitlock, the pawnbroker, opens
-- only on the WEEKEND (Saturday and Sunday of the game's calendar; BankPawnEveryDay opens him every day). Each weekend he
-- wants 5 KINDS of valuables (of PD.CATS: gold, silver, coins, gems, rings, necklaces ...) - a kind takes every item of it
-- (every ring of the game when he asks for rings) - and pays a price rolled for that weekend: an item of base worth v
-- pays at the roll of its best wanted kind: bullion (bars, sheets, coins, loose gems) 2.5 - 12.5 v (a gold bar $1,000 - $5,000),
-- everything else 0.5 - 2 v (a gold ring $12 - $50); one roll a kind, high rolls rarer. A piece counts for its own kind, its
-- metal (gold / silver) and its stone (gems). Open all weekend, day and night (Saturday 00:00 - Sunday 24:00).
-- This file is shared: the list, the calendar, the prices of an offer and which carried items are taken (main inventory
-- and bags; never worn, equipped, attached or favourite). The server decides (server/PRPGE_BankPawn.lua).
local D=require 'PRPGE_PlayerTradeData'
local PD={}
PD.NAME='Ambrose Whitlock'
-- his 3D look (user: an old pawn shop owner, very unique): white hair with a bald top and a white pointed goatee under
-- a gangster fedora, a monocle, a white formal shirt with a bow tie and a burgundy waistcoat, suit trousers and polished
-- shoes, the pawnbroker's own gold (a diamond chain, a diamond ring, an expensive watch). No trader wears any of these
-- pieces, his hair or his beard; one body slot each; every piece with a fixed texture (vanilla picks one at random).
PD.LOOK={f=false,skin=1,hair='Baldspot',beard='PointyChin',hc={.90,.89,.86},
 worn={'Base.Hat_Fedora_Delmonte','Base.Glasses_MonocleRight','Base.Shirt_FormalWhite','Base.Tie_BowTieFull','Base.Vest_WaistcoatTINT',
  'Base.Trousers_Suit','Base.Shoes_Fancy','Base.Necklace_GoldDiamond','Base.Ring_Right_RingFinger_GoldDiamond','Base.WristWatch_Left_Expensive'},
 tint={['Base.Vest_WaistcoatTINT']={.36,.09,.12}},
 tex={['Base.Hat_Fedora_Delmonte']=0,['Base.Glasses_MonocleRight']=0,['Base.Shirt_FormalWhite']=0,['Base.Tie_BowTieFull']=0,['Base.Vest_WaistcoatTINT']=0,
  ['Base.Trousers_Suit']=0,['Base.Shoes_Fancy']=0,['Base.Necklace_GoldDiamond']=0,['Base.Ring_Right_RingFinger_GoldDiamond']=0,['Base.WristWatch_Left_Expensive']=0}}
PD.WANT=5            -- kinds wanted a weekend
PD.LO,PD.HI=2.5,12.5 -- the price range, x the item's base worth
PD.CATS={'goldbar','silverbar','coins','gems','rings','necklaces','earrings','piercings','bracelets','watches','cups','medals','cutlery'}
PD.CATCOL={goldbar={1,.80,.30},silverbar={.82,.84,.90},coins={1,.70,.35},gems={.55,.85,1},rings={.95,.60,.85},necklaces={.90,.55,.70},
 earrings={.85,.65,.95},piercings={.70,.60,.90},bracelets={.95,.75,.60},watches={.80,.80,.86},cups={.75,.90,.55},medals={.95,.85,.45},cutlery={.70,.80,.75}}
-- the list: {type, base worth in dollars, kind}
local L={
 {'Base.GoldBar',400,'goldbar'},{'Base.SmallGoldBar',120,'goldbar'},{'Base.GoldSheet',60,'goldbar'},{'Base.GoldScrap',8,'goldbar'},
 {'Base.SilverBar',150,'silverbar'},{'Base.SmallSilverBar',40,'silverbar'},{'Base.SilverSheet',25,'silverbar'},{'Base.SilverScrap',4,'silverbar'},
 {'Base.GoldCoin',50,'coins'},{'Base.SilverCoin',15,'coins'},
 {'Base.Diamond',200,'gems'},{'Base.Ruby',120,'gems'},{'Base.Emerald',120,'gems'},{'Base.Sapphire',120,'gems'},{'Base.Amethyst',50,'gems'},
 {'Base.Necklace_Gold',30,'necklaces'},{'Base.NecklaceLong_Gold',35,'necklaces'},{'Base.Necklace_GoldDiamond',100,'necklaces'},{'Base.NecklaceLong_GoldDiamond',110,'necklaces'},
 {'Base.Necklace_GoldRuby',80,'necklaces'},{'Base.Necklace_Pearl',45,'necklaces'},{'Base.Necklace_Silver',12,'necklaces'},{'Base.NecklaceLong_Silver',14,'necklaces'},
 {'Base.Necklace_SilverDiamond',65,'necklaces'},{'Base.NecklaceLong_SilverDiamond',70,'necklaces'},{'Base.NecklaceLong_SilverEmerald',60,'necklaces'},
 {'Base.NecklaceLong_SilverSapphire',60,'necklaces'},{'Base.Necklace_SilverSapphire',55,'necklaces'},{'Base.Necklace_SilverCrucifix',15,'necklaces'},
 {'Base.Necklace_Choker_Diamond',70,'necklaces'},{'Base.Necklace_Choker_Sapphire',50,'necklaces'},{'Base.NecklaceLong_Amber',20,'necklaces'},
 {'Base.Necklace_Choker_Amber',15,'necklaces'},{'Base.Locket',25,'necklaces'},
 {'Base.Earring_Stud_Gold',12,'earrings'},{'Base.Earring_LoopSmall_Gold_Both',12,'earrings'},{'Base.Earring_LoopSmall_Gold_Top',12,'earrings'},
 {'Base.Earring_LoopMed_Gold',15,'earrings'},{'Base.Earring_LoopLrg_Gold',18,'earrings'},{'Base.Earring_Stud_Silver',5,'earrings'},
 {'Base.Earring_LoopSmall_Silver_Both',5,'earrings'},{'Base.Earring_LoopSmall_Silver_Top',5,'earrings'},{'Base.Earring_LoopMed_Silver',6,'earrings'},
 {'Base.Earring_LoopLrg_Silver',7,'earrings'},{'Base.Earring_Pearl',20,'earrings'},{'Base.Earring_Dangly_Diamond',60,'earrings'},
 {'Base.Earring_Dangly_Ruby',45,'earrings'},{'Base.Earring_Dangly_Emerald',45,'earrings'},{'Base.Earring_Dangly_Sapphire',45,'earrings'},
 {'Base.Earring_Dangly_Pearl',25,'earrings'},{'Base.Earring_Stone_Emerald',35,'earrings'},{'Base.Earring_Stone_Ruby',35,'earrings'},{'Base.Earring_Stone_Sapphire',35,'earrings'},
 {'Base.NoseRing_Gold',8,'piercings'},{'Base.NoseStud_Gold',8,'piercings'},{'Base.NoseRing_Silver',3,'piercings'},{'Base.NoseStud_Silver',3,'piercings'},
 {'Base.BellyButton_DangleGold',10,'piercings'},{'Base.BellyButton_RingGold',10,'piercings'},{'Base.BellyButton_StudGold',10,'piercings'},
 {'Base.BellyButton_DangleGoldRuby',30,'piercings'},{'Base.BellyButton_RingGoldRuby',30,'piercings'},{'Base.BellyButton_RingGoldDiamond',35,'piercings'},
 {'Base.BellyButton_StudGoldDiamond',35,'piercings'},{'Base.BellyButton_DangleSilver',4,'piercings'},{'Base.BellyButton_RingSilver',4,'piercings'},
 {'Base.BellyButton_StudSilver',4,'piercings'},{'Base.BellyButton_DangleSilverDiamond',20,'piercings'},{'Base.BellyButton_RingSilverDiamond',20,'piercings'},
 {'Base.BellyButton_StudSilverDiamond',20,'piercings'},{'Base.BellyButton_RingSilverAmethyst',15,'piercings'},{'Base.BellyButton_RingSilverRuby',18,'piercings'},
 {'Base.Bracelet_BangleLeftGold',30,'bracelets'},{'Base.Bracelet_BangleRightGold',30,'bracelets'},{'Base.Bracelet_ChainLeftGold',25,'bracelets'},
 {'Base.Bracelet_ChainRightGold',25,'bracelets'},{'Base.Bracelet_BangleLeftSilver',10,'bracelets'},{'Base.Bracelet_BangleRightSilver',10,'bracelets'},
 {'Base.Bracelet_ChainLeftSilver',8,'bracelets'},{'Base.Bracelet_ChainRightSilver',8,'bracelets'},
 -- watches: only the gold and the expensive ones (a plastic digital watch is worth nothing to him)
 {'Base.WristWatch_Left_Expensive',120,'watches'},{'Base.WristWatch_Right_Expensive',120,'watches'},
 {'Base.WristWatch_Left_ClassicGold',50,'watches'},{'Base.WristWatch_Right_ClassicGold',50,'watches'},
 {'Base.GoldCup',80,'cups'},{'Base.SilverCup',30,'cups'},{'Base.Goblet_Gold',70,'cups'},{'Base.Goblet_Silver',25,'cups'},
 {'Base.TrophyGold',40,'cups'},{'Base.TrophySilver',20,'cups'},
 {'Base.Medal_Gold',20,'medals'},{'Base.Medal_Silver',10,'medals'},{'Base.Medal_Bronze',5,'medals'},{'Base.MilitaryMedal',25,'medals'},
 {'Base.Fork_Gold',15,'cutlery'},{'Base.Spoon_Gold',15,'cutlery'},{'Base.ButterKnife_Gold',15,'cutlery'},{'Base.Fork_Silver',6,'cutlery'},
 {'Base.Spoon_Silver',6,'cutlery'},{'Base.ButterKnife_Silver',6,'cutlery'},{'Base.KeyRing_Forged_Gold',10,'cutlery'},{'Base.KeyRing_Forged_Silver',4,'cutlery'},
}
-- rings: left / right hand, ring / middle finger, every metal and stone (all of them when he wants rings)
for _,side in ipairs({'Left','Right'}) do for _,f in ipairs({'RingFinger','MiddleFinger'}) do
 for _,m in ipairs({{'Gold',25},{'GoldDiamond',90},{'GoldRuby',70},{'Signet',40},{'Silver',10},{'SilverDiamond',60}}) do
  L[#L+1]={'Base.Ring_'..side..'_'..f..'_'..m[1],m[2],'rings'}
 end
end end
PD.LIST=L
PD.WORTH={};PD.CAT={};PD.TAGS={}
-- (user) every kind an item is of: its own (rings ...), then its metal - anything of gold counts when he wants gold, of
-- silver when he wants silver - and its stone (a diamond / ruby / emerald / sapphire / amethyst piece counts as gems)
local METAL={{'Gold','goldbar'},{'Silver','silverbar'}}
local STONE={'Diamond','Ruby','Emerald','Sapphire','Amethyst'}
for _,e in ipairs(L) do
 local t,c=e[1],e[3];PD.WORTH[t]=e[2];PD.CAT[t]=c
 local tags,seen={c},{[c]=true}
 local name=t:sub(6)   -- after 'Base.'
 for _,m in ipairs(METAL) do if string.find(name,m[1],1,true) and not seen[m[2]] then tags[#tags+1]=m[2];seen[m[2]]=true end end
 for _,s in ipairs(STONE) do if string.find(name,s,1,true) and not seen.gems then tags[#tags+1]='gems';seen.gems=true end end
 PD.TAGS[t]=tags
end
function PD.HasTag(t,cat) for _,c in ipairs(PD.TAGS[t] or {}) do if c==cat then return true end end;return false end
PD.MAX_LINES=60      -- kinds asked in one sale
PD.MAX_ITEMS=300     -- items in one sale
local function q(f) local ok,v=pcall(f);return ok and v==true end
local function md(a,b) return a-math.floor(a/b)*b end   -- (never %: Kahlua keeps the sign)
----------------------------------------------------------------------------
-- the calendar: day of the week (0 Sunday .. 6 Saturday) from the game's date, days since a fixed day
----------------------------------------------------------------------------
function PD.Date()
 local ok,y,m,d,h=pcall(function() local g=getGameTime();return g:getYear(),g:getMonth(),g:getDay(),g:getHour() end)
 if not ok or not tonumber(y) then return 1993,7,9,0 end
 return math.floor(y),math.floor(m)+1,math.floor(d)+1,math.floor(tonumber(h) or 0)   -- the game counts months and days from 0
end
function PD.DayNo(y,m,d)
 y=m<=2 and y-1 or y;local era=math.floor(y/400);local yoe=y-era*400
 local mp=md(m+9,12);local doy=math.floor((153*mp+2)/5)+d-1
 local doe=yoe*365+math.floor(yoe/4)-math.floor(yoe/100)+doy
 return era*146097+doe-719468   -- days since 1970-01-01 (a Thursday)
end
function PD.Weekday(y,m,d) return md(PD.DayNo(y,m,d)+4,7) end   -- 0 Sunday .. 6 Saturday
-- now: open?, the weekend's id (the day number of its Saturday), hours until it opens / closes
function PD.Now(every)
 local y,m,d,h=PD.Date();local n=PD.DayNo(y,m,d);local w=PD.Weekday(y,m,d)
 if every then return true,n,24-h end
 if w==6 then return true,n,48-h end
 if w==0 then return true,n-1,24-h end
 return false,n+(6-w),(6-w)*24-h
end
----------------------------------------------------------------------------
-- the offer of a weekend: {wk, cats={{c=kind,r=0..1},...}}
----------------------------------------------------------------------------
function PD.Roll(wk,rand)
 local pool={};for i,c in ipairs(PD.CATS) do pool[i]=c end
 local out={}
 for i=1,math.min(PD.WANT,#pool) do
  local k=1+math.floor(rand()*#pool);if k>#pool then k=#pool end
  local c=table.remove(pool,k)
  local r=rand();r=r^1.6   -- high prices are the rare ones
  out[#out+1]={c=c,r=math.floor(r*1000+.5)/1000}
 end
 return {wk=wk,cats=out}
end
function PD.RollOf(offer,cat)
 if type(offer)~='table' or type(offer.cats)~='table' then return nil end
 for _,e in ipairs(offer.cats) do if type(e)=='table' and e.c==cat then return tonumber(e.r) end end
 return nil
end
-- the best wanted kind of an item in this offer: its roll and the kind (nil = he does not want it)
function PD.Best(t,offer)
 local br,bc=nil,nil
 for _,c in ipairs(PD.TAGS[t] or {}) do local r=PD.RollOf(offer,c);if r and (not br or r>br) then br,bc=r,c end end
 return br,bc
end
-- the price of one item in this offer (0 = not wanted), x the world's percent: the item's own worth at the roll of its best
-- wanted kind (a gold ring when he wants gold: the ring's worth at gold's roll - never a gold bar's price)
-- (user: rings are nothing next to gold bars) only bullion - bars, sheets, coins and loose gems - pays the big range
-- (2.5 - 12.5 x its worth: a gold bar $1,000 - $5,000); jewelry, watches, cups, medals, cutlery and scrap pay 0.5 - 2 x
-- their worth (a silver ring $5 - $20, a gold ring $12 - $50), whatever kind they are wanted as
PD.LO2,PD.HI2=.5,2
PD.RAW={['Base.GoldBar']=true,['Base.SmallGoldBar']=true,['Base.GoldSheet']=true,['Base.SilverBar']=true,['Base.SmallSilverBar']=true,['Base.SilverSheet']=true,
 ['Base.GoldCoin']=true,['Base.SilverCoin']=true,['Base.Diamond']=true,['Base.Ruby']=true,['Base.Emerald']=true,['Base.Sapphire']=true,['Base.Amethyst']=true}
function PD.Span(t) if PD.RAW[t] then return PD.LO,PD.HI end;return PD.LO2,PD.HI2 end
function PD.Price(t,offer,pct)
 local v=PD.WORTH[t];if not v then return 0 end
 local r=PD.Best(t,offer);if not r then return 0 end
 pct=tonumber(pct) or 100;if pct~=pct or pct<=0 then return 0 end
 local lo,hi=PD.Span(t)
 local p=v*(lo+(hi-lo)*math.max(0,math.min(1,r)))*pct/100
 return math.max(1,math.floor(p+.5))
end
-- the prices a kind pays this weekend: lowest and highest item of that kind (at that kind's roll)
function PD.Range(cat,offer,pct)
 local r=PD.RollOf(offer,cat);if not r then return 0,0 end
 local one={cats={{c=cat,r=r}}};local lo,hi=nil,0
 for _,e in ipairs(L) do if PD.HasTag(e[1],cat) then local p=PD.Price(e[1],one,pct);if p>0 then lo=math.min(lo or p,p);hi=math.max(hi,p) end end end
 return lo or 0,hi
end
-- why a carried item is not taken (nil = it is): not his kind of thing, worn / in the hands / attached, a favourite
function PD.Why(p,it)
 local t=D.Full(it);if not t or not PD.WORTH[t] then return 'list' end
 local w=D.Why(p,it);if w then return w end
 if q(function() return it:isFavorite() end) then return 'fav' end
 return nil
end
-- everything of the list the survivor carries, by item: {t, cat, n (can be sold), blocked, why, items}; wanted kinds first
function PD.Carried(p,offer)
 local by,out={},{}
 D.Walk(p,function(it)
  local t=D.Full(it);if not t or not PD.WORTH[t] then return end
  local e=by[t];if not e then e={t=t,n=0,blocked=0,items={},cat=PD.CAT[t]};by[t]=e;out[#out+1]=e end
  local w=PD.Why(p,it)
  if w then e.blocked=e.blocked+1;e.why=e.why or w else e.n=e.n+1;e.items[#e.items+1]=it end
 end)
 local ci={};for i,c in ipairs(PD.CATS) do ci[c]=i end
 for _,e in ipairs(out) do local r,c=PD.Best(e.t,offer);e.want=r~=nil;e.via=c end
 table.sort(out,function(a,b)
  if a.want~=b.want then return a.want end
  local pa,pb=PD.Price(a.t,offer,100),PD.Price(b.t,offer,100);if pa~=pb then return pa>pb end
  local ca,cb=ci[a.cat] or 99,ci[b.cat] or 99;if ca~=cb then return ca<cb end
  local wa,wb=PD.WORTH[a.t] or 0,PD.WORTH[b.t] or 0;if wa~=wb then return wa>wb end
  return a.t<b.t end)
 return out
end
PRPGE_PawnData=PD
return PD
