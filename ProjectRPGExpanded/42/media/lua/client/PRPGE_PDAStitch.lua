-- Survivor PDA 1.0.12 (user): Bank > FORGE > BILE STITCHING. Evil Bile repairs a piece of clothing (its condition and
-- its holes) and rerolls its MARROW WEAVING bonuses, with a chance - the SOUL MENDING page for clothing (made from
-- client/PRPGE_PDASoulMend.lua by tools/parts_1_0_12/clothforge/make_stitch_page.py). Pick a piece (left); the altar
-- shows it with its condition around it and its three bonus slots under it; REPAIR and each slot are switched on by a
-- click - every one adds Evil Bile and money and lowers the chance. STITCH sends it to the server
-- (server/PRPGE_BankClothForge.lua decides); a failure loses all paid and changes nothing.
if isServer and isServer() and not (isClient and isClient()) then return {} end
local G=PRPGE_PDAForge;if type(G)~='table' or not G.FX then return {} end
local WV=PRPGE_PDAWeave;if type(WV)~='table' or not WV.Clothes then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local FD=require 'PRPGE_ForgeData'
local M=require 'PRPGE_ClothForgeData'
local U=B.U;local P=PDA.P;local FX=G.FX
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,centre,glyph,hit,inside,width,lh,money,clamp,now,sound=U.line,U.centre,U.glyph,U.hit,U.inside,U.width,U.lh,U.money,U.clamp,U.now,U.sound
local light,ring,poly,bigIcon,mix,rnd=FX.light,FX.ring,FX.poly,FX.bigIcon,FX.mix,FX.rnd
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local SOUL={.50,.95,.35};local SOUL2={.80,1,.45};local WHITE={1,1,1}
local Q={sel=nil,repair=true,pick={},anim=nil,result=nil}
local function cfg() return B.state and type(B.state.cloth)=='table' and B.state.cloth or {} end
local function idOf(it) local ok,id=pcall(function() return it:getID() end);return ok and id or nil end
local function cond(it) return G.Num(it,'getCondition') or 0,math.max(1,G.Num(it,'getConditionMax') or 1) end
-- the souls carried (main inventory, as the mending takes them), read once a second
local function soulsHave()
 local t=now();if Q.soulN and t-(Q.soulAt or -10)<1 then return Q.soulN end;Q.soulAt=t
 local p=G.Player();local inv=p and p.getInventory and p:getInventory();local n=0
 if inv then local ok,c=pcall(function() return inv:getCountType(M.BILE_ITEM) end);if ok and tonumber(c) then n=tonumber(c) end end
 Q.soulN=n;return n
