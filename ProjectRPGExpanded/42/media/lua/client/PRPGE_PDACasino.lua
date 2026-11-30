-- Survivor PDA 1.0.11: the SURVIVOR CASINO page of the bank (Bank > CASINO). A lobby in the slot machine's cabinet
-- style - SINGLE GAMES (the LUCKY SURVIVOR slot machine, WHEEL OF FORTUNE, BLACKJACK, PACHINKO coming soon) and LUCKY
-- ONLINE (games with every survivor of the server: ROULETTE, POKER NIGHT, LUCKY DICE - all COMING SOON) - and the games
-- themselves. The server decides every result (server/PRPGE_BankCasino.lua); this page only draws and animates it.
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local D=require 'PRPGE_CasinoData'
local U=B.U
local P=PDA.P
local CZ={game='lobby',wheel={rot=0},bj={vis={},q=0}}
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,centre,glyph,hit,inside,width,lh,money,clamp,mod,now,sound=U.line,U.centre,U.glyph,U.hit,U.inside,U.width,U.lh,U.money,U.clamp,U.mod,U.now,U.sound
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local function cas() return B.state and type(B.state.casino)=='table' and B.state.casino or {} end
local function poly(ui,x1,y1,x2,y2,x3,y3,x4,y4,c,a)
 if ui.drawPolygon then ui:drawPolygon(nil,x1,y1,x2,y2,x3,y3,x4,y4,c[1],c[2],c[3],a or 1) end
end
local function lamp(ui,x,y,s,on,c) Skin.Rounded(ui,x-s/2,y-s/2,s,s,s/2,c,on and 1 or .22) end
----------------------------------------------------------------------------
-- the cabinet of the slot machine (dark red, gold edge, a marquee with chasing lights): every game stands in one
----------------------------------------------------------------------------
function CZ.Cabinet(ui,r,title,t,right)
 local anim=PDA.Animated()
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,14,{.16,.03,.05},1);Skin.Rounded(ui,r.x+4,r.y+4,r.w-8,r.h-8,12,{.26,.06,.07},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,.9,gold[1],gold[2],gold[3])
 local mh=lh(UIFont.Large)+22;local m={x=r.x+12,y=r.y+10,w=r.w-24,h=mh}
 Skin.Rounded(ui,m.x,m.y,m.w,m.h,10,{.08,.01,.02},1)
 local nl=math.max(10,math.floor(m.w/22));local step=anim and math.floor(t*9) or 0
 for i=0,nl-1 do local on=mod(i+step,3)==0;local lx=m.x+8+i*(m.w-16)/(nl-1);lamp(ui,lx,m.y+5,6,on,{1,.9,.5});lamp(ui,lx,m.y+m.h-5,6,not on,{1,.9,.5}) end
 local pulse=anim and (.85+.15*math.sin(t*3)) or 1
 local rw=right and math.floor(m.w*.40) or 0
 line(ui,title,m.x+18,m.y+11,m.w-rw-50,{gold[1]*pulse,gold[2]*pulse,gold[3]*pulse},UIFont.Large)
 if right then right({x=m.x+m.w-rw-12,y=m.y+10,w=rw,h=m.h-20}) end
 return {x=r.x+16,y=m.y+m.h+12,w=r.w-32,h=r.y+r.h-(m.y+m.h+12)-12}
end
-- the big lit key of the slot machine (SPIN / DEAL): breathes when it can be pressed, sinks while busy
function CZ.BigKey(ui,sr,label,sublabel,can,busy,fn,mx,my,t)
 local anim=PDA.Animated();local hov=inside(mx,my,sr) and can
 local press=busy and 3 or 0;local br=sr.y+press
 local g=anim and can and (.5+.5*math.sin(t*4)) or 0
 if g>0 then for e=1,3 do Skin.Rounded(ui,sr.x-e*3,sr.y-e*3,sr.w+e*6,sr.h+e*6,14+e*3,gold,(.10+.10*g)/e) end end
 Skin.Rounded(ui,sr.x,br+4,sr.w,sr.h-4,14,{.30,.16,.02},1)
 Skin.Rounded(ui,sr.x,br,sr.w,sr.h-6,14,can and (hov and {1,.78,.20} or {.92,.62,.10}) or {.32,.26,.16},1)
 Skin.Rounded(ui,sr.x+6,br+4,sr.w-12,(sr.h-6)*.42,10,{1,1,1},can and .22 or .06)
 if can and anim then local k=mod(t,2.6)/2.6;local sx=sr.x+8+k*(sr.w-40);ui:drawRect(sx,br+6,14,sr.h-18,.18,1,1,1) end
 ui:drawRectBorder(sr.x,br,sr.w,sr.h-6,can and 1 or .35,1,.92,.6)
 local big=sr.h>=lh(UIFont.Large)*2.2 and UIFont.Large or UIFont.Medium
 if sublabel then
  centre(ui,label,sr.x+sr.w/2,br+(sr.h-6)/2-lh(big)*.62,sr.w-20,can and {.22,.08,0} or {.75,.66,.5},big)
  centre(ui,sublabel,sr.x+sr.w/2,br+(sr.h-6)/2+lh(big)*.38,sr.w-20,can and {.30,.12,0} or {.6,.55,.45})
 else centre(ui,label,sr.x+sr.w/2,br+(sr.h-6-lh(big))/2,sr.w-20,can and {.22,.08,0} or {.75,.66,.5},big) end
 if can then hit(ui,sr,fn,true) end
end
local function goldKey(ui,r,label,fn,on,disabled,mx,my,c)
 c=c or gold;local hov=inside(mx,my,r) and not disabled
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,disabled and {.10,.05,.05} or hov and {.34,.10,.08} or {.20,.05,.05},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .25 or (on or hov) and 1 or .6,c[1],c[2],c[3])
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh(UIFont.Medium))/2,r.w-10,disabled and {.45,.36,.30} or c,UIFont.Medium)
 if not disabled then hit(ui,r,fn) end
end
----------------------------------------------------------------------------
-- small pictures for the lobby cards
----------------------------------------------------------------------------
local WCOL={none={.20,.18,.20},money={.10,.48,.30},Normal={.18,.40,.86},Rare={.56,.24,.80},Legendary={.95,.66,.12},sp={.10,.70,.80},blood={.55,.05,.07},soul={.10,.30,.80},marrow={.70,.55,.08},bile={.18,.55,.12}}
local function segCol(s,i)
 local c=(s.k=='box' and WCOL[s.t]) or WCOL[s.k] or WCOL.none
 if s.k=='money' then local f=s.v>=1000 and .25 or s.v>=500 and .12 or 0;c={c[1]+f,c[2]+f*.6,c[3]+f*.3} end
 if s.k=='blood' then local f=(s.v or 1)>=10 and .25 or (s.v or 1)>=5 and .12 or 0;c={c[1]+f,c[2]+f*.2,c[3]+f*.2} end   -- 1.0.12: more blood, brighter
 if s.k=='soul' then local f=(s.v or 1)>=10 and .25 or (s.v or 1)>=5 and .12 or 0;c={c[1]+f*.3,c[2]+f*.6,c[3]+f*.2} end   -- 1.0.12: more souls, brighter
 if s.k=='marrow' or s.k=='bile' then local f=(s.v or 1)>=10 and .22 or (s.v or 1)>=5 and .11 or 0;c={c[1]+f*.5,c[2]+f*.5,c[3]+f*.1} end   -- 1.0.12: the clothing forge's
 if mod(i,2)==0 then c={c[1]*.86,c[2]*.86,c[3]*.86} end
 return c
