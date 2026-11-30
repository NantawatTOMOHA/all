-- Survivor PDA 1.0.12 (user): ROULETTE of the LUCKY SURVIVOR casino, played together in rooms (shared: the server decides,
-- server/PRPGE_BankRoulette.lua; the PDA draws, client/PRPGE_PDARoulette.lua). European roulette, the casino's own rules:
-- one zero, 37 pockets; a bet covers a set of numbers and a winning bet gives back stake x 36 / (numbers covered):
--   straight 1 number 35:1, split 2 17:1, street 3 11:1 (also the trios 0-1-2 / 0-2-3), corner 4 8:1 (also the first
--   four 0-1-2-3), six line 6 5:1, dozen / column 12 2:1, red / black / odd / even / 1-18 / 19-36 18 1:1.
-- Zero loses every outside bet (no la partage). House edge 1/37 = 2.7 % for every bet (return 97.3 %).
-- A bet is a KEY string (the same on both sides): 's:17', 'sp:17-20', 'st:13', 'c:17', 'l:13', 'tr:1', 'tr:2', 'ff',
-- 'd:2', 'col:3', 'red', 'black', 'odd', 'even', 'low', 'high'. D.Numbers(key) gives its numbers, or nil when the key is
-- not a legal bet (the server takes only legal keys).
local D={}
D.WHEEL={0,32,15,19,4,21,2,25,17,34,6,27,13,36,11,30,8,23,10,5,24,16,33,1,20,14,31,9,22,18,29,7,28,12,35,3,26}
D.REDS={};for _,n in ipairs({1,3,5,7,9,12,14,16,18,19,21,23,25,27,30,32,34,36}) do D.REDS[n]=true end
function D.Colour(n) n=tonumber(n) or -1;if n==0 then return 'green' end;if D.REDS[n] then return 'red' end;return 'black' end
D.POS={};for i,n in ipairs(D.WHEEL) do D.POS[n]=i end   -- the pocket of a number on the wheel (1 .. 37)
-- the table: number n sits in column c (1 .. 12, left to right) and row r (1 bottom .. 3 top); n = 3 (c - 1) + r
function D.Col(n) return math.floor((n-1)/3)+1 end
function D.Row(n) return n-(D.Col(n)-1)*3 end
local function range(a,b) local t={};for i=a,b do t[#t+1]=i end;return t end
local cache={}
function D.Numbers(key)
 key=tostring(key or '');local c=cache[key];if c~=nil then return c or nil end
 local out=nil
 local k,a,b=key:match('^(%a+):(%d+)%-(%d+)$')
 if not k then k,a=key:match('^(%a+):(%d+)$') end
 if not k then k=key end
 a=tonumber(a);b=tonumber(b)
 if k=='s' and a and a>=0 and a<=36 then out={a}
 elseif k=='sp' and a and b and a<b and b<=36 then
  if a==0 and b>=1 and b<=3 then out={0,b}
  elseif a>=1 and b==a+3 then out={a,b}                         -- side by side in a row
  elseif a>=1 and b==a+1 and D.Row(a)<3 then out={a,b} end      -- one above the other
 elseif k=='st' and a and a>=1 and a<=34 and D.Row(a)==1 then out={a,a+1,a+2}
 elseif k=='c' and a and a>=1 and a<=32 and D.Row(a)<3 then out={a,a+1,a+3,a+4}
 elseif k=='l' and a and a>=1 and a<=31 and D.Row(a)==1 then out=range(a,a+5)
 elseif k=='tr' and a==1 then out={0,1,2}
 elseif k=='tr' and a==2 then out={0,2,3}
 elseif k=='ff' then out={0,1,2,3}
 elseif k=='d' and a and a>=1 and a<=3 then out=range(12*(a-1)+1,12*a)
 elseif k=='col' and a and a>=1 and a<=3 then out={};for n=a,36,3 do out[#out+1]=n end
 elseif k=='red' or k=='black' then out={};for n=1,36 do if (D.REDS[n]==true)==(k=='red') then out[#out+1]=n end end
 elseif k=='odd' or k=='even' then out={};for n=1,36 do if (n-math.floor(n/2)*2==1)==(k=='odd') then out[#out+1]=n end end
 elseif k=='low' then out=range(1,18)
 elseif k=='high' then out=range(19,36) end
 if out then cache[key]=out end
 return out
end
-- what a bet of `amount` on `key` gives back when `num` wins (0 when it loses): amount x 36 / covered
function D.Pays(key,amount,num)
 local ns=D.Numbers(key);if not ns then return 0 end
 for _,n in ipairs(ns) do if n==num then return math.floor((tonumber(amount) or 0)*36/#ns+.5) end end
 return 0
end
-- how a bet pays, as the table says it (35:1 ... 1:1)
function D.Odds(key) local ns=D.Numbers(key);if not ns then return 0 end;return 36/#ns-1 end
-- the colours of the survivors at a table (one each, in the order they sat down)
D.SEAT={{.95,.30,.25},{.30,.65,1},{.35,.90,.45},{1,.80,.25},{.75,.45,1},{1,.55,.80},{.40,.95,.95},{1,.62,.30},{.80,.80,.80},{.55,.75,.35}}
D.SPIN_MS=10000;D.RESULT_MS=6000   -- the spin sound PRPGE_PDA_RLSpin is as long (roulette/make_roulette_sounds.py)
PRPGE_RouletteData=D
return D