end
function Q.Busy() return Q.anim~=nil end
function Q.Frozen() local a=Q.anim;if a then return a.bal0-a.price end;return nil end
-- what is switched on for this weapon: the repair (only when worn), the slots (only with a bonus and another one possible)
local function plan(it)
 local slots=M.Slots(it);local steps,ats={},{}
 for _,sl in ipairs(slots) do if Q.pick[sl.at] and sl.key and sl.alt>0 then steps[#steps+1]=sl.step;ats[#ats+1]=sl.at end end
 local rep=Q.repair and M.Worn(it)
 local c=cfg();local q=M.Quote(M.Level(it),rep,steps,c.sp,c.sb)
 return q,rep,ats,slots
end
Q.Plan=plan
----------------------------------------------------------------------------
-- MEND: the try, the souls spiralling in, the result
----------------------------------------------------------------------------
local function go(it)
 if Q.anim or not it then return end
 local q,rep,ats=plan(it)
 if q.n==0 then B.Status(T('BankMendNothing','Choose a repair or a bonus to reroll'),false);sound('Deny');return end
 if (tonumber(B.state and B.state.bal) or 0)<q.price then B.Status(T('BankNoFunds','Not enough money in the bank'),false);sound('Deny');return end
 if soulsHave()<q.bile then B.Status(T('BankStitchNoBile','Not enough Evil Bile'),false);sound('Deny');return end
 Q.result=nil
 local c0,cm0=cond(it)
 Q.anim={t0=now(),dur=M.StitchDur(q.n),id=idOf(it),price=q.price,bile=q.bile,bal0=tonumber(B.state.bal) or 0,tick=now(),name=it:getName(),tex=G.TexOf(it),
  c0=c0,cm=cm0,ats=ats,rep=rep,perks0=M.Perks(it),have=soulsHave()}
 G.RpgSound('RPG_EnhanceStart');B.Ask('Stitch',{id=idOf(it),repair=rep,slots=ats})
end
Q.Go=go   -- (tests)
local function update()
 local a=Q.anim;if not a then return end
 local t=now();local k=clamp((t-a.t0)/a.dur,0,1)
 local gap=.36*(1-k*.8);if t-a.tick>=gap and k<1 then a.tick=t;G.RpgSound('RPG_EnhanceTick');Q.hitAt=t end
 if a.fail then Q.anim=nil;B.Status(T(tostring(a.fail),tostring(a.fail)),false);sound('Deny');return end
 if k>=1 and not a.r and t-a.t0>a.dur+6 then Q.anim=nil;B.Status(T('BankFailed','The bank could not do that'),false);return end
 if k<1 or not a.r then return end
 local r=a.r;Q.anim=nil;Q.result={r=r,at=t,name=a.name,tex=a.tex};Q.hitAt=nil;Q.soulN=nil;G.list=nil
 if r.res=='success' then G.RpgSound(r.new and 'RPG_EnhanceLegendary' or 'RPG_EnhanceRare');B.burst(nil,nil,30,'Prestige');Q.pick={}
 else sound('SlotStop');sound('Deny') end
end
----------------------------------------------------------------------------
-- the altar: the souls' ring, the condition around it, the weapon, the build-up and the result
----------------------------------------------------------------------------
local function altar(ui,r,it,t)
 local anim=PDA.Animated()
 local cx,cy=r.x+r.w/2,r.y+r.h/2;local R=math.floor(math.min(r.w,r.h)/2)-12
 local a=Q.anim;local k=a and clamp((t-a.t0)/a.dur,0,1) or 0
 local res=Q.result;local rk=res and clamp((t-res.at)/1.2,0,1) or 1;local kind=res and res.r.res
 local hk=Q.hitAt and clamp((t-Q.hitAt)/.16,0,1) or 1
 local sh=(anim and a) and (k*k*5+(1-hk)*2) or 0
 local sx,sy=cx+(sh>0 and math.sin(t*61)*sh or 0),cy+(sh>0 and math.cos(t*47)*sh*.8 or 0)
 local col=a and mix(SOUL,WHITE,k*.6) or SOUL
 Skin.Rounded(ui,sx-R,sy-R,2*R,2*R,R,{.02,.03,.06},1)
 light(ui,'Glow',sx,sy,R*2.3,.16+(a and k*.25 or 0),col)
 -- the condition: an arc round the altar (green - amber - red), full white after a repair
 local c,cm=0,1;if it then c,cm=cond(it) end
 if a and a.id==idOf(it) then c=a.c0 end
 local cf=clamp(c/cm,0,1);local cc=cf>.6 and green or cf>.3 and amber or red
 ring(ui,sx,sy,R*.92,R*.99,1,{.10,.10,.14},1)
 ring(ui,sx,sy,R*.92,R*.99,cf,cc,.95)
 -- the rune ring of souls: turning, faster during a try
 local spin=(anim and t*.3 or 0)+(a and (k*k*k)*18 or 0)
 for i=0,17 do local a0=spin+i*math.pi/9;local a1=a0+.10;local r1,r2=R*.78,R*.86
  local lit=a and (math.floor(i+k*40)-math.floor((i+k*40)/3)*3==0) or (i-math.floor(i/3)*3==0)
  poly(ui,sx+math.cos(a0)*r1,sy+math.sin(a0)*r1,sx+math.cos(a0)*r2,sy+math.sin(a0)*r2,sx+math.cos(a1)*r2,sy+math.sin(a1)*r2,sx+math.cos(a1)*r1,sy+math.sin(a1)*r1,lit and col or {.20,.26,.40},lit and .9 or .5) end
 -- the souls: lights circling the weapon; during a try they spiral in, one after the other
 local n=a and math.min(24,math.max(3,a.bile)) or 6
 for i=1,n do
  local ph=i/n*math.pi*2+(anim and t*(a and (1.2+k*5) or .7) or 0)
  local rr=R*(.62+.06*math.sin((anim and t or 0)*2+i))
  if a then local start=(i-1)/n*.7;local q=clamp((k-start)/.3,0,1);rr=rr*(1-q*.95) end
  local s=R*(.16+.04*math.sin((anim and t or 0)*3+i*1.7))
  light(ui,'Spark',sx+math.cos(ph)*rr,sy+math.sin(ph)*rr*.92,s,.85,(i-math.floor(i/2)*2==0) and SOUL or SOUL2)
 end
 -- the weapon
 local is=math.floor(R*.78)
 local tx=it and G.TexOf(it) or (res and res.tex)
 if tx then
  local bob=anim and math.sin(t*1.7)*R*.025 or 0;local tox=0
  if a and k>.5 and anim then tox=math.sin(t*67)*(k-.5)*10 end
  light(ui,'Glow',sx,sy,R*(1.2+(a and k*.5 or 0)),.35+(a and k*.3 or 0),col)
  bigIcon(ui,tx,sx-is/2+tox,sy-is/2+bob,is)
  if a and hk<1 then bigIcon(ui,tx,sx-is/2+tox,sy-is/2+bob,is,(1-hk)*.5);light(ui,'Ring',sx,sy,R*(.6+hk),(1-hk)*.7,SOUL2) end
  local f=it and M.Level(it) or 0
  if f>0 then local s=FD.Tag(f);local fc=FD.Color(f);centre(ui,s,sx+1,sy+is/2+3,R,{0,0,0},UIFont.Large);centre(ui,s,sx,sy+is/2+2,R,fc,UIFont.Large) end
 else centre(ui,T('CF_pick','Pick a piece of clothing'),cx,cy-lh(UIFont.Medium)/2,R*1.6,P.muted,UIFont.Medium) end
 -- lightning of souls at the end of a try
 if anim and a and k>.75 and rnd()<.6 then local ang=rnd()*math.pi*2;FX.bolt(ui,sx+math.cos(ang)*R*.9,sy+math.sin(ang)*R*.9,sx,sy,mix(SOUL2,WHITE,.5),.7,1.3) end
 -- the result
 if res and rk<1 then
  local rc=kind=='success' and SOUL or red
  Skin.Rounded(ui,sx-R,sy-R,2*R,2*R,R,kind=='success' and WHITE or rc,(kind=='success' and .5 or .3)*(1-rk)^2)
  light(ui,'Ring',sx,sy,R*(.6+rk*2),(1-rk)*.9,rc)
  if kind=='success' then local fl=FX.fxtex('Flare');if fl then local s=R*(2.2-rk*.5);ui:drawTextureScaled(fl,sx-s/2,sy-s/2,s,s,.7*(1-rk*.6),SOUL[1],SOUL[2],SOUL[3]) end end
 end
 if res then
  local word=kind=='success' and T('ST_ok','MENDED') or T('ST_fail','THE BILE DRIED UP')
  local c2=kind=='success' and SOUL or red
  local bw=math.min(r.w-20,width(word,UIFont.Large)+60);local bh=lh(UIFont.Large)+16;local by=cy-R-6
  light(ui,'Glow',cx,by+bh/2,bw*1.4,.35*(1-rk*.5),c2)
  Skin.Rounded(ui,cx-bw/2,by,bw,bh,10,{.02,.03,.06},.92);ui:drawRectBorder(cx-bw/2,by,bw,bh,1,c2[1],c2[2],c2[3])
  centre(ui,word,cx,by+8,bw-16,c2,UIFont.Large)
 elseif a then centre(ui,T('ST_hold','The bile is stitching...'),cx,cy+R+4,R*2,mix(SOUL,WHITE,k*.5),UIFont.Medium) end
end
----------------------------------------------------------------------------
-- the bonus slots under the altar: +5 / +7 / +10, a click switches its reroll
----------------------------------------------------------------------------
local function slotCards(ui,r,it,mx,my,t)
 local slots=it and M.Slots(it) or {}
 local a=Q.anim;local hold=a and a.id==idOf(it) and a.perks0 or nil
 local gap=10;local w=math.floor((r.w-gap*2)/3)
 local res=Q.result;local fresh=res and res.r.res=='success' and type(res.r.new)=='table' and res.r.new or nil;local rk=res and clamp((now()-res.at)/2,0,1) or 1
 for i=1,3 do
  local at=M.PERK_AT[i];local sl=slots[i] or {at=at,step=i};local x=r.x+(i-1)*(w+gap)
  local cr={x=x,y=r.y,w=w,h=r.h};local key=sl.key;if hold then key=hold[tostring(at)];if key and not M.PERKS[key] then key=nil end end
  local lc=FD.Color(at);local can=key and sl.alt>0 and not Q.anim;local on=can and Q.pick[at]
  local hov=can and inside(mx,my,cr)
  local pul=PDA.Animated() and (.6+.4*math.sin(t*5)) or 1
  Skin.Rounded(ui,cr.x,cr.y,cr.w,cr.h,10,on and {.16,.10,.26} or hov and {.10,.08,.16} or {.04,.04,.07},1)
  ui:drawRectBorder(cr.x,cr.y,cr.w,cr.h,on and pul or key and .7 or .3,on and SOUL2[1] or lc[1],on and SOUL2[2] or lc[2],on and SOUL2[3] or lc[3])
  if fresh and fresh[tostring(at)] and rk<1 then light(ui,'Glow',cr.x+cr.w/2,cr.y+cr.h/2,cr.w*1.2,.6*(1-rk),SOUL) end
  local y=cr.y+8
  line(ui,FD.Tag(at),cr.x+10,y,cr.w*.4,key and lc or P.muted,UIFont.Medium)
  local state=(not key and T('MD_locked','LOCKED')) or (on and T('MD_reroll_on','REROLL')) or (sl.alt<=0 and T('MD_noalt','no other bonus')) or (not sl.on and T('MD_off','inactive')) or ''
  if state~='' then local sc=on and SOUL2 or (not key) and P.muted or amber;local sw=math.min(cr.w*.56,width(state));line(ui,state,cr.x+cr.w-10-sw,y+(lh(UIFont.Medium)-lh())/2,cr.w*.56,sc) end
  if on then glyph(ui,'CZDice',cr.x+cr.w-10-lh(),cr.y+cr.h-lh()-8,lh(),SOUL2) end
  y=y+lh(UIFont.Medium)+6
  if key then
   line(ui,T('CF_perk_'..key,key),cr.x+10,y,cr.w-20,sl.on and P.text or P.muted);y=y+lh()+3
   line(ui,M.PerkText(key,i),cr.x+10,y,cr.w*.5,sl.on and green or P.muted)
   if fresh and fresh[tostring(at)] then line(ui,T('MD_new','NEW'),cr.x+cr.w*.5,y,cr.w*.3,SOUL) end
  else
   glyph(ui,'Lock',cr.x+10,y,lh(),P.muted);line(ui,sub(T('MD_reach','Reach [L] at the forge'),'L',FD.Tag(at)),cr.x+16+lh(),y,cr.w-26-lh(),P.muted)
  end
  if can then hit(ui,cr,function() Q.pick[at]=not Q.pick[at];Q.result=nil;sound(Q.pick[at] and 'Key' or 'Tap') end) end
 end
end
----------------------------------------------------------------------------
-- the page
----------------------------------------------------------------------------
function Q.Render(ui,area,mx,my,t)
 update()
 local list=WV.Clothes()
 local sel=nil;for _,it in ipairs(list) do if idOf(it)==Q.sel then sel=it end end
 if not sel and not Q.anim and list[1] then sel=list[1];Q.sel=idOf(sel) end
 local busy=Q.anim~=nil
 local lw=math.floor(area.w*.25);local rw=math.floor(area.w*.29);local mw=area.w-lw-rw-24
 local L={x=area.x,y=area.y,w=lw,h=area.h};local Mr={x=L.x+lw+12,y=area.y,w=mw,h=area.h};local R={x=Mr.x+mw+12,y=area.y,w=rw,h=area.h}
 -- the weapons: their forge level and condition
 PDA.Panel(ui,L.x,L.y,L.w,L.h,SOUL)
 line(ui,T('CF_clothes','YOUR CLOTHING'),L.x+12,L.y+10,L.w-24,SOUL,UIFont.Medium)
 local y=L.y+lh(UIFont.Medium)+18;local rh=lh()*2+14
 if #list==0 then U.para(ui,T('CF_none','No clothing in your inventory (clothing in bags does not count).'),L.x+12,y,L.w-24,P.muted) end
 for _,it in ipairs(G.Rows(ui,list,L,y,rh,mx,my)) do   -- 1.0.12: the list scrolls (wheel / keys)
  local rr={x=L.x+8,y=y,w=L.w-16,h=rh};local id=idOf(it);local on=id==Q.sel;local f=M.Level(it)
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,on and P.buttonHover or inside(mx,my,rr) and P.button or P.screen,1)
  ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,on and .9 or .3,SOUL[1],SOUL[2],SOUL[3])
  local is=rh-10;local tx=G.TexOf(it);if tx then TC.DrawIcon(ui,tx,rr.x+6,rr.y+5,is) end
  line(ui,tostring(it:getName() or ''),rr.x+is+14,rr.y+6,rr.w-is-22,on and P.text or P.accent)
  local c,cm=cond(it);local cf=clamp(c/cm,0,1);local cc=cf>.6 and green or cf>.3 and amber or red
  local bx=rr.x+is+14;local bw=math.floor((rr.w-is-22)*.45);local by=rr.y+10+lh()
  Skin.Rounded(ui,bx,by+3,bw,lh()-6,3,{.08,.08,.10},1);Skin.Rounded(ui,bx,by+3,math.max(3,bw*cf),lh()-6,3,cc,1)
  line(ui,math.floor(cf*100+.5)..' %',bx+bw+6,by,rr.w*.2,cc)
  if f>0 then local s=FD.Tag(f);line(ui,s,rr.x+rr.w-10-width(s),by,60,FD.Color(f)) end
  if not busy then hit(ui,rr,function() if Q.sel~=id then Q.sel=id;Q.result=nil;Q.pick={};sound('Tap') end end) end
  y=y+rh+6
 end
 -- the altar and the bonus slots
 PDA.Panel(ui,Mr.x,Mr.y,Mr.w,Mr.h,SOUL)
 line(ui,T('FG_tab_stitch','BILE STITCHING'),Mr.x+16,Mr.y+10,Mr.w-32,SOUL,UIFont.Large)
 local sh=lh()*3+26;local top=Mr.y+lh(UIFont.Large)+20;local msgH=lh(UIFont.Medium)+lh()+14
 local stageH=Mr.h-(top-Mr.y)-sh-msgH-24
 altar(ui,{x=Mr.x+10,y=top,w=Mr.w-20,h=stageH},sel,t)
 local ry=top+stageH+6
 if Q.result then
  local r=Q.result.r;local nm=tostring(Q.result.name or '')
  local msg
  if r.res=='success' then
   local parts={};if r.repair then parts[#parts+1]=T('ST_repaired','repaired') end
   if type(r.new)=='table' then for _,m in ipairs(M.PERK_AT) do local k=r.new[tostring(m)];if k then parts[#parts+1]=FD.Tag(m)..' '..T('CF_perk_'..k,k)..' '..M.PerkText(k,M.PerkStep(m) or 1) end end end
   msg=nm..':  '..table.concat(parts,'  /  ')
  else msg=sub(sub(T('ST_lost','Nothing changed: [P] and [S] Evil Bile lost'),'P',money(r.price or 0)),'S',r.bile or 0) end
  centre(ui,msg,Mr.x+Mr.w/2,ry,Mr.w-30,r.res=='success' and SOUL or red,UIFont.Medium)
 elseif not Q.anim then
  centre(ui,T('MD_pick','Click a bonus to reroll it'),Mr.x+Mr.w/2,ry+4,Mr.w-30,P.muted)
 end
 slotCards(ui,{x=Mr.x+14,y=Mr.y+Mr.h-sh-14,w=Mr.w-28,h=sh},sel,mx,my,t)
 -- the mend: what is switched on, the chance, the cost, MEND
 PDA.Panel(ui,R.x,R.y,R.w,R.h,SOUL)
 local x0,w0=R.x+14,R.w-28;y=R.y+12
 if not sel then line(ui,T('CF_pick','Pick a piece of clothing'),x0,y,w0,P.muted,UIFont.Medium);return end
 local q,rep,ats,slots=plan(sel)
 local a=Q.anim;if a and a.id==idOf(sel) then q={price=a.price,bile=a.bile,ok=q.ok,n=q.n} end
 line(ui,T('ST_title','STITCH AND REROLL'),x0,y,w0,SOUL,UIFont.Medium);y=y+lh(UIFont.Medium)+10
 -- REPAIR: a switch (only for a worn weapon)
 local c,cm=cond(sel);local worn=M.Worn(sel)
 local sr={x=x0,y=y,w=w0,h=lh()*2+12};local son=Q.repair and worn
 Skin.Rounded(ui,sr.x,sr.y,sr.w,sr.h,8,son and {.08,.14,.20} or {.04,.04,.07},1);ui:drawRectBorder(sr.x,sr.y,sr.w,sr.h,son and 1 or .35,SOUL[1],SOUL[2],SOUL[3])
 local bs=lh();Skin.Rounded(ui,sr.x+10,sr.y+(sr.h-bs)/2,bs,bs,4,son and SOUL or {.12,.12,.16},1)
 if son then Skin.Rounded(ui,sr.x+14,sr.y+(sr.h-bs)/2+4,bs-8,bs-8,3,{.02,.05,.10},1) end
 line(ui,T('MD_repair','REPAIR'),sr.x+bs+20,sr.y+6,sr.w-bs-30,worn and P.text or P.muted)
 local f=M.Level(sel)
 local nh=M.Holes(sel);line(ui,worn and (math.floor(c)..' / '..math.floor(cm)..(nh>0 and ('   '..sub(T('ST_holes','[N] holes'),'N',nh)) or '')..'   +'..M.REPAIR_BILE[f+1]..' '..T('ST_bile','Evil Bile')) or T('ST_full','Whole: nothing to repair'),sr.x+bs+20,sr.y+8+lh(),sr.w-bs-30,worn and P.muted or green)
 if worn and not busy then hit(ui,sr,function() Q.repair=not Q.repair;Q.result=nil;sound('Tap') end) end
 y=y+sr.h+8
 -- the rerolls switched on, each with its own cost
 for i,sl in ipairs(slots) do if Q.pick[sl.at] and sl.key and sl.alt>0 then
  glyph(ui,'CZDice',x0,y,lh(),SOUL2)
  line(ui,sub(T('MD_reroll_l','Reroll [L]'),'L',FD.Tag(sl.at))..'  '..T('CF_perk_'..sl.key,sl.key),x0+lh()+8,y,w0*.62,P.text)
  local s2='+'..M.REROLL_BILE[i]..'  -'..math.floor(M.REROLL_RISK[i]*100+.5)..' %';line(ui,s2,x0+w0-width(s2),y,w0*.36,SOUL2);y=y+lh()+4
 end end
 y=y+4
 -- the chance (user: show how much it can fail)
 y=FX.chanceRow(ui,x0,y,w0,T('FG_c_success','Success'),q.ok,SOUL)
 y=FX.chanceRow(ui,x0,y,w0,T('MD_c_fail','Fails (all paid is lost)'),q.n>0 and 1-q.ok or 0,red)
 if q.n>1 then line(ui,T('MD_more','Every choice adds to the cost and to the risk'),x0,y,w0,amber);y=y+lh()+6 end
 y=y+4
 line(ui,T('FG_cost','COST'),x0,y,w0,SOUL);y=y+lh()+4
 local bal=tonumber(B.state and B.state.bal) or 0;local have=soulsHave();if a and a.have then have=a.have end
 glyph(ui,'Coin',x0,y,lh(),gold);line(ui,money(q.price),x0+lh()+8,y,w0*.6,bal>=q.price and P.text or red);y=y+lh()+4
 local bi=lh();if not U.item(ui,M.BILE_ITEM,x0,y,bi) then glyph(ui,'Heart',x0,y,bi,SOUL) end
 line(ui,T('ST_bile','Evil Bile')..'  '..tostring(have)..' / '..tostring(q.bile),x0+bi+8,y,w0-bi-8,have>=q.bile and P.text or red);y=y+lh()+10
 local kh=math.max(70,math.floor(R.h*.16));local can=not busy and q.n>0 and bal>=q.price and have>=q.bile
 local label=busy and T('ST_hold','The bile is stitching...') or (rep and #ats>0 and T('ST_go_both','STITCH + REROLL')) or (#ats>0 and T('MD_go_reroll','REROLL')) or T('ST_go','STITCH')
 local okC,CZ=pcall(require,'PRPGE_PDACasino');if not okC then CZ=nil end
 local kr={x=x0,y=R.y+R.h-kh-12,w=w0,h=kh}
 if CZ and CZ.BigKey then CZ.BigKey(ui,kr,label,q.n>0 and money(q.price) or T('MD_none','Nothing chosen'),can,busy,function() go(sel) end,mx,my,t)
 else U.button(ui,kr,label,function() go(sel) end,SOUL,not can,false,mx,my) end
end
-- the server's answer (kept until the build-up ends)
local result=B.HANDLERS.Result
B.HANDLERS.Result=function(a)
 if type(a)=='table' and a.op=='Stitch' then
  local g=Q.anim;if g then if a.ok then g.r=type(a.info)=='table' and a.info or {} else g.fail=tostring(a.code) end end
  return
 end
 return result(a)
end
PRPGE_PDAStitch=Q
return Q