end
function CZ.WheelDraw(ui,cx,cy,R,rot,detail,t)
 local n=#D.WHEEL;local step=math.pi*2/n
 for i,s in ipairs(D.WHEEL) do
  local a0=rot+(i-1)*step-math.pi/2;local a1=a0+step/2;local a2=a0+step;local c=segCol(s,i)
  if s.jp then c={.62,.05,.07} end
  poly(ui,cx,cy,cx+math.cos(a0)*R,cy+math.sin(a0)*R,cx+math.cos(a1)*R,cy+math.sin(a1)*R,cx+math.cos(a2)*R,cy+math.sin(a2)*R,c,1)
  if s.jp then
   -- the JACKPOT slot: red with a gold edge and a pulsing gold glow
   local pul=PDA.Animated() and (.5+.5*math.sin((t or 0)*5)) or .6
   local Ri=R*.95
   poly(ui,cx+math.cos(a0)*Ri,cy+math.sin(a0)*Ri,cx+math.cos(a0)*R,cy+math.sin(a0)*R,cx+math.cos(a2)*R,cy+math.sin(a2)*R,cx+math.cos(a2)*Ri,cy+math.sin(a2)*Ri,{.95,.70,.20},.85)
   poly(ui,cx,cy,cx+math.cos(a0)*Ri,cy+math.sin(a0)*Ri,cx+math.cos(a1)*Ri,cy+math.sin(a1)*Ri,cx+math.cos(a2)*Ri,cy+math.sin(a2)*Ri,{1,.75,.20},.10+.22*pul)
  end
  -- the gold rim
  local Ro=R+7
  poly(ui,cx+math.cos(a0)*R,cy+math.sin(a0)*R,cx+math.cos(a0)*Ro,cy+math.sin(a0)*Ro,cx+math.cos(a2)*Ro,cy+math.sin(a2)*Ro,cx+math.cos(a2)*R,cy+math.sin(a2)*R,{.70,.50,.14},1)
  -- the divider
  poly(ui,cx,cy,cx+math.cos(a0-.004)*R,cy+math.sin(a0-.004)*R,cx+math.cos(a0+.006)*R,cy+math.sin(a0+.006)*R,cx,cy,{.95,.85,.55},.8)
  if detail then
   local am=a0+step/2
   -- the prize icon and its value inside the slot
   local ir=s.jp and R*.50 or R*.60;local is=math.max(10,math.floor(math.min(s.k=='box' and R*.18 or R*.15,ir*step*(s.k=='box' and .92 or .78))));local ix,iy=cx+math.cos(am)*ir,cy+math.sin(am)*ir
   if s.jp then glyph(ui,'CZStar',ix-is/2,iy-is/2,is,{1,.86,.30})
    local jr=R*.68;local jx,jy=cx+math.cos(am)*jr,cy+math.sin(am)*jr;local jv=(B.Jackpot and tonumber(B.Jackpot())) or s.v;local jl=jv>=1000 and ('$'..math.floor(jv/1000)..'K') or ('$'..math.floor(jv))   -- 1.0.12: the live jackpot
    local js=math.min(1.15,(jr*step*.95)/math.max(1,width(jl)));ui:drawTextZoomed(jl,jx-width(jl)*js/2,jy-lh()*js/2,js,1,.90,.40,1,UIFont.Small)
   elseif s.k=='box' then local tex=TC.ItemIcon and TC.ItemIcon(D.BOX_ITEM[s.t]);if tex then TC.DrawIcon(ui,tex,ix-is/2,iy-is/2,is) else glyph(ui,'Parcel',ix-is/2,iy-is/2,is,WCOL[s.t] or gold) end
   elseif s.k=='money' then glyph(ui,'Coin',ix-is/2,iy-is/2,is,gold)
   elseif s.k=='sp' then glyph(ui,'SP',ix-is/2,iy-is/2,is,{.6,1,1})
   elseif s.k=='blood' then local tex=TC.ItemIcon and TC.ItemIcon(D.BLOOD_ITEM);if tex then TC.DrawIcon(ui,tex,ix-is/2,iy-is/2,is) else glyph(ui,'Coin',ix-is/2,iy-is/2,is,{1,.3,.3}) end
   elseif s.k=='soul' then local tex=TC.ItemIcon and TC.ItemIcon(D.SOUL_ITEM);if tex then TC.DrawIcon(ui,tex,ix-is/2,iy-is/2,is) else glyph(ui,'Heart',ix-is/2,iy-is/2,is,{.5,.8,1}) end
   elseif s.k=='marrow' or s.k=='bile' then local tex=TC.ItemIcon and TC.ItemIcon(s.k=='marrow' and D.MARROW_ITEM or D.BILE_ITEM);if tex then TC.DrawIcon(ui,tex,ix-is/2,iy-is/2,is) else glyph(ui,'Forge',ix-is/2,iy-is/2,is,{1,.85,.3}) end
   else glyph(ui,'Reset',ix-is/2,iy-is/2,is*.8,{.55,.50,.50},.7) end
   local lr=R*.84;local lx,ly=cx+math.cos(am)*lr,cy+math.sin(am)*lr
   local lab=(s.jp and T('CZ_w_jackpot','JACKPOT')) or (s.k=='money' and ('$'..(s.v>=1000 and (math.floor(s.v/1000)..'K') or tostring(s.v)))) or (s.k=='sp' and T('CZ_w_l_sp','1 SP')) or (s.k=='box' and T('CZ_w_l_'..s.t,s.t)) or ((s.k=='blood' or s.k=='soul' or s.k=='marrow' or s.k=='bile') and ('x'..tostring(s.v or 1))) or ''
   if lab~='' then local sc=math.min(1,(lr*step*.92)/math.max(1,width(lab)));ui:drawTextZoomed(lab,lx-width(lab)*sc/2,ly-lh()*sc/2,sc,1,.97,.88,1,UIFont.Small) end
  end
 end
 -- lights on the rim, the hub
 local anim=PDA.Animated();local blink=anim and math.floor((t or 0)*6) or 0
 for i=1,n do local a=rot+(i-1)*step-math.pi/2;lamp(ui,cx+math.cos(a)*(R+3.5),cy+math.sin(a)*(R+3.5),math.max(4,R*.035),mod(i+blink,2)==0,{1,.92,.6}) end
 -- the jackpot slot's own lamps along its rim, blinking fast
 local fast=anim and math.floor((t or 0)*10) or 0
 for i,s in ipairs(D.WHEEL) do if s.jp then
  for k=1,3 do local a=rot+(i-1)*step-math.pi/2+step*k/4;lamp(ui,cx+math.cos(a)*(R+3.5),cy+math.sin(a)*(R+3.5),math.max(5,R*.045),mod(k+fast,2)==0,{1,.35,.25}) end
 end end
 local hr=math.max(10,R*.16);Skin.Rounded(ui,cx-hr,cy-hr,2*hr,2*hr,hr,{.70,.50,.14},1);Skin.Rounded(ui,cx-hr*.7,cy-hr*.7,1.4*hr,1.4*hr,hr*.7,{.22,.05,.05},1)
 -- the pointer at the top
 local pw=math.max(9,R*.09);local py=cy-R-12
 poly(ui,cx-pw,py-pw*.6,cx+pw,py-pw*.6,cx+pw*.25,py+pw*1.6,cx-pw*.25,py+pw*1.6,{1,.86,.35},1)
end
----------------------------------------------------------------------------
-- a playing card: face (rank in the corners, the suit in the middle) or its red back
----------------------------------------------------------------------------
local SUIT={'S','H','D','C'};local suitTex={}
local function suit(ui,k,x,y,s,c)
 if suitTex[k]==nil then suitTex[k]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_CardSuit'..k..'.png') or false end
 if suitTex[k] then ui:drawTextureScaled(suitTex[k],x,y,s,s,1,c[1],c[2],c[3]) else Skin.Rounded(ui,x,y,s,s,s/2,c,1) end
end
function CZ.Card(ui,x,y,w,h,c,face,flip)
 flip=flip or 1;local fw=w*math.abs(flip);local fx=x+(w-fw)/2
 Skin.Rounded(ui,fx+2,y+3,fw,h,math.min(8,w*.1),{0,0,0},.35)
 if not face or (tonumber(c) or 0)<=0 then
  Skin.Rounded(ui,fx,y,fw,h,math.min(8,w*.1),{.62,.08,.10},1);ui:drawRectBorder(fx,y,fw,h,1,.95,.85,.6)
  if fw>8 then Skin.Rounded(ui,fx+fw*.14,y+h*.10,fw*.72,h*.80,math.min(6,w*.08),{.45,.04,.06},1)
   for k=1,4 do local yy=y+h*(.12+.19*k)-h*.05;ui:drawRect(fx+fw*.2,yy,fw*.6,1,.45,1,.85,.5) end end
  return
 end
 Skin.Rounded(ui,fx,y,fw,h,math.min(8,w*.1),{.97,.96,.93},1);ui:drawRectBorder(fx,y,fw,h,.9,.55,.50,.42)
 if fw<w*.35 then return end
 local k=D.Suit(c);local col=(k==2 or k==3) and {.80,.10,.12} or {.10,.10,.12}
 local rk=D.RANK_TEXT[D.Rank(c)] or '?'
 local f=h>=90 and UIFont.Medium or UIFont.Small
 ui:drawTextZoomed(rk,fx+w*.08,y+h*.04,1,col[1],col[2],col[3],1,f)
 suit(ui,SUIT[k],fx+w*.08,y+h*.04+lh(f),w*.18,col)
 suit(ui,SUIT[k],fx+fw/2-w*.22,y+h/2-w*.22,w*.44,col)
 ui:drawTextZoomed(rk,fx+fw-w*.08-width(rk,f),y+h-h*.04-lh(f),1,col[1],col[2],col[3],1,f)
end
----------------------------------------------------------------------------
-- the lobby
----------------------------------------------------------------------------
CZ.GAMES={
 {id='slots',name='CZ_slots',fb='SLOT MACHINE',d='CZ_slots_d',dfb='Up to x250 and the shared jackpot',art='slots'},
 {id='wheel',name='CZ_wheel',fb='WHEEL OF FORTUNE',d='CZ_wheel_d',dfb='[PRICE] a spin: Mystery Boxes, money and a skill point',art='wheel'},
 {id='bj',name='CZ_bj',fb='BLACKJACK',d='CZ_bj_d',dfb='Beat the dealer to 21 - bets [MIN] to [MAX]',art='cards'},
 {id='pachinko',name='CZ_pachinko',fb='PACHINKO',d='CZ_pachinko_d2',dfb='Balls from [PMIN]: FEVER x130, KAKUHEN and the jackpot',art='pins'}}   -- 1.0.12: open
CZ.ONLINE={
 {id='roulette',name='CZ_roulette',fb='ROULETTE',d='CZ_roulette_d2',dfb='Rooms of survivors around one wheel: bets from [RMIN]',art='roulette'},   -- 1.0.12: open
 {id='poker',name='CZ_poker',fb='POKER NIGHT',d='CZ_poker_d2',dfb="No-Limit Hold'em between survivors: blinds [PBB]",art='poker'},   -- 1.0.12: open
 {id='dice',name='CZ_dice',fb='LUCKY DICE',d='CZ_dice_d2',dfb="Liar's Dice between survivors: stakes from [DMIN]",art='dice'}}   -- 1.0.12: open
local function gameOn(id)
 local c=cas();local s=B.state or {}
 local BP=PRPGE_BankParts;local pid=BP and BP.GAME[id];if pid and B.Part and not B.Part(pid) then return false end   -- 1.0.12: switched off on this world
 if id=='slots' then return (tonumber(s.maxBet) or 0)>0 end
 if id=='wheel' then return (tonumber(c.wheel and c.wheel.price) or 0)>0 end
 if id=='bj' then return (tonumber(c.bj and c.bj.max) or 0)>0 end
 if id=='pachinko' then return CZ.Pachinko~=nil and (tonumber(c.pachi and c.pachi.max) or 0)>0 end   -- 1.0.12
 if id=='roulette' then return CZ.Roulette~=nil and (tonumber(c.roulette and c.roulette.max) or 0)>0 end   -- 1.0.12
 if id=='poker' then return CZ.Poker~=nil and not (c.poker and c.poker.on==false) end   -- 1.0.12
 if id=='dice' then return CZ.Dice~=nil and not (c.dice and c.dice.on==false) end   -- 1.0.12
 return false
