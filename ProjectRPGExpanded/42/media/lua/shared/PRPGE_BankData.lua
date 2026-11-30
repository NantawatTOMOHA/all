-- Survivor PDA 1.0.9: the SURVIVOR.NET BANK's fixed data, shared by the server (which decides everything) and the
-- PDA page (which only draws it): the slot machine's reels and paytable, and the trader companies on the market.
local B={}
-- Slot machine: three reels of 40 stops; a spin stops each reel on one stop (the payline is the middle row).
-- Symbols are drawn with these game items' icons.
B.SYMBOLS={
 C={item='Base.Cherry',name='Cherry'},
 L={item='Base.Lemon',name='Lemon'},
 G={item='Base.Grapes',name='Grapes'},
 W={item='Base.Watermelon',name='Watermelon'},
 B={item='Base.Bell',name='Bell'},
 R={item='Base.GoldBar',name='GoldBar'},
 D={item='Base.Diamond',name='Diamond'},
}
B.STRIPS={
 'LCLWGCLCGLCLCRBWCGCBWGWGLCDCLCLCGRBCGLWB',
 'GLRCWGCGBCGLGCLBCBLCDCGCWGLCLCRLWLCLWCBW',
 'WCWLDWBLCGCLCLCGLCGLCRCLWCGCBGCBCBGWLRGL',
}
B.STOPS=40
-- 1.0.11 (user): three diamonds roll the third reel once more 1 time in 3 (the jackpot about 1 in 95,000 spins instead of
-- 64,000), any other three of a kind 1 time in 20: about 88.2 % comes back instead of 90.6 % (B.Return counts it)
B.REROLL={D=1/3,R=1/20,B=1/20,W=1/20,G=1/20,L=1/20,C=1/20}
-- Three of a kind on the payline pays bet x this (most x250); three diamonds also win the jackpot shared by the whole
-- server (all of it with the maximum bet, a part with a smaller bet). About 90.6 % comes back over time, a little more
-- with the jackpot.
B.THREE={C=6,L=12,G=25,W=50,B=80,R=120,D=250}
B.CHERRY2=3      -- cherries on the first two reels
B.DIAMOND2=10    -- two diamonds anywhere on the line
B.DIAMOND1=1     -- one diamond: the bet back
B.ORDER={'D','R','B','W','G','L','C'}   -- the paytable, best first
B.JACKPOT_SEED=1000;B.JACKPOT_MAX=250000;B.JACKPOT_CUT=.03   -- 3 % of every bet goes into the jackpot
-- (never % on a negative number: the game's Lua keeps its sign; the reels show stops below 1 while turning)
function B.Symbol(reel,stop) local s=B.STRIPS[reel];local i=math.floor(stop)-1;i=i-math.floor(i/B.STOPS)*B.STOPS;return s:sub(i+1,i+1) end
-- what a line pays (x the bet) and its kind: 'jackpot', 'three', 'pair', 'diamond' or nil
-- the paytable the admins set (admin console > BANK; settings BankPay*); these values are the defaults
B.PAY_KEYS={D='BankPayD',R='BankPayR',B='BankPayB',W='BankPayW',G='BankPayG',L='BankPayL',C='BankPayC'}
function B.DefaultPaytable() local three={};for k,v in pairs(B.THREE) do three[k]=v end;return {three=three,cc=B.CHERRY2,dd=B.DIAMOND2,d1=B.DIAMOND1} end
function B.Pays(a,b,c,pt)
 pt=pt or B.DefaultPaytable()
 if a==b and b==c then return pt.three[a] or 0,(a=='D' and 'jackpot' or 'three') end
 if a=='C' and b=='C' then return pt.cc or 0,'pair' end
 local n=(a=='D' and 1 or 0)+(b=='D' and 1 or 0)+(c=='D' and 1 or 0)
 if n==2 then return pt.dd or 0,'diamond' end
 if n==1 then return pt.d1 or 0,'diamond' end
 return 0,nil
end
-- what a paytable pays back over time (0.93 = 93 %, the jackpot not counted), exact over every reel stop
local counts=nil
function B.Return(pt)
 if not counts then
  counts={}
  for r=1,3 do local c={};for i=1,B.STOPS do local s=B.Symbol(r,i);c[s]=(c[s] or 0)+1 end;counts[r]=c end
 end
 local tot=0
 for a,na in pairs(counts[1]) do for b,nb in pairs(counts[2]) do for c,nc in pairs(counts[3]) do
  local p=a==b and b==c and (B.REROLL[a] or 0) or 0
  if p>0 then local re=0;for x,nx in pairs(counts[3]) do re=re+nx*(B.Pays(a,b,x,pt)) end;tot=tot+na*nb*nc*((1-p)*(B.Pays(a,b,c,pt))+p*re/B.STOPS)
  else tot=tot+na*nb*nc*(B.Pays(a,b,c,pt)) end
 end end end
 return tot/(B.STOPS*B.STOPS*B.STOPS)
end
-- The market: one company per SURVIVOR.NET trader (her business name). base = its usual price, vol = how much it
-- moves in a day (the medic's clinic is steady, Hollis's army surplus wild), risk 1-4 (LOW, MEDIUM, HIGH, EXTREME).
-- Prices move every in-game hour on the server and are saved with the world: time only passes while the world runs.
B.COMPANIES={
 MD={base=120,vol=.008,risk=1},EN={base=85,vol=.012,risk=1},SV={base=50,vol=.015,risk=2},TC={base=90,vol=.020,risk=2},
 MK={base=75,vol=.025,risk=3},SC={base=40,vol=.035,risk=3},SH={base=60,vol=.045,risk=4},VG={base=140,vol=.060,risk=4},
}
B.CO_ORDER={'MD','EN','SV','TC','MK','SC','SH','VG'}
-- How each company is doing, picked again when one ends (days): calm, normal, volatile (wild swings), bear (falling for
-- weeks), bull (a rare rally), recover (climbing back slowly). A crash is a fall of 12-52 % over one to three days.
-- vx = volatility x, drift = daily drift in units of the company's vol.
B.MOODS={calm={vx=.6,drift=.10,days={5,30}},normal={vx=1,drift=.05,days={5,25}},volatile={vx=1.8,drift=-.10,days={3,14}},
 bear={vx=1.3,drift=-.35,days={10,60}},bull={vx=1.25,drift=1.1,days={3,12}},recover={vx=1,drift=.50,days={10,40}}}
B.MOOD_ORDER={'calm','normal','volatile','bear','bull','recover'}
B.HOURS=168           -- hourly prices kept (one in-game week)
B.DAYS=120            -- daily closing prices kept (four in-game months)
B.BACKFILL=90         -- a new market starts with 90 days of history
B.LOG=24              -- account history lines kept
B.MAX_SHARES=100000
B.BOX_ITEM='RPGSkillTree.Randombox_Normal'
-- 1.0.10: the market page - each company's ticker, the shares it has (market cap = price x shares), the shares an
-- hour usually trade, and the live ticks (every 10 in-game minutes; 36 = the last 6 hours)
B.CO_INFO={MD={tk='HART',sh=18000000,vol=3200},EN={tk='KWLZ',sh=9000000,vol=4100},SV={tk='RDFN',sh=14000000,vol=6500},
 TC={tk='VOLK',sh=11000000,vol=3800},MK={tk='CRNE',sh=8000000,vol=4700},SC={tk='MRLW',sh=16000000,vol=8800},
 SH={tk='BKDR',sh=6000000,vol=6100},VG={tk='HLLS',sh=7000000,vol=2600}}
B.TICKS=6;B.TICK_KEEP=36;B.MAX_LIMITS=12
PRPGE_BankData=B
return B
