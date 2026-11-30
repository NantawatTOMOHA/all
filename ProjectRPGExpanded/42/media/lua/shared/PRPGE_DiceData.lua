-- Survivor PDA 1.0.12 (user): LUCKY DICE of the LUCKY SURVIVOR casino - LIAR'S DICE between survivors, the rules shared
-- by the server (it decides) and the PDA (it shows).
--   every survivor has DICE (5) under a cup; a BID says "there are at least Q dice showing F" among ALL the dice on
--   the table (F 2..6: the 1s are wild and count as any face, so nobody bids on 1s)
--   a new bid is higher: more dice (any face), or as many dice of a higher face
--   LIAR! lifts every cup: the bid is true when the dice showing F plus all the 1s are at least Q - then the one who
--   called loses a die, else the one who bid loses one. No dice left = out; the last survivor with dice takes the pot.
local D={}
D.DICE=5
D.SEATS_MAX=6
D.START_MS=4000      -- the wait before a game starts
D.REVEAL_MS=6000     -- the cups lifted before the next roll
D.RESULT_MS=7000     -- the winner shown before a new game
-- is bid b (q, f) higher than bid p (nil = the first bid)? n = the dice on the table (a bid can not ask for more)
function D.Higher(b,p,n)
 local q,f=tonumber(b and b.q),tonumber(b and b.f)
 if not q or not f or q~=math.floor(q) or f~=math.floor(f) then return false end
 if f<2 or f>6 or q<1 or (n and q>n) then return false end
 if not p then return true end
 if q>p.q then return true end
 return q==p.q and f>p.f
end
-- the dice showing face f among all the cups (the 1s count too)
function D.Count(cups,f)
 local n=0
 for _,dice in pairs(cups) do for _,v in ipairs(dice) do if v==f or v==1 then n=n+1 end end end
 return n
end
-- the smallest bid above p (for a turn not taken in time); nil when none is left
function D.Next(p,n)
 if not p then return {q=1,f=2} end
 if p.f<6 then return {q=p.q,f=p.f+1} end
 if p.q<n then return {q=p.q+1,f=2} end
 return nil
end
PRPGE_DiceData=D
return D