end
-- 1.0.12: the games of a list a world has not switched off (COMING SOON cards stay)
function CZ.Shown(list) local out={};local BP=PRPGE_BankParts;for _,g in ipairs(list) do local pid=BP and BP.GAME[g.id];if g.soon or not pid or not B.Part or B.Part(pid) then out[#out+1]=g end end;return out end
-- every game has a flat icon in the style of the slot machine icon (PRPGE_UI_InfoCZ*.png, tools/parts_1_0_11/casino/make_casino_icons.py)
local ART={slots='Slots',wheel='CZWheel',cards='CZCards',pins='CZPachinko',roulette='CZRoulette',poker='CZPoker',dice='CZDice'}
local function art(ui,kind,r,t,dim,hov)
 local s=math.min(r.w,r.h);local cx,cy=r.x+r.w/2,r.y+r.h/2;local g=s*.72
 glyph(ui,ART[kind] or 'Slots',cx-g/2,cy-g/2,g,dim and P.muted or (hov and {1,.85,.40} or gold),dim and .55 or 1)
end
local function gameCard(ui,r,g,mx,my,t)
 local on=not g.soon and gameOn(g.id);local hov=inside(mx,my,r) and on
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,10,hov and {.30,.08,.09} or {.12,.02,.03},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,hov and 1 or g.soon and .3 or .7,gold[1],gold[2],gold[3])
 local ah=math.floor(r.h*.50);art(ui,g.art,{x=r.x+10,y=r.y+8,w=r.w-20,h=ah},t,g.soon,hov)
 local y=r.y+ah+14
 centre(ui,T(g.name,g.fb),r.x+r.w/2,y,r.w-16,g.soon and {.62,.52,.44} or gold,UIFont.Medium);y=y+lh(UIFont.Medium)+4
 local c=cas();local d=T(g.d,g.dfb)
 d=sub(d,'RMIN',money(c.roulette and c.roulette.min or 0))   -- 1.0.12: roulette
 d=sub(d,'PBB',money(c.poker and c.poker.bb or 20))   -- 1.0.12: poker
 d=sub(d,'DMIN',money(c.dice and c.dice.minStake or 50))   -- 1.0.12: dice
 d=sub(d,'PMIN',money(c.pachi and c.pachi.min or 0));d=sub(d,'PMAX',money(c.pachi and c.pachi.max or 0))   -- 1.0.12: pachinko
 d=sub(d,'PRICE',money(c.wheel and c.wheel.price or 0));d=sub(d,'MIN',money(c.bj and c.bj.min or 0));d=sub(d,'MAX',money(c.bj and c.bj.max or 0))
 -- the wheel's card counts down while it recharges
 local dc=P.muted;local left=(g.id=='wheel' and on and CZ.WheelLeft) and CZ.WheelLeft() or 0
 if left>0 then d=sub(T('CZ_w_next','Next spin in [T]'),'T',CZ.Clock(left));dc=amber end
 for _,s in ipairs(U.wrap and U.wrap(d,r.w-20) or {d}) do if y+lh()>r.y+r.h-lh()-20 then break end;centre(ui,s,r.x+r.w/2,y,r.w-20,dc);y=y+lh()+2 end
 local kr={x=r.x+14,y=r.y+r.h-lh()-20,w=r.w-28,h=lh()+12}
 if g.soon then
  Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,6,{.08,.02,.02},1);ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,.4,amber[1],amber[2],amber[3])
  centre(ui,T('CZ_soon_s','COMING SOON'),kr.x+kr.w/2,kr.y+6,kr.w-10,amber)
 elseif on then goldKey(ui,kr,T('CZ_play','PLAY')..(left>0 and ('   '..CZ.BigClock(left)) or ''),function() CZ.game=g.id;sound('Key') end,false,false,mx,my)
 else centre(ui,T('CZ_off','Closed on this server'),kr.x+kr.w/2,kr.y+6,kr.w-10,P.muted) end
 if on then hit(ui,r,function() CZ.game=g.id;sound('Key') end) end
