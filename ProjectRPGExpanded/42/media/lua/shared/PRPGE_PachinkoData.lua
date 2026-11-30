-- Survivor PDA 1.0.12 (user): PACHINKO of the LUCKY SURVIVOR casino (shared: the server decides every ball in
-- server/PRPGE_BankPachinko.lua, the PDA draws them with client/PRPGE_PDAPachinko.lua).
-- A real machine's game: the survivor sets a stake per ball and launches balls (one by one or AUTO). A ball falls through
-- the pins into a pocket:
--  OUT    lost;
--  TULIP  (left or right) pays x TULIP_PAY;
--  START  the centre pocket: the ball back (x START_PAY) and one draw of the digital reels (held, up to 4 lamps, like a
--         real machine's reserve lamps). Three of a kind is a FEVER: x FEVER_PAY. An odd number (1, 3, 5, 9) is a KAKUHEN
--         FEVER: the next KK_SPINS draws hit 1 in HIT_KK instead of 1 in HIT and the START pocket opens wider (START_KK).
--  7-7-7  1 in JP draws: the JACKPOT of the server (the slot machine's: the whole of it from a stake of S.JackpotBet, a
--         share below), and a KAKUHEN FEVER too.
-- Every ball is a play: +1 to the server's ONE jackpot (PRPGE_BankCasino X.Feed). Return 88.2 % without the jackpot,
-- the same as the slot machine (tools/parts_1_0_12/pachinko/pachi_model.py; pachinko_sim.py checks this file).
local D={}
D.PACHI={TOTAL=10000,OUT=7550,TULIP=1650,START=800,START_KK=2400,TULIP_PAY=2,START_PAY=1,HIT=36,HIT_KK=6,FEVER_PAY=130,
 KK_SPINS=6,JP=9000,MAX_BALLS=5}
-- the reels show 1 .. 9; a FEVER of an odd number is a KAKUHEN one (7 is kept for the JACKPOT)
D.KK_NUMS={1,3,5,9};D.FEVER_NUMS={2,4,6,8}
-- the board (fractions of its rectangle): where the pockets are, where the pins stand (rows), the rail the balls fly up
D.BOARD={
 start={x=.50,y=.64,w=.13},tl={x=.22,y=.74,w=.12},tr={x=.78,y=.74,w=.12},out={x=.50,y=.95,w=.16},
 lcd={x=.30,y=.20,w=.40,h=.26},
 rows={.10,.155,.21,.50,.555,.61,.68,.735,.79,.845,.90},
 rail={x=.06,top=.05},
}
-- the pins of the board: rows from D.BOARD.rows, every other row shifted half a step; none inside the LCD screen or a pocket
function D.Pins()
 if D._pins then return D._pins end
 local out={};local L=D.BOARD.lcd
 for i,y in ipairs(D.BOARD.rows) do
  local n=(i%2==1) and 11 or 10;local step=.80/10;local x0=(i%2==1) and .10 or .10+step/2
  for k=0,n-1 do
   local x=x0+k*step
   local inLcd=x>L.x-.03 and x<L.x+L.w+.03 and y>L.y-.03 and y<L.y+L.h+.03
   local inPocket=false
   for _,pk in ipairs({D.BOARD.start,D.BOARD.tl,D.BOARD.tr}) do if math.abs(x-pk.x)<pk.w*.55 and math.abs(y-pk.y)<.035 then inPocket=true end end
   if not inLcd and not inPocket then out[#out+1]={x=x,y=y} end
  end
 end
 D._pins=out;return out
end
-- where a pocket is (an OUT ball goes to one of the three gaps over the out hole)
function D.Target(pocket,salt)
 local B=D.BOARD
 if pocket=='start' then return B.start.x,B.start.y end
 if pocket=='tl' then return B.tl.x,B.tl.y end
 if pocket=='tr' then return B.tr.x,B.tr.y end
 local s=math.floor(tonumber(salt) or 0);local k=s-math.floor(s/3)*3
 return (k==0 and .18) or (k==1 and .50) or .82,B.out.y
end
-- what a ball pays (in stakes) for its pocket, a FEVER aside
function D.PocketPay(pocket) local P=D.PACHI;if pocket=='tl' or pocket=='tr' then return P.TULIP_PAY end;if pocket=='start' then return P.START_PAY end;return 0 end
PRPGE_PachinkoData=D
return D
