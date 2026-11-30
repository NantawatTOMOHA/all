-- Survivor PDA 1.0.12 (user): the PACHINKO machine of the LUCKY SURVIVOR casino (Bank > CASINO > PACHINKO). The server
-- decides every ball (server/PRPGE_BankPachinko.lua); this page launches them and animates what it answered: each ball
-- flies up the rail, falls through the pins into its pocket, the START pocket's draws wait on the hold lamps and spin
-- the digital reels one after the other (REACH, FEVER, KAKUHEN, 7-7-7 JACKPOT). The balance shows each win when it is
-- seen (Frozen: the account less what is still on its way).
if isServer and isServer() and not (isClient and isClient()) then return {} end
local CZ=PRPGE_PDACasino;if type(CZ)~='table' then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local D=require 'PRPGE_PachinkoData'
local U=B.U;local P=PDA.P;local PP=D.PACHI
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,centre,hit,inside,lh,money,clamp,now,sound=U.line,U.centre,U.hit,U.inside,U.lh,U.money,U.clamp,U.now,U.sound
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local function cas() return B.state and type(B.state.casino)=='table' and B.state.casino or {} end
local function pc() return cas().pachi or {} end
local Q={balls={},draws={},pops={},pend=0,auto=false,ses={n=0,won=0,staked=0},stake=nil}
CZ.pachi=Q
local TEX={}
local function tex(n) if TEX[n]==nil then TEX[n]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_Pachi_'..n..'.png') or false end;return TEX[n] or nil end
local circle
local function disk(ui,x,y,r,c,a)
 if circle==nil then circle=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Circle.png') or false end
 if circle then ui:drawTextureScaled(circle,x-r,y-r,r*2,r*2,a or 1,c[1],c[2],c[3]) else Skin.Rounded(ui,x-r,y-r,r*2,r*2,r,c,a or 1) end
