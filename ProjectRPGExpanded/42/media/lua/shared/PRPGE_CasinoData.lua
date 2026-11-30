-- Survivor PDA 1.0.11: the SURVIVOR CASINO games next to the LUCKY SURVIVOR slot machine (shared: the server decides,
-- the PDA draws). Everything random is rolled on the server (server/PRPGE_BankCasino.lua).
local D={}
----------------------------------------------------------------------------
-- WHEEL OF FORTUNE: 24 slots around the wheel, each with its own chance (w, out of 100,000). A wheel of MYSTERY BOXES
-- (user, 1.0.11): 7 Normal box slots (the most common prize, 49 %; a Normal box is worth less than a spin), 3 Rare
-- (10 %), 1 Legendary (1 %) - a box in about 3 spins of 5 - then money, 1 skill point and 4 empty slots. The best prizes
-- are the rarest: the $5,000 JACKPOT (jp=true: drawn as the jackpot slot) 0.005 % (1 in 20,000), the skill point
-- 0.05 %, $1,000 0.5 %. Money goes to the bank account, boxes to the inventory, the skill point to the skill tree.
-- Price, wait and skip price are world settings. Return about 58 % of the price at the bank's box prices (checked by
-- tools/parts_1_0_11/casino_sim.py).
----------------------------------------------------------------------------
-- 1.0.12 (user): the jackpot slot (jp=true) pays the server's ONE jackpot (the slot machine's; every spin feeds it), not v
D.WHEEL={
 {k='money',v=5000,w=5,jp=true},{k='box',t='Normal',w=7000},{k='money',v=200,w=4000},{k='blood',v=1,w=4000},
 {k='box',t='Rare',w=3334},{k='soul',v=5,w=1500},{k='box',t='Normal',w=7000},{k='money',v=350,w=4800},{k='box',t='Normal',w=7000},
 {k='blood',v=5,w=1500},{k='money',v=500,w=4000},{k='box',t='Rare',w=3333},{k='box',t='Normal',w=7000},
 {k='box',t='Legendary',w=1000},{k='box',t='Normal',w=7000},{k='money',v=200,w=4000},{k='blood',v=10,w=500},
 {k='box',t='Normal',w=7000},{k='money',v=350,w=4800},{k='box',t='Rare',w=3333},{k='soul',v=10,w=500},{k='money',v=1000,w=500},
 {k='soul',v=1,w=4000},{k='marrow',v=1,w=500},{k='bile',v=1,w=500},{k='marrow',v=5,w=200},{k='bile',v=5,w=200},{k='marrow',v=10,w=100},{k='bile',v=10,w=100},{k='none',w=245},{k='sp',v=1,w=50},{k='money',v=500,w=4000},{k='box',t='Normal',w=7000}}
-- a chance out of WHEEL_TOTAL as a percent text: 52.5 %, 0.05 %, 0.005 %
function D.Pct(w) local f=w/D.WHEEL_TOTAL*100;if f<0.01 then return string.format('%.3f %%',f) end;if f<0.1 then return string.format('%.2f %%',f) end;return string.format('%.1f %%',f) end
D.WHEEL_TOTAL=0;for _,s in ipairs(D.WHEEL) do D.WHEEL_TOTAL=D.WHEEL_TOTAL+s.w end
-- 1.0.12 (user): Zombie Blood (the forge's material) x1 4 %, x5 1.5 %, x10 0.5 % - in place of three empty slots
D.BLOOD_ITEM='RPGSkillTree.Evil_Blood'
-- 1.0.12 (user): Evil Souls (SOUL MENDING) like the blood: x1 4 %, x5 1.5 %, x10 0.5 % - from the empty slot (1.8 % left)
D.SOUL_ITEM='RPGSkillTree.Evil_Soul'
-- 1.0.12 (user): the clothing forge's materials, from the empty slot: x1 0.5 %, x5 0.2 %, x10 0.1 % each
D.MARROW_ITEM='Base.PRPGE_EvilMarrow';D.BILE_ITEM='Base.PRPGE_EvilBile'
D.BOX_ITEM={Normal='RPGSkillTree.Randombox_Normal',Rare='RPGSkillTree.Randombox_Rare',Legendary='RPGSkillTree.Randombox_Legendary'}
-- the slot for a roll r in 0 .. WHEEL_TOTAL-1
function D.WheelPick(r)
 local acc=0
 for i,s in ipairs(D.WHEEL) do acc=acc+s.w;if r<acc then return i end end
 return #D.WHEEL
end
----------------------------------------------------------------------------
-- BLACKJACK against the house dealer, the rules of a real table: a six-deck shoe shuffled on the server (a new shoe
-- after three quarters), the dealer peeks for blackjack with an ace or a ten up, hits soft 17; blackjack pays 6 to 5,
-- a win pays 1 to 1, a push gives the bet back; double down on any first two cards, one split of a pair (split aces
-- get one card each; 21 after a split is not a blackjack); no insurance, no surrender. The house edge comes from these
-- rules only (about 2 %): every card is a fair draw from the shoe.
----------------------------------------------------------------------------
D.BJ={DECKS=6,CUT=.75,BJ_NUM=6,BJ_DEN=5}
function D.Rank(c) c=tonumber(c) or 0;if c<=0 then return 0 end;return c-math.floor((c-1)/13)*13 end   -- 1 = ace ... 13 = king
function D.Suit(c) c=tonumber(c) or 0;if c<=0 then return 0 end;return math.floor((c-1)/13)+1 end      -- 1 spades, 2 hearts, 3 diamonds, 4 clubs
function D.Value(c) local r=D.Rank(c);if r==1 then return 11 end;if r>=10 then return 10 end;return r end
-- the best total of a hand and whether an ace still counts 11 (soft)
function D.Total(cards)
 local t,aces=0,0
 for _,c in ipairs(cards or {}) do if (tonumber(c) or 0)>0 then local v=D.Value(c);t=t+v;if v==11 then aces=aces+1 end end end
 while t>21 and aces>0 do t=t-10;aces=aces-1 end
 return t,aces>0
end
function D.Natural(cards) return #cards==2 and D.Total(cards)==21 end
D.RANK_TEXT={'A','2','3','4','5','6','7','8','9','10','J','Q','K'}
PRPGE_CasinoData=D
return D
