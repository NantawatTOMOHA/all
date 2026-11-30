-- Survivor PDA 1.0.12 (user): PACHINKO of the LUCKY SURVIVOR casino, decided on the server (single player: the same code
-- on the player's game). Command Pachi {bet, n}: n balls (1 .. MAX_BALLS) at a stake between BankPachiMin and
-- BankPachiMax (0 = the machine is closed), each one paid from the account, each one +1 to the server's jackpot, each
-- pocket and each draw of the reels rolled here (shared/PRPGE_PachinkoData.lua). The KAKUHEN draws left stay on the
-- account (a.pachiKK) until they are used. The PDA gets every ball (pocket, pay, the reels of a draw) to animate.
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local X=require 'PRPGE_BankCasino'
local D=require 'PRPGE_PachinkoData'
local P=D.PACHI
local K={}
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function K.Min() return math.floor(num('BankPachiMin',10,1,1000000)) end
function K.Max() return math.floor(num('BankPachiMax',500,0,1000000)) end
local function rand(n) return S.Rand(n) end
-- the reels of a draw that missed: never three of a kind; one in four a REACH (the first two the same)
local function missReels()
 local a=1+rand(9);local b,c
 if rand(4)==0 then b=a else b=1+rand(9) end
 c=1+rand(9);if a==b and c==a then c=a==9 and 1 or a+1 end
 return {a,b,c}
end
-- one ball: its pocket, what it pays and, in the START pocket, its draw
function K.Ball(p,a,bet)
 local kk=tonumber(a.pachiKK) or 0
 local start=kk>0 and P.START_KK or P.START
 local r=rand(P.TOTAL);local b={p='out',win=0}
 if r<start then
  b.p='start';b.win=bet*P.START_PAY
  local hit=(kk>0 and P.HIT_KK) or P.HIT
  if kk>0 then kk=kk-1 end
  local dr={}
  if rand(P.JP)==0 then   -- 7-7-7: the JACKPOT (and a KAKUHEN FEVER)
   local d=S.Data();local jp=math.floor((tonumber(d.slots.jp) or 0)*math.min(1,bet/S.JackpotBet()))
   d.slots.jp=math.max(S.JackpotSeed(),(tonumber(d.slots.jp) or 0)-jp);S.jpDirty=true
   if jp>0 then S.Winner(p,jp) end
   dr.reels={7,7,7};dr.fever=true;dr.kk=true;dr.jp=jp;b.win=b.win+bet*P.FEVER_PAY+jp;kk=P.KK_SPINS
  elseif rand(hit)==0 then
   local isKK=rand(2)==0;local nums=isKK and D.KK_NUMS or D.FEVER_NUMS;local n=nums[1+rand(#nums)]
   dr.reels={n,n,n};dr.fever=true;dr.kk=isKK;b.win=b.win+bet*P.FEVER_PAY
   if isKK then kk=P.KK_SPINS end
  else dr.reels=missReels() end
  dr.left=kk;b.draw=dr
 elseif r<start+P.TULIP then
  b.p=rand(2)==0 and 'tl' or 'tr';b.win=bet*P.TULIP_PAY
 end
 b.salt=rand(1000)   -- the path of the ball on the PDA (any)
 a.pachiKK=kk>0 and kk or nil
 return b
end
function S.ACT.Pachi(p,a,args)
 local max=K.Max();if max<=0 then return 'BankPachiOff' end
 local bet=math.floor(tonumber(args.bet) or 0);if bet<K.Min() or bet>max then return 'BankBadAmount' end
 local n=math.max(1,math.min(P.MAX_BALLS,math.floor(tonumber(args.n) or 1)))
 if a.bal<bet then return 'BankNoFunds' end
 n=math.min(n,math.floor(a.bal/bet))
 local balls={};local staked,won=0,0
 for i=1,n do
  a.bal=a.bal-bet;staked=staked+bet
  X.Feed(bet)   -- every ball is a play: +1 to the jackpot (user)
  local b=K.Ball(p,a,bet);balls[i]=b
  won=won+b.win;a.bal=a.bal+b.win
 end
 if X.Log then X.Log(a,'pachi',won-staked) end
 return nil,{bet=bet,balls=balls,kk=tonumber(a.pachiKK) or 0,net=won-staked,bal=a.bal}
end
-- what the bank page gets: casino.pachi
local snap=S.Snapshot
S.Snapshot=function(p,...)
 local out=snap(p,...)
 local a=S.Account(p)
 if type(out)=='table' and type(out.casino)=='table' and a then out.casino.pachi={min=K.Min(),max=K.Max(),kk=tonumber(a.pachiKK) or 0,jb=S.JackpotBet()} end
 return out
end
PRPGE_BankPachinko=K
return K