end
function CZ.Lobby(ui,area,mx,my,t)
 local inner=CZ.Cabinet(ui,area,T('CZ_title','LUCKY SURVIVOR'),t,function(jr)
  Skin.Rounded(ui,jr.x,jr.y,jr.w,jr.h,6,{.02,0,0},1);ui:drawRectBorder(jr.x,jr.y,jr.w,jr.h,.8,1,.3,.25)
  centre(ui,T('BankJackpot','JACKPOT')..'  '..money(B.Jackpot()),jr.x+jr.w/2,jr.y+(jr.h-lh(UIFont.Medium))/2,jr.w-14,{1,.40,.30},UIFont.Medium)
 end)
 local gap=12;local sh=lh(UIFont.Medium)+8
 local half=math.floor((inner.h-2*sh-gap*3)*.56)
 -- SINGLE GAMES
 line(ui,T('CZ_single','SINGLE GAMES'),inner.x+4,inner.y,inner.w*.5,gold,UIFont.Medium)
 local GS=CZ.Shown(CZ.GAMES);local n=math.max(1,#GS);local cw=math.floor((inner.w-gap*(n-1))/n);local y=inner.y+sh   -- 1.0.12: only the games switched on
 if #GS==0 then centre(ui,T('CZ_none','No game of this kind is open on this server'),inner.x+inner.w/2,y+half/2-lh()/2,inner.w-40,P.muted) end
 for i,g in ipairs(GS) do gameCard(ui,{x=inner.x+(i-1)*(cw+gap),y=y,w=cw,h=half},g,mx,my,t) end
 -- LUCKY ONLINE, under a COMING SOON! banner
 y=y+half+gap
 line(ui,T('CZ_online','LUCKY ONLINE'),inner.x+4,y,inner.w*.4,{.45,.80,1},UIFont.Medium)
 line(ui,T('CZ_online_note','Play with the other survivors of this server'),inner.x+inner.w*.24,y+lh(UIFont.Medium)-lh()-2,inner.w*.4,P.muted)
 local bw=math.min(360,math.floor(inner.w*.32));local br={x=inner.x+inner.w-bw,y=y-4,w=bw,h=sh+2}
 local anim=PDA.Animated();local pul=anim and (.6+.4*math.sin(t*4)) or 1
 local anySoon=false;for _,g in ipairs(CZ.ONLINE) do if g.soon then anySoon=true end end   -- 1.0.12: every online game open = no banner
 if anySoon then Skin.Rounded(ui,br.x,br.y,br.w,br.h,8,{.40*pul,.20*pul,.02},1);ui:drawRectBorder(br.x,br.y,br.w,br.h,1,1,.82,.3)
 centre(ui,T('CZ_soon','COMING SOON!'),br.x+br.w/2,br.y+(br.h-lh(UIFont.Medium))/2,br.w-10,{1,.92,.55},UIFont.Medium) end
 y=y+sh+4;local oh=inner.y+inner.h-y
 local OS=CZ.Shown(CZ.ONLINE);local m=math.max(1,#OS);local ow=math.floor((inner.w-gap*(m-1))/m)
 for i,g in ipairs(OS) do gameCard(ui,{x=inner.x+(i-1)*(ow+gap),y=y,w=ow,h=oh},g,mx,my,t) end
end
----------------------------------------------------------------------------
-- WHEEL OF FORTUNE
----------------------------------------------------------------------------
local W=CZ.wheel
-- the REAL seconds left before the next spin: the server's count at the last snapshot, less the real time since it
-- came (BankWheelCooldown real minutes, 60 by default, 0 = no wait)
local function wheelLeft()
 local w=cas().wheel or {};local left=tonumber(w.left) or 0
 if left<=0 then return 0 end
 if W.cw~=w then W.cw=w;W.t0=now() end
 return math.max(0,left-math.max(0,now()-(W.t0 or now())))
end
CZ.WheelLeft=wheelLeft
-- seconds as a clock: 59:12, or 1:00:00 from an hour (rounded up: the wheel is ready when it shows 0:00)
function CZ.BigClock(sec)
 local s=math.ceil(math.max(0,sec));local h=math.floor(s/3600);s=s-h*3600;local m=math.floor(s/60);s=s-m*60
 if h>0 then return string.format('%d:%02d:%02d',h,m,s) end
 return string.format('%d:%02d',m,s)
end
CZ.Clock=CZ.BigClock
-- pay to skip the wait (BankWheelSkipPrice, 100 by default, 0 = no skip); the spin itself is paid after, as always
function CZ.WheelSkip()
 local w=cas().wheel or {};local cost=tonumber(w.skip) or 0
 if cost<=0 or W.skipAsk then return end
 if (tonumber(B.state and B.state.bal) or 0)<cost then B.Status(T('BankNoFunds','Not enough money in the bank'),false);sound('Deny');return end
 W.skipAsk=now();sound('Key');B.Ask('WheelSkip',{})
end
function CZ.Frozen() if W.spin then return W.spin.bal0-W.spin.price end;if CZ.PachiFrozen then return CZ.PachiFrozen() end;return nil end   -- 1.0.12: pachinko wins shown when seen
-- the wheel turning: a looping sound (user), stopped by its handle when the wheel lands, the page changes or the PDA closes
local loopH,loopSeen=nil,0
local function loopStop()
 if loopH then local sm=getSoundManager and getSoundManager();if sm then pcall(function() sm:stopUISound(loopH) end) end;loopH=nil end
end
local function loopStart()
 if loopH then return end
 if PDA.Option and PDA.SOUNDS and PDA.Option('PDASounds')==PDA.SOUNDS.OFF then return end
 local sm=getSoundManager and getSoundManager();if not sm then return end
 local ok,h=pcall(function() return sm:playUISound('PRPGE_PDA_WheelLoop') end)
 if ok and h and h~=-1 and h~=0 then loopH=h;loopSeen=now()
  local okA,Au=pcall(require,'RPG_Client_ModAudio');local v=okA and type(Au)=='table' and Au.getVolume and Au.getVolume() or 1
  if v<1 then pcall(function() local e=sm:getUIEmitter();if e then e:setVolume(h,v) end end) end
 end
end
CZ.LoopStop=loopStop
-- a safety net: a loop that is no longer drawn (the PDA closed, another page) stops (cheap: nothing to do without one)
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() if loopH and (not CZ.wheel.spin or now()-loopSeen>.6) then loopStop() end end,15,'CasinoWheelLoop') end end
function CZ.WheelSpin()
 local w=cas().wheel or {};local price=tonumber(w.price) or 0
 if W.spin or price<=0 then return end
 if (tonumber(B.state and B.state.bal) or 0)<price then B.Status(T('BankNoFunds','Not enough money in the bank'),false);sound('Deny');return end
 W.spin={t0=now(),r0=W.rot,price=price,bal0=tonumber(B.state.bal) or 0};W.win=nil;sound('SlotSpin');loopStart();B.Ask('Wheel',{})
end
local SPEED=7   -- radians per second while waiting for the server
local function ease(u) return 1-(1-u)^3 end
local function updateWheel(t)
 local sp=W.spin;if not sp then return end
 loopSeen=now()
 if not sp.res and not sp.fail and t-sp.t0>5 then sp.fail='BankFailed' end
 if (sp.res or sp.fail) and not sp.plan then
  local n=#D.WHEEL;local step=math.pi*2/n;local cur=sp.r0+SPEED*(t-sp.t0)
  local i=sp.res and sp.res.i or 1
  local target=-((i-.5)*step)
  local base=cur+math.pi*2*4;target=target+math.ceil((base-target)/(math.pi*2))*math.pi*2
  sp.plan={a=t,ra=cur,T=t+(sp.fail and 1 or 4.2),rb=sp.fail and cur+2 or target}
 end
 if not sp.plan then W.rot=sp.r0+SPEED*(t-sp.t0);return end
 local pl=sp.plan;local u=clamp((t-pl.a)/math.max(.01,pl.T-pl.a),0,1);local nr=pl.ra+(pl.rb-pl.ra)*ease(u)
 local n=#D.WHEEL;local step=math.pi*2/n
 if math.floor(nr/step)~=math.floor(W.rot/step) and u<.97 then sound('Hover') end   -- a click on every peg
 W.rot=nr
 if u>=1 then
  W.spin=nil;W.rot=mod(W.rot,math.pi*2);loopStop()   -- the wheel landed: the turning sound stops
  if sp.res then
   local s=D.WHEEL[sp.res.i] or {};W.win={i=sp.res.i,s=s,at=t,jpa=tonumber(sp.res.jp)}
   if s.k=='none' then sound('Deny')
   elseif s.k=='box' then CZ.TierSound(s.t);B.burst(nil,nil,s.t=='Legendary' and 60 or 24,'Parcel')   -- the box's own rarity sound
   elseif s.k=='sp' then W.spWin=true;sound('SlotJackpot');B.burst(nil,nil,40,'Coin')
   elseif s.k=='blood' then CZ.TierSound((s.v or 1)>=10 and 'Legendary' or (s.v or 1)>=5 and 'Rare' or 'Normal');B.burst(nil,nil,12+2*(s.v or 1),'Coin')   -- 1.0.12: Zombie Blood
   elseif s.k=='soul' then CZ.TierSound((s.v or 1)>=10 and 'Legendary' or (s.v or 1)>=5 and 'Rare' or 'Normal');B.burst(nil,nil,12+2*(s.v or 1),'Coin')   -- 1.0.12: Evil Souls
   elseif s.k=='marrow' or s.k=='bile' then CZ.TierSound((s.v or 1)>=10 and 'Legendary' or (s.v or 1)>=5 and 'Rare' or 'Normal');B.burst(nil,nil,12+2*(s.v or 1),'Coin')   -- 1.0.12: the clothing forge's
   elseif s.k=='sp' or (s.k=='box' and s.t=='Legendary') or (s.k=='money' and (s.v or 0)>=5000) then sound('SlotJackpot');B.burst(nil,nil,60,s.k=='box' and 'Parcel' or 'Coin')
   else sound('SlotWin');B.burst(nil,nil,18,s.k=='box' and 'Parcel' or 'Coin') end
  else B.Status(T(tostring(sp.fail),tostring(sp.fail)),false) end
 end
end
local function prizeName(s)
 if s.k=='money' then return money(s.v) end
 if s.k=='box' then return T('CZ_w_box_'..s.t,s.t..' Mystery Box') end
 if s.k=='sp' then return T('CZ_w_sp','1 skill point') end
 if s.k=='blood' then return T('FG_blood','Evil Blood')..' x'..tostring(s.v or 1) end   -- 1.0.12
 if s.k=='soul' then return T('MD_souls_n','Evil Souls')..' x'..tostring(s.v or 1) end
 if s.k=='marrow' then return T('CF_marrow','Evil Marrow')..' x'..tostring(s.v or 1) end
 if s.k=='bile' then return T('ST_bile','Evil Bile')..' x'..tostring(s.v or 1) end
 return T('CZ_w_none','No prize')
end
-- the prizes and their chances (the same prize on several slots counted together), best first
local function prizeList()
 local by,order={},{}
 for _,s in ipairs(D.WHEEL) do
  local key=(s.k=='blood' or s.k=='soul' or s.k=='marrow' or s.k=='bile') and s.k or (s.k..':'..tostring(s.v or s.t or ''));if not by[key] then by[key]={s=s,w=0};order[#order+1]=key end
  by[key].w=by[key].w+s.w
  if s.k=='blood' or s.k=='soul' or s.k=='marrow' or s.k=='bile' then local e=by[key];e.parts=e.parts or {};e.parts[#e.parts+1]={v=s.v or 1,w=s.w};table.sort(e.parts,function(a,b) return a.v<b.v end) end   -- 1.0.12
 end
 local rank=function(s) if s.jp then return 2e6 end;if s.k=='box' and s.t=='Legendary' then return 1e6 end;if s.k=='sp' then return 9e5 end;if s.k=='box' then return s.t=='Rare' and 8e5 or 7e5 end;if s.k=='blood' then return 6e5+(s.v or 1) end;if s.k=='soul' then return 5.9e5+(s.v or 1) end;if s.k=='marrow' then return 5.8e5+(s.v or 1) end;if s.k=='bile' then return 5.7e5+(s.v or 1) end;if s.k=='money' then return s.v end;return -1 end   -- a wheel of boxes: the boxes right after the top prizes
 local out={};for _,k in ipairs(order) do out[#out+1]=by[k] end
 table.sort(out,function(a,b) return rank(a.s)>rank(b.s) end)
 return out
end
-- a ring (from r1 to r2) filled for the part f (0..1) clockwise from the top
local function ring(ui,cx,cy,r1,r2,f,c,a)
 local seg=48;f=clamp(f,0,1);local n=math.floor(seg*f+.999)
 for i=0,n-1 do
  local a0=-math.pi/2+i/seg*math.pi*2;local a1=-math.pi/2+math.min(f,(i+1)/seg)*math.pi*2
  poly(ui,cx+math.cos(a0)*r1,cy+math.sin(a0)*r1,cx+math.cos(a0)*r2,cy+math.sin(a0)*r2,cx+math.cos(a1)*r2,cy+math.sin(a1)*r2,cx+math.cos(a1)*r1,cy+math.sin(a1)*r1,c,a)
 end
end
-- the wait between two spins (only when the world sets one: BankWheelCooldown, 0 by default), drawn as a clock ring
function CZ.Cooldown(ui,r,left,cd,t)
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,14,{.10,.03,.03},1);ui:drawRectBorder(r.x,r.y,r.w,r.h,.8,amber[1],amber[2],amber[3])
 local rr=math.floor((r.h-18)/2);local cx,cy=r.x+12+rr,r.y+r.h/2
 local f=cd>0 and 1-left/cd or 0
 ring(ui,cx,cy,rr*.72,rr,1,{.25,.12,.06},1)
 ring(ui,cx,cy,rr*.72,rr,f,{1,.72,.20},1)
 local ha=-math.pi/2+clamp(f,0,1)*math.pi*2;local pul=PDA.Animated() and (.6+.4*math.sin(t*4)) or 1
 lamp(ui,cx+math.cos(ha)*rr*.86,cy+math.sin(ha)*rr*.86,math.max(6,rr*.22),true,{1,.9*pul,.5})
 glyph(ui,'Timer',cx-rr*.42,cy-rr*.42,rr*.84,amber)
 -- the right column: NEXT SPIN, the clock, the bar, then SKIP THE WAIT (or a line when it cannot be skipped)
 local sk=r.skip;local tx=cx+rr+14;local tw=r.x+r.w-tx-12
 local kh=lh()+10;local need=lh()+2+lh(UIFont.Large)+6+4+8+kh
 local ty=r.y+math.max(8,(r.h-need)/2)
 local wpr=money(tonumber(B.state and B.state.casino and B.state.casino.wheel and B.state.casino.wheel.price) or 0);local wps=T('CZ_w_price','Price')..'  '..wpr
 line(ui,T('CZ_w_cool','NEXT SPIN'),tx,ty,tw-width(wps)-12,amber);line(ui,wps,tx+tw-width(wps),ty,width(wps)+4,gold);ty=ty+lh()+2   -- 1.0.12: the price, out of the top box
 line(ui,CZ.BigClock(left),tx,ty,tw,{1,.92,.70},UIFont.Large);ty=ty+lh(UIFont.Large)+6
 ui:drawRect(tx,ty,tw,4,.6,.25,.12,.06);ui:drawRect(tx,ty,tw*clamp(f,0,1),4,1,1,.72,.20);ty=ty+12
 if sk then
  local bal=tonumber(B.state and B.state.bal) or 0
  goldKey(ui,{x=tx,y=ty,w=tw,h=kh},T('CZ_w_skip','SKIP THE WAIT')..'  '..money(sk),CZ.WheelSkip,false,(bal<sk or W.skipAsk~=nil) and true or false,r.mx,r.my)
 else line(ui,T('CZ_w_cool_h','The wheel is recharging'),tx,ty+4,tw,P.muted) end
end
-- a Mystery Box won on the wheel: where it goes (like a box of the shop, already paid) - the inventory, opened at once,
-- or a gift to a survivor online (multiplayer)
function CZ.ClaimH() local rows=W.giftPick and 4 or ((B.state and B.state.mp) and 3 or 2);return 10+lh()+4+lh(UIFont.Medium)+4+8+rows*(lh()+18)+6 end   -- just the room its keys need
function CZ.Claim2(mode,to) if W.claimAsk then return end;W.claimAsk=now();sound('Key');B.Ask('WheelClaim',{mode=mode,to=to}) end
function CZ.Claim(ui,r,tier,mx,my,t)
 if W.claimAsk and now()-W.claimAsk>6 then W.claimAsk=nil end
 local pul=PDA.Animated() and (.75+.25*math.sin(t*4)) or 1
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,14,{.14*pul,.07*pul,.02},1);ui:drawRectBorder(r.x,r.y,r.w,r.h,1,gold[1],gold[2],gold[3])
 local y=r.y+10
 line(ui,T('CZ_w_claim','WHERE DOES YOUR BOX GO?'),r.x+14,y,r.w-28,gold);y=y+lh()+4
 local is=lh(UIFont.Medium)+4;local tex=TC.ItemIcon and TC.ItemIcon(D.BOX_ITEM[tier])
 if tex then TC.DrawIcon(ui,tex,r.x+14,y,is) else glyph(ui,'Parcel',r.x+14,y,is,WCOL[tier] or gold) end
 line(ui,T('CZ_w_box_'..tier,tier..' Mystery Box'),r.x+20+is,y+2,r.w-is-40,{1,.95,.85},UIFont.Medium);y=y+is+8
 local kh=lh()+12;local busy=W.claimAsk~=nil
 if W.giftPick then
  local pl=B.players
  if pl==nil then line(ui,'...',r.x+14,y,r.w-28,P.muted)
  elseif #pl==0 then line(ui,T('CZ_w_c_none','Nobody else is online'),r.x+14,y,r.w-28,P.muted)
  else
   local per=2;local pages=math.ceil(#pl/per);local pg=W.gpage or 1;if pg>pages then pg=1;W.gpage=1 end
   for i=(pg-1)*per+1,math.min(#pl,pg*per) do local q=pl[i]
    goldKey(ui,{x=r.x+14,y=y,w=r.w-28,h=kh},tostring(q.n or q.u),function() CZ.Claim2('gift',q.u) end,false,busy,mx,my);y=y+kh+6
   end
   if pages>1 then goldKey(ui,{x=r.x+14,y=y,w=r.w-28,h=kh},tostring(pg)..' / '..tostring(pages)..'  >',function() W.gpage=pg+1;sound('Key') end,false,busy,mx,my) end
  end
  goldKey(ui,{x=r.x+14,y=r.y+r.h-kh-10,w=r.w-28,h=kh},T('CZ_w_c_back','BACK'),function() W.giftPick=nil;sound('Key') end,false,busy,mx,my)
 else
  local keys={{'deliver','CZ_w_c_inv','TO MY INVENTORY'},{'open','CZ_w_c_open','OPEN IT NOW'}}
  if B.state and B.state.mp then keys[#keys+1]={'gift','CZ_w_c_gift','GIFT IT TO A SURVIVOR'} end
  for _,k in ipairs(keys) do
   local mode=k[1]
   goldKey(ui,{x=r.x+14,y=y,w=r.w-28,h=kh},T(k[2],k[3]),function()
    if mode=='gift' then W.giftPick=true;W.gpage=1;B.players=nil;B.Ask('Players',{});sound('Key') else CZ.Claim2(mode) end
   end,false,busy,mx,my)
   y=y+kh+6
  end
 end
end
-- the prize scene over the wheel (user): a Mystery Box won - its icon glowing in its rarity colour and the three choices
-- in a big window under it, there until one is chosen; a skill point won - a key straight to the skill tree
local TIER_SOUND={Normal='RPG_BoxCommon',Rare='RPG_BoxRare',Legendary='RPG_BoxLegendary'}
function CZ.TierSound(tier) local ok,Au=pcall(require,'RPG_Client_ModAudio');if ok and type(Au)=='table' and Au.play then pcall(Au.play,TIER_SOUND[tier] or 'RPG_BoxCommon') end end
local function glowIcon(ui,cx,cy,is,col,t,draw)
 local anim=PDA.Animated();local pul=anim and (.5+.5*math.sin(t*3)) or .6;local rot=anim and t*.6 or 0
 for k=1,12 do local a0=rot+k*math.pi/6;local a1=a0+.10;local R1,R2=is*.55,is*(1.05+.12*pul)
  poly(ui,cx+math.cos(a0)*R1,cy+math.sin(a0)*R1,cx+math.cos(a0)*R2,cy+math.sin(a0)*R2,cx+math.cos(a1)*R2,cy+math.sin(a1)*R2,cx+math.cos(a1)*R1,cy+math.sin(a1)*R1,col,.16+.14*pul) end
 for e=1,4 do local s=is*(.7+e*.16+.05*pul);Skin.Rounded(ui,cx-s/2,cy-s/2,s,s,s/2,col,(.12+.08*pul)/e) end
 draw(cx-is/2,cy-is/2,is)
end
function CZ.PrizeScene(ui,wr,kind,tier,mx,my,t)
 local kh=lh()+18;local rows=kind=='box' and (W.giftPick and 4 or ((B.state and B.state.mp) and 3 or 2)) or 2
 local is=math.floor(math.min(110,wr.h*.24))
 local need=14+lh(UIFont.Large)+6+lh(UIFont.Medium)+14+is+30+rows*(kh+8)+10
 local o={w=math.min(wr.w-24,560),h=math.min(wr.h-12,need)};o.x=math.floor(wr.x+(wr.w-o.w)/2);o.y=math.floor(wr.y+(wr.h-o.h)/2)
 ui:drawRect(wr.x,wr.y,wr.w,wr.h,.55,0,0,0)
 Skin.Rounded(ui,o.x,o.y,o.w,o.h,16,{.10,.02,.03},.97);ui:drawRectBorder(o.x,o.y,o.w,o.h,1,gold[1],gold[2],gold[3])
 hit(ui,o,function() end,true)   -- the scene takes every click inside it
 local y=o.y+14
 centre(ui,T('CZ_w_won','YOU WIN'),o.x+o.w/2,y,o.w-30,gold,UIFont.Large);y=y+lh(UIFont.Large)+6
 local name=kind=='box' and T('CZ_w_box_'..tier,tier..' Mystery Box') or T('CZ_w_sp','1 skill point')
 local col=kind=='box' and (WCOL[tier] or gold) or {.45,1,1}
 centre(ui,name,o.x+o.w/2,y,o.w-30,{1,.95,.85},UIFont.Medium);y=y+lh(UIFont.Medium)+14
 glowIcon(ui,o.x+o.w/2,y+is/2+10,is,col,t,function(x,yy,s)
  if kind=='box' then local tex=TC.ItemIcon and TC.ItemIcon(D.BOX_ITEM[tier]);if tex then TC.DrawIcon(ui,tex,x,yy,s) else glyph(ui,'Parcel',x,yy,s,col) end
  else glyph(ui,'SP',x,yy,s,col) end
 end)
 y=y+is+30
 local kx,kw=o.x+24,o.w-48
 if kind=='sp' then
  goldKey(ui,{x=kx,y=y,w=kw,h=kh},T('CZ_w_sp_tree','OPEN THE SKILL TREE'),function() W.spWin=nil;sound('Key');PDA.Tab='tree' end,false,false,mx,my);y=y+kh+8
  goldKey(ui,{x=kx,y=y,w=kw,h=kh},T('CZ_b_close','CLOSE'),function() W.spWin=nil;sound('Key') end,false,false,mx,my)
  return
 end
 if W.claimAsk and now()-W.claimAsk>6 then W.claimAsk=nil end
 local busy=W.claimAsk~=nil
 if W.giftPick then
  local pl=B.players
  if pl==nil then centre(ui,'...',o.x+o.w/2,y,kw,P.muted);y=y+kh+8
  elseif #pl==0 then centre(ui,T('CZ_w_c_none','Nobody else is online'),o.x+o.w/2,y+(kh-lh())/2,kw,P.muted);y=y+kh+8
  else
   local per=2;local pages=math.ceil(#pl/per);local pg=W.gpage or 1;if pg>pages then pg=1;W.gpage=1 end
   for i=(pg-1)*per+1,math.min(#pl,pg*per) do local q=pl[i]
    goldKey(ui,{x=kx,y=y,w=kw,h=kh},tostring(q.n or q.u),function() CZ.Claim2('gift',q.u) end,false,busy,mx,my);y=y+kh+8
   end
   if pages>1 then goldKey(ui,{x=kx,y=y,w=kw,h=kh},tostring(pg)..' / '..tostring(pages)..'  >',function() W.gpage=pg+1;sound('Key') end,false,busy,mx,my);y=y+kh+8 end
  end
  goldKey(ui,{x=kx,y=o.y+o.h-kh-12,w=kw,h=kh},T('CZ_w_c_back','BACK'),function() W.giftPick=nil;sound('Key') end,false,busy,mx,my)
  return
 end
 local keys={{'deliver','CZ_w_c_inv','TO MY INVENTORY'},{'open','CZ_w_c_open','OPEN IT NOW'}}
 if B.state and B.state.mp then keys[#keys+1]={'gift','CZ_w_c_gift','GIFT IT TO A SURVIVOR'} end
 for _,k in ipairs(keys) do
  local mode=k[1]
  goldKey(ui,{x=kx,y=y,w=kw,h=kh},T(k[2],k[3]),function()
   if mode=='gift' then W.giftPick=true;W.gpage=1;B.players=nil;B.Ask('Players',{});sound('Key') else CZ.Claim2(mode) end
  end,false,busy,mx,my)
  y=y+kh+8
 end
end
function CZ.Wheel(ui,area,mx,my,t)
 updateWheel(t)
 local w=cas().wheel or {};local price=tonumber(w.price) or 0
 local inner=CZ.Cabinet(ui,area,T('CZ_wheel','WHEEL OF FORTUNE'),t,function(jr)
  Skin.Rounded(ui,jr.x,jr.y,jr.w,jr.h,6,{.02,0,0},1);ui:drawRectBorder(jr.x,jr.y,jr.w,jr.h,.8,1,.3,.25)
  centre(ui,T('BankJackpot','JACKPOT')..'  '..money(B.Jackpot()),jr.x+jr.w/2,jr.y+(jr.h-lh(UIFont.Medium))/2,jr.w-14,{1,.40,.30},UIFont.Medium)   -- 1.0.12: the jackpot (one for the casino)
 end)
 local pw=clamp(math.floor(inner.w*.34),250,420)
 local wr={x=inner.x,y=inner.y,w=inner.w-pw-16,h=inner.h}
 local R=math.floor(math.min(wr.w,wr.h)/2)-22
 local cx,cy=wr.x+wr.w/2,wr.y+wr.h/2+6
 CZ.WheelDraw(ui,cx,cy,R,W.rot,true,t)
 local left=wheelLeft()
 -- the result over the wheel (the jackpot in its own colours)
 local win=W.win
 if win and t-win.at<6 and win.s.k~='box' and win.s.k~='sp' then   -- a box or a skill point: the prize scene
  local s=win.s;local jp=s.jp
  local txt=s.k=='none' and T('CZ_w_lost','NO PRIZE THIS TIME') or ((jp and (T('CZ_w_jackpot','JACKPOT')..'!') or T('CZ_w_won','YOU WIN'))..'  '..((jp and win.jpa) and money(win.jpa) or prizeName(s)))   -- 1.0.12: what the jackpot paid
  local bw=math.min(wr.w-20,width(txt,UIFont.Large)+60);local bh=lh(UIFont.Large)+20
  local pul=PDA.Animated() and (.6+.4*math.sin(t*8)) or 1
  Skin.Rounded(ui,cx-bw/2,cy-bh/2,bw,bh,10,jp and {.45*pul,.04,.05} or {.10,.02,.02},.92);ui:drawRectBorder(cx-bw/2,cy-bh/2,bw,bh,1,gold[1],gold[2],gold[3])
  centre(ui,txt,cx,cy-lh(UIFont.Large)/2,bw-20,s.k=='none' and {.85,.75,.70} or (jp and {1,.90,.45} or gold),UIFont.Large)
 elseif left>0 and not W.spin then
  -- the time left in the hub while the wheel waits
  local hr=math.max(10,R*.16);local s=CZ.BigClock(left);local sc=math.min(1,hr*1.3/math.max(1,width(s)))
  ui:drawTextZoomed(s,cx-width(s)*sc/2,cy-lh()*sc/2,sc,1,.86,.40,1,UIFont.Small)
 end
 -- the side: SPIN (or the time left), the prizes and their chances
 local sx=wr.x+wr.w+16;local y=inner.y
 local can=not W.spin and price>0 and left<=0 and (tonumber(B.state and B.state.bal) or 0)>=price
 local kh=math.max(84,math.floor(inner.h*.19))
 local skip=tonumber(w.skip) or 0
 if left>0 and not W.spin then kh=math.max(kh,lh()*2+lh(UIFont.Large)+44) end
 local wb=not W.spin and w.box or nil   -- a won box: the prize scene over the wheel at once, until it is chosen
 if wb then can=false end
 if W.skipAsk and now()-W.skipAsk>5 then W.skipAsk=nil end
 if left>0 and not W.spin and not wb then CZ.Cooldown(ui,{x=sx,y=y,w=pw,h=kh,skip=skip>0 and skip or nil,mx=mx,my=my},left,tonumber(w.cd) or 0,t)
 else CZ.BigKey(ui,{x=sx,y=y,w=pw,h=kh},W.spin and T('BankSpinning','SPINNING') or T('BankSpin','SPIN'),money(price),can,W.spin~=nil,CZ.WheelSpin,mx,my,t) end
 y=y+kh+8
 -- the survivor's own switch: a SURVIVOR.NET mail when the wheel is ready again (OFF by default)
 if (tonumber(w.cd) or 0)>0 then
  local on=w.mail==true;if W.mailAsk then on=W.mailAsk.on end
  local mr={x=sx,y=y,w=pw,h=lh()+14};local hov=inside(mx,my,mr)
  Skin.Rounded(ui,mr.x,mr.y,mr.w,mr.h,8,hov and {.20,.06,.06} or {.10,.03,.03},1);ui:drawRectBorder(mr.x,mr.y,mr.w,mr.h,.6,gold[1],gold[2],gold[3])
  local gi=mr.h-10;glyph(ui,'Mail',mr.x+8,mr.y+5,gi,on and gold or P.muted)
  local sw=math.max(54,width(T('CZ_w_on','ON'))+30);local sr={x=mr.x+mr.w-sw-8,y=mr.y+4,w=sw,h=mr.h-8}
  line(ui,T('CZ_w_mail','Mail me when the wheel is ready'),mr.x+gi+16,mr.y+7,mr.w-gi-sw-34,on and {1,.95,.85} or P.text)
  Skin.Rounded(ui,sr.x,sr.y,sr.w,sr.h,sr.h/2,on and {.18,.55,.25} or {.25,.18,.16},1)
  local kn=sr.h-6;Skin.Rounded(ui,on and (sr.x+sr.w-kn-3) or (sr.x+3),sr.y+3,kn,kn,kn/2,{.95,.92,.85},1)
  local lab=on and T('CZ_w_on','ON') or T('CZ_w_off','OFF');local lx=on and (sr.x+6) or (sr.x+kn+8)
  line(ui,lab,lx,sr.y+(sr.h-lh())/2,sr.w-kn-12,{1,1,1})
  hit(ui,mr,function() if W.mailAsk then return end;W.mailAsk={on=not on,at=now()};B.Ask('WheelMail',{on=not on}) end,true)   -- 1.0.12: silent (user)
  if W.mailAsk and now()-W.mailAsk.at>5 then W.mailAsk=nil end
  y=y+mr.h+8
 else y=y+4 end
 Skin.Rounded(ui,sx,y,pw,inner.y+inner.h-y,10,{.08,.01,.02},1);ui:drawRectBorder(sx,y,pw,inner.y+inner.h-y,.6,gold[1],gold[2],gold[3])
 local yy=y+10
 line(ui,T('CZ_w_prizes','PRIZES'),sx+14,yy,pw*.5,gold,UIFont.Medium)
 local ch=T('CZ_w_chance','chance');line(ui,ch,sx+pw-14-math.min(width(ch),pw*.3),yy+lh(UIFont.Medium)-lh(),pw*.3,P.muted)
 yy=yy+lh(UIFont.Medium)+8
 -- a wheel of Mystery Boxes: how often a box comes out (when it leaves room for every prize)
 local plist=prizeList();local bh=lh()+12
 if inner.y+inner.h-yy-8-(bh+6)>=#plist*(lh()+1) then
  local bw=0;for _,s in ipairs(D.WHEEL) do if s.k=='box' then bw=bw+s.w end end
  Skin.Rounded(ui,sx+8,yy,pw-16,bh,6,{.30,.18,.04},.55);ui:drawRectBorder(sx+8,yy,pw-16,bh,.6,gold[1],gold[2],gold[3])
  local bi=bh-6;glyph(ui,'Parcel',sx+14,yy+3,bi,gold)
  local bp=string.format('%.1f %%',bw/D.WHEEL_TOTAL*100)
  line(ui,T('CZ_w_boxodds','Mystery Box chance'),sx+20+bi,yy+6,pw-bi-110,{1,.92,.70});line(ui,bp,sx+pw-20-width(bp),yy+6,80,{1,.86,.40})
  yy=yy+bh+6
 end
 -- the note at the bottom only when every prize has its row
 local noteH=lh()*2+14;local room=inner.y+inner.h-yy-4
 if room-noteH<#plist*(lh()+1) then noteH=0 end
 local rh=math.max(lh()+1,math.min(lh()+10,math.floor((room-noteH)/math.max(1,#plist))))
 for _,e in ipairs(plist) do
  if yy+rh>inner.y+inner.h-noteH-2 then break end
  local s=e.s;local is=math.min(rh-4,26)
  if s.jp then local pul=PDA.Animated() and (.5+.5*math.sin(t*5)) or .6;Skin.Rounded(ui,sx+6,yy,pw-12,rh,5,{.60,.06,.08},.35+.25*pul) end
  if s.jp then glyph(ui,'CZStar',sx+12,yy+(rh-is)/2,is,{1,.86,.30})
  elseif s.k=='box' then local tex=TC.ItemIcon and TC.ItemIcon(D.BOX_ITEM[s.t]);if tex then TC.DrawIcon(ui,tex,sx+12,yy+(rh-is)/2,is) else glyph(ui,'Parcel',sx+12,yy+(rh-is)/2,is,WCOL[s.t] or gold) end
  elseif s.k=='money' then glyph(ui,'Coin',sx+12,yy+(rh-is)/2,is,gold)
  elseif s.k=='sp' then glyph(ui,'SP',sx+12,yy+(rh-is)/2,is,{.6,1,1})
  elseif s.k=='blood' then local tex=TC.ItemIcon and TC.ItemIcon(D.BLOOD_ITEM);if tex then TC.DrawIcon(ui,tex,sx+12,yy+(rh-is)/2,is) else glyph(ui,'Coin',sx+12,yy+(rh-is)/2,is,{1,.3,.3}) end
  elseif s.k=='soul' then local tex=TC.ItemIcon and TC.ItemIcon(D.SOUL_ITEM);if tex then TC.DrawIcon(ui,tex,sx+12,yy+(rh-is)/2,is) else glyph(ui,'Heart',sx+12,yy+(rh-is)/2,is,{.5,.8,1}) end
  elseif s.k=='marrow' or s.k=='bile' then local tex=TC.ItemIcon and TC.ItemIcon(s.k=='marrow' and D.MARROW_ITEM or D.BILE_ITEM);if tex then TC.DrawIcon(ui,tex,sx+12,yy+(rh-is)/2,is) else glyph(ui,'Forge',sx+12,yy+(rh-is)/2,is,{1,.85,.3}) end
  else glyph(ui,'Reset',sx+14,yy+(rh-is)/2+2,is-4,P.muted) end
  local best=(s.k=='box' and s.t=='Legendary') or s.k=='sp' or s.jp
  local nm=(s.jp and B.Jackpot) and money(B.Jackpot()) or prizeName(s);if s.jp then nm=nm..'  '..T('CZ_w_jackpot','JACKPOT') end
  local pc=D.Pct(e.w)
  if e.parts then local a,c={},{};for _,q in ipairs(e.parts) do a[#a+1]='x'..q.v;c[#c+1]=D.Pct(q.w):gsub(' %%$','') end;nm=(e.s and e.s.k=='soul' and T('MD_souls_n','Evil Souls') or e.s and e.s.k=='marrow' and T('CF_marrow','Evil Marrow') or e.s and e.s.k=='bile' and T('ST_bile','Evil Bile') or T('FG_blood','Evil Blood'))..' '..table.concat(a,' / ');pc=table.concat(c,' / ')..' %' end   -- 1.0.12: Zombie Blood x1 / x5 / x10
  line(ui,nm,sx+18+is,yy+(rh-lh())/2,pw-is-math.max(90,width(pc)+34),s.jp and {1,.90,.45} or (best and gold or (s.k=='none' and P.muted or (s.k=='box' and {1,.95,.85} or P.text))))
  line(ui,pc,sx+pw-14-width(pc),yy+(rh-lh())/2,math.max(70,width(pc)+4),best and amber or P.muted)
  yy=yy+rh
 end
 if noteH>0 then U.para(ui,T('CZ_w_note','Money goes to your account, boxes to your inventory, the skill point to your skill tree.'),sx+14,inner.y+inner.h-lh()*2-10,pw-28,P.muted) end
 if B.anim and B.ShopAnim then pcall(B.ShopAnim,ui,inner,t) end   -- a won box sent to the inventory
 -- the prize scene last: over everything, it takes the clicks
 if wb then CZ.PrizeScene(ui,wr,'box',wb,mx,my,t) elseif W.spWin and not W.spin then CZ.PrizeScene(ui,wr,'sp',nil,mx,my,t) end
end
----------------------------------------------------------------------------
-- BLACKJACK
----------------------------------------------------------------------------
local J=CZ.bj
J.bet=J.bet or 25
local BETS={5,10,25,50,100,250,500,1000,2500,5000}
local function bjc() return cas().bj or {} end
-- a new view from the server: every card not on the table yet gets its moment (dealt one after another)
function CZ.BJView(v,instant)
 if type(v)~='table' then return end
 local t=now();if v.seq~=J.seq then J.vis={};J.q=t;J.seq=v.seq end
 local order={}
 local h1=v.hands and v.hands[1]
 if h1 and h1.c then order={'h1c1','d1','h1c2','d2'} end
 for hi,h in ipairs(v.hands or {}) do for ci=1,#(h.c or {}) do local k='h'..hi..'c'..ci;if not (hi==1 and ci<=2) then order[#order+1]=k end end end
 for ci=3,#(v.dealer or {}) do order[#order+1]='d'..ci end
 local q=math.max(J.q,t)
 for _,k in ipairs(order) do
  if not J.vis[k] then J.vis[k]={at=instant and t-1 or q};if not instant then q=q+.34 end end
 end
 -- the hole card turned: flips in its own moment (before the dealer's next cards)
 local hole=v.dealer and v.dealer[2]
 if hole and hole>0 and J.vis.d2 and not J.vis.d2.flip then
  local at=instant and t-1 or math.max(J.q,t)
  J.vis.d2.flip=at
  if not instant then for ci=3,#v.dealer do local e=J.vis['d'..ci];if e and e.at<at+.5 then e.at=at+.5+(ci-3)*.34 end end end
  q=math.max(q,at+.5+(#v.dealer-2)*.34)
 end
 J.q=q;J.view=v;J.shownAt=q
end
function CZ.BJBusy() return J.view and now()<(J.q or 0)+.1 end
local function act(a) if CZ.BJBusy() then return end;sound('Key');B.Ask('BJAct',{act=a}) end
local function deal()
 local c=bjc();local bet=clamp(J.bet,tonumber(c.min) or 1,tonumber(c.max) or 1)
 if (tonumber(B.state and B.state.bal) or 0)<bet then B.Status(T('BankNoFunds','Not enough money in the bank'),false);sound('Deny');return end
 J.bet=bet;sound('Drop');B.Ask('BJDeal',{bet=bet})
end
local RES={bj={'CZ_b_res_bj','BLACKJACK!',gold},win={'CZ_b_res_win','YOU WIN',green},push={'CZ_b_res_push','PUSH',{.75,.80,1}},lose={'CZ_b_res_lose','DEALER WINS',red},bust={'CZ_b_res_bust','BUST',red}}
-- one row of cards: dealt from the shoe (top right), the hole card flipping
local function cardRow(ui,cards,prefix,cx,y,cw,chh,shoe,t)
 local n=#cards;local gap=math.floor(cw*.42);local w=n*cw-(n-1)*(cw-gap);local x0=cx-w/2
 for i,c in ipairs(cards) do
  local e=J.vis[prefix..i]
  if e and t>=e.at then
   local u=clamp((t-e.at)/.30,0,1);local k=ease(u)
   local tx,ty=x0+(i-1)*gap,y
   local x=shoe.x+(tx-shoe.x)*k;local yy=shoe.y+(ty-shoe.y)*k
   local face=(tonumber(c) or 0)>0;local flip=1
   if prefix=='d' and i==2 and e.flip then
    local f=clamp((t-e.flip)/.3,0,1);if t<e.flip then face=false else flip=math.abs(1-2*f);face=f>=.5 end
   elseif prefix=='d' and i==2 and (tonumber(c) or 0)<=0 then face=false end
   CZ.Card(ui,x,yy,cw,chh,c,face,flip)
   if u<1 and not e.snd then e.snd=true;sound('Grab') end
  end
 end
end
local function shown(cards,prefix,t) local out={};for i,c in ipairs(cards) do local e=J.vis[prefix..i];if e and t>=e.at+.3 then local flipOk=not (prefix=='d' and i==2) or (e.flip and t>=e.flip+.3);out[#out+1]=flipOk and c or 0 end end;return out end
function CZ.Blackjack(ui,area,mx,my,t)
 local c=bjc();local v=J.view
 if not v and c.hand then CZ.BJView(c.hand,true);v=J.view end
 local inner=CZ.Cabinet(ui,area,T('CZ_bj','BLACKJACK'),t,function(jr)
  Skin.Rounded(ui,jr.x,jr.y,jr.w,jr.h,6,{.02,0,0},1);ui:drawRectBorder(jr.x,jr.y,jr.w,jr.h,.8,gold[1],gold[2],gold[3])
  centre(ui,money(c.min or 0)..'  -  '..money(c.max or 0),jr.x+jr.w/2,jr.y+(jr.h-lh(UIFont.Medium))/2,jr.w-14,gold,UIFont.Medium)
 end)
 -- the felt
 local dh=clamp(math.floor(inner.h*.22),84,130);local felt={x=inner.x,y=inner.y,w=inner.w,h=inner.h-dh-10}
 Skin.Rounded(ui,felt.x,felt.y,felt.w,felt.h,40,{.04,.26,.14},1);Skin.Rounded(ui,felt.x+6,felt.y+6,felt.w-12,felt.h-12,36,{.06,.34,.19},1)
 ui:drawRectBorder(felt.x,felt.y,felt.w,felt.h,1,gold[1]*.8,gold[2]*.8,gold[3]*.8)
 local chh=clamp(math.floor(felt.h*.30),64,150);local cw=math.floor(chh*.70)
 local hy=felt.y+felt.h-chh-26
 -- the rules between the dealer's cards and the player's hand label
 local top=felt.y+16+chh;local bot=hy-lh(UIFont.Medium)-6;local mid=math.floor((top+bot)/2+(lh(UIFont.Medium)-lh())/2)
 centre(ui,T('CZ_b_rules','BLACKJACK PAYS 6 TO 5  -  DEALER HITS SOFT 17'),felt.x+felt.w/2,mid-lh(UIFont.Medium),felt.w-60,{.95,.85,.45},UIFont.Medium)
 centre(ui,T('CZ_b_rules2','Double on any two cards  -  one split  -  no insurance'),felt.x+felt.w/2,mid+4,felt.w-60,{.70,.86,.70})
 -- the shoe
 local shoe={x=felt.x+felt.w-cw-30,y=felt.y+18}
 for k=0,4 do CZ.Card(ui,shoe.x+k*2,shoe.y-k*2,cw,chh,0,false) end
 Skin.Rounded(ui,shoe.x-6,shoe.y+chh*.55,cw+20,chh*.5,6,{.10,.06,.04},1)
 local cx=felt.x+felt.w/2
 -- the dealer
 local dealer=v and v.dealer or {}
 line(ui,T('CZ_b_dealer','DEALER'),felt.x+28,felt.y+16,felt.w*.3,{.90,.95,.85},UIFont.Medium)
 cardRow(ui,dealer,'d',cx,felt.y+16,cw,chh,shoe,t)
 local ds=shown(dealer,'d',t)
 if #ds>0 then local dt=D.Total(ds);local hole=false;for _,x in ipairs(ds) do if x==0 then hole=true end end
  local s=hole and (tostring(D.Total({ds[1]}))..' + ?') or tostring(dt)
  line(ui,s,felt.x+28,felt.y+20+lh(UIFont.Medium),felt.w*.2,dt>21 and red or {.95,.95,.85},UIFont.Large) end
 -- the player's hands
 local hands=v and v.hands or {}
 local nh=math.max(1,#hands);local hw=felt.w/nh
 for hi,h in ipairs(hands) do
  local hx=felt.x+hw*(hi-0.5)
  local cur=v.phase=='play' and v.cur==hi
  if cur and #hands>1 then Skin.Rounded(ui,hx-hw*.4,hy-10,hw*.8,chh+20,14,gold,.10) end
  cardRow(ui,h.c or {},'h'..hi..'c',hx,hy,cw,chh,shoe,t)
  local ps=shown(h.c or {},'h'..hi..'c',t)
  if #ps>0 then
   local pt=D.Total(ps)
   local label=(#hands>1 and (sub(T('CZ_b_hand','HAND [N]'),'N',hi)..'  ') or T('CZ_b_you','YOU')..'  ')..tostring(pt)..'   '..money(h.bet)..(h.dbl and '  x2' or '')
   centre(ui,label,hx,hy-lh(UIFont.Medium)-6,hw-20,pt>21 and red or {.95,.95,.85},UIFont.Medium)
  end
  -- the result of the hand once every card is on the table
  if h.res and v.phase=='over' and t>=(J.shownAt or 0)+.2 then
   local r=RES[h.res] or RES.lose;local txt=T(r[1],r[2])
   if (h.pay or 0)>0 and h.res~='push' then txt=txt..'  +'..money(h.pay) end
   local bw=math.min(hw-20,width(txt,UIFont.Large)+40);local bh=lh(UIFont.Large)+14
   Skin.Rounded(ui,hx-bw/2,hy+chh*.30,bw,bh,10,{.05,.03,.02},.88);ui:drawRectBorder(hx-bw/2,hy+chh*.30,bw,bh,1,r[3][1],r[3][2],r[3][3])
   centre(ui,txt,hx,hy+chh*.30+7,bw-16,r[3],UIFont.Large)
   if not J.cheered and v.seq then J.cheered=true end
  end
 end
 if v and v.phase=='over' and t>=(J.shownAt or 0)+.2 and J.paidSeq~=v.seq then
  J.paidSeq=v.seq;local net=tonumber(v.net) or 0
  if net>0 then sound('SlotWin');B.burst(nil,nil,math.min(30,8+math.floor(net/50)),'Coin') elseif net<0 then sound('Deny') end
 end
 if v and v.dbj and v.phase=='over' and t>=(J.shownAt or 0)+.2 then centre(ui,T('CZ_b_dbj','Dealer blackjack'),cx,mid+lh()+10,felt.w*.5,red) end
 if not v or v.phase~='play' then if not (v and v.phase=='over') then centre(ui,T('CZ_b_place','Place your bet and press DEAL'),cx,hy+chh*.35,felt.w*.6,{.80,.92,.80},UIFont.Medium) end end
 -- RULES: how to play, over the felt
 local rl=T('CZ_b_rulesbtn','RULES');local rw=math.max(110,width(rl)+34);local rr={x=shoe.x-rw-18,y=felt.y+14,w=rw,h=lh()+12}
 goldKey(ui,rr,rl,function() J.rules=not J.rules;sound('Key') end,J.rules==true,false,mx,my)
 -- the deck: chips and DEAL, or the moves
 local dk={x=inner.x,y=inner.y+inner.h-dh,w=inner.w,h=dh}
 Skin.Rounded(ui,dk.x,dk.y,dk.w,dk.h,10,{.10,.10,.12},1);ui:drawRectBorder(dk.x,dk.y,dk.w,dk.h,.7,gold[1],gold[2],gold[3])
 local playing=v and v.phase=='play';local busy=CZ.BJBusy()
 local kw=clamp(math.floor(dk.w*.24),200,320)
 if playing then
  local h=v.hands[v.cur] or {};local bal=tonumber(B.state and B.state.bal) or 0
  local canD=#(h.c or {})==2 and not h.aces and bal>=(h.bet or 0)
  local canS=#v.hands==1 and #(h.c or {})==2 and D.Rank(h.c[1])==D.Rank(h.c[2]) and bal>=(h.bet or 0)
  local moves={{'hit','CZ_b_hit','HIT',true},{'stand','CZ_b_stand','STAND',true},{'double','CZ_b_double','DOUBLE',canD},{'split','CZ_b_split','SPLIT',canS}}
  local mw=math.floor((dk.w-40-12*3)/4)
  for i,m in ipairs(moves) do
   local r={x=dk.x+20+(i-1)*(mw+12),y=dk.y+12,w=mw,h=dk.h-24}
   local a=m[1];if i<=2 then CZ.BigKey(ui,r,T(m[2],m[3]),nil,not busy,busy,function() act(a) end,mx,my,t)
   else goldKey(ui,r,T(m[2],m[3]),function() act(a) end,false,busy or not m[4],mx,my) end
  end
 else
  line(ui,T('CZ_b_bet','BET'),dk.x+14,dk.y+8,100,P.muted)
  local list={};for _,b in ipairs(BETS) do if b>=(tonumber(c.min) or 1) and b<=(tonumber(c.max) or 0) then list[#list+1]=b end end
  while #list>6 do table.remove(list,2) end
  local left=dk.w-kw-40;local rad=clamp(math.floor(math.min(dk.h*.30,left/(math.max(1,#list)*2.5))),14,30)
  local cy=dk.y+dk.h/2+lh()*.3
  for i,b in ipairs(list) do
   local cxp=dk.x+20+rad+(i-1)*rad*2.5;local cr={x=cxp-rad,y=cy-rad,w=2*rad,h=2*rad};local on=J.bet==b
   CZ.Chip(ui,cxp,cy,rad,b,on,inside(mx,my,cr),t)
   hit(ui,cr,function() J.bet=b;sound('Tap') end)
  end
  local vx=dk.x+20+#list*rad*2.5+10;local vw=math.max(90,dk.x+dk.w-kw-30-vx)
  centre(ui,money(J.bet),vx+vw/2,dk.y+(dk.h-lh(UIFont.Large))/2,vw,gold,UIFont.Large)
  local can=(tonumber(c.max) or 0)>0 and (tonumber(B.state and B.state.bal) or 0)>=J.bet and not busy
  CZ.BigKey(ui,{x=dk.x+dk.w-kw-14,y=dk.y+10,w=kw,h=dk.h-20},T('CZ_b_deal','DEAL'),money(J.bet),can,false,deal,mx,my,t)
 end
 if J.rules then CZ.Rules(ui,felt,mx,my) end
end
-- the rules of the table in plain words, two columns over the felt (the RULES key opens and closes it)
local RH={'GOAL','CARD VALUES','BLACKJACK','YOUR TURN','SPLIT','THE DEALER','PAYOUTS'}
local RB={'Get closer to 21 than the dealer without going over. Over 21 is a bust: you lose your bet.',
 'Cards 2 to 10 count their number. J, Q and K count 10. An Ace counts 11, or 1 when 11 would take you over 21.',
 'An Ace and a 10, J, Q or K as your first two cards is a BLACKJACK. It pays 6 to 5: bet $50, win $60.',
 'HIT takes one more card. STAND keeps your total and ends your turn. DOUBLE doubles your bet and gives you exactly one more card.',
 'Two cards of the same rank can be SPLIT into two hands, each with its own bet. Once per round; split Aces get one card each.',
 'The dealer shows one card. After your turn the dealer draws until 17 or more, and also draws on 17 when an Ace counts 11. With an Ace or a 10 showing, the dealer checks for blackjack first.',
 'A win pays your bet plus the same amount. A tie (PUSH) gives your bet back. There is no insurance and no surrender.'}
function CZ.Rules(ui,felt,mx,my)
 local o={x=felt.x+16,y=felt.y+10,w=felt.w-32,h=felt.h-20}
 Skin.Rounded(ui,o.x,o.y,o.w,o.h,18,{.02,.09,.05},.97);ui:drawRectBorder(o.x,o.y,o.w,o.h,1,gold[1],gold[2],gold[3])
 hit(ui,o,function() J.rules=false end,true)
 line(ui,T('CZ_b_howto','HOW TO PLAY BLACKJACK'),o.x+22,o.y+12,o.w-200,gold,UIFont.Large)
 goldKey(ui,{x=o.x+o.w-140,y=o.y+12,w=120,h=lh()+12},T('CZ_b_close','CLOSE'),function() J.rules=false;sound('Key') end,false,false,mx,my)
 local top=o.y+lh(UIFont.Large)+24;local cw=math.floor((o.w-66)/2);local font=UIFont.Small
 local y={top,top}
 for i=1,#RB do
  local col=i<=4 and 1 or 2;local x=o.x+22+(col-1)*(cw+22)
  if y[col]+lh(font)*2<=o.y+o.h-8 then
   line(ui,T('CZ_b_rh'..i,RH[i]),x,y[col],cw,{1,.90,.55},font);y[col]=y[col]+lh(font)+2
   y[col]=y[col]+U.para(ui,T('CZ_b_r'..i,RB[i]),x+10,y[col],cw-10,{.86,.95,.86},font)+8
  end
 end
end
-- a casino chip (the slot machine's own textures)
local CHIP_COL={{.85,.16,.16},{.18,.42,.92},{.16,.66,.32},{.14,.14,.17},{.58,.22,.76},{.95,.66,.10},{.92,.36,.62},{.95,.44,.12}}
-- one colour per chip, as on the slot machine: $10 blue, $25 red, $50 green, $100 black, $250 pink, $500 purple, $1K gold
local chipTex,chipTop
function CZ.Chip(ui,cx,cy,rad,v,on,hov,t)
 local c=CHIP_COL[(v<=10 and 2) or (v<=25 and 1) or (v<=50 and 3) or (v<=100 and 4) or (v<=250 and 7) or (v<=500 and 5) or (v<=1000 and 6) or 8]
 if chipTex==nil then chipTex=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_BankChip.png') or false;chipTop=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_BankChipTop.png') or false end
 local lift=on and 7 or hov and 3 or 0;local y=cy-lift
 Skin.Rounded(ui,cx-rad*.95,cy+rad*.55,rad*1.9,rad*.6,rad*.3,{0,0,0},.45)
 if on then local g=PDA.Animated() and (.5+.5*math.sin((t or 0)*5)) or .6;Skin.Rounded(ui,cx-rad-6,y-rad-6,2*rad+12,2*rad+12,rad+6,gold,.20+.25*g) end
 if chipTex and chipTop then ui:drawTextureScaled(chipTex,cx-rad,y-rad,2*rad,2*rad,1,c[1],c[2],c[3]);ui:drawTextureScaled(chipTop,cx-rad,y-rad,2*rad,2*rad,1,1,1,1)
 else Skin.Rounded(ui,cx-rad,y-rad,2*rad,2*rad,rad,c,1) end
 local s=v>=1000 and (math.floor(v/1000)..'K') or tostring(v)
 centre(ui,s,cx,y-lh()/2,rad*.9,{c[1]*.7,c[2]*.7,c[3]*.7})
end
----------------------------------------------------------------------------
-- the page: the lobby or a game with a CASINO key back to the lobby
----------------------------------------------------------------------------
function CZ.Render(ui,area,mx,my,t,slots)
 if not B.state then return end
 local g=CZ.game or 'lobby'
 if g~='lobby' and not gameOn(g) then g='lobby';CZ.game=g end
 local cw=cas().wheel;if cw and cw.box then g='wheel';CZ.game=g end   -- a won box waits for its choice: nothing else first
 if g=='lobby' then return CZ.Lobby(ui,area,mx,my,t) end
 local kh=lh()+14;local kr={x=area.x,y=area.y,w=math.min(220,area.w*.2),h=kh}
 local busy=(g=='wheel' and (W.spin or (cw and cw.box))) or (g=='slots' and B.spin) or (g=='bj' and J.view and J.view.phase=='play')
  or (g=='pachinko' and CZ.PachiBusy and CZ.PachiBusy())   -- 1.0.12: balls in flight / spins waiting
 goldKey(ui,kr,'<  '..T('CZ_back','CASINO'),function() CZ.game='lobby';sound('Key') end,false,busy and true or false,mx,my)
 local r={x=area.x,y=area.y+kh+8,w=area.w,h=area.h-kh-8}
 if g=='slots' then return slots(ui,r,mx,my,t) end
 if g=='wheel' then return CZ.Wheel(ui,r,mx,my,t) end
 if g=='bj' then return CZ.Blackjack(ui,r,mx,my,t) end
 if g=='pachinko' and CZ.Pachinko then return CZ.Pachinko(ui,r,mx,my,t) end   -- 1.0.12
 if g=='roulette' and CZ.Roulette then return CZ.Roulette(ui,r,mx,my,t) end   -- 1.0.12
 if g=='poker' and CZ.Poker then return CZ.Poker(ui,r,mx,my,t) end   -- 1.0.12
 if g=='dice' and CZ.Dice then return CZ.Dice(ui,r,mx,my,t) end   -- 1.0.12
end
-- the server's answers for these games (the slot machine keeps its own)
local result=B.HANDLERS.Result
B.HANDLERS.Result=function(a)
 if type(a)=='table' and a.op=='Pachi' then if CZ.PachiResult then CZ.PachiResult(a) end;return end   -- 1.0.12: pachinko
 if type(a)=='table' and a.op=='WheelMail' then
  local want=W.mailAsk and W.mailAsk.on;W.mailAsk=nil
  if a.ok then local c=cas();if c.wheel then c.wheel.mail=(type(a.info)=='table' and a.info.on==true) end
  else B.Status(T(tostring(a.code),tostring(a.code)),false);sound('Deny') end
  return
 end
 if type(a)=='table' and a.op=='WheelClaim' then
  W.claimAsk=nil;W.giftPick=nil;local info=type(a.info)=='table' and a.info or {}
  if a.ok then local c=cas();if c.wheel then c.wheel.box=nil end
   if info.mode=='open' then sound('TradeBuy');B.lastBuy=nil;B.OpenNow({item=info.item,back='wheel'})
   elseif info.mode=='gift' then sound('MailSent');B.Status(sub(T('CZ_w_c_sent','Sent to [NAME] by SURVIVOR.NET mail'),'NAME',tostring(info.to or '')),true)
   else sound('TradeBuy');B.anim={kind='deliver',at=now(),item=info.item};B.Status(T('BankWheelClaimOk','The Mystery Box is in your inventory'),true) end   -- the shop's own delivery animation
  else B.Status(T(tostring(a.code),tostring(a.code)),false);sound('Deny') end
  return
 end
 if type(a)=='table' and a.op=='WheelSkip' then
  W.skipAsk=nil;W.cw=nil
  if a.ok then sound('BankCoin') else B.Status(T(tostring(a.code),tostring(a.code)),false);sound('Deny') end   -- 1.0.12: a payment, not a win
  return
 end
 if type(a)=='table' and (a.op=='Wheel' or a.op=='BJDeal' or a.op=='BJAct') then
  local info=type(a.info)=='table' and a.info or {}
  if a.op=='Wheel' then
   local s=W.spin;if s and not s.res and not s.fail then if a.ok then s.res=info else s.fail=tostring(a.code) end end
   if not a.ok then B.Status(T(tostring(a.code),tostring(a.code)),false);sound('Deny') end
  else
   if a.ok then CZ.BJView(info,false) else B.Status(T(tostring(a.code),tostring(a.code)),false);sound('Deny') end
  end
  return
 end
 return result(a)
end
PRPGE_PDACasino=CZ
pcall(require,'PRPGE_PDAPachinko')   -- 1.0.12: the PACHINKO machine
pcall(require,'PRPGE_PDARoulette')   -- 1.0.12: the ROULETTE rooms
pcall(require,'PRPGE_PDAPoker')   -- 1.0.12: POKER NIGHT
pcall(require,'PRPGE_PDADice')   -- 1.0.12: LUCKY DICE
return CZ
