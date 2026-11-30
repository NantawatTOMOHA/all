-- Survivor PDA 1.0.12 (user): POKER NIGHT of the LUCKY SURVIVOR casino - the rules of No-Limit Texas Hold'em, shared by
-- the server (it decides) and the PDA (it shows). Cards are 1..52 like the blackjack shoe (PRPGE_CasinoData): rank 1 =
-- ace ... 13 = king, suit 1 spades, 2 hearts, 3 diamonds, 4 clubs.
--   D.Eval(cards)        the best five of up to seven cards: {cat, k1..k5} (cat 1 high card ... 9 straight flush; the
--                        k values are the ranks that break a tie, ace = 14, an ace-low straight counts 5)
--   D.Compare(a,b)       1 / 0 / -1
--   D.Pots(bets,live)    side pots from what each seat put in this hand: {{amt, who={seat=true}}} - every seat's chips
--                        go in, only seats still in the hand (live) can win a pot, a pot nobody can win goes back
if not PRPGE_Wrap then pcall(require,'00_PRPGE_0Builtins') end
local D={}
D.SEATS_MAX=8
D.START_MS=4000      -- the wait before a hand is dealt
D.RESULT_MS=6000     -- the winners shown before the next hand
D.STEP_MS=900        -- the board dealt card by card when everyone is all in
D.CAT={'PK_cat1','PK_cat2','PK_cat3','PK_cat4','PK_cat5','PK_cat6','PK_cat7','PK_cat8','PK_cat9'}
D.CAT_FB={'High card','One pair','Two pair','Three of a kind','Straight','Flush','Full house','Four of a kind','Straight flush'}
function D.Rank(c) c=tonumber(c) or 0;if c<=0 then return 0 end;return c-math.floor((c-1)/13)*13 end
function D.Suit(c) c=tonumber(c) or 0;if c<=0 then return 0 end;return math.floor((c-1)/13)+1 end
local function hi(c) local r=D.Rank(c);if r==1 then return 14 end;return r end
D.Hi=hi
-- a straight in a set of ranks (ranks[v]=true, v 2..14): its top card, the ace also counts 1
local function straightTop(has)
 for top=14,5,-1 do
  local ok=true
  for v=top-4,top do local w=(v==1) and 14 or v;if not has[w] then ok=false;break end end
  if ok then return top end
 end
 return nil
end
function D.Eval(cards)
 local cnt={};local bysuit={{},{},{},{}};local has={}
 for _,c in ipairs(cards) do
  local v=hi(c);local s=D.Suit(c)
  if v>0 and s>0 then cnt[v]=(cnt[v] or 0)+1;has[v]=true;table.insert(bysuit[s],v) end
 end
 -- straight flush / flush
 local flush=nil
 for s=1,4 do if #bysuit[s]>=5 then flush=bysuit[s] end end
 if flush then
  local fh={};for _,v in ipairs(flush) do fh[v]=true end
  local t=straightTop(fh);if t then return {9,t} end
 end
 -- groups: by count, then by rank
 local groups={}
 for v,n in pairs(cnt) do groups[#groups+1]={v=v,n=n} end
 table.sort(groups,function(a,b) if a.n~=b.n then return a.n>b.n end;return a.v>b.v end)
 local function kick(skip,k)
  local out={}
  for v=14,2,-1 do if cnt[v] and not skip[v] then for _=1,cnt[v] do if #out<k then out[#out+1]=v end end end end
  return out
 end
 local g1,g2=groups[1],groups[2]
 if g1 and g1.n>=4 then local k=kick({[g1.v]=true},1);return {8,g1.v,k[1] or 0} end
 if g1 and g1.n==3 then
  -- full house: the best other set of two or more
  local pair=nil
  for i=2,#groups do if groups[i].n>=2 then pair=groups[i].v;break end end
  if pair then return {7,g1.v,pair} end
 end
 if flush then table.sort(flush,function(a,b) return a>b end);return {6,flush[1],flush[2],flush[3],flush[4],flush[5]} end
 local t=straightTop(has);if t then return {5,t} end
 if g1 and g1.n==3 then local k=kick({[g1.v]=true},2);return {4,g1.v,k[1] or 0,k[2] or 0} end
 if g1 and g1.n==2 and g2 and g2.n==2 then local k=kick({[g1.v]=true,[g2.v]=true},1);return {3,g1.v,g2.v,k[1] or 0} end
 if g1 and g1.n==2 then local k=kick({[g1.v]=true},3);return {2,g1.v,k[1] or 0,k[2] or 0,k[3] or 0} end
 local k=kick({},5);return {1,k[1] or 0,k[2] or 0,k[3] or 0,k[4] or 0,k[5] or 0}
end
function D.Compare(a,b)
 for i=1,math.max(#a,#b) do local x,y=a[i] or 0,b[i] or 0;if x>y then return 1 end;if x<y then return -1 end end
 return 0
end
-- side pots: bets[seat]=chips put in this hand (folded seats too), live[seat]=true while still in the hand
function D.Pots(bets,live)
 local levels={}
 for s,b in pairs(bets) do if b>0 and live[s] then levels[#levels+1]=b end end
 table.sort(levels)
 local pots={};local prev=0
 local top=0;for _,b in pairs(bets) do if b>top then top=b end end
 local used={}
 for _,lv in ipairs(levels) do
  if lv>prev and not used[lv] then
   used[lv]=true
   local amt=0;local who={}
   for s,b in pairs(bets) do local part=math.min(b,lv)-math.min(b,prev);if part>0 then amt=amt+part end;if live[s] and b>=lv then who[s]=true end end
   if amt>0 then pots[#pots+1]={amt=amt,who=who} end
   prev=lv
  end
 end
 -- chips above the highest live bet (a folded seat put in more than any seat still in): to the last pot
 if top>prev then
  local rest=0;for _,b in pairs(bets) do if b>prev then rest=rest+(b-prev) end end
  if rest>0 then if #pots>0 then pots[#pots].amt=pots[#pots].amt+rest else pots[1]={amt=rest,who={}} end end
 end
 return pots
end
-- a fresh deck of 52, shuffled with rnd(n) -> 0..n-1
function D.Deck(rnd)
 local d={};for i=1,52 do d[i]=i end
 for i=52,2,-1 do local j=rnd(i)+1;d[i],d[j]=d[j],d[i] end
 return d
end
PRPGE_PokerData=D
return D