end
-- the stakes offered: the casino chips between the machine's smallest and biggest stake
local CHIPS={10,25,50,100,250,500,1000}
function CZ.PachiStakes()
 local c=pc();local lo,hi=tonumber(c.min) or 10,tonumber(c.max) or 500;local out={}
 for _,v in ipairs(CHIPS) do if v>=lo and v<=hi then out[#out+1]=v end end
 if #out==0 then out[1]=lo end
 return out
end
local function stake()
 local list=CZ.PachiStakes();local s=Q.stake
 for _,v in ipairs(list) do if v==s then return s end end
 Q.stake=list[1];return Q.stake
end
----------------------------------------------------------------------------
-- a ball's way: up the rail, over the top, down through the pins to its pocket (fractions of the board)
----------------------------------------------------------------------------
local function rnd(s) s=s*16807;return s-math.floor(s/2147483647)*2147483647 end   -- Park-Miller, never % (Kahlua)
function CZ.PachiPath(pocket,salt)
 local tx,ty=D.Target(pocket,salt);local s=math.floor(tonumber(salt) or 1)+7
 local pts={{x=D.BOARD.rail.x,y=.97,t=0},{x=D.BOARD.rail.x,y=.16,t=.42}}
 s=rnd(s);local ex=.32+(s-math.floor(s/1000)*1000)/1000*.36   -- where it leaves the top arc
 pts[#pts+1]={x=.28,y=.045,t=.58};pts[#pts+1]={x=ex,y=.07,t=.70}
 local rows={};for _,y in ipairs(D.BOARD.rows) do if y>.07 and y<ty-.01 then rows[#rows+1]=y end end
 local L=D.BOARD.lcd;local tt=.70;local n=#rows
 for i,y in ipairs(rows) do
  local k=i/(n+1);local x=ex+(tx-ex)*k
  s=rnd(s);local j=((s-math.floor(s/100)*100)/100-.5)*.07*(1-k*.85)
  x=clamp(x+j,.09,.91)
  if y>L.y-.02 and y<L.y+L.h+.02 and x>L.x-.02 and x<L.x+L.w+.02 then x=x<.5 and L.x-.03 or L.x+L.w+.03 end   -- around the screen
  tt=tt+.11;pts[#pts+1]={x=x,y=y,t=tt}
 end
 pts[#pts+1]={x=tx,y=ty,t=tt+.16}
 return pts
end
local function at(pts,u)
 if u<=pts[1].t then return pts[1].x,pts[1].y end
 for i=2,#pts do local a,b=pts[i-1],pts[i]
  if u<=b.t then local k=(u-a.t)/math.max(.001,b.t-a.t);local bounce=math.sin(k*math.pi)*.006;return a.x+(b.x-a.x)*k,a.y+(b.y-a.y)*k-bounce end end
 local e=pts[#pts];return e.x,e.y
end
----------------------------------------------------------------------------
-- launching and what the server answered
----------------------------------------------------------------------------
function CZ.PachiBusy() return Q.ask~=nil or #Q.balls>0 or #Q.draws>0 or Q.cur~=nil end
function CZ.PachiLaunch(n)
 local st=stake();local bal=tonumber(B.state and B.state.bal) or 0
 if Q.ask then return false end
 if bal<st then B.Status(T('CZ_p_need','Not enough money for a ball'),false);sound('Deny');Q.auto=false;return false end
 Q.ask=now();Q.lastAsk=now();B.Ask('Pachi',{bet=st,n=n or 1});return true
end
function CZ.PachiResult(a)
 Q.ask=nil
 if not a.ok then B.Status(T(tostring(a.code),tostring(a.code)),false);sound('Deny');Q.auto=false;return end
 local info=type(a.info)=='table' and a.info or {};local t=now()
 Q.bal=tonumber(info.bal);Q.kk=tonumber(info.kk) or 0
 for i,b in ipairs(info.balls or {}) do
  local w=tonumber(b.win) or 0;Q.pend=Q.pend+w
  Q.ses.n=Q.ses.n+1;Q.ses.staked=Q.ses.staked+(tonumber(info.bet) or 0)
  Q.balls[#Q.balls+1]={t0=t+(i-1)*.30,res=b,bet=tonumber(info.bet) or 0,path=CZ.PachiPath(b.p,b.salt),dur=nil}
 end
 sound('Hover')
end
-- the balance as the page shows it: the account less every win still on its way
function CZ.PachiFrozen()
 if Q.pend>0 and Q.bal then return Q.bal-Q.pend end
 return nil
end
local function land(b,t)
 local r=b.res;local pay=D.PocketPay(r.p)*b.bet
 if r.p=='tl' or r.p=='tr' then Q.pend=Q.pend-pay;Q.ses.won=Q.ses.won+pay;sound('BankCoin')
  local x,y=D.Target(r.p,r.salt);Q.pops[#Q.pops+1]={x=x,y=y,s='+'..money(pay),at=t,c=green}
 elseif r.p=='start' then
  Q.pend=Q.pend-pay;Q.ses.won=Q.ses.won+pay;sound('Key')
  local x,y=D.Target('start');Q.pops[#Q.pops+1]={x=x,y=y,s='+'..money(pay),at=t,c={1,.85,.4}}
  if type(r.draw)=='table' then Q.draws[#Q.draws+1]={dr=r.draw,win=(tonumber(r.win) or 0)-pay,bet=b.bet} end
 end
end
local REEL_T,REACH_T=1.5,1.3
local function startDraw(t)
 local d=table.remove(Q.draws,1);if not d then return end
 local r=d.dr.reels or {1,2,3};local reach=r[1]==r[2]
 Q.cur={d=d,t0=t,T=t+REEL_T+(reach and REACH_T or 0),reach=reach};sound('SlotSpin')
end
local function endDraw(t)
 local c=Q.cur;Q.cur=nil;local d=c.d;Q.last=d.dr.reels
 if d.dr.fever then
  Q.pend=Q.pend-d.win;Q.ses.won=Q.ses.won+d.win
  Q.fever={at=t,win=d.win,kk=d.dr.kk,jp=tonumber(d.dr.jp) or 0}
  sound('SlotJackpot');B.burst(nil,nil,(Q.fever.jp>0 and 80) or 40,'Coin')
  if Q.fever.jp>0 then B.Status(T('BankJackpot','JACKPOT')..'  '..money(Q.fever.jp),true) end
 end
 Q.kkShown=tonumber(d.dr.left) or 0
end
function CZ.PachiUpdate(t)
 -- the balls in flight
 local keep={}
 for _,b in ipairs(Q.balls) do
  local u=t-b.t0;local e=b.path[#b.path].t
  if u>=e then land(b,t) else keep[#keep+1]=b end
 end
 Q.balls=keep
 -- the reels: one draw after the other, a FEVER shown 2.6 s
 if Q.cur and t>=Q.cur.T then endDraw(t) end
 if not Q.cur and #Q.draws>0 and not (Q.fever and t-Q.fever.at<2.6) then startDraw(t) end
 -- AUTO: three balls a press while the money lasts
 if Q.auto and not Q.ask and #Q.balls<6 and t-(Q.lastAsk or 0)>1.0 then CZ.PachiLaunch(3) end
 if #Q.balls==0 and #Q.draws==0 and not Q.cur and Q.pend~=0 and not Q.ask then Q.pend=0 end   -- never left behind
end
----------------------------------------------------------------------------
-- drawing the machine
----------------------------------------------------------------------------
local function bp(br,x,y) return br.x+x*br.w,br.y+y*br.h end
local function reelDigit(c,i,t)
 if not c then return Q.last and Q.last[i] or ({7,7,7})[i] end
 local r=c.d.dr.reels or {1,2,3};local stopAt={c.t0+.6,c.t0+.95,c.T}
 if t>=stopAt[i] then return r[i] end
 return 1+math.floor(t*18+i*3)-math.floor((math.floor(t*18+i*3))/9)*9
end
local function lcd(ui,br,t)
 local L=D.BOARD.lcd;local x,y=bp(br,L.x,L.y);local w,h=L.w*br.w,L.h*br.h
 local kk=(Q.cur and 0) or 0;local kkNow=(Q.kkShown or tonumber(pc().kk) or 0)
 Skin.Rounded(ui,x-4,y-4,w+8,h+8,10,{.55,.40,.10},1);Skin.Rounded(ui,x,y,w,h,8,{.02,.03,.06},1)
 local anim=PDA.Animated()
 if kkNow>0 then local pul=anim and (.5+.5*math.sin(t*6)) or 1;ui:drawRectBorder(x-2,y-2,w+4,h+4,.6+.4*pul,1,.25,.2) end
 local top=kkNow>0 and sub(T('CZ_p_kkleft','KAKUHEN  [N]'),'N',kkNow) or T('CZ_p_title','PACHINKO')
 centre(ui,top,x+w/2,y+6,w-10,kkNow>0 and {1,.40,.30} or gold)
 local c=Q.cur;local cw=math.floor((w-30)/3);local ch=h-lh()*2-22
 for i=1,3 do
  local rx=x+10+(i-1)*(cw+5);local ry=y+lh()+12
  Skin.Rounded(ui,rx,ry,cw,ch,6,{.10,.10,.16},1)
  local dg=reelDigit(c,i,t);local spinning=c and t<({c.t0+.6,c.t0+.95,c.T})[i]
  local col=(dg==7 and {1,.30,.25}) or ((dg==1 or dg==3 or dg==5 or dg==9) and {1,.82,.30}) or {.55,.85,1}
  if spinning then col={col[1]*.7,col[2]*.7,col[3]*.7} end
  centre(ui,tostring(dg),rx+cw/2,ry+(ch-lh(UIFont.Large))/2,cw-6,col,UIFont.Large)
 end
 if c and c.reach and t>=c.t0+.95 then local pul=anim and (.5+.5*math.sin(t*10)) or 1
  centre(ui,T('CZ_p_reach','REACH!'),x+w/2,y+h-lh()-6,w-10,{1,.4*pul+.4,.3},UIFont.Small) end
 -- the hold lamps: draws waiting (up to 4, like a real machine)
 local n=#Q.draws;local lr=math.max(4,math.floor(h*.045))
 for i=1,4 do disk(ui,x+w/2+(i-2.5)*lr*3,y+h+lr*2+2,lr,i<=n and {1,.75,.25} or {.25,.18,.10},1) end
 if n>4 then line(ui,'+'..(n-4),x+w/2+lr*7,y+h+lr+2,60,{1,.75,.25}) end
end
local function pocket(ui,br,pk,name,t,lit)
 local cx,cy=bp(br,pk.x,pk.y);local s=pk.w*br.w*(lit and 1.15 or 1)
 local tx=tex(name);if tx then ui:drawTextureScaled(tx,cx-s/2,cy-s*.62,s,s,1,1,1,1) else Skin.Rounded(ui,cx-s/2,cy-s/4,s,s/2,6,gold,1) end
end
function CZ.PachiBoard(ui,br,t)
 local bt=tex('Board');if bt then ui:drawTextureScaled(bt,br.x,br.y,br.w,br.h,1,1,1,1) else Skin.Rounded(ui,br.x,br.y,br.w,br.h,12,{.25,.05,.10},1) end
 ui:drawRectBorder(br.x,br.y,br.w,br.h,1,gold[1],gold[2],gold[3])
 local kkNow=(Q.kkShown or tonumber(pc().kk) or 0)
 -- the pins: baked into the board picture (1.0.12 performance: ~200 draws a frame fewer); drawn only without it
 if not bt then local pr=math.max(2,br.w*.009)
  for _,pin in ipairs(D.Pins()) do local x,y=bp(br,pin.x,pin.y);disk(ui,x,y,pr+1,{.15,.12,.08},1);disk(ui,x,y,pr,{.92,.86,.62},1) end
 end
 -- the pockets (the START pocket opens wider during KAKUHEN)
 pocket(ui,br,D.BOARD.tl,'Tulip',t);pocket(ui,br,D.BOARD.tr,'Tulip',t)
 pocket(ui,br,D.BOARD.start,'Start',t,kkNow>0)
 local ox,oy=bp(br,.5,D.BOARD.out.y);Skin.Rounded(ui,ox-br.w*.08,oy-6,br.w*.16,12,6,{0,0,0},.9)
 lcd(ui,br,t)
 -- the balls
 local bs=math.max(7,br.w*.032);local btx=tex('Ball')
 for _,b in ipairs(Q.balls) do
  local u=t-b.t0
  if u>=0 then local fx,fy=at(b.path,u);local x,y=bp(br,fx,fy)
   if btx then ui:drawTextureScaled(btx,x-bs/2,y-bs/2,bs,bs,1,1,1,1) else disk(ui,x,y,bs/2,{.85,.85,.9},1) end end
 end
 -- wins floating up from their pocket
 local keep={}
 for _,p in ipairs(Q.pops) do local k=(t-p.at)/1.1
  if k<1 then local x,y=bp(br,p.x,p.y);centre(ui,p.s,x,y-24-k*30,140,p.c);keep[#keep+1]=p end
 end
 Q.pops=keep
 -- FEVER!
 local f=Q.fever
 if f and t-f.at<2.6 then
  local k=(t-f.at)/2.6;local pul=PDA.Animated() and (.5+.5*math.sin(t*12)) or 1
  local L=D.BOARD.lcd;local _,y=bp(br,L.x,L.y+L.h+.05);local w=br.w*.84;local x=br.x+(br.w-w)/2   -- 1.0.12: the board's width
  local bh=lh(UIFont.Large)*2+16
  Skin.Rounded(ui,x,y,w,bh,10,{.30,.04,.02},.92);ui:drawRectBorder(x,y,w,bh,pul,1,.85,.3)
  local title=f.jp>0 and T('BankJackpot','JACKPOT') or (f.kk and T('CZ_p_kakuhen','KAKUHEN FEVER!') or T('CZ_p_fever','FEVER!'))
  local tf=(U.width and U.width(title,UIFont.Large) or 0)>w-16 and UIFont.Medium or UIFont.Large
  centre(ui,title,x+w/2,y+6+(tf==UIFont.Medium and (lh(UIFont.Large)-lh(UIFont.Medium))/2 or 0),w-12,{1,.75+.25*pul,.3},tf)
  centre(ui,'+'..money(f.win),x+w/2,y+lh(UIFont.Large)+10,w-12,{1,1,.85},UIFont.Large)
  if k>.98 then Q.fever=nil end
 elseif f then Q.fever=nil end
end
----------------------------------------------------------------------------
-- the page
----------------------------------------------------------------------------
local function goldKey(ui,r,label,fn,on,disabled,mx,my,c)
 c=c or gold;local hov=inside(mx,my,r) and not disabled
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,disabled and {.10,.05,.05} or (on and {.40,.14,.06}) or hov and {.34,.10,.08} or {.20,.05,.05},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .25 or (on or hov) and 1 or .6,c[1],c[2],c[3])
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh(UIFont.Medium))/2,r.w-10,disabled and {.45,.36,.30} or c,UIFont.Medium)
 if not disabled then hit(ui,r,fn) end
end
local RULES={'Choose a stake per ball, then LAUNCH one ball or switch AUTO on (three balls a press while your money lasts).',
 'A ball in a TULIP pays x[TP]. A ball in the START pocket comes back (x[SP]) and spins the reels; up to 4 spins wait on the hold lamps.',
 'Three of a kind is a FEVER: x[FP] your stake. An odd number (1, 3, 5, 9) is a KAKUHEN FEVER: the next [KS] spins hit far more often and the START pocket opens wider.',
 '7-7-7 is the JACKPOT of the server: all of it from a stake of [JB], a share below. Every ball adds $1 to it.',
 'Every ball is decided by the server; the machine returns about 88 % of the stakes, like the slot machine.'}
function CZ.PachiRules(ui,o,mx,my)
 Skin.Rounded(ui,o.x,o.y,o.w,o.h,14,{.06,.02,.03},.97);ui:drawRectBorder(o.x,o.y,o.w,o.h,1,gold[1],gold[2],gold[3])
 hit(ui,o,function() Q.rules=false end,true)
 line(ui,T('CZ_p_howto','HOW TO PLAY PACHINKO'),o.x+18,o.y+12,o.w-170,gold,UIFont.Large)
 goldKey(ui,{x=o.x+o.w-130,y=o.y+12,w=112,h=lh()+12},T('CZ_b_close','CLOSE'),function() Q.rules=false;sound('Key') end,false,false,mx,my)
 local y=o.y+lh(UIFont.Large)+28
 for i,fb in ipairs(RULES) do
  local s=T('CZ_p_r'..i,fb);s=sub(s,'TP',PP.TULIP_PAY);s=sub(s,'SP',PP.START_PAY);s=sub(s,'FP',PP.FEVER_PAY);s=sub(s,'KS',PP.KK_SPINS)
  s=sub(s,'JB',money(tonumber(pc().jb) or 250))
  if y+lh()*2>o.y+o.h-8 then break end
  y=y+U.para(ui,s,o.x+24,y,o.w-48,{.92,.90,.84},UIFont.Small)+12
 end
end
function CZ.Pachinko(ui,area,mx,my,t)
 CZ.PachiUpdate(t)
 local inner=CZ.Cabinet(ui,area,T('CZ_p_title','PACHINKO'),t,function(jr)
  Skin.Rounded(ui,jr.x,jr.y,jr.w,jr.h,6,{.02,0,0},1);ui:drawRectBorder(jr.x,jr.y,jr.w,jr.h,.8,1,.3,.25)
  centre(ui,T('BankJackpot','JACKPOT')..'  '..money(B.Jackpot()),jr.x+jr.w/2,jr.y+(jr.h-lh(UIFont.Medium))/2,jr.w-14,{1,.40,.30},UIFont.Medium)
 end)
 -- the board on the left (as tall as the cabinet, near square), the controls on the right
 local bh=inner.h;local bw=math.min(math.floor(inner.w*.46),math.floor(bh*.95))
 local br={x=inner.x,y=inner.y,w=bw,h=bh}
 CZ.PachiBoard(ui,br,t)
 local px=br.x+bw+18;local pw=inner.x+inner.w-px;local y=inner.y
 local st=stake();local bal=tonumber(B.state and B.state.bal) or 0
 -- the stake per ball: chips
 line(ui,T('CZ_p_stake','STAKE PER BALL'),px,y,pw,gold,UIFont.Medium);y=y+lh(UIFont.Medium)+4
 local list=CZ.PachiStakes();local rad=math.max(14,math.min(24,math.floor(pw/(#list*2.6))))
 local cx0=px+rad+4
 for i,v in ipairs(list) do local cx=cx0+(i-1)*rad*2.4;local cy=y+rad+6;local cr={x=cx-rad,y=cy-rad,w=2*rad,h=2*rad}
  CZ.Chip(ui,cx,cy,rad,v,v==st,inside(mx,my,cr),t)
  hit(ui,cr,function() Q.stake=v;sound('Key') end)
 end
 y=y+rad*2+16
 -- LAUNCH (one ball) and AUTO side by side
 local can=bal>=st and not Q.ask
 local kh=math.max(lh(UIFont.Large)+lh()+14,math.floor(inner.h*.15));local lw=math.floor(pw*.58)
 CZ.BigKey(ui,{x=px,y=y,w=lw,h=kh},T('CZ_p_launch','LAUNCH'),sub(T('CZ_p_launch_s','1 ball  -  [P]'),'P',money(st)),can and not Q.auto,Q.ask~=nil,function() CZ.PachiLaunch(1) end,mx,my,t)
 goldKey(ui,{x=px+lw+10,y=y,w=pw-lw-10,h=kh-6},Q.auto and T('CZ_p_autostop','AUTO: ON  -  STOP') or T('CZ_p_auto','AUTO  (3 balls a press)'),function()
  Q.auto=not Q.auto;sound('Key');if Q.auto then Q.lastAsk=0 end end,Q.auto,bal<st and not Q.auto,mx,my)
 y=y+kh+12
 -- two columns: this machine (KAKUHEN, held spins, the session) and what pays
 local cw=math.floor((pw-12)/2);local bottom=inner.y+inner.h-lh()-24
 local kk=(Q.kkShown or tonumber(pc().kk) or 0)
 local box={x=px,y=y,w=cw,h=math.max(lh()*4+30,math.min(bottom-y,lh()*6+44))};Skin.Rounded(ui,box.x,box.y,box.w,box.h,8,{.10,.02,.03},1);ui:drawRectBorder(box.x,box.y,box.w,box.h,.6,gold[1],gold[2],gold[3])
 local yy=box.y+8;local vx=box.x+box.w*.66
 local function stat(label,value,col) if yy+lh()<=box.y+box.h-4 then line(ui,label,box.x+10,yy,box.w*.64-10,P.muted);line(ui,value,vx,yy,box.w*.34-8,col or P.text);yy=yy+lh()+5 end end
 stat(T('CZ_p_kk','KAKUHEN spins'),tostring(kk),kk>0 and {1,.40,.30} or nil)
 stat(T('CZ_p_held','Spins held'),tostring(#Q.draws+(Q.cur and 1 or 0)))
 stat(T('CZ_p_balls','Balls this session'),tostring(Q.ses.n))
 local net=Q.ses.won-Q.ses.staked
 stat(T('CZ_p_net','Won / lost'),(net>=0 and '+' or '-')..money(math.abs(net)),net>=0 and green or red)
 -- what pays
 local qx=px+cw+12;local qy=y
 Skin.Rounded(ui,qx,qy,cw,box.h,8,{.10,.02,.03},1);ui:drawRectBorder(qx,qy,cw,box.h,.6,gold[1],gold[2],gold[3])
 line(ui,T('CZ_p_pays','PAYS'),qx+10,qy+6,cw-20,gold);qy=qy+lh()+10
 local rows={{tex('Tulip'),T('CZ_p_pay_tulip','Tulip pocket'),'x'..PP.TULIP_PAY},{tex('Start'),T('CZ_p_pay_start','START pocket + a spin'),'x'..PP.START_PAY},
  {nil,T('CZ_p_pay_fever','Three of a kind: FEVER'),'x'..PP.FEVER_PAY},{nil,sub(T('CZ_p_pay_kk','1 3 5 9: KAKUHEN, [N] boosted spins'),'N',PP.KK_SPINS),''},
  {nil,T('CZ_p_pay_jp','7 7 7: the JACKPOT'),''}}
 local ih=lh()+3
 for _,r in ipairs(rows) do
  if qy+ih>y+box.h-4 then break end
  if r[1] then ui:drawTextureScaled(r[1],qx+8,qy-2,ih,ih,1,1,1,1) end
  local tx=qx+ih+14;local vw=r[3]~='' and math.floor(cw*.20) or 0
  line(ui,r[2],tx,qy,cw-(tx-qx)-vw-10,P.text);if vw>0 then line(ui,r[3],qx+cw-vw-8,qy,vw,gold) end;qy=qy+ih+2
 end
 -- RULES
 local rk={x=px,y=inner.y+inner.h-lh()-14,w=math.min(170,pw),h=lh()+14}
 goldKey(ui,rk,T('CZ_p_rules','RULES'),function() Q.rules=not Q.rules;sound('Key') end,Q.rules,false,mx,my)
 if Q.rules then CZ.PachiRules(ui,{x=br.x+10,y=br.y+10,w=inner.w-20,h=inner.h-20},mx,my) end
end
PRPGE_PDAPachinko=Q
return Q
